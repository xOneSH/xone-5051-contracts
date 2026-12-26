// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

/// @title W32USD — Clean 6-decimal ERC-20 test token for Wave 32 zero-ECDSA PQ onboarding
contract W32USD {
    string public constant name = "Wave 32 Zero-ECDSA PQ USD";
    string public constant symbol = "W32USD";
    uint8 public constant decimals = 6;

    address public immutable owner;
    uint256 public totalSupply;
    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);

    error OnlyOwner();
    error InsufficientBalance();
    error InsufficientAllowance();

    constructor() {
        owner = address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90);
    }

    function mint(address to, uint256 amount) external {
        if (msg.sender != owner) revert OnlyOwner();
        totalSupply += amount;
        balanceOf[to] += amount;
        emit Transfer(address(0), to, amount);
    }

    function transfer(address to, uint256 amount) external returns (bool) {
        _transfer(msg.sender, to, amount);
        return true;
    }

    function approve(address spender, uint256 amount) external returns (bool) {
        allowance[msg.sender][spender] = amount;
        emit Approval(msg.sender, spender, amount);
        return true;
    }

    function transferFrom(address from, address to, uint256 amount) external returns (bool) {
        uint256 allowed = allowance[from][msg.sender];
        if (allowed < amount) revert InsufficientAllowance();
        if (allowed != type(uint256).max) {
            unchecked {
                allowance[from][msg.sender] = allowed - amount;
            }
        }
        _transfer(from, to, amount);
        return true;
    }

    function _transfer(address from, address to, uint256 amount) internal {
        uint256 bal = balanceOf[from];
        if (bal < amount) revert InsufficientBalance();
        unchecked {
            balanceOf[from] = bal - amount;
            balanceOf[to] += amount;
        }
        emit Transfer(from, to, amount);
    }
}

interface IERC20Min {
    function transfer(address to, uint256 amount) external returns (bool);
}

/// @title PQNativeAccount — Zero-ECDSA native post-quantum smart account
/// @notice Holds zero ECDSA owner address. Operational authorization uses ML-DSA-65 (precompile 0x0113)
///         backed by keccak256(pubkey) + SSTORE2 bytecode pointer (STOP || 1,952 B pubkey).
///         Cold-key operational rotation uses SLH-DSA-SHA2-128s (precompile 0x0115) without ECDSA.
contract PQNativeAccount {
    uint256 public constant ML_DSA_65_PUBKEY_BYTES = 1952;
    uint256 public constant ML_DSA_65_SIG_BYTES = 3309;
    uint256 public constant SLH_DSA_128S_PUBKEY_BYTES = 32;
    uint256 public constant SLH_DSA_128S_SIG_BYTES = 7856;

    bytes32 public constant EXEC_DOMAIN = keccak256("XONE_W32_PQ_NATIVE_EXEC_V1");
    bytes32 public constant RECOVERY_DOMAIN = keccak256("XONE_W32_PQ_NATIVE_RECOVERY_SLHDSA_V1");

    bytes4 internal constant ERC1271_MAGIC = 0x1626ba7e;
    bytes4 internal constant ERC1271_INVALID = 0xffffffff;

    address public immutable factory;

    bytes32 public mlDsaPkHash;
    address public mlDsaPkPtr;
    bytes32 public slhDsaPkHash;
    uint64 public keyEpoch;
    uint64 public nonce;
    uint64 public recoveryNonce;

    event AccountInitialized(
        bytes32 indexed mlDsaPkHash,
        address indexed mlDsaPkPtr,
        bytes32 slhDsaPkHash,
        uint64 keyEpoch
    );
    event Executed(
        address indexed target,
        uint256 value,
        uint64 indexed keyEpoch,
        uint64 nonce,
        address feeToken,
        uint256 feeAmount,
        address indexed relayer,
        bool usedSstore2
    );
    event OperationalKeyRotated(
        uint64 indexed newKeyEpoch,
        bytes32 oldMlDsaPkHash,
        bytes32 newMlDsaPkHash,
        address newMlDsaPkPtr,
        uint64 recoveryNonce,
        address indexed relayer
    );
    event PQVerifyGas(bytes32 indexed tag, uint256 gasUsed);

    error OnlyFactory();
    error AlreadyInitialized();
    error NotInitialized();
    error InvalidPubkeyLength();
    error InvalidPubkeyHash();
    error InvalidSlhPubkeyHash();
    error InvalidSignatureLength();
    error InvalidPQSignature();
    error InvalidSlhSignature();
    error DeadlineExpired();
    error RelayerFeeTooHigh();
    error SSTORE2DeployFailed();
    error SSTORE2HashMismatch();
    error CallFailed();
    error FeeTransferFailed();

    constructor() {
        factory = msg.sender;
    }

    receive() external payable {}

    /// @notice Called exactly once by PQZeroEcdsaFactory during counterfactual deployment.
    function initialize(bytes calldata mlDsaPubkey, bytes32 slhDsaPkHash_) external {
        if (msg.sender != factory) revert OnlyFactory();
        if (keyEpoch != 0) revert AlreadyInitialized();
        if (mlDsaPubkey.length != ML_DSA_65_PUBKEY_BYTES) revert InvalidPubkeyLength();
        if (slhDsaPkHash_ == bytes32(0)) revert InvalidSlhPubkeyHash();

        address ptr = _deploySSTORE2(mlDsaPubkey);
        bytes32 pkHash = keccak256(mlDsaPubkey);

        mlDsaPkHash = pkHash;
        mlDsaPkPtr = ptr;
        slhDsaPkHash = slhDsaPkHash_;
        keyEpoch = 1;

        emit AccountInitialized(pkHash, ptr, slhDsaPkHash_, 1);
    }

    // ---------------------------------------------------------------- digests

    function executionDigest(
        address target,
        uint256 value,
        bytes calldata data,
        uint64 deadline,
        address feeToken,
        uint256 maxFee,
        address relayer
    ) public view returns (bytes32) {
        return keccak256(
            abi.encode(
                EXEC_DOMAIN,
                block.chainid,
                address(this),
                keyEpoch,
                nonce,
                target,
                value,
                keccak256(data),
                deadline,
                feeToken,
                maxFee,
                relayer
            )
        );
    }

    function recoveryDigest(
        bytes32 newMlDsaPkHash,
        uint64 deadline
    ) public view returns (bytes32) {
        return keccak256(
            abi.encode(
                RECOVERY_DOMAIN,
                block.chainid,
                address(this),
                recoveryNonce,
                keyEpoch,
                newMlDsaPkHash,
                deadline
            )
        );
    }

    // ---------------------------------------------------------------- execution

    /// @notice Gasless execution verifying ML-DSA-65 (0x0113) against SSTORE2-stored 1,952 B pubkey.
    function executeSstore2(
        address target,
        uint256 value,
        bytes calldata data,
        uint64 deadline,
        address feeToken,
        uint256 feeAmount,
        uint256 maxFee,
        address relayer,
        bytes calldata sig
    ) external returns (bytes memory result) {
        if (keyEpoch == 0) revert NotInitialized();
        if (block.timestamp > deadline) revert DeadlineExpired();
        if (feeAmount > maxFee) revert RelayerFeeTooHigh();
        if (sig.length != ML_DSA_65_SIG_BYTES) revert InvalidSignatureLength();

        bytes32 digest = executionDigest(target, value, data, deadline, feeToken, maxFee, relayer);
        (bool ok, uint256 vg) = _verifyMlDsaPointer(mlDsaPkPtr, mlDsaPkHash, sig, digest);
        emit PQVerifyGas("EXECUTE_SSTORE2", vg);
        if (!ok) revert InvalidPQSignature();

        uint64 usedNonce = nonce;
        unchecked {
            nonce = usedNonce + 1;
        }

        result = _executeAndPayFee(target, value, data, feeToken, feeAmount, relayer);
        emit Executed(target, value, keyEpoch, usedNonce, feeToken, feeAmount, relayer, true);
    }

    /// @notice Identical execution using raw calldata pubkey for apples-to-apples gas comparison.
    function executeCalldata(
        address target,
        uint256 value,
        bytes calldata data,
        uint64 deadline,
        address feeToken,
        uint256 feeAmount,
        uint256 maxFee,
        address relayer,
        bytes calldata pubkey,
        bytes calldata sig
    ) external returns (bytes memory result) {
        if (keyEpoch == 0) revert NotInitialized();
        if (block.timestamp > deadline) revert DeadlineExpired();
        if (feeAmount > maxFee) revert RelayerFeeTooHigh();
        if (pubkey.length != ML_DSA_65_PUBKEY_BYTES) revert InvalidPubkeyLength();
        if (keccak256(pubkey) != mlDsaPkHash) revert InvalidPubkeyHash();
        if (sig.length != ML_DSA_65_SIG_BYTES) revert InvalidSignatureLength();

        bytes32 digest = executionDigest(target, value, data, deadline, feeToken, maxFee, relayer);
        (bool ok, uint256 vg) = _verifyMlDsaCalldata(pubkey, sig, digest);
        emit PQVerifyGas("EXECUTE_CALLDATA", vg);
        if (!ok) revert InvalidPQSignature();

        uint64 usedNonce = nonce;
        unchecked {
            nonce = usedNonce + 1;
        }

        result = _executeAndPayFee(target, value, data, feeToken, feeAmount, relayer);
        emit Executed(target, value, keyEpoch, usedNonce, feeToken, feeAmount, relayer, false);
    }

    // ---------------------------------------------------------------- ERC-1271

    /// @notice ERC-1271 signature validation using the SSTORE2 ML-DSA-65 public key and precompile 0x0113.
    function isValidSignature(bytes32 hash, bytes calldata signature) external view returns (bytes4) {
        if (keyEpoch == 0 || signature.length != ML_DSA_65_SIG_BYTES) {
            return ERC1271_INVALID;
        }
        (bool ok, ) = _verifyMlDsaPointer(mlDsaPkPtr, mlDsaPkHash, signature, hash);
        return ok ? ERC1271_MAGIC : ERC1271_INVALID;
    }

    // ---------------------------------------------------------------- cold-key SLH-DSA recovery

    /// @notice Rotates the operational ML-DSA-65 key using the cold SLH-DSA-SHA2-128s (0x0115) recovery key.
    function rotateOperationalKeySLHDSA(
        bytes calldata newMlDsaPubkey,
        uint64 deadline,
        bytes calldata slhPubkey,
        bytes calldata slhSig
    ) external returns (uint64 newEpoch, address newPtr) {
        if (keyEpoch == 0) revert NotInitialized();
        if (block.timestamp > deadline) revert DeadlineExpired();
        if (newMlDsaPubkey.length != ML_DSA_65_PUBKEY_BYTES) revert InvalidPubkeyLength();
        if (slhPubkey.length != SLH_DSA_128S_PUBKEY_BYTES || keccak256(slhPubkey) != slhDsaPkHash) {
            revert InvalidSlhPubkeyHash();
        }
        if (slhSig.length != SLH_DSA_128S_SIG_BYTES) revert InvalidSignatureLength();

        bytes32 newPkHash = keccak256(newMlDsaPubkey);
        bytes32 digest = recoveryDigest(newPkHash, deadline);
        (bool ok, uint256 vg) = _verifySlh(slhPubkey, slhSig, digest);
        emit PQVerifyGas("ROTATE_SLHDSA", vg);
        if (!ok) revert InvalidSlhSignature();

        bytes32 oldPkHash = mlDsaPkHash;
        newPtr = _deploySSTORE2(newMlDsaPubkey);
        mlDsaPkHash = newPkHash;
        mlDsaPkPtr = newPtr;
        unchecked {
            keyEpoch += 1;
            recoveryNonce += 1;
        }
        newEpoch = keyEpoch;

        emit OperationalKeyRotated(newEpoch, oldPkHash, newPkHash, newPtr, recoveryNonce, msg.sender);
    }

    // ---------------------------------------------------------------- internals

    function _executeAndPayFee(
        address target,
        uint256 value,
        bytes calldata data,
        address feeToken,
        uint256 feeAmount,
        address relayer
    ) internal returns (bytes memory result) {
        bool ok;
        (ok, result) = target.call{value: value}(data);
        if (!ok) revert CallFailed();

        if (feeAmount > 0) {
            if (feeToken == address(0)) {
                (bool feeOk, ) = relayer.call{value: feeAmount}("");
                if (!feeOk) revert FeeTransferFailed();
            } else {
                bool feeOk = IERC20Min(feeToken).transfer(relayer, feeAmount);
                if (!feeOk) revert FeeTransferFailed();
            }
        }
    }

    function _deploySSTORE2(bytes calldata data) internal returns (address pointer) {
        // runtime bytecode: 0x00 (STOP) || 1,952 B pubkey => 1,953 B (0x07a1)
        bytes memory creationCode = abi.encodePacked(hex"6107a180600a3d393df300", data);
        assembly {
            pointer := create(0, add(creationCode, 0x20), mload(creationCode))
        }
        if (pointer == address(0)) revert SSTORE2DeployFailed();
    }

    function _verifyMlDsaCalldata(
        bytes calldata pubkey,
        bytes calldata sig,
        bytes32 digest
    ) internal view returns (bool ok, uint256 vg) {
        assembly {
            let buf := mload(0x40)
            calldatacopy(buf, pubkey.offset, 1952)
            calldatacopy(add(buf, 1952), sig.offset, 3309)
            mstore(add(buf, 5261), digest)
            let g0 := gas()
            let s := staticcall(gas(), 0x0113, buf, 5293, 0x00, 0x20)
            vg := sub(g0, gas())
            ok := and(and(s, eq(returndatasize(), 0x20)), eq(mload(0x00), 1))
        }
    }

    function _verifyMlDsaPointer(
        address ptr,
        bytes32 expectHash,
        bytes calldata sig,
        bytes32 digest
    ) internal view returns (bool ok, uint256 vg) {
        bytes32 h;
        assembly {
            let buf := mload(0x40)
            extcodecopy(ptr, buf, 1, 1952)
            calldatacopy(add(buf, 1952), sig.offset, 3309)
            mstore(add(buf, 5261), digest)
            h := keccak256(buf, 1952)
        }
        if (h != expectHash) revert SSTORE2HashMismatch();
        assembly {
            let buf := mload(0x40)
            let g0 := gas()
            let s := staticcall(gas(), 0x0113, buf, 5293, 0x00, 0x20)
            vg := sub(g0, gas())
            ok := and(and(s, eq(returndatasize(), 0x20)), eq(mload(0x00), 1))
        }
    }

    function _verifySlh(
        bytes calldata pubkey,
        bytes calldata sig,
        bytes32 digest
    ) internal view returns (bool ok, uint256 vg) {
        assembly {
            let buf := mload(0x40)
            calldatacopy(buf, pubkey.offset, 32)
            calldatacopy(add(buf, 32), sig.offset, 7856)
            mstore(add(buf, 7888), digest)
            let g0 := gas()
            let s := staticcall(gas(), 0x0115, buf, 7920, 0x00, 0x20)
            vg := sub(g0, gas())
            ok := and(and(s, eq(returndatasize(), 0x20)), eq(mload(0x00), 1))
        }
    }
}

/// @title PQZeroEcdsaFactory — Deterministic counterfactual onboarding for zero-ECDSA PQ accounts
/// @notice Binds the CREATE2 address to keccak256(abi.encode(mlDsaPkHash, slhDsaPkHash, salt)) so
///         a counterfactual address can receive funds before deployment and cannot be hijacked.
contract PQZeroEcdsaFactory {
    bytes32 public immutable accountCreationCodeHash;

    event AccountDeployedAndExecuted(
        address indexed account,
        bytes32 indexed mlDsaPkHash,
        bytes32 indexed slhDsaPkHash,
        bytes32 salt,
        address relayer
    );

    error InvalidPubkeyLength();
    error InvalidSlhPubkeyHash();
    error AccountAlreadyDeployed();

    constructor() {
        accountCreationCodeHash = keccak256(type(PQNativeAccount).creationCode);
    }

    function effectiveSalt(
        bytes32 mlDsaPkHash,
        bytes32 slhDsaPkHash,
        bytes32 salt
    ) public pure returns (bytes32) {
        return keccak256(abi.encode(mlDsaPkHash, slhDsaPkHash, salt));
    }

    /// @notice Deterministic CREATE2 counterfactual address bound to both PQ key hashes and salt.
    function predictAddress(
        bytes32 mlDsaPkHash,
        bytes32 slhDsaPkHash,
        bytes32 salt
    ) public view returns (address) {
        bytes32 effSalt = effectiveSalt(mlDsaPkHash, slhDsaPkHash, salt);
        bytes32 hash = keccak256(
            abi.encodePacked(bytes1(0xff), address(this), effSalt, accountCreationCodeHash)
        );
        return address(uint160(uint256(hash)));
    }

    /// @notice Atomically deploys PQNativeAccount at its counterfactual address, materializes its
    ///         SSTORE2 ML-DSA-65 pubkey pointer, and executes the user's first gasless spend.
    function deployAndExecute(
        bytes calldata mlDsaPubkey,
        bytes32 slhDsaPkHash,
        bytes32 salt,
        address target,
        uint256 value,
        bytes calldata data,
        uint64 deadline,
        address feeToken,
        uint256 feeAmount,
        uint256 maxFee,
        address relayer,
        bytes calldata sig
    ) external returns (address account) {
        if (mlDsaPubkey.length != 1952) revert InvalidPubkeyLength();
        if (slhDsaPkHash == bytes32(0)) revert InvalidSlhPubkeyHash();

        bytes32 mlDsaPkHash = keccak256(mlDsaPubkey);
        address predicted = predictAddress(mlDsaPkHash, slhDsaPkHash, salt);
        if (predicted.code.length != 0) revert AccountAlreadyDeployed();

        bytes32 effSalt = effectiveSalt(mlDsaPkHash, slhDsaPkHash, salt);
        PQNativeAccount acc = new PQNativeAccount{salt: effSalt}();
        account = address(acc);

        acc.initialize(mlDsaPubkey, slhDsaPkHash);
        acc.executeSstore2(target, value, data, deadline, feeToken, feeAmount, maxFee, relayer, sig);

        emit AccountDeployedAndExecuted(account, mlDsaPkHash, slhDsaPkHash, salt, relayer);
    }
}
