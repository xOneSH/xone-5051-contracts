// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

/// @title PQPrecompileLib40 — Direct calls to calibrated NIST PQ precompiles on xOne 5051 + classical 0x01 ecrecover
/// @notice Precompile addresses are passed in by each contract (immutable, constructor-configurable for local dry-runs),
///         defaulting to the live 5051 addresses when the constructor receives address(0).
library PQPrecompileLib40 {
    address internal constant DEFAULT_ECRECOVER = address(0x01);
    // 0x0114: ML-DSA-44 (FIPS 204), layout pk(1312) || msg(32) || sig(2420) = 3,764 B
    address internal constant DEFAULT_MLDSA44 = address(0x0114);
    // 0x0113: ML-DSA-65 (FIPS 204), layout pk(1952) || sig(3309) || msg(32) = 5,293 B
    address internal constant DEFAULT_MLDSA65 = address(0x0113);
    // 0x0026: ML-DSA-87 (FIPS 204), layout msg(32) || sig(4627) || pk(2592) = 7,251 B
    address internal constant DEFAULT_MLDSA87 = address(0x0026);
    // 0x0115: SLH-DSA-SHA2-128s (FIPS 205), layout pk(32) || sig(7856) || msg(32) = 7,920 B
    address internal constant DEFAULT_SLHDSA128S = address(0x0115);

    uint256 internal constant SECP256K1_HALF_N = 0x7FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFF5D576E7357A4501DDFE92F46681B20A0;

    function orDefault(address given, address fallbackAddr) internal pure returns (address) {
        return given == address(0) ? fallbackAddr : given;
    }

    function verifyMLDSA44(address pc, bytes calldata pk, bytes calldata sig, bytes32 digest) internal view returns (bool) {
        if (pk.length != 1312 || sig.length != 2420) return false;
        (bool ok, bytes memory ret) = pc.staticcall(abi.encodePacked(pk, digest, sig));
        return ok && ret.length == 32 && abi.decode(ret, (uint256)) == 1;
    }

    function verifyMLDSA65(address pc, bytes calldata pk, bytes calldata sig, bytes32 digest) internal view returns (bool) {
        if (pk.length != 1952 || sig.length != 3309) return false;
        (bool ok, bytes memory ret) = pc.staticcall(abi.encodePacked(pk, sig, digest));
        return ok && ret.length == 32 && abi.decode(ret, (uint256)) == 1;
    }

    function verifyMLDSA87(address pc, bytes calldata pk, bytes calldata sig, bytes32 digest) internal view returns (bool) {
        if (pk.length != 2592 || sig.length != 4627) return false;
        (bool ok, bytes memory ret) = pc.staticcall(abi.encodePacked(digest, sig, pk));
        return ok && ret.length == 32 && abi.decode(ret, (uint256)) == 1;
    }

    function verifySLHDSA128S(address pc, bytes calldata pk, bytes calldata sig, bytes32 digest) internal view returns (bool) {
        if (pk.length != 32 || sig.length != 7856) return false;
        (bool ok, bytes memory ret) = pc.staticcall(abi.encodePacked(pk, sig, digest));
        return ok && ret.length == 32 && abi.decode(ret, (uint256)) == 1;
    }

    /// @notice Classical ecrecover (0x01) over a 32-byte digest. Rejects high-s (EIP-2) and v not in {27, 28}.
    function recover(address pc, bytes32 digest, uint8 v, bytes32 r, bytes32 s) internal view returns (address) {
        if (v != 27 && v != 28) return address(0);
        if (uint256(s) > SECP256K1_HALF_N || uint256(s) == 0 || uint256(r) == 0) return address(0);
        (bool ok, bytes memory ret) = pc.staticcall(abi.encodePacked(digest, bytes32(uint256(v)), r, s));
        if (!ok || ret.length != 32) return address(0);
        return address(uint160(uint256(bytes32(ret))));
    }
}

/// @title DualAuthSLHDSAGate — ECDSA + SLH-DSA-SHA2-128s dual-signing gate with one-way graduation to pure PQ
/// @notice Stores the classical signer address and keccak256(slhDsaPubKey); never a raw PQ public key.
contract DualAuthSLHDSAGate {
    address public immutable ecrecoverPc;
    address public immutable slhPc;
    address public immutable admin;

    address public ecdsaSigner;
    bytes32 public slhKeyHash;
    bool public registered;
    bool public purePqOnly;
    uint64 public nonce;

    event SignerRegistered(address indexed ecdsaSigner, bytes32 indexed slhKeyHash);
    event DualAuthExecuted(address indexed target, uint256 value, uint64 nonce);
    event GraduatedToPurePQ(bytes32 indexed slhKeyHash, uint64 nonce, uint64 atBlock);
    event PurePQExecuted(address indexed target, uint256 value, uint64 nonce);

    error OnlyAdmin();
    error ZeroAddress();
    error AlreadyRegistered();
    error NotRegistered();
    error InvalidSlhKeyLength();
    error SlhKeyMismatch();
    error InvalidSlhProofOfPossession();
    error DualAuthDisabled();
    error NotPurePqOnly();
    error AlreadyPurePq();
    error InvalidNonce();
    error InvalidEcdsaSignature();
    error InvalidSlhSignature();
    error InsufficientBalance();
    error CallFailed();

    constructor(address _ecrecoverPc, address _slhPc) payable {
        ecrecoverPc = PQPrecompileLib40.orDefault(_ecrecoverPc, PQPrecompileLib40.DEFAULT_ECRECOVER);
        slhPc = PQPrecompileLib40.orDefault(_slhPc, PQPrecompileLib40.DEFAULT_SLHDSA128S);
        admin = address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90);
    }

    receive() external payable {}

    function registerDigest(address signer, bytes32 keyHash) public view returns (bytes32) {
        return keccak256(abi.encode("XONE_W40_DUAL_REGISTER_V1", block.chainid, address(this), signer, keyHash));
    }

    /// @dev EIP-191 personal-sign envelope so hardware/software ECDSA wallets can display and sign the digest.
    function ethSigned(bytes32 digest) public pure returns (bytes32) {
        return keccak256(abi.encodePacked("\x19Ethereum Signed Message:\n32", digest));
    }

    function actionDigest(uint64 txNonce, address target, uint256 value, bytes calldata data) public view returns (bytes32) {
        return keccak256(
            abi.encode("XONE_W40_DUAL_ACTION_V1", block.chainid, address(this), txNonce, target, value, keccak256(data))
        );
    }

    function graduateDigest(uint64 txNonce) public view returns (bytes32) {
        return keccak256(abi.encode("XONE_W40_GRADUATE_V1", block.chainid, address(this), txNonce, slhKeyHash));
    }

    /// @notice Bind the classical ECDSA signer and keccak256(slhDsaPubKey). Only the deploying admin (relay) may register,
    ///         and the SLH-DSA-128s key must prove possession over the registration digest.
    function registerDualSigner(address _ecdsaSigner, bytes calldata slhPubKey, bytes calldata slhSig) external {
        if (msg.sender != admin) revert OnlyAdmin();
        if (registered) revert AlreadyRegistered();
        if (_ecdsaSigner == address(0)) revert ZeroAddress();
        if (slhPubKey.length != 32) revert InvalidSlhKeyLength();
        bytes32 kh = keccak256(slhPubKey);
        if (!PQPrecompileLib40.verifySLHDSA128S(slhPc, slhPubKey, slhSig, registerDigest(_ecdsaSigner, kh))) {
            revert InvalidSlhProofOfPossession();
        }
        ecdsaSigner = _ecdsaSigner;
        slhKeyHash = kh;
        registered = true;
        emit SignerRegistered(_ecdsaSigner, kh);
    }

    function _execute(address target, uint256 value, bytes calldata data) internal {
        if (address(this).balance < value) revert InsufficientBalance();
        (bool ok, ) = target.call{value: value}(data);
        if (!ok) revert CallFailed();
    }

    /// @notice Dual-auth mode: requires BOTH the registered ECDSA signature AND the SLH-DSA-128s (0x0115) co-signature.
    function executeDualAuth(
        address target,
        uint256 value,
        bytes calldata data,
        uint64 txNonce,
        uint8 v,
        bytes32 r,
        bytes32 s,
        bytes calldata slhPubKey,
        bytes calldata slhSig
    ) external {
        if (!registered) revert NotRegistered();
        if (purePqOnly) revert DualAuthDisabled();
        if (target == address(0)) revert ZeroAddress();
        if (txNonce != nonce) revert InvalidNonce();

        bytes32 digest = actionDigest(txNonce, target, value, data);
        address recovered = PQPrecompileLib40.recover(ecrecoverPc, ethSigned(digest), v, r, s);
        if (recovered != ecdsaSigner) revert InvalidEcdsaSignature();

        if (keccak256(slhPubKey) != slhKeyHash) revert SlhKeyMismatch();
        if (!PQPrecompileLib40.verifySLHDSA128S(slhPc, slhPubKey, slhSig, digest)) revert InvalidSlhSignature();

        nonce = txNonce + 1;
        _execute(target, value, data);
        emit DualAuthExecuted(target, value, txNonce);
    }

    /// @notice One-way cutover to pure PQ, authorized only by the SLH-DSA-128s (0x0115) key.
    function graduateToPurePQ(uint64 txNonce, bytes calldata slhPubKey, bytes calldata slhSig) external {
        if (!registered) revert NotRegistered();
        if (purePqOnly) revert AlreadyPurePq();
        if (txNonce != nonce) revert InvalidNonce();
        if (keccak256(slhPubKey) != slhKeyHash) revert SlhKeyMismatch();
        if (!PQPrecompileLib40.verifySLHDSA128S(slhPc, slhPubKey, slhSig, graduateDigest(txNonce))) {
            revert InvalidSlhSignature();
        }
        purePqOnly = true;
        nonce = txNonce + 1;
        emit GraduatedToPurePQ(slhKeyHash, txNonce, uint64(block.number));
    }

    /// @notice Pure-PQ mode: SLH-DSA-128s only. The ECDSA signature is ignored entirely, even if the ECDSA key leaked.
    function executePurePQ(
        address target,
        uint256 value,
        bytes calldata data,
        uint64 txNonce,
        bytes calldata slhPubKey,
        bytes calldata slhSig
    ) external {
        if (!purePqOnly) revert NotPurePqOnly();
        if (target == address(0)) revert ZeroAddress();
        if (txNonce != nonce) revert InvalidNonce();
        if (keccak256(slhPubKey) != slhKeyHash) revert SlhKeyMismatch();
        bytes32 digest = actionDigest(txNonce, target, value, data);
        if (!PQPrecompileLib40.verifySLHDSA128S(slhPc, slhPubKey, slhSig, digest)) revert InvalidSlhSignature();

        nonce = txNonce + 1;
        _execute(target, value, data);
        emit PurePQExecuted(target, value, txNonce);
    }
}

/// @title SweeperResistantPQVault — ML-DSA-65 epoch-capped spends + SLH-DSA-128s quarantine & recovery sweep
/// @notice Custody is bound to keccak256(spendMlDsa65PubKey) and keccak256(guardianSlhDsaPubKey), not to any EOA key,
///         so a leaked EOA or an EIP-7702 delegation sweeper cannot move vault funds.
contract SweeperResistantPQVault {
    address public immutable mlDsa65Pc;
    address public immutable slhPc;
    bytes32 public immutable spendKeyHash;
    bytes32 public immutable guardianKeyHash;
    uint256 public immutable epochSpendCap;
    uint64 public immutable epochDuration;

    uint64 public epochStart;
    uint256 public spentThisEpoch;
    uint64 public spendNonce;
    uint64 public guardianNonce;
    uint64 public recoveryEpoch;
    bool public quarantined;

    event Deposited(address indexed sender, uint256 amount);
    event Spent(address indexed to, uint256 amount, uint64 spendNonce, uint256 spentThisEpoch);
    event EpochRolled(uint64 epochStart);
    event Quarantined(uint64 recoveryEpoch, uint64 atBlock);
    event RecoverySwept(address indexed destination, uint256 amount, uint64 newRecoveryEpoch);

    error ZeroAddress();
    error InvalidKeyHash();
    error InvalidCapConfig();
    error VaultQuarantined();
    error NotQuarantined();
    error InvalidNonce();
    error SpendKeyMismatch();
    error InvalidSpendSignature();
    error EpochSpendCapExceeded();
    error GuardianKeyMismatch();
    error InvalidGuardianSignature();
    error InsufficientBalance();
    error TransferFailed();

    constructor(
        bytes32 _spendKeyHash,
        bytes32 _guardianKeyHash,
        uint256 _epochSpendCap,
        uint64 _epochDuration,
        address _mlDsa65Pc,
        address _slhPc
    ) payable {
        if (_spendKeyHash == bytes32(0) || _guardianKeyHash == bytes32(0)) revert InvalidKeyHash();
        if (_epochSpendCap == 0 || _epochDuration == 0) revert InvalidCapConfig();
        spendKeyHash = _spendKeyHash;
        guardianKeyHash = _guardianKeyHash;
        epochSpendCap = _epochSpendCap;
        epochDuration = _epochDuration;
        mlDsa65Pc = PQPrecompileLib40.orDefault(_mlDsa65Pc, PQPrecompileLib40.DEFAULT_MLDSA65);
        slhPc = PQPrecompileLib40.orDefault(_slhPc, PQPrecompileLib40.DEFAULT_SLHDSA128S);
        epochStart = uint64(block.timestamp);
        if (msg.value > 0) emit Deposited(address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90), msg.value);
    }

    receive() external payable {
        emit Deposited(msg.sender, msg.value);
    }

    function spendDigest(address to, uint256 amount, uint64 txNonce, uint64 epoch) public view returns (bytes32) {
        return keccak256(
            abi.encode("XONE_W40_VAULT_SPEND_V1", block.chainid, address(this), epoch, txNonce, to, amount)
        );
    }

    function quarantineDigest(uint64 gNonce, uint64 epoch) public view returns (bytes32) {
        return keccak256(abi.encode("XONE_W40_VAULT_QUARANTINE_V1", block.chainid, address(this), epoch, gNonce));
    }

    function recoveryDigest(address destination, uint64 gNonce, uint64 epoch) public view returns (bytes32) {
        return keccak256(
            abi.encode("XONE_W40_VAULT_RECOVERY_V1", block.chainid, address(this), epoch, gNonce, destination)
        );
    }

    function currentEpochSpent() public view returns (uint256) {
        if (block.timestamp >= uint256(epochStart) + uint256(epochDuration)) return 0;
        return spentThisEpoch;
    }

    /// @notice Normal spend authorized by ML-DSA-65 (0x0113), capped per epoch. Blocked while quarantined.
    function spendWithMLDSA65(
        address payable to,
        uint256 amount,
        uint64 txNonce,
        bytes calldata spendPubKey,
        bytes calldata spendSig
    ) external {
        if (quarantined) revert VaultQuarantined();
        if (to == address(0)) revert ZeroAddress();
        if (txNonce != spendNonce) revert InvalidNonce();
        if (keccak256(spendPubKey) != spendKeyHash) revert SpendKeyMismatch();
        if (!PQPrecompileLib40.verifyMLDSA65(mlDsa65Pc, spendPubKey, spendSig, spendDigest(to, amount, txNonce, recoveryEpoch))) {
            revert InvalidSpendSignature();
        }

        if (block.timestamp >= uint256(epochStart) + uint256(epochDuration)) {
            epochStart = uint64(block.timestamp);
            spentThisEpoch = 0;
            emit EpochRolled(epochStart);
        }
        if (spentThisEpoch + amount > epochSpendCap) revert EpochSpendCapExceeded();
        if (address(this).balance < amount) revert InsufficientBalance();

        spentThisEpoch += amount;
        spendNonce = txNonce + 1;
        (bool ok, ) = to.call{value: amount}("");
        if (!ok) revert TransferFailed();
        emit Spent(to, amount, txNonce, spentThisEpoch);
    }

    function _checkGuardian(bytes calldata guardianPubKey, bytes calldata guardianSig, bytes32 digest) internal view {
        if (keccak256(guardianPubKey) != guardianKeyHash) revert GuardianKeyMismatch();
        if (!PQPrecompileLib40.verifySLHDSA128S(slhPc, guardianPubKey, guardianSig, digest)) {
            revert InvalidGuardianSignature();
        }
    }

    /// @notice Emergency lock by the SLH-DSA-128s (0x0115) guardian: blocks every ML-DSA-65 spend.
    function quarantineWithSLHDSA(uint64 gNonce, bytes calldata guardianPubKey, bytes calldata guardianSig) external {
        if (quarantined) revert VaultQuarantined();
        if (gNonce != guardianNonce) revert InvalidNonce();
        _checkGuardian(guardianPubKey, guardianSig, quarantineDigest(gNonce, recoveryEpoch));
        quarantined = true;
        guardianNonce = gNonce + 1;
        emit Quarantined(recoveryEpoch, uint64(block.number));
    }

    /// @notice SLH-DSA-128s (0x0115) guardian drains a quarantined vault to a fresh PQ destination and opens a new epoch.
    function recoverySweepWithSLHDSA(
        address payable destination,
        uint64 gNonce,
        bytes calldata guardianPubKey,
        bytes calldata guardianSig
    ) external {
        if (!quarantined) revert NotQuarantined();
        if (destination == address(0)) revert ZeroAddress();
        if (gNonce != guardianNonce) revert InvalidNonce();
        _checkGuardian(guardianPubKey, guardianSig, recoveryDigest(destination, gNonce, recoveryEpoch));

        uint256 bal = address(this).balance;
        quarantined = false;
        recoveryEpoch += 1;
        guardianNonce = gNonce + 1;
        spentThisEpoch = 0;
        epochStart = uint64(block.timestamp);
        (bool ok, ) = destination.call{value: bal}("");
        if (!ok) revert TransferFailed();
        emit RecoverySwept(destination, bal, recoveryEpoch);
    }
}

/// @title PQDualModeSessionRouter — ML-DSA-87 owner grants scoped ML-DSA-44 session keys; SLH-DSA-128s O(1) global revoke
contract PQDualModeSessionRouter {
    struct Session {
        bytes32 keyHash; // keccak256(mlDsa44PubKey)
        address allowedTarget;
        bytes4 allowedSelector;
        uint256 maxValue;
        uint64 expiry;
        uint64 grantedEpoch;
        uint64 nonce;
        bool active;
    }

    address public immutable mlDsa87Pc;
    address public immutable mlDsa44Pc;
    address public immutable slhPc;
    bytes32 public immutable ownerKeyHash;    // keccak256(mlDsa87PubKey)
    bytes32 public immutable guardianKeyHash; // keccak256(slhDsa128sPubKey)

    uint64 public globalRevocationEpoch;
    uint64 public ownerNonce;
    uint64 public guardianNonce;
    mapping(bytes32 => Session) public sessions;

    event Deposited(address indexed sender, uint256 amount);
    event SessionGranted(bytes32 indexed sessionId, bytes32 indexed keyHash, address allowedTarget, bytes4 allowedSelector, uint256 maxValue, uint64 expiry, uint64 epoch);
    event SessionExecuted(bytes32 indexed sessionId, address indexed target, uint256 value, uint64 sessionNonce);
    event AllSessionsRevoked(uint64 newEpoch, uint64 atBlock);

    error InvalidKeyHash();
    error InvalidOwnerNonce();
    error OwnerKeyMismatch();
    error InvalidOwnerSignature();
    error InvalidSessionConfig();
    error SessionExists();
    error SessionUnknown();
    error SessionRevoked();
    error SessionExpired();
    error TargetNotAllowed();
    error SelectorNotAllowed();
    error ValueExceedsLimit();
    error InvalidSessionNonce();
    error SessionKeyMismatch();
    error InvalidSessionSignature();
    error InvalidGuardianNonce();
    error GuardianKeyMismatch();
    error InvalidGuardianSignature();
    error InsufficientBalance();
    error CallFailed();

    constructor(bytes32 _ownerKeyHash, bytes32 _guardianKeyHash, address _mlDsa87Pc, address _mlDsa44Pc, address _slhPc) payable {
        if (_ownerKeyHash == bytes32(0) || _guardianKeyHash == bytes32(0)) revert InvalidKeyHash();
        ownerKeyHash = _ownerKeyHash;
        guardianKeyHash = _guardianKeyHash;
        mlDsa87Pc = PQPrecompileLib40.orDefault(_mlDsa87Pc, PQPrecompileLib40.DEFAULT_MLDSA87);
        mlDsa44Pc = PQPrecompileLib40.orDefault(_mlDsa44Pc, PQPrecompileLib40.DEFAULT_MLDSA44);
        slhPc = PQPrecompileLib40.orDefault(_slhPc, PQPrecompileLib40.DEFAULT_SLHDSA128S);
        if (msg.value > 0) emit Deposited(address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90), msg.value);
    }

    receive() external payable {
        emit Deposited(msg.sender, msg.value);
    }

    function grantDigest(
        bytes32 sessionId,
        bytes32 sessionKeyHash,
        address allowedTarget,
        bytes4 allowedSelector,
        uint256 maxValue,
        uint64 expiry,
        uint64 oNonce
    ) public view returns (bytes32) {
        return keccak256(
            abi.encode(
                "XONE_W40_SESSION_GRANT_V1", block.chainid, address(this), globalRevocationEpoch, oNonce,
                sessionId, sessionKeyHash, allowedTarget, allowedSelector, maxValue, expiry
            )
        );
    }

    function sessionDigest(bytes32 sessionId, address target, uint256 value, bytes calldata data, uint64 sNonce)
        public
        view
        returns (bytes32)
    {
        return keccak256(
            abi.encode(
                "XONE_W40_SESSION_EXEC_V1", block.chainid, address(this), globalRevocationEpoch,
                sessionId, sNonce, target, value, keccak256(data)
            )
        );
    }

    function revokeAllDigest(uint64 gNonce, uint64 epoch) public view returns (bytes32) {
        return keccak256(abi.encode("XONE_W40_REVOKE_ALL_V1", block.chainid, address(this), epoch, gNonce));
    }

    /// @notice Owner (ML-DSA-87, 0x0026) grants a scoped, expiring ML-DSA-44 session key.
    function grantSession(
        bytes32 sessionId,
        bytes32 sessionKeyHash,
        address allowedTarget,
        bytes4 allowedSelector,
        uint256 maxValue,
        uint64 expiry,
        uint64 oNonce,
        bytes calldata ownerPubKey,
        bytes calldata ownerSig
    ) external {
        if (oNonce != ownerNonce) revert InvalidOwnerNonce();
        if (sessionKeyHash == bytes32(0) || allowedTarget == address(0) || expiry <= block.timestamp) {
            revert InvalidSessionConfig();
        }
        if (sessions[sessionId].keyHash != bytes32(0)) revert SessionExists();
        if (keccak256(ownerPubKey) != ownerKeyHash) revert OwnerKeyMismatch();
        bytes32 digest = grantDigest(sessionId, sessionKeyHash, allowedTarget, allowedSelector, maxValue, expiry, oNonce);
        if (!PQPrecompileLib40.verifyMLDSA87(mlDsa87Pc, ownerPubKey, ownerSig, digest)) revert InvalidOwnerSignature();

        sessions[sessionId] = Session({
            keyHash: sessionKeyHash,
            allowedTarget: allowedTarget,
            allowedSelector: allowedSelector,
            maxValue: maxValue,
            expiry: expiry,
            grantedEpoch: globalRevocationEpoch,
            nonce: 0,
            active: true
        });
        ownerNonce = oNonce + 1;
        emit SessionGranted(sessionId, sessionKeyHash, allowedTarget, allowedSelector, maxValue, expiry, globalRevocationEpoch);
    }

    /// @notice Session key (ML-DSA-44, 0x0114) executes within its scope.
    function executeSession(
        bytes32 sessionId,
        address target,
        uint256 value,
        bytes calldata data,
        uint64 sNonce,
        bytes calldata sessionPubKey,
        bytes calldata sessionSig
    ) external {
        Session storage s = sessions[sessionId];
        if (s.keyHash == bytes32(0)) revert SessionUnknown();
        if (!s.active || s.grantedEpoch != globalRevocationEpoch) revert SessionRevoked();
        if (block.timestamp > s.expiry) revert SessionExpired();
        if (target != s.allowedTarget) revert TargetNotAllowed();
        if (data.length < 4 || bytes4(data[0:4]) != s.allowedSelector) revert SelectorNotAllowed();
        if (value > s.maxValue) revert ValueExceedsLimit();
        if (sNonce != s.nonce) revert InvalidSessionNonce();
        if (keccak256(sessionPubKey) != s.keyHash) revert SessionKeyMismatch();
        if (!PQPrecompileLib40.verifyMLDSA44(mlDsa44Pc, sessionPubKey, sessionSig, sessionDigest(sessionId, target, value, data, sNonce))) {
            revert InvalidSessionSignature();
        }
        if (address(this).balance < value) revert InsufficientBalance();

        s.nonce = sNonce + 1;
        (bool ok, ) = target.call{value: value}(data);
        if (!ok) revert CallFailed();
        emit SessionExecuted(sessionId, target, value, sNonce);
    }

    /// @notice SLH-DSA-128s (0x0115) guardian bumps globalRevocationEpoch: every prior session dies in O(1) writes.
    function emergencyRevokeAllWithSLHDSA(uint64 gNonce, bytes calldata guardianPubKey, bytes calldata guardianSig) external {
        if (gNonce != guardianNonce) revert InvalidGuardianNonce();
        if (keccak256(guardianPubKey) != guardianKeyHash) revert GuardianKeyMismatch();
        if (!PQPrecompileLib40.verifySLHDSA128S(slhPc, guardianPubKey, guardianSig, revokeAllDigest(gNonce, globalRevocationEpoch))) {
            revert InvalidGuardianSignature();
        }
        globalRevocationEpoch += 1;
        guardianNonce = gNonce + 1;
        emit AllSessionsRevoked(globalRevocationEpoch, uint64(block.number));
    }
}

/// @title W40Counter — Minimal call target that records forwarded calls and received XDC
contract W40Counter {
    uint256 public count;
    uint256 public received;
    address public lastCaller;

    function ping(uint256 x) external payable {
        count += x;
        received += msg.value;
        lastCaller = msg.sender;
    }

    function drain() external payable {
        count += 1000;
    }
}

/// @title MockPQ40 — Layout-aware precompile mock for local Anvil dry-run (when GAP-13 blocks live txs)
/// @notice Verifies exact xOne 5051 precompile byte lengths & layouts and binds validity to BOTH pubkey and 32-byte msg.
contract MockPQ40 {
    fallback(bytes calldata input) external returns (bytes memory) {
        uint256 len = input.length;
        // 0x0114 ML-DSA-44: pk(1312) || msg(32) || sig(2420) = 3764 B
        if (len == 3764) {
            bytes32 expected = keccak256(abi.encodePacked("MOCK40_MLDSA44", input[0:1312], input[1312:1344]));
            return abi.encode(uint256(bytes32(input[1344:1376]) == expected ? 1 : 0));
        }
        // 0x0113 ML-DSA-65: pk(1952) || sig(3309) || msg(32) = 5293 B
        if (len == 5293) {
            bytes32 expected = keccak256(abi.encodePacked("MOCK40_MLDSA65", input[0:1952], input[5261:5293]));
            return abi.encode(uint256(bytes32(input[1952:1984]) == expected ? 1 : 0));
        }
        // 0x0026 ML-DSA-87: msg(32) || sig(4627) || pk(2592) = 7251 B
        if (len == 7251) {
            bytes32 expected = keccak256(abi.encodePacked("MOCK40_MLDSA87", input[4659:7251], input[0:32]));
            return abi.encode(uint256(bytes32(input[32:64]) == expected ? 1 : 0));
        }
        // 0x0115 SLH-DSA-128s: pk(32) || sig(7856) || msg(32) = 7920 B
        if (len == 7920) {
            bytes32 expected = keccak256(abi.encodePacked("MOCK40_SLHDSA128S", input[0:32], input[7888:7920]));
            return abi.encode(uint256(bytes32(input[32:64]) == expected ? 1 : 0));
        }
        return abi.encode(uint256(0));
    }
}
