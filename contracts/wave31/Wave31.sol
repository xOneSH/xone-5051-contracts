// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

/// @title W31USD — Minimal 6-decimal ERC-20 test token for Wave 31 fleet accounts & relayer fee accounting
contract W31USD {
    string public constant name = "Wave 31 PQ Shared Keystore USD";
    string public constant symbol = "W31USD";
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
        owner = msg.sender;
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

/// @title PQSharedKeystore — Post-Quantum shared key slots with atomic 1-tx fleet key rotation
/// @notice Each bytes32 keySlot stores ONLY keccak256(mlDsaPubkey), an SSTORE2 pointer holding the 1,952 B ML-DSA-65
///         public key, keccak256(slhDsaPubkey) of an independent break-glass guardian, keyEpoch, slotNonce, guardianNonce.
///         Any number of PQKeystoreAccount instances bound to the same keySlot follow one rotation transaction.
contract PQSharedKeystore {
    uint256 public constant SCHEME_ML_DSA_65 = 0x0113;
    uint256 public constant SCHEME_SLH_DSA_128S = 0x0115;
    uint256 public constant ML_DSA_65_PUBKEY_BYTES = 1952;
    uint256 public constant ML_DSA_65_SIG_BYTES = 3309;
    uint256 public constant SLH_DSA_128S_PUBKEY_BYTES = 32;
    uint256 public constant SLH_DSA_128S_SIG_BYTES = 7856;

    bytes32 public constant ROTATE_MLDSA_DOMAIN = keccak256("XONE_W31_KEYSTORE_ROTATE_MLDSA_V1");
    bytes32 public constant ROTATE_SLHDSA_DOMAIN = keccak256("XONE_W31_KEYSTORE_EMERGENCY_ROTATE_SLHDSA_V1");

    struct KeySlotRecord {
        bytes32 mlDsaPubkeyHash;
        address sstore2Pointer;
        uint64 keyEpoch;
        uint64 slotNonce;
        uint64 guardianNonce;
        bytes32 slhDsaPubkeyHash;
    }

    mapping(bytes32 => KeySlotRecord) internal slots;
    address public immutable registrar;
    uint256 public slotCount;

    event SlotRegistered(
        bytes32 indexed slot,
        address indexed registrar,
        bytes32 mlDsaPubkeyHash,
        address sstore2Pointer,
        bytes32 slhDsaPubkeyHash,
        uint64 keyEpoch
    );
    event KeyRotated(
        bytes32 indexed slot,
        uint64 indexed keyEpoch,
        bytes32 oldMlDsaPubkeyHash,
        bytes32 newMlDsaPubkeyHash,
        address newSstore2Pointer,
        bool breakGlass,
        address relayer
    );
    event PQVerifyGas(bytes32 indexed tag, uint256 gasUsed);

    error OnlyRegistrar();
    error SlotAlreadyRegistered();
    error SlotNotRegistered();
    error InvalidPubkeyLength();
    error InvalidCurrentPubkey();
    error InvalidGuardianPubkey();
    error InvalidSignatureLength();
    error InvalidPQSignature();
    error InvalidSlhSignature();
    error DeadlineExpired();
    error SSTORE2DeployFailed();
    error SSTORE2HashMismatch();

    constructor() {
        registrar = msg.sender;
    }

    // ---------------------------------------------------------------- views

    function getSlot(bytes32 slot) external view returns (KeySlotRecord memory) {
        return slots[slot];
    }

    function keyEpochOf(bytes32 slot) external view returns (uint64) {
        return slots[slot].keyEpoch;
    }

    function slotNonceOf(bytes32 slot) external view returns (uint64) {
        return slots[slot].slotNonce;
    }

    function guardianNonceOf(bytes32 slot) external view returns (uint64) {
        return slots[slot].guardianNonce;
    }

    function mlDsaPubkeyHashOf(bytes32 slot) external view returns (bytes32) {
        return slots[slot].mlDsaPubkeyHash;
    }

    function sstore2PointerOf(bytes32 slot) external view returns (address) {
        return slots[slot].sstore2Pointer;
    }

    function slhDsaPubkeyHashOf(bytes32 slot) external view returns (bytes32) {
        return slots[slot].slhDsaPubkeyHash;
    }

    /// @notice Reads the slot's current 1,952 B ML-DSA-65 public key from its SSTORE2 pointer (EXTCODECOPY, skip STOP byte).
    function readMlDsaPubkey(bytes32 slot) public view returns (bytes memory pk) {
        KeySlotRecord storage r = slots[slot];
        if (r.keyEpoch == 0) revert SlotNotRegistered();
        address ptr = r.sstore2Pointer;
        pk = new bytes(1952);
        assembly {
            extcodecopy(ptr, add(pk, 0x20), 1, 1952)
        }
        if (keccak256(pk) != r.mlDsaPubkeyHash) revert SSTORE2HashMismatch();
    }

    function rotateDigestMLDSA(
        bytes32 slot,
        bytes32 newMlDsaPubkeyHash,
        uint64 deadline
    ) public view returns (bytes32) {
        KeySlotRecord storage r = slots[slot];
        return keccak256(
            abi.encode(
                ROTATE_MLDSA_DOMAIN,
                block.chainid,
                address(this),
                slot,
                r.keyEpoch,
                r.slotNonce,
                newMlDsaPubkeyHash,
                deadline
            )
        );
    }

    function emergencyRotateDigestSLHDSA(
        bytes32 slot,
        bytes32 newMlDsaPubkeyHash,
        uint64 deadline
    ) public view returns (bytes32) {
        KeySlotRecord storage r = slots[slot];
        return keccak256(
            abi.encode(
                ROTATE_SLHDSA_DOMAIN,
                block.chainid,
                address(this),
                slot,
                r.keyEpoch,
                r.guardianNonce,
                newMlDsaPubkeyHash,
                deadline
            )
        );
    }

    // ---------------------------------------------------------------- registration

    /// @notice Registers a key slot with its initial ML-DSA-65 key (stored via SSTORE2) and SLH-DSA-128s guardian hash.
    function registerSlot(bytes32 slot, bytes calldata mlDsaPubkey, bytes calldata slhDsaPubkey) external {
        if (msg.sender != registrar) revert OnlyRegistrar();
        if (slots[slot].keyEpoch != 0) revert SlotAlreadyRegistered();
        if (mlDsaPubkey.length != ML_DSA_65_PUBKEY_BYTES) revert InvalidPubkeyLength();
        if (slhDsaPubkey.length != SLH_DSA_128S_PUBKEY_BYTES) revert InvalidPubkeyLength();

        address ptr = _deploySSTORE2(mlDsaPubkey);
        slots[slot] = KeySlotRecord({
            mlDsaPubkeyHash: keccak256(mlDsaPubkey),
            sstore2Pointer: ptr,
            keyEpoch: 1,
            slotNonce: 0,
            guardianNonce: 0,
            slhDsaPubkeyHash: keccak256(slhDsaPubkey)
        });
        unchecked {
            slotCount += 1;
        }
        emit SlotRegistered(slot, msg.sender, keccak256(mlDsaPubkey), ptr, keccak256(slhDsaPubkey), 1);
    }

    // ---------------------------------------------------------------- rotation

    /// @notice Rotates the active ML-DSA-65 key of a slot, authorized by the CURRENT ML-DSA-65 key.
    ///         Updates hash + deploys the new SSTORE2 pointer + bumps keyEpoch & slotNonce in ONE atomic transaction.
    function rotateKeyMLDSA(
        bytes32 slot,
        bytes calldata currentPubkey,
        bytes calldata newMlDsaPubkey,
        uint64 deadline,
        bytes calldata sig
    ) external {
        KeySlotRecord storage r = slots[slot];
        if (r.keyEpoch == 0) revert SlotNotRegistered();
        if (block.timestamp > deadline) revert DeadlineExpired();
        if (currentPubkey.length != ML_DSA_65_PUBKEY_BYTES || keccak256(currentPubkey) != r.mlDsaPubkeyHash) {
            revert InvalidCurrentPubkey();
        }
        if (newMlDsaPubkey.length != ML_DSA_65_PUBKEY_BYTES) revert InvalidPubkeyLength();
        if (sig.length != ML_DSA_65_SIG_BYTES) revert InvalidSignatureLength();

        bytes32 digest = rotateDigestMLDSA(slot, keccak256(newMlDsaPubkey), deadline);
        (bool ok, uint256 vg) = _verifyMlDsaCalldata(currentPubkey, sig, digest);
        emit PQVerifyGas("ROTATE_MLDSA", vg);
        if (!ok) revert InvalidPQSignature();

        bytes32 oldHash = r.mlDsaPubkeyHash;
        address ptr = _deploySSTORE2(newMlDsaPubkey);
        r.mlDsaPubkeyHash = keccak256(newMlDsaPubkey);
        r.sstore2Pointer = ptr;
        unchecked {
            r.keyEpoch += 1;
            r.slotNonce += 1;
        }
        emit KeyRotated(slot, r.keyEpoch, oldHash, r.mlDsaPubkeyHash, ptr, false, msg.sender);
    }

    /// @notice Break-glass rotation authorized by the independent SLH-DSA-SHA2-128s (0x0115) guardian key.
    function emergencyRotateKeySLHDSA(
        bytes32 slot,
        bytes calldata slhPubkey,
        bytes calldata newMlDsaPubkey,
        uint64 deadline,
        bytes calldata slhSig
    ) external {
        KeySlotRecord storage r = slots[slot];
        if (r.keyEpoch == 0) revert SlotNotRegistered();
        if (block.timestamp > deadline) revert DeadlineExpired();
        if (slhPubkey.length != SLH_DSA_128S_PUBKEY_BYTES || keccak256(slhPubkey) != r.slhDsaPubkeyHash) {
            revert InvalidGuardianPubkey();
        }
        if (newMlDsaPubkey.length != ML_DSA_65_PUBKEY_BYTES) revert InvalidPubkeyLength();
        if (slhSig.length != SLH_DSA_128S_SIG_BYTES) revert InvalidSignatureLength();

        bytes32 digest = emergencyRotateDigestSLHDSA(slot, keccak256(newMlDsaPubkey), deadline);
        (bool ok, uint256 vg) = _verifySlh(slhPubkey, slhSig, digest);
        emit PQVerifyGas("EMERGENCY_ROTATE_SLHDSA", vg);
        if (!ok) revert InvalidSlhSignature();

        bytes32 oldHash = r.mlDsaPubkeyHash;
        address ptr = _deploySSTORE2(newMlDsaPubkey);
        r.mlDsaPubkeyHash = keccak256(newMlDsaPubkey);
        r.sstore2Pointer = ptr;
        unchecked {
            r.keyEpoch += 1;
            r.guardianNonce += 1;
        }
        emit KeyRotated(slot, r.keyEpoch, oldHash, r.mlDsaPubkeyHash, ptr, true, msg.sender);
    }

    // ---------------------------------------------------------------- verification for bound accounts

    /// @notice Verifies an ML-DSA-65 signature against the slot's active key, with the public key supplied in calldata.
    function verifyForSlotRaw(
        bytes32 slot,
        bytes32 digest,
        bytes calldata pubkey,
        bytes calldata sig
    ) external returns (bool) {
        KeySlotRecord storage r = slots[slot];
        if (r.keyEpoch == 0) revert SlotNotRegistered();
        if (pubkey.length != ML_DSA_65_PUBKEY_BYTES || keccak256(pubkey) != r.mlDsaPubkeyHash) revert InvalidCurrentPubkey();
        if (sig.length != ML_DSA_65_SIG_BYTES) revert InvalidSignatureLength();
        (bool ok, uint256 vg) = _verifyMlDsaCalldata(pubkey, sig, digest);
        emit PQVerifyGas("VERIFY_SLOT_RAW", vg);
        return ok;
    }

    /// @notice Verifies an ML-DSA-65 signature against the slot's active key read from its SSTORE2 pointer.
    function verifyForSlotSSTORE2(bytes32 slot, bytes32 digest, bytes calldata sig) external returns (bool) {
        KeySlotRecord storage r = slots[slot];
        if (r.keyEpoch == 0) revert SlotNotRegistered();
        if (sig.length != ML_DSA_65_SIG_BYTES) revert InvalidSignatureLength();
        address ptr = r.sstore2Pointer;
        bytes32 expect = r.mlDsaPubkeyHash;
        (bool ok, uint256 vg) = _verifyMlDsaPointer(ptr, expect, sig, digest);
        emit PQVerifyGas("VERIFY_SLOT_SSTORE2", vg);
        return ok;
    }

    // ---------------------------------------------------------------- internals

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

/// @title PQKeystoreAccount — Lightweight CREATE2 smart account bound to a PQSharedKeystore key slot
/// @notice Stores ONLY immutable keystore, immutable keySlot, and a uint64 nonce. Authorization always resolves
///         the slot's CURRENT key and epoch, so one keystore rotation instantly applies to every bound account.
contract PQKeystoreAccount {
    bytes32 public constant EXEC_DOMAIN = keccak256("XONE_W31_ACCOUNT_EXECUTE_V1");
    bytes32 public constant BATCH_DOMAIN = keccak256("XONE_W31_ACCOUNT_EXECUTE_BATCH_V1");
    bytes4 internal constant ERC1271_MAGIC = 0x1626ba7e;
    bytes4 internal constant ERC1271_INVALID = 0xffffffff;

    PQSharedKeystore public immutable keystore;
    bytes32 public immutable keySlot;
    uint64 public nonce;

    struct Call {
        address target;
        uint256 value;
        bytes data;
    }

    event Executed(
        address indexed target,
        uint256 value,
        uint64 indexed keyEpoch,
        uint64 nonce,
        address indexed relayer,
        uint256 relayerFee,
        bool usedSSTORE2
    );
    event BatchExecuted(uint256 callCount, uint64 indexed keyEpoch, uint64 nonce, address indexed relayer, uint256 relayerFee);

    error StaleKeyEpoch();
    error InvalidNonce();
    error DeadlineExpired();
    error RelayerFeeTooHigh();
    error InvalidPQSignature();
    error CallFailed();
    error FeeTransferFailed();

    constructor(PQSharedKeystore keystore_, bytes32 keySlot_) {
        keystore = keystore_;
        keySlot = keySlot_;
    }

    receive() external payable {}

    function executeDigest(
        address target,
        uint256 value,
        bytes32 dataHash,
        address feeToken,
        uint256 relayerFee,
        uint256 maxRelayerFee,
        uint64 keyEpoch,
        uint64 opNonce,
        uint64 deadline
    ) public view returns (bytes32) {
        return keccak256(
            abi.encode(
                EXEC_DOMAIN,
                block.chainid,
                address(this),
                keySlot,
                target,
                value,
                dataHash,
                feeToken,
                relayerFee,
                maxRelayerFee,
                keyEpoch,
                opNonce,
                deadline
            )
        );
    }

    function batchDigest(
        Call[] calldata calls,
        address feeToken,
        uint256 relayerFee,
        uint256 maxRelayerFee,
        uint64 keyEpoch,
        uint64 opNonce,
        uint64 deadline
    ) public view returns (bytes32) {
        bytes32[] memory hs = new bytes32[](calls.length);
        for (uint256 i = 0; i < calls.length; i++) {
            hs[i] = keccak256(abi.encode(calls[i].target, calls[i].value, keccak256(calls[i].data)));
        }
        return keccak256(
            abi.encode(
                BATCH_DOMAIN,
                block.chainid,
                address(this),
                keySlot,
                keccak256(abi.encode(hs)),
                feeToken,
                relayerFee,
                maxRelayerFee,
                keyEpoch,
                opNonce,
                deadline
            )
        );
    }

    /// @notice Gasless relayer execution; ML-DSA-65 key read from the keystore's SSTORE2 pointer.
    function executeSSTORE2(
        address target,
        uint256 value,
        bytes calldata data,
        address feeToken,
        uint256 relayerFee,
        uint256 maxRelayerFee,
        uint64 keyEpoch,
        uint64 opNonce,
        uint64 deadline,
        bytes calldata sig
    ) external {
        _preChecks(keyEpoch, opNonce, deadline, relayerFee, maxRelayerFee);
        bytes32 digest = executeDigest(
            target, value, keccak256(data), feeToken, relayerFee, maxRelayerFee, keyEpoch, opNonce, deadline
        );
        if (!keystore.verifyForSlotSSTORE2(keySlot, digest, sig)) revert InvalidPQSignature();
        _consumeAndPayFee(feeToken, relayerFee);
        _call(target, value, data);
        emit Executed(target, value, keyEpoch, opNonce, msg.sender, relayerFee, true);
    }

    /// @notice Gasless relayer execution; ML-DSA-65 key supplied in calldata (head-to-head benchmark vs SSTORE2).
    function executeRaw(
        address target,
        uint256 value,
        bytes calldata data,
        address feeToken,
        uint256 relayerFee,
        uint256 maxRelayerFee,
        uint64 keyEpoch,
        uint64 opNonce,
        uint64 deadline,
        bytes calldata pubkey,
        bytes calldata sig
    ) external {
        _preChecks(keyEpoch, opNonce, deadline, relayerFee, maxRelayerFee);
        bytes32 digest = executeDigest(
            target, value, keccak256(data), feeToken, relayerFee, maxRelayerFee, keyEpoch, opNonce, deadline
        );
        if (!keystore.verifyForSlotRaw(keySlot, digest, pubkey, sig)) revert InvalidPQSignature();
        _consumeAndPayFee(feeToken, relayerFee);
        _call(target, value, data);
        emit Executed(target, value, keyEpoch, opNonce, msg.sender, relayerFee, false);
    }

    /// @notice Gasless relayer multi-call (e.g. ERC-20 transfer + native XDC transfer) verified via SSTORE2 key.
    function executeBatchSSTORE2(
        Call[] calldata calls,
        address feeToken,
        uint256 relayerFee,
        uint256 maxRelayerFee,
        uint64 keyEpoch,
        uint64 opNonce,
        uint64 deadline,
        bytes calldata sig
    ) external {
        _preChecks(keyEpoch, opNonce, deadline, relayerFee, maxRelayerFee);
        bytes32 digest = batchDigest(calls, feeToken, relayerFee, maxRelayerFee, keyEpoch, opNonce, deadline);
        if (!keystore.verifyForSlotSSTORE2(keySlot, digest, sig)) revert InvalidPQSignature();
        _consumeAndPayFee(feeToken, relayerFee);
        for (uint256 i = 0; i < calls.length; i++) {
            _call(calls[i].target, calls[i].value, calls[i].data);
        }
        emit BatchExecuted(calls.length, keyEpoch, opNonce, msg.sender, relayerFee);
    }

    /// @notice ERC-1271: signature = abi.encode(uint64 keyEpoch, bytes mlDsaSig). Valid only for the CURRENT slot epoch.
    function isValidSignature(bytes32 hash, bytes calldata signature) external returns (bytes4) {
        if (signature.length < 128) return ERC1271_INVALID;
        uint256 epoch;
        uint256 off;
        uint256 len;
        assembly {
            epoch := calldataload(signature.offset)
            off := calldataload(add(signature.offset, 32))
            len := calldataload(add(signature.offset, 64))
        }
        if (epoch != keystore.keyEpochOf(keySlot)) return ERC1271_INVALID;
        if (off != 64 || len != 3309 || signature.length < 96 + len) return ERC1271_INVALID;
        bytes calldata sig = signature[96:96 + len];
        try keystore.verifyForSlotSSTORE2(keySlot, hash, sig) returns (bool ok) {
            return ok ? ERC1271_MAGIC : ERC1271_INVALID;
        } catch {
            return ERC1271_INVALID;
        }
    }

    function _preChecks(
        uint64 keyEpoch,
        uint64 opNonce,
        uint64 deadline,
        uint256 relayerFee,
        uint256 maxRelayerFee
    ) internal view {
        if (block.timestamp > deadline) revert DeadlineExpired();
        if (relayerFee > maxRelayerFee) revert RelayerFeeTooHigh();
        if (keyEpoch != keystore.keyEpochOf(keySlot)) revert StaleKeyEpoch();
        if (opNonce != nonce) revert InvalidNonce();
    }

    function _consumeAndPayFee(address feeToken, uint256 relayerFee) internal {
        unchecked {
            nonce += 1;
        }
        if (relayerFee > 0) {
            (bool ok, bytes memory ret) = feeToken.call(
                abi.encodeCall(IERC20Min.transfer, (msg.sender, relayerFee))
            );
            if (!ok || (ret.length != 0 && !abi.decode(ret, (bool)))) revert FeeTransferFailed();
        }
    }

    function _call(address target, uint256 value, bytes calldata data) internal {
        (bool ok, ) = target.call{value: value}(data);
        if (!ok) revert CallFailed();
    }
}

/// @title PQKeystoreAccountFactory — Deterministic CREATE2 deployment of PQKeystoreAccount instances
contract PQKeystoreAccountFactory {
    PQSharedKeystore public immutable keystore;

    event AccountCreated(address indexed account, bytes32 indexed keySlot, bytes32 indexed salt, address creator);

    error Create2Failed();
    error SlotNotRegistered();

    constructor(PQSharedKeystore keystore_) {
        keystore = keystore_;
    }

    function initCodeHash(bytes32 keySlot) public view returns (bytes32) {
        return keccak256(abi.encodePacked(type(PQKeystoreAccount).creationCode, abi.encode(keystore, keySlot)));
    }

    function computeAddress(bytes32 keySlot, bytes32 salt) public view returns (address) {
        return address(
            uint160(uint256(keccak256(abi.encodePacked(bytes1(0xff), address(this), salt, initCodeHash(keySlot)))))
        );
    }

    function createAccount(bytes32 keySlot, bytes32 salt) external returns (address account) {
        if (keystore.keyEpochOf(keySlot) == 0) revert SlotNotRegistered();
        account = computeAddress(keySlot, salt);
        if (account.code.length == 0) {
            PQKeystoreAccount a = new PQKeystoreAccount{salt: salt}(keystore, keySlot);
            account = address(a);
            emit AccountCreated(account, keySlot, salt, msg.sender);
        }
    }
}
