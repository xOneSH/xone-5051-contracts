// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

/// @title W33USD — Minimal 6-decimal ERC-20 test token for Wave 33 on xOne 5051
contract W33USD {
    string public constant name = "Wave33 USD";
    string public constant symbol = "W33USD";
    uint8 public constant decimals = 6;

    uint256 public totalSupply;
    address public immutable owner;
    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    error OnlyOwner();
    error InsufficientBalance();
    error InsufficientAllowance();

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);

    constructor() {
        owner = address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90);
    }

    function mint(address to, uint256 amount) external {
        if (msg.sender != owner) revert OnlyOwner();
        totalSupply += amount;
        balanceOf[to] += amount;
        emit Transfer(address(0), to, amount);
    }

    function approve(address spender, uint256 amount) external returns (bool) {
        allowance[msg.sender][spender] = amount;
        emit Approval(msg.sender, spender, amount);
        return true;
    }

    function transfer(address to, uint256 amount) external returns (bool) {
        uint256 bal = balanceOf[msg.sender];
        if (bal < amount) revert InsufficientBalance();
        unchecked {
            balanceOf[msg.sender] = bal - amount;
            balanceOf[to] += amount;
        }
        emit Transfer(msg.sender, to, amount);
        return true;
    }

    function transferFrom(address from, address to, uint256 amount) external returns (bool) {
        uint256 allowed = allowance[from][msg.sender];
        if (allowed < amount) revert InsufficientAllowance();
        uint256 bal = balanceOf[from];
        if (bal < amount) revert InsufficientBalance();
        unchecked {
            allowance[from][msg.sender] = allowed - amount;
            balanceOf[from] = bal - amount;
            balanceOf[to] += amount;
        }
        emit Transfer(from, to, amount);
        return true;
    }
}

interface IERC20Minimal {
    function transfer(address to, uint256 amount) external returns (bool);
}

interface IPQPolicyCommitmentRegistry {
    function verifyAndConsume(
        uint64 epoch,
        bytes32 leaf,
        bytes32[] calldata proof,
        bytes32 nullifier
    ) external;
}

/// @title PQPolicyCommitmentRegistry — Blinded Merkle Policy Root & Nullifier Registry
/// @notice Stores only a blinded Merkle root per epoch, nullifier bitmap, and keccak256(slhDsaPubkey).
///         Zero master owner address and zero raw PQ public keys are stored on-chain.
contract PQPolicyCommitmentRegistry {
    address internal constant SLHDSA_128S_PRECOMPILE = address(0x0115);
    bytes32 public constant ROTATE_DOMAIN = keccak256("XONE_W33_PQ_POLICY_ROTATE_SLHDSA_V1");

    bytes32 public immutable slhDsaPkHash;
    bytes32 public policyRoot;
    uint64 public currentEpoch;
    uint64 public rotationNonce;

    mapping(uint64 => bytes32) public policyRootHistory;
    mapping(bytes32 => bool) public spentNullifiers;

    error InvalidPolicyRoot();
    error InvalidSlhPubkeyHash();
    error InvalidSlhPubkeyLength();
    error InvalidSlhSignatureLength();
    error UnauthorizedRotation();
    error InvalidSlhSignature();
    error DeadlineExpired();
    error StalePolicyEpoch();
    error NullifierAlreadySpent();
    error InvalidMerkleProof();

    event PolicyRootRotated(uint64 indexed newEpoch, bytes32 indexed newRoot, uint64 rotationNonce);
    event PolicyNullifierConsumed(uint64 indexed epoch, bytes32 indexed nullifier);
    event PQVerifyGas(bytes32 indexed tag, uint256 gasUsed);

    constructor(bytes32 initialPolicyRoot, bytes32 _slhDsaPkHash) {
        if (initialPolicyRoot == bytes32(0)) revert InvalidPolicyRoot();
        if (_slhDsaPkHash == bytes32(0)) revert InvalidSlhPubkeyHash();
        slhDsaPkHash = _slhDsaPkHash;
        currentEpoch = 1;
        policyRoot = initialPolicyRoot;
        policyRootHistory[1] = initialPolicyRoot;
        emit PolicyRootRotated(1, initialPolicyRoot, 0);
    }

    function rotatePolicyRoot(
        bytes32 newRoot,
        uint64 deadline,
        bytes calldata slhPubkey,
        bytes calldata slhSig
    ) external {
        if (block.timestamp > deadline) revert DeadlineExpired();
        if (newRoot == bytes32(0)) revert InvalidPolicyRoot();
        if (slhPubkey.length != 32) revert InvalidSlhPubkeyLength();
        if (slhSig.length != 7856) revert InvalidSlhSignatureLength();
        if (keccak256(slhPubkey) != slhDsaPkHash) revert UnauthorizedRotation();

        bytes32 digest = keccak256(
            abi.encode(
                ROTATE_DOMAIN,
                block.chainid,
                address(this),
                currentEpoch,
                rotationNonce,
                newRoot,
                deadline
            )
        );

        bytes memory payload = abi.encodePacked(slhPubkey, slhSig, digest);
        uint256 g0 = gasleft();
        (bool ok, bytes memory ret) = SLHDSA_128S_PRECOMPILE.staticcall(payload);
        uint256 gUsed = g0 - gasleft();
        emit PQVerifyGas("SLHDSA_128S_ROTATE", gUsed);

        if (!ok || ret.length != 32 || abi.decode(ret, (uint256)) != 1) {
            revert InvalidSlhSignature();
        }

        unchecked {
            currentEpoch += 1;
            rotationNonce += 1;
        }
        policyRoot = newRoot;
        policyRootHistory[currentEpoch] = newRoot;
        emit PolicyRootRotated(currentEpoch, newRoot, rotationNonce);
    }

    function verifyAndConsume(
        uint64 epoch,
        bytes32 leaf,
        bytes32[] calldata proof,
        bytes32 nullifier
    ) external {
        if (epoch != currentEpoch) revert StalePolicyEpoch();
        if (spentNullifiers[nullifier]) revert NullifierAlreadySpent();
        if (!_verifyProof(proof, policyRoot, leaf)) revert InvalidMerkleProof();

        spentNullifiers[nullifier] = true;
        emit PolicyNullifierConsumed(epoch, nullifier);
    }

    function _verifyProof(
        bytes32[] calldata proof,
        bytes32 root,
        bytes32 leaf
    ) internal pure returns (bool) {
        bytes32 computed = leaf;
        uint256 len = proof.length;
        for (uint256 i = 0; i < len; ) {
            bytes32 sibling = proof[i];
            if (computed <= sibling) {
                computed = keccak256(abi.encodePacked(computed, sibling));
            } else {
                computed = keccak256(abi.encodePacked(sibling, computed));
            }
            unchecked {
                ++i;
            }
        }
        return computed == root;
    }
}

/// @title PQPrivateAccount — Unlinkable Policy-Authorized Post-Quantum Account
/// @notice Parameterized ONLY by immutable (registry, accountSalt). Holds zero owner address,
///         zero pubkey hash, and zero mutable storage slots.
contract PQPrivateAccount {
    address internal constant MLDSA65_PRECOMPILE = address(0x0113);
    bytes32 public constant SPEND_ERC20_DOMAIN = keccak256("XONE_W33_PQ_PRIVATE_SPEND_ERC20_V1");
    bytes32 public constant SPEND_NATIVE_DOMAIN = keccak256("XONE_W33_PQ_PRIVATE_SPEND_NATIVE_V1");

    address public immutable registry;
    bytes32 public immutable accountSalt;

    error DeadlineExpired();
    error RelayerFeeCapExceeded();
    error InvalidPubkeyLength();
    error InvalidSignatureLength();
    error InvalidPQSignature();
    error TransferFailed();

    event PrivateSpendExecuted(
        uint64 indexed epoch,
        bytes32 indexed nullifier,
        address indexed token,
        address to,
        uint256 amount,
        address relayer,
        uint256 feeAmount
    );
    event PQVerifyGas(bytes32 indexed tag, uint256 gasUsed);

    constructor(address _registry, bytes32 _accountSalt) {
        registry = _registry;
        accountSalt = _accountSalt;
    }

    receive() external payable {}

    function computePolicyLeaf(
        bytes32 mlDsaPkHash,
        uint256 maxFeeBps,
        uint64 epoch
    ) public view returns (bytes32) {
        return keccak256(abi.encode(address(this), mlDsaPkHash, maxFeeBps, epoch));
    }

    function executePrivateSpend(
        address token,
        address to,
        uint256 amount,
        address relayer,
        uint256 feeAmount,
        uint256 maxFeeBps,
        uint64 epoch,
        uint64 deadline,
        bytes32 nullifier,
        bytes32[] calldata merkleProof,
        bytes calldata mlDsaPubkey,
        bytes calldata mlDsaSig
    ) external {
        if (block.timestamp > deadline) revert DeadlineExpired();
        if (maxFeeBps > 10_000 || feeAmount * 10_000 > amount * maxFeeBps) {
            revert RelayerFeeCapExceeded();
        }
        if (mlDsaPubkey.length != 1952) revert InvalidPubkeyLength();
        if (mlDsaSig.length != 3309) revert InvalidSignatureLength();

        bytes32 leaf = keccak256(
            abi.encode(address(this), keccak256(mlDsaPubkey), maxFeeBps, epoch)
        );
        IPQPolicyCommitmentRegistry(registry).verifyAndConsume(epoch, leaf, merkleProof, nullifier);

        bytes32 digest = keccak256(
            abi.encode(
                SPEND_ERC20_DOMAIN,
                block.chainid,
                address(this),
                epoch,
                nullifier,
                token,
                to,
                amount,
                relayer,
                feeAmount,
                maxFeeBps,
                deadline
            )
        );
        _verifyMlDsa65(mlDsaPubkey, mlDsaSig, digest, "MLDSA65_PRIVATE_ERC20");

        if (!IERC20Minimal(token).transfer(to, amount)) revert TransferFailed();
        if (feeAmount > 0) {
            if (!IERC20Minimal(token).transfer(relayer, feeAmount)) revert TransferFailed();
        }

        emit PrivateSpendExecuted(epoch, nullifier, token, to, amount, relayer, feeAmount);
    }

    function executePrivateNativeSpend(
        address payable to,
        uint256 amount,
        address payable relayer,
        uint256 feeAmount,
        uint256 maxFeeBps,
        uint64 epoch,
        uint64 deadline,
        bytes32 nullifier,
        bytes32[] calldata merkleProof,
        bytes calldata mlDsaPubkey,
        bytes calldata mlDsaSig
    ) external {
        if (block.timestamp > deadline) revert DeadlineExpired();
        if (maxFeeBps > 10_000 || feeAmount * 10_000 > amount * maxFeeBps) {
            revert RelayerFeeCapExceeded();
        }
        if (mlDsaPubkey.length != 1952) revert InvalidPubkeyLength();
        if (mlDsaSig.length != 3309) revert InvalidSignatureLength();

        bytes32 leaf = keccak256(
            abi.encode(address(this), keccak256(mlDsaPubkey), maxFeeBps, epoch)
        );
        IPQPolicyCommitmentRegistry(registry).verifyAndConsume(epoch, leaf, merkleProof, nullifier);

        bytes32 digest = keccak256(
            abi.encode(
                SPEND_NATIVE_DOMAIN,
                block.chainid,
                address(this),
                epoch,
                nullifier,
                to,
                amount,
                relayer,
                feeAmount,
                maxFeeBps,
                deadline
            )
        );
        _verifyMlDsa65(mlDsaPubkey, mlDsaSig, digest, "MLDSA65_PRIVATE_NATIVE");

        (bool okTo, ) = to.call{value: amount}("");
        if (!okTo) revert TransferFailed();
        if (feeAmount > 0) {
            (bool okFee, ) = relayer.call{value: feeAmount}("");
            if (!okFee) revert TransferFailed();
        }

        emit PrivateSpendExecuted(epoch, nullifier, address(0), to, amount, relayer, feeAmount);
    }

    function _verifyMlDsa65(
        bytes calldata pk,
        bytes calldata sig,
        bytes32 digest,
        bytes32 tag
    ) internal {
        bytes memory payload = abi.encodePacked(pk, sig, digest);
        uint256 g0 = gasleft();
        (bool ok, bytes memory ret) = MLDSA65_PRECOMPILE.staticcall(payload);
        uint256 gUsed = g0 - gasleft();
        emit PQVerifyGas(tag, gUsed);

        if (!ok || ret.length != 32 || abi.decode(ret, (uint256)) != 1) {
            revert InvalidPQSignature();
        }
    }
}

/// @title PQPrivateAccountFactory — CREATE2 Factory for Unlinkable PQPrivateAccount Instances
contract PQPrivateAccountFactory {
    event PrivateAccountDeployed(
        address indexed account,
        address indexed registry,
        bytes32 indexed accountSalt
    );

    function predictAccount(address registry, bytes32 accountSalt) public view returns (address) {
        bytes memory initCode = abi.encodePacked(
            type(PQPrivateAccount).creationCode,
            abi.encode(registry, accountSalt)
        );
        bytes32 hash = keccak256(
            abi.encodePacked(bytes1(0xff), address(this), accountSalt, keccak256(initCode))
        );
        return address(uint160(uint256(hash)));
    }

    function deployAccount(address registry, bytes32 accountSalt) external returns (address account) {
        PQPrivateAccount acc = new PQPrivateAccount{salt: accountSalt}(registry, accountSalt);
        account = address(acc);
        emit PrivateAccountDeployed(account, registry, accountSalt);
    }
}
