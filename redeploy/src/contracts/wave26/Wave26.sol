// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

/// @dev Post-Quantum precompile verification helpers on xOne 5051.
///      Input layout: publicKey || signature || message (32-byte digest).
///      0x0113 = VERIFY_MLDSA65 (FIPS 204, pk 1,952 B, sig 3,309 B)
///      0x0115 = VERIFY_SLHDSA_SHA2_128S (FIPS 205, pk 32 B, sig 7,856 B)
library PQVerify {
    address internal constant MLDSA65 = address(0x0113);
    address internal constant SLHDSA128S = address(0x0115);

    function verifyMLDSA65(bytes memory pk, bytes calldata sig, bytes32 digest)
        internal
        view
        returns (bool valid, uint256 precompileGas)
    {
        if (pk.length != 1952 || sig.length != 3309) return (false, 0);
        bytes memory payload = bytes.concat(pk, sig, digest);
        uint256 g0 = gasleft();
        (bool ok, bytes memory ret) = MLDSA65.staticcall(payload);
        precompileGas = g0 - gasleft();
        valid = ok && ret.length == 32 && abi.decode(ret, (uint256)) == 1;
    }

    function verifySLHDSA128S(bytes calldata pk, bytes calldata sig, bytes32 digest)
        internal
        view
        returns (bool valid, uint256 precompileGas)
    {
        if (pk.length != 32 || sig.length != 7856) return (false, 0);
        bytes memory payload = bytes.concat(pk, sig, digest);
        uint256 g0 = gasleft();
        (bool ok, bytes memory ret) = SLHDSA128S.staticcall(payload);
        precompileGas = g0 - gasleft();
        valid = ok && ret.length == 32 && abi.decode(ret, (uint256)) == 1;
    }
}

interface IERC20 {
    function balanceOf(address account) external view returns (uint256);
    function transfer(address to, uint256 amount) external returns (bool);
    function transferFrom(address from, address to, uint256 amount) external returns (bool);
}

/// @title Wave26Token — 6-decimal ERC-20 mock asset (W26USD) for Wave 26 vault
contract Wave26Token {
    string public constant name = "Wave 26 Vault USD";
    string public constant symbol = "W26USD";
    uint8 public constant decimals = 6;

    address public immutable owner;
    uint256 public totalSupply;
    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);

    error NotOwner();
    error InsufficientBalance();
    error InsufficientAllowance();

    constructor() {
        owner = address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90);
    }

    function mint(address to, uint256 amount) external {
        if (msg.sender != owner) revert NotOwner();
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
        if (balanceOf[msg.sender] < amount) revert InsufficientBalance();
        unchecked {
            balanceOf[msg.sender] -= amount;
            balanceOf[to] += amount;
        }
        emit Transfer(msg.sender, to, amount);
        return true;
    }

    function transferFrom(address from, address to, uint256 amount) external returns (bool) {
        uint256 allowed = allowance[from][msg.sender];
        if (allowed < amount) revert InsufficientAllowance();
        if (balanceOf[from] < amount) revert InsufficientBalance();
        unchecked {
            if (allowed != type(uint256).max) {
                allowance[from][msg.sender] = allowed - amount;
            }
            balanceOf[from] -= amount;
            balanceOf[to] += amount;
        }
        emit Transfer(from, to, amount);
        return true;
    }
}

/// @title SSTORE2PQKeyRegistry — Stores 1,952-byte ML-DSA-65 public keys once as SSTORE2 runtime bytecode
/// @notice Keyed by self-certifying keyId = keccak256(pubkey). Runtime bytecode is 0x00 (STOP) || pubkey (1,953 B).
contract SSTORE2PQKeyRegistry {
    mapping(bytes32 => address) public pointerOf;

    event PubkeyRegistered(bytes32 indexed keyId, address indexed pointer, uint256 runtimeBytes);

    error InvalidPubkeyLength();
    error KeyAlreadyRegistered();
    error SSTORE2DeployFailed();
    error KeyNotRegistered();
    error KeyHashMismatch();

    function registerPubkey(bytes calldata pubkey) external returns (bytes32 keyId, address ptr) {
        if (pubkey.length != 1952) revert InvalidPubkeyLength();
        keyId = keccak256(pubkey);
        if (pointerOf[keyId] != address(0)) revert KeyAlreadyRegistered();

        // Runtime bytecode: 0x00 (STOP) || pubkey (1,952 B) => 1,953 B (0x07a1).
        bytes memory creationCode = abi.encodePacked(hex"6107a180600a3d393df300", pubkey);
        assembly {
            ptr := create(0, add(creationCode, 0x20), mload(creationCode))
        }
        if (ptr == address(0)) revert SSTORE2DeployFailed();

        pointerOf[keyId] = ptr;
        emit PubkeyRegistered(keyId, ptr, 1953);
    }

    function isRegistered(bytes32 keyId) external view returns (bool) {
        return pointerOf[keyId] != address(0);
    }

    function readPubkey(bytes32 keyId) external view returns (bytes memory pk) {
        address ptr = pointerOf[keyId];
        if (ptr == address(0)) revert KeyNotRegistered();

        pk = new bytes(1952);
        assembly {
            extcodecopy(ptr, add(pk, 0x20), 1, 1952)
        }
        if (keccak256(pk) != keyId) revert KeyHashMismatch();
    }
}

/// @title PQSocialRecoveryInheritanceVault — Post-Quantum 2-of-3 Social Recovery & Dead-Man's-Switch Inheritance Vault
/// @notice Uses SSTORE2-backed ML-DSA-65 (0x0113) for owner heartbeats, withdrawals, 2-of-3 guardian recovery, and
///         heir inheritance claims, paired with an SLH-DSA-SHA2-128s (0x0115) owner veto key stored only as keccak256.
contract PQSocialRecoveryInheritanceVault {
    struct PendingRecovery {
        bytes32 proposedOwnerKeyId;
        uint256 initiatedBlock;
        uint256 executeAfterBlock;
        uint8 guardianIdxA;
        uint8 guardianIdxB;
        bool active;
    }

    IERC20 public immutable token;
    SSTORE2PQKeyRegistry public immutable registry;
    bytes32 public immutable ownerSlhPubkeyHash;
    uint256 public immutable challengeWindowBlocks;
    uint256 public immutable inactivityWindowBlocks;

    bytes32 public ownerKeyId;
    bytes32[3] public guardianKeyIds;
    bytes32 public heirKeyId;

    uint256 public lastHeartbeatBlock;
    uint256 public ownerNonce;
    uint256 public recoveryNonce;
    uint256 public vetoNonce;
    uint256 public inheritanceNonce;
    bool public inherited;

    PendingRecovery public pendingRecovery;

    event ERC20Deposited(address indexed from, uint256 amount);
    event NativeDeposited(address indexed from, uint256 amount);
    event PQVerifyGas(bytes32 indexed tag, uint256 verifyGas);
    event HeartbeatCheckedIn(bytes32 indexed ownerKeyId, uint256 indexed nonce, uint256 blockNumber, address indexed relayer);
    event ActiveWithdrawal(address indexed to, uint256 tokenAmount, uint256 nativeAmount, address indexed relayer, uint256 relayerFee);
    event RecoveryInitiated(
        bytes32 indexed proposedOwnerKeyId,
        uint8 guardianIdxA,
        uint8 guardianIdxB,
        uint256 indexed nonce,
        uint256 executeAfterBlock,
        uint256 totalVerifyGas
    );
    event RecoveryVetoed(bytes32 indexed cancelledProposedKeyId, uint256 indexed nonce, uint256 resetHeartbeatBlock, address indexed relayer, uint256 verifyGas);
    event RecoveryFinalized(bytes32 indexed oldOwnerKeyId, bytes32 indexed newOwnerKeyId, uint256 finalizedBlock);
    event InheritanceClaimed(bytes32 indexed heirKeyId, address indexed dest, uint256 tokenSwept, uint256 nativeSwept, address indexed relayer, uint256 verifyGas);

    error ZeroAddress();
    error ZeroAmount();
    error InvalidWindow();
    error KeyNotRegistered();
    error InvalidOwnerKey();
    error InvalidHeirKey();
    error InvalidGuardianIndex();
    error DuplicateGuardian();
    error InvalidNonce();
    error DeadlineExpired();
    error RelayerFeeTooHigh();
    error InvalidMLDSASignature();
    error InvalidSLHDSAPubkey();
    error InvalidSLHDSASignature();
    error RecoveryAlreadyPending();
    error NoPendingRecovery();
    error ChallengeWindowActive();
    error OwnerStillActive();
    error AlreadyInherited();
    error TransferFailed();

    constructor(
        address _token,
        address _registry,
        bytes32 _ownerSlhPubkeyHash,
        bytes32 _ownerKeyId,
        bytes32[3] memory _guardianKeyIds,
        bytes32 _heirKeyId,
        uint256 _challengeWindowBlocks,
        uint256 _inactivityWindowBlocks
    ) {
        if (_token == address(0) || _registry == address(0)) revert ZeroAddress();
        if (_challengeWindowBlocks == 0 || _inactivityWindowBlocks == 0) revert InvalidWindow();
        SSTORE2PQKeyRegistry reg = SSTORE2PQKeyRegistry(_registry);
        if (!reg.isRegistered(_ownerKeyId) || !reg.isRegistered(_heirKeyId)) revert KeyNotRegistered();
        for (uint256 i = 0; i < 3; i++) {
            if (!reg.isRegistered(_guardianKeyIds[i])) revert KeyNotRegistered();
            for (uint256 j = i + 1; j < 3; j++) {
                if (_guardianKeyIds[i] == _guardianKeyIds[j]) revert DuplicateGuardian();
            }
        }

        token = IERC20(_token);
        registry = reg;
        ownerSlhPubkeyHash = _ownerSlhPubkeyHash;
        ownerKeyId = _ownerKeyId;
        guardianKeyIds = _guardianKeyIds;
        heirKeyId = _heirKeyId;
        challengeWindowBlocks = _challengeWindowBlocks;
        inactivityWindowBlocks = _inactivityWindowBlocks;
        lastHeartbeatBlock = block.number;
    }

    receive() external payable {
        emit NativeDeposited(msg.sender, msg.value);
    }

    function depositERC20(uint256 amount) external {
        if (amount == 0) revert ZeroAmount();
        if (!token.transferFrom(msg.sender, address(this), amount)) revert TransferFailed();
        emit ERC20Deposited(msg.sender, amount);
    }

    // ---- Domain-separated digests ----

    function checkInDigest(bytes32 keyId, uint256 nonce, uint256 deadline) public view returns (bytes32) {
        return keccak256(abi.encode("XONE_W26_CHECKIN", block.chainid, address(this), keyId, nonce, deadline));
    }

    function withdrawDigest(
        bytes32 keyId,
        address to,
        uint256 tokenAmount,
        uint256 nativeAmount,
        uint256 maxRelayerFee,
        uint256 nonce,
        uint256 deadline
    ) public view returns (bytes32) {
        return keccak256(
            abi.encode("XONE_W26_WITHDRAW", block.chainid, address(this), keyId, to, tokenAmount, nativeAmount, maxRelayerFee, nonce, deadline)
        );
    }

    function recoveryDigest(
        bytes32 proposedOwnerKeyId,
        uint8 idxA,
        uint8 idxB,
        uint256 nonce,
        uint256 deadline
    ) public view returns (bytes32) {
        return keccak256(abi.encode("XONE_W26_RECOVERY", block.chainid, address(this), proposedOwnerKeyId, idxA, idxB, nonce, deadline));
    }

    function vetoDigest(bytes32 proposedOwnerKeyId, uint256 nonce, uint256 deadline) public view returns (bytes32) {
        return keccak256(abi.encode("XONE_W26_VETO", block.chainid, address(this), proposedOwnerKeyId, nonce, deadline));
    }

    function inheritanceDigest(bytes32 keyId, address dest, uint256 nonce, uint256 deadline) public view returns (bytes32) {
        return keccak256(abi.encode("XONE_W26_INHERIT", block.chainid, address(this), keyId, dest, nonce, deadline));
    }

    // ---- Benchmark 1: Heartbeat Check-In (Raw vs SSTORE2) ----

    function checkInWithPQRaw(
        uint256 nonce,
        uint256 deadline,
        bytes calldata pubkey,
        bytes calldata sig
    ) external {
        if (inherited) revert AlreadyInherited();
        if (nonce != ownerNonce) revert InvalidNonce();
        if (block.timestamp > deadline) revert DeadlineExpired();
        if (pubkey.length != 1952 || keccak256(pubkey) != ownerKeyId) revert InvalidOwnerKey();

        bytes32 digest = checkInDigest(ownerKeyId, nonce, deadline);
        (bool valid, uint256 verifyGas) = PQVerify.verifyMLDSA65(pubkey, sig, digest);
        if (!valid) revert InvalidMLDSASignature();

        ownerNonce = nonce + 1;
        lastHeartbeatBlock = block.number;
        emit PQVerifyGas("CHECKIN_RAW", verifyGas);
        emit HeartbeatCheckedIn(ownerKeyId, nonce, block.number, msg.sender);
    }

    function checkInWithPQSSTORE2(
        bytes32 keyId,
        uint256 nonce,
        uint256 deadline,
        bytes calldata sig
    ) external {
        if (inherited) revert AlreadyInherited();
        if (nonce != ownerNonce) revert InvalidNonce();
        if (block.timestamp > deadline) revert DeadlineExpired();

        bytes memory pubkey = registry.readPubkey(keyId);
        if (keyId != ownerKeyId) revert InvalidOwnerKey();

        bytes32 digest = checkInDigest(keyId, nonce, deadline);
        (bool valid, uint256 verifyGas) = PQVerify.verifyMLDSA65(pubkey, sig, digest);
        if (!valid) revert InvalidMLDSASignature();

        ownerNonce = nonce + 1;
        lastHeartbeatBlock = block.number;
        emit PQVerifyGas("CHECKIN_SSTORE2", verifyGas);
        emit HeartbeatCheckedIn(keyId, nonce, block.number, msg.sender);
    }

    // ---- Workflow 2: Gasless Active Withdrawal ----

    function withdrawWithPQSSTORE2(
        address payable to,
        uint256 tokenAmount,
        uint256 nativeAmount,
        uint256 relayerFee,
        uint256 maxRelayerFee,
        uint256 nonce,
        uint256 deadline,
        bytes calldata sig
    ) external {
        if (inherited) revert AlreadyInherited();
        if (to == address(0)) revert ZeroAddress();
        if (relayerFee > maxRelayerFee) revert RelayerFeeTooHigh();
        if (nonce != ownerNonce) revert InvalidNonce();
        if (block.timestamp > deadline) revert DeadlineExpired();

        bytes32 kId = ownerKeyId;
        bytes memory pubkey = registry.readPubkey(kId);
        bytes32 digest = withdrawDigest(kId, to, tokenAmount, nativeAmount, maxRelayerFee, nonce, deadline);
        (bool valid, uint256 verifyGas) = PQVerify.verifyMLDSA65(pubkey, sig, digest);
        if (!valid) revert InvalidMLDSASignature();

        ownerNonce = nonce + 1;
        lastHeartbeatBlock = block.number;
        emit PQVerifyGas("WITHDRAW_SSTORE2", verifyGas);

        if (tokenAmount > 0) {
            if (!token.transfer(to, tokenAmount)) revert TransferFailed();
        }
        if (relayerFee > 0) {
            if (!token.transfer(msg.sender, relayerFee)) revert TransferFailed();
        }
        if (nativeAmount > 0) {
            (bool ok, ) = to.call{value: nativeAmount}("");
            if (!ok) revert TransferFailed();
        }
        emit ActiveWithdrawal(to, tokenAmount, nativeAmount, msg.sender, relayerFee);
    }

    // ---- Workflow 3 & 4: 2-of-3 SSTORE2 ML-DSA-65 Social Recovery + SLH-DSA-128s Veto ----

    function initiateRecoveryWith2of3SSTORE2(
        bytes32 proposedOwnerKeyId,
        uint8 idxA,
        uint8 idxB,
        uint256 nonce,
        uint256 deadline,
        bytes calldata sigA,
        bytes calldata sigB
    ) external {
        if (inherited) revert AlreadyInherited();
        if (idxA >= 3 || idxB >= 3) revert InvalidGuardianIndex();
        if (idxA == idxB) revert DuplicateGuardian();
        if (nonce != recoveryNonce) revert InvalidNonce();
        if (block.timestamp > deadline) revert DeadlineExpired();
        if (pendingRecovery.active) revert RecoveryAlreadyPending();
        if (!registry.isRegistered(proposedOwnerKeyId)) revert KeyNotRegistered();

        bytes memory pkA = registry.readPubkey(guardianKeyIds[idxA]);
        bytes memory pkB = registry.readPubkey(guardianKeyIds[idxB]);
        bytes32 digest = recoveryDigest(proposedOwnerKeyId, idxA, idxB, nonce, deadline);

        (bool okA, uint256 vgA) = PQVerify.verifyMLDSA65(pkA, sigA, digest);
        if (!okA) revert InvalidMLDSASignature();
        (bool okB, uint256 vgB) = PQVerify.verifyMLDSA65(pkB, sigB, digest);
        if (!okB) revert InvalidMLDSASignature();

        recoveryNonce = nonce + 1;
        uint256 execAfter = block.number + challengeWindowBlocks;
        pendingRecovery = PendingRecovery({
            proposedOwnerKeyId: proposedOwnerKeyId,
            initiatedBlock: block.number,
            executeAfterBlock: execAfter,
            guardianIdxA: idxA,
            guardianIdxB: idxB,
            active: true
        });

        emit PQVerifyGas("RECOVERY_G1", vgA);
        emit PQVerifyGas("RECOVERY_G2", vgB);
        emit RecoveryInitiated(proposedOwnerKeyId, idxA, idxB, nonce, execAfter, vgA + vgB);
    }

    function vetoRecoveryWithSLHDSA(
        uint256 nonce,
        uint256 deadline,
        bytes calldata slhPubkey,
        bytes calldata slhSig
    ) external {
        if (!pendingRecovery.active) revert NoPendingRecovery();
        if (nonce != vetoNonce) revert InvalidNonce();
        if (block.timestamp > deadline) revert DeadlineExpired();
        if (slhPubkey.length != 32 || keccak256(slhPubkey) != ownerSlhPubkeyHash) revert InvalidSLHDSAPubkey();

        bytes32 proposed = pendingRecovery.proposedOwnerKeyId;
        bytes32 digest = vetoDigest(proposed, nonce, deadline);
        (bool valid, uint256 verifyGas) = PQVerify.verifySLHDSA128S(slhPubkey, slhSig, digest);
        if (!valid) revert InvalidSLHDSASignature();

        vetoNonce = nonce + 1;
        delete pendingRecovery;
        lastHeartbeatBlock = block.number;
        emit PQVerifyGas("VETO_SLHDSA", verifyGas);
        emit RecoveryVetoed(proposed, nonce, block.number, msg.sender, verifyGas);
    }

    function finalizeRecovery() external {
        if (!pendingRecovery.active) revert NoPendingRecovery();
        if (block.number < pendingRecovery.executeAfterBlock) revert ChallengeWindowActive();

        bytes32 oldKey = ownerKeyId;
        bytes32 newKey = pendingRecovery.proposedOwnerKeyId;
        ownerKeyId = newKey;
        lastHeartbeatBlock = block.number;
        delete pendingRecovery;

        emit RecoveryFinalized(oldKey, newKey, block.number);
    }

    // ---- Workflow 5: Dead-Man's-Switch Inactivity Inheritance ----

    function claimInheritanceWithPQSSTORE2(
        bytes32 keyId,
        address payable dest,
        uint256 nonce,
        uint256 deadline,
        bytes calldata sig
    ) external {
        if (inherited) revert AlreadyInherited();
        if (dest == address(0)) revert ZeroAddress();
        if (nonce != inheritanceNonce) revert InvalidNonce();
        if (block.timestamp > deadline) revert DeadlineExpired();
        if (block.number < lastHeartbeatBlock + inactivityWindowBlocks) revert OwnerStillActive();
        if (keyId != heirKeyId) revert InvalidHeirKey();

        bytes memory pubkey = registry.readPubkey(keyId);
        bytes32 digest = inheritanceDigest(keyId, dest, nonce, deadline);
        (bool valid, uint256 verifyGas) = PQVerify.verifyMLDSA65(pubkey, sig, digest);
        if (!valid) revert InvalidMLDSASignature();

        inheritanceNonce = nonce + 1;
        inherited = true;
        delete pendingRecovery;
        emit PQVerifyGas("INHERITANCE_SSTORE2", verifyGas);

        uint256 tokBal = token.balanceOf(address(this));
        if (tokBal > 0) {
            if (!token.transfer(dest, tokBal)) revert TransferFailed();
        }
        uint256 natBal = address(this).balance;
        if (natBal > 0) {
            (bool ok, ) = dest.call{value: natBal}("");
            if (!ok) revert TransferFailed();
        }
        emit InheritanceClaimed(keyId, dest, tokBal, natBal, msg.sender, verifyGas);
    }
}
