// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

/// @title PQPrecompileLib38 — Direct calls to calibrated NIST PQ precompiles on xOne 5051
library PQPrecompileLib38 {
    // 0x0113: ML-DSA-65 (FIPS 204), layout pk(1952) || sig(3309) || msg(32) = 5,293 B
    address internal constant PC_MLDSA65 = address(0x0113);
    // 0x0026: ML-DSA-87 (FIPS 204), layout msg(32) || sig(4627) || pk(2592) = 7,251 B
    address internal constant PC_MLDSA87 = address(0x0026);
    // 0x0115: SLH-DSA-SHA2-128s (FIPS 205), layout pk(32) || sig(7856) || msg(32) = 7,920 B
    address internal constant PC_SLHDSA128S = address(0x0115);

    function verifyMLDSA65(
        bytes calldata pk,
        bytes calldata sig,
        bytes32 digest
    ) internal view returns (bool) {
        if (pk.length != 1952 || sig.length != 3309) return false;
        bytes memory payload = abi.encodePacked(pk, sig, digest);
        (bool ok, bytes memory ret) = PC_MLDSA65.staticcall(payload);
        return ok && ret.length == 32 && abi.decode(ret, (uint256)) == 1;
    }

    function verifyMLDSA87(
        bytes calldata pk,
        bytes calldata sig,
        bytes32 digest
    ) internal view returns (bool) {
        if (pk.length != 2592 || sig.length != 4627) return false;
        bytes memory payload = abi.encodePacked(digest, sig, pk);
        (bool ok, bytes memory ret) = PC_MLDSA87.staticcall(payload);
        return ok && ret.length == 32 && abi.decode(ret, (uint256)) == 1;
    }

    function verifySLHDSA128S(
        bytes calldata pk,
        bytes calldata sig,
        bytes32 digest
    ) internal view returns (bool) {
        if (pk.length != 32 || sig.length != 7856) return false;
        bytes memory payload = abi.encodePacked(pk, sig, digest);
        (bool ok, bytes memory ret) = PC_SLHDSA128S.staticcall(payload);
        return ok && ret.length == 32 && abi.decode(ret, (uint256)) == 1;
    }
}

/// @title W38Stake — minimal ERC-20 staking token for validator bonds
contract W38Stake {
    string public constant name = "Wave 38 Validator Stake";
    string public constant symbol = "W38STK";
    uint8 public constant decimals = 18;

    uint256 public totalSupply;
    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);

    error InsufficientBalance();
    error InsufficientAllowance();
    error ZeroAddress();

    constructor(uint256 initialSupply) {
        totalSupply = initialSupply;
        balanceOf[address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90)] = initialSupply;
        emit Transfer(address(0), address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90), initialSupply);
    }

    function approve(address spender, uint256 amount) external returns (bool) {
        if (spender == address(0)) revert ZeroAddress();
        allowance[msg.sender][spender] = amount;
        emit Approval(msg.sender, spender, amount);
        return true;
    }

    function transfer(address to, uint256 amount) external returns (bool) {
        _transfer(msg.sender, to, amount);
        return true;
    }

    function transferFrom(address from, address to, uint256 amount) external returns (bool) {
        uint256 allowed = allowance[from][msg.sender];
        if (allowed < amount) revert InsufficientAllowance();
        if (allowed != type(uint256).max) allowance[from][msg.sender] = allowed - amount;
        _transfer(from, to, amount);
        return true;
    }

    function _transfer(address from, address to, uint256 amount) internal {
        if (to == address(0)) revert ZeroAddress();
        uint256 bal = balanceOf[from];
        if (bal < amount) revert InsufficientBalance();
        unchecked {
            balanceOf[from] = bal - amount;
            balanceOf[to] += amount;
        }
        emit Transfer(from, to, amount);
    }
}

/// @title PQValidatorKeyRegistry — 3-tier PQ validator keys (hash-only storage) with historical hot-key epochs
/// @notice Tier 1 hot key = ML-DSA-65 (0x0113, attestations + proposals); tier 2 withdrawal key = ML-DSA-87
///         (0x0026, key-churn rotation); tier 3 cold exit key = SLH-DSA-SHA2-128s (0x0115, emergency exit).
///         Only keccak256(pubkey) commitments are stored; raw PQ public keys never touch storage.
contract PQValidatorKeyRegistry {
    struct ValidatorKeys {
        bytes32 hotKeyHash;
        bytes32 withdrawalKeyHash;
        bytes32 coldExitKeyHash;
        uint64 keyEpoch;
        uint64 rotationNonce;
        uint64 coldExitNonce;
        bool registered;
        bool frozen;
        bool exitInitiated;
    }

    address public immutable admin;
    address public vault;

    mapping(address => ValidatorKeys) internal validators;
    /// @dev historicalHotKeyHash[validator][keyEpoch] keeps every superseded hot key verifiable so
    ///      equivocation proofs for past epochs survive later key churn.
    mapping(address => mapping(uint64 => bytes32)) public historicalHotKeyHash;
    address[] public validatorList;

    event VaultSet(address indexed vault);
    event ValidatorRegistered(
        address indexed validator,
        bytes32 hotKeyHash,
        bytes32 withdrawalKeyHash,
        bytes32 coldExitKeyHash
    );
    event HotKeyRotated(address indexed validator, uint64 newKeyEpoch, bytes32 oldHotKeyHash, bytes32 newHotKeyHash, uint64 nonce);
    event ColdExitTriggered(address indexed validator, uint64 nonce);

    error OnlyAdmin();
    error OnlyVault();
    error VaultAlreadySet();
    error ZeroAddress();
    error ZeroKeyHash();
    error ValidatorAlreadyRegistered();
    error ValidatorNotRegistered();
    error ValidatorFrozen();
    error InvalidKeyEpoch();
    error InvalidRotationNonce();
    error InvalidWithdrawalPubkeyHash();
    error InvalidWithdrawalSignature();
    error InvalidColdExitNonce();
    error InvalidColdExitPubkeyHash();
    error InvalidColdExitSignature();

    constructor() {
        admin = address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90);
    }

    function setVault(address _vault) external {
        if (msg.sender != admin) revert OnlyAdmin();
        if (vault != address(0)) revert VaultAlreadySet();
        if (_vault == address(0)) revert ZeroAddress();
        vault = _vault;
        emit VaultSet(_vault);
    }

    function registerValidator(
        address validator,
        bytes32 hotKeyHash,
        bytes32 withdrawalKeyHash,
        bytes32 coldExitKeyHash
    ) external {
        if (msg.sender != admin) revert OnlyAdmin();
        if (validator == address(0)) revert ZeroAddress();
        if (hotKeyHash == bytes32(0) || withdrawalKeyHash == bytes32(0) || coldExitKeyHash == bytes32(0)) revert ZeroKeyHash();
        ValidatorKeys storage v = validators[validator];
        if (v.registered) revert ValidatorAlreadyRegistered();
        v.hotKeyHash = hotKeyHash;
        v.withdrawalKeyHash = withdrawalKeyHash;
        v.coldExitKeyHash = coldExitKeyHash;
        v.registered = true;
        historicalHotKeyHash[validator][0] = hotKeyHash;
        validatorList.push(validator);
        emit ValidatorRegistered(validator, hotKeyHash, withdrawalKeyHash, coldExitKeyHash);
    }

    /// @notice Rotation digest signed by the ML-DSA-87 withdrawal key. Binds chain, registry,
    ///         validator, expected key epoch, the new hot key hash and a replay-protected nonce.
    function rotationDigest(
        address validator,
        uint64 expectedKeyEpoch,
        bytes32 newHotKeyHash,
        uint64 nonce
    ) public view returns (bytes32) {
        return keccak256(
            abi.encode("W38_ROTATE_HOT", block.chainid, address(this), validator, expectedKeyEpoch, newHotKeyHash, nonce)
        );
    }

    /// @notice Rotate the hot key. Callable by anyone holding a valid ML-DSA-87 withdrawal-key signature.
    ///         The superseded key stays in historicalHotKeyHash for past-epoch equivocation proofs.
    function rotateHotKey(
        address validator,
        uint64 expectedKeyEpoch,
        bytes32 newHotKeyHash,
        uint64 nonce,
        bytes calldata withdrawalPk,
        bytes calldata withdrawalSig
    ) external {
        ValidatorKeys storage v = validators[validator];
        if (!v.registered) revert ValidatorNotRegistered();
        if (v.frozen) revert ValidatorFrozen();
        if (newHotKeyHash == bytes32(0)) revert ZeroKeyHash();
        if (expectedKeyEpoch != v.keyEpoch) revert InvalidKeyEpoch();
        if (nonce != v.rotationNonce) revert InvalidRotationNonce();
        if (keccak256(withdrawalPk) != v.withdrawalKeyHash) revert InvalidWithdrawalPubkeyHash();
        bytes32 digest = rotationDigest(validator, expectedKeyEpoch, newHotKeyHash, nonce);
        if (!PQPrecompileLib38.verifyMLDSA87(withdrawalPk, withdrawalSig, digest)) revert InvalidWithdrawalSignature();

        bytes32 old = v.hotKeyHash;
        uint64 newEpoch = expectedKeyEpoch + 1;
        v.hotKeyHash = newHotKeyHash;
        v.keyEpoch = newEpoch;
        v.rotationNonce = nonce + 1;
        historicalHotKeyHash[validator][newEpoch] = newHotKeyHash;
        emit HotKeyRotated(validator, newEpoch, old, newHotKeyHash, nonce);
    }

    /// @notice Digest signed by the SLH-DSA-SHA2-128s cold exit key.
    function coldExitDigest(address validator, uint64 nonce) public view returns (bytes32) {
        return keccak256(abi.encode("W38_COLD_EXIT", block.chainid, address(this), address(vault), validator, nonce));
    }

    /// @notice Called only by the vault after it has verified nothing itself; the registry verifies the cold key.
    function triggerColdExit(
        address validator,
        uint64 nonce,
        bytes calldata coldPk,
        bytes calldata coldSig
    ) external {
        if (msg.sender != vault) revert OnlyVault();
        ValidatorKeys storage v = validators[validator];
        if (!v.registered) revert ValidatorNotRegistered();
        if (nonce != v.coldExitNonce) revert InvalidColdExitNonce();
        if (keccak256(coldPk) != v.coldExitKeyHash) revert InvalidColdExitPubkeyHash();
        bytes32 digest = coldExitDigest(validator, nonce);
        if (!PQPrecompileLib38.verifySLHDSA128S(coldPk, coldSig, digest)) revert InvalidColdExitSignature();
        v.coldExitNonce = nonce + 1;
        v.frozen = true;
        v.exitInitiated = true;
        emit ColdExitTriggered(validator, nonce);
    }

    function getValidator(address validator) external view returns (ValidatorKeys memory) {
        return validators[validator];
    }

    function validatorCount() external view returns (uint256) {
        return validatorList.length;
    }

    /// @notice True only if the supplied hot key hash is the validator's CURRENT hot key and it is not frozen.
    function isCurrentHotKey(address validator, bytes32 pkHash) external view returns (bool) {
        ValidatorKeys storage v = validators[validator];
        return v.registered && !v.frozen && v.hotKeyHash == pkHash;
    }
}

/// @title PQAttestationAndSlashingVault — PQ validator bonds, epoch attestations, quorum checkpoints,
///         dual-mode slashing (pausable attester vs always-on proposer equivocation) and cold exit.
contract PQAttestationAndSlashingVault {
    struct Bond {
        uint256 stake;
        uint256 unbondAmount;
        uint64 unbondAvailableAt;
        bool jailed;
        bool exited;
    }

    struct Attestation {
        bytes32 targetRoot;
        uint64 keyEpoch;
        bool attested;
    }

    struct SignedAttestation {
        uint64 epoch;
        bytes32 targetRoot;
        bytes32 sourceCheckpoint;
        bytes hotPk;
        bytes sig;
    }

    struct SignedProposal {
        uint64 slot;
        bytes32 blockRoot;
        bytes hotPk;
        bytes sig;
    }

    uint256 public constant ATTESTER_SLASH_BPS = 1000; // 10%
    uint256 public constant PROPOSER_SLASH_BPS = 2500; // 25%
    uint256 public constant WHISTLEBLOWER_BPS = 1000; // 10% of the slashed amount
    uint256 public constant QUORUM_BPS = 6667; // >= 2/3 of bonded stake
    uint256 public constant UNBOND_COOLDOWN = 5; // blocks

    W38Stake public immutable stakeToken;
    PQValidatorKeyRegistry public immutable registry;
    address public immutable governance;

    mapping(address => Bond) public bonds;
    address[] public bondedValidators;
    uint256 public totalBondedStake;

    bool public attesterSlashingPaused;
    uint64 public finalizedEpoch;
    bytes32 public latestCheckpoint;

    mapping(uint64 => bytes32) public checkpointOfEpoch;
    mapping(uint64 => uint256) public attestedStake;
    mapping(uint64 => mapping(address => Attestation)) public attestations;
    mapping(address => mapping(uint64 => bool)) public attesterSlashed;
    mapping(address => mapping(uint64 => bool)) public proposerSlashed;

    uint256 public totalBurned;
    uint256 public totalWhistleblowerRewards;

    event Bonded(address indexed validator, uint256 amount, uint256 newStake);
    event AttestationSubmitted(address indexed validator, uint64 indexed epoch, bytes32 targetRoot, uint64 keyEpoch, uint256 attestedStake);
    event QuorumCheckpointFinalized(uint64 indexed epoch, bytes32 checkpoint, uint256 attestedStake);
    event AttesterSlashingPauseSet(bool paused);
    event AttesterEquivocationSlashed(address indexed validator, uint64 indexed epoch, uint64 keyEpoch, address indexed whistleblower, uint256 slashed, uint256 reward);
    event ProposerEquivocationSlashed(address indexed validator, uint64 indexed slot, uint64 keyEpoch, bool duringAttesterPause, address indexed whistleblower, uint256 slashed, uint256 reward);
    event EmergencyColdExit(address indexed validator, uint256 exitAmount);
    event UnbondRequested(address indexed validator, uint256 amount, uint64 availableAt);
    event Withdrawn(address indexed validator, uint256 amount);

    error UnauthorizedGovernance();
    error ValidatorNotRegistered();
    error ValidatorFrozen();
    error ValidatorJailed();
    error ValidatorExited();
    error ZeroAmount();
    error InsufficientBond();
    error StaleHotKey();
    error InvalidHotKeyEpoch();
    error EpochAlreadyFinalized();
    error DuplicateAttestation();
    error InvalidAttestationSignature();
    error AttesterSlashingPaused();
    error ConflictingTargetsRequired();
    error IdenticalProposals();
    error AlreadySlashed();
    error InvalidProposalSignature();
    error NoUnbondPending();
    error UnbondAlreadyPending();
    error CooldownActive();
    error TransferFailed();

    constructor(address _stakeToken, address _registry) {
        stakeToken = W38Stake(_stakeToken);
        registry = PQValidatorKeyRegistry(_registry);
        governance = address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90);
    }

    // ---------------- Staking ----------------
    function bondStake(uint256 amount) external {
        if (amount == 0) revert ZeroAmount();
        PQValidatorKeyRegistry.ValidatorKeys memory k = registry.getValidator(msg.sender);
        if (!k.registered) revert ValidatorNotRegistered();
        if (k.frozen) revert ValidatorFrozen();
        Bond storage b = bonds[msg.sender];
        if (b.exited) revert ValidatorExited();
        if (!stakeToken.transferFrom(msg.sender, address(this), amount)) revert TransferFailed();
        if (b.stake == 0 && b.unbondAmount == 0) bondedValidators.push(msg.sender);
        b.stake += amount;
        totalBondedStake += amount;
        emit Bonded(msg.sender, amount, b.stake);
    }

    function requestUnbond(uint256 amount) external {
        if (amount == 0) revert ZeroAmount();
        Bond storage b = bonds[msg.sender];
        if (b.unbondAmount != 0) revert UnbondAlreadyPending();
        if (b.stake < amount) revert InsufficientBond();
        b.stake -= amount;
        totalBondedStake -= amount;
        b.unbondAmount = amount;
        b.unbondAvailableAt = uint64(block.number + UNBOND_COOLDOWN);
        emit UnbondRequested(msg.sender, amount, b.unbondAvailableAt);
    }

    function withdraw() external {
        Bond storage b = bonds[msg.sender];
        uint256 amount = b.unbondAmount;
        if (amount == 0) revert NoUnbondPending();
        if (block.number < b.unbondAvailableAt) revert CooldownActive();
        b.unbondAmount = 0;
        b.unbondAvailableAt = 0;
        if (!stakeToken.transfer(msg.sender, amount)) revert TransferFailed();
        emit Withdrawn(msg.sender, amount);
    }

    // ---------------- Attestations ----------------
    function attestationDigest(
        address validator,
        uint64 epoch,
        uint64 keyEpoch,
        bytes32 targetRoot,
        bytes32 sourceCheckpoint
    ) public view returns (bytes32) {
        return keccak256(
            abi.encode("W38_ATTEST", block.chainid, address(this), validator, epoch, keyEpoch, targetRoot, sourceCheckpoint)
        );
    }

    /// @notice Submit an epoch attestation signed by the validator's CURRENT hot key (ML-DSA-65, 0x0113).
    function submitAttestation(
        address validator,
        uint64 epoch,
        uint64 keyEpoch,
        bytes32 targetRoot,
        bytes32 sourceCheckpoint,
        bytes calldata hotPk,
        bytes calldata sig
    ) external {
        if (epoch <= finalizedEpoch) revert EpochAlreadyFinalized();
        Bond storage b = bonds[validator];
        if (b.jailed) revert ValidatorJailed();
        if (b.exited) revert ValidatorExited();
        if (b.stake == 0) revert InsufficientBond();
        PQValidatorKeyRegistry.ValidatorKeys memory k = registry.getValidator(validator);
        if (k.frozen) revert ValidatorFrozen();
        if (keyEpoch != k.keyEpoch) revert InvalidHotKeyEpoch();
        if (keccak256(hotPk) != k.hotKeyHash) revert StaleHotKey();
        Attestation storage a = attestations[epoch][validator];
        if (a.attested) revert DuplicateAttestation();
        bytes32 digest = attestationDigest(validator, epoch, keyEpoch, targetRoot, sourceCheckpoint);
        if (!PQPrecompileLib38.verifyMLDSA65(hotPk, sig, digest)) revert InvalidAttestationSignature();

        a.attested = true;
        a.targetRoot = targetRoot;
        a.keyEpoch = keyEpoch;
        uint256 newAttested = attestedStake[epoch] + b.stake;
        attestedStake[epoch] = newAttested;
        emit AttestationSubmitted(validator, epoch, targetRoot, keyEpoch, newAttested);

        _maybeFinalize(epoch, targetRoot, newAttested);
    }

    function _maybeFinalize(uint64 epoch, bytes32 targetRoot, uint256 newAttested) internal {
        if (newAttested * 10000 < totalBondedStake * QUORUM_BPS) return;
        if (checkpointOfEpoch[epoch] != bytes32(0)) return;
        bytes32 cp = keccak256(abi.encode("W38_CHECKPOINT", epoch, targetRoot));
        checkpointOfEpoch[epoch] = cp;
        finalizedEpoch = epoch;
        latestCheckpoint = cp;
        emit QuorumCheckpointFinalized(epoch, cp, newAttested);
    }

    // ---------------- Dual-mode slashing ----------------
    function setAttesterSlashingPaused(bool paused) external {
        if (msg.sender != governance) revert UnauthorizedGovernance();
        attesterSlashingPaused = paused;
        emit AttesterSlashingPauseSet(paused);
    }

    /// @dev Verifies a historical hot key: keccak256(pk) must equal historicalHotKeyHash[v][keyEpoch],
    ///      so proofs remain valid after the hot key has been rotated away.
    function _checkHistorical(address validator, uint64 keyEpoch, bytes calldata pk) internal view returns (bool) {
        bytes32 h = registry.historicalHotKeyHash(validator, keyEpoch);
        return h != bytes32(0) && keccak256(pk) == h;
    }

    /// @notice Slash an attester that signed two conflicting targets for one epoch. Paused during a PQ migration window.
    function submitAttesterEquivocation(
        address validator,
        uint64 keyEpochA,
        uint64 keyEpochB,
        SignedAttestation calldata a,
        SignedAttestation calldata b
    ) external {
        if (attesterSlashingPaused) revert AttesterSlashingPaused();
        if (a.epoch != b.epoch) revert InvalidHotKeyEpoch();
        if (a.targetRoot == b.targetRoot) revert ConflictingTargetsRequired();
        if (attesterSlashed[validator][a.epoch]) revert AlreadySlashed();
        if (!_checkHistorical(validator, keyEpochA, a.hotPk) || !_checkHistorical(validator, keyEpochB, b.hotPk)) revert StaleHotKey();
        bytes32 dA = attestationDigest(validator, a.epoch, keyEpochA, a.targetRoot, a.sourceCheckpoint);
        bytes32 dB = attestationDigest(validator, b.epoch, keyEpochB, b.targetRoot, b.sourceCheckpoint);
        if (!PQPrecompileLib38.verifyMLDSA65(a.hotPk, a.sig, dA) || !PQPrecompileLib38.verifyMLDSA65(b.hotPk, b.sig, dB)) {
            revert InvalidAttestationSignature();
        }
        attesterSlashed[validator][a.epoch] = true;
        (uint256 slashed, uint256 reward) = _slash(validator, ATTESTER_SLASH_BPS, false);
        emit AttesterEquivocationSlashed(validator, a.epoch, keyEpochA, msg.sender, slashed, reward);
    }

    function proposalDigest(
        address validator,
        uint64 slot,
        uint64 keyEpoch,
        bytes32 blockRoot
    ) public view returns (bytes32) {
        return keccak256(abi.encode("W38_PROPOSE", block.chainid, address(this), validator, slot, keyEpoch, blockRoot));
    }

    /// @notice Slash a proposer that signed two conflicting block roots for one slot. ALWAYS active,
    ///         even while attesterSlashingPaused == true. Also jails the validator.
    function submitProposerEquivocation(
        address validator,
        uint64 keyEpochA,
        uint64 keyEpochB,
        SignedProposal calldata a,
        SignedProposal calldata b
    ) external {
        if (a.slot != b.slot) revert InvalidHotKeyEpoch();
        if (a.blockRoot == b.blockRoot) revert IdenticalProposals();
        if (proposerSlashed[validator][a.slot]) revert AlreadySlashed();
        if (!_checkHistorical(validator, keyEpochA, a.hotPk) || !_checkHistorical(validator, keyEpochB, b.hotPk)) revert StaleHotKey();
        bytes32 dA = proposalDigest(validator, a.slot, keyEpochA, a.blockRoot);
        bytes32 dB = proposalDigest(validator, b.slot, keyEpochB, b.blockRoot);
        if (!PQPrecompileLib38.verifyMLDSA65(a.hotPk, a.sig, dA) || !PQPrecompileLib38.verifyMLDSA65(b.hotPk, b.sig, dB)) {
            revert InvalidProposalSignature();
        }
        proposerSlashed[validator][a.slot] = true;
        (uint256 slashed, uint256 reward) = _slash(validator, PROPOSER_SLASH_BPS, true);
        emit ProposerEquivocationSlashed(validator, a.slot, keyEpochA, attesterSlashingPaused, msg.sender, slashed, reward);
    }

    function _slash(address validator, uint256 bps, bool jail) internal returns (uint256 slashed, uint256 reward) {
        Bond storage b = bonds[validator];
        slashed = (b.stake * bps) / 10000;
        reward = (slashed * WHISTLEBLOWER_BPS) / 10000;
        uint256 burned = slashed - reward;
        b.stake -= slashed;
        totalBondedStake -= slashed;
        if (jail) b.jailed = true;
        totalBurned += burned;
        totalWhistleblowerRewards += reward;
        if (burned != 0 && !stakeToken.transfer(address(0xdead), burned)) revert TransferFailed();
        if (reward != 0 && !stakeToken.transfer(msg.sender, reward)) revert TransferFailed();
    }

    // ---------------- Cold exit ----------------
    /// @notice Emergency exit authorized by the SLH-DSA-SHA2-128s cold key (0x0115); works even if the
    ///         hot and withdrawal keys are compromised. Freezes the hot key and schedules full-stake exit.
    function emergencyColdExit(
        address validator,
        uint64 nonce,
        bytes calldata coldPk,
        bytes calldata coldSig
    ) external {
        Bond storage b = bonds[validator];
        if (b.exited) revert ValidatorExited();
        registry.triggerColdExit(validator, nonce, coldPk, coldSig);
        uint256 amount = b.stake + b.unbondAmount;
        totalBondedStake -= b.stake;
        b.stake = 0;
        b.unbondAmount = amount;
        b.unbondAvailableAt = uint64(block.number + UNBOND_COOLDOWN);
        b.exited = true;
        emit EmergencyColdExit(validator, amount);
    }
}

/// @title MockPQ38 — Layout-aware local Anvil precompile mock for 0x0114, 0x0113, 0x0026, 0x0115, 0x0101
/// @dev Signatures are bound to the public key AND the 32-byte message. Live cryptography is verified
///      separately against the real 5051 precompiles.
contract MockPQ38 {
    fallback(bytes calldata input) external returns (bytes memory) {
        uint256 len = input.length;
        // 0x0114 ML-DSA-44: pk(1312) || msg(32) || sig(2420) = 3764 B
        if (len == 3764) {
            bytes32 expected = keccak256(abi.encodePacked("MOCK38_MLDSA44", input[0:1312], input[1312:1344]));
            return abi.encode(uint256(bytes32(input[1344:1376]) == expected ? 1 : 0));
        }
        // 0x0113 ML-DSA-65: pk(1952) || sig(3309) || msg(32) = 5293 B
        if (len == 5293) {
            bytes32 expected = keccak256(abi.encodePacked("MOCK38_MLDSA65", input[0:1952], input[5261:5293]));
            return abi.encode(uint256(bytes32(input[1952:1984]) == expected ? 1 : 0));
        }
        // 0x0026 ML-DSA-87: msg(32) || sig(4627) || pk(2592) = 7251 B
        if (len == 7251) {
            bytes32 expected = keccak256(abi.encodePacked("MOCK38_MLDSA87", input[4659:7251], input[0:32]));
            return abi.encode(uint256(bytes32(input[32:64]) == expected ? 1 : 0));
        }
        // 0x0115 SLH-DSA-128s: pk(32) || sig(7856) || msg(32) = 7920 B
        if (len == 7920) {
            bytes32 expected = keccak256(abi.encodePacked("MOCK38_SLHDSA128S", input[0:32], input[7888:7920]));
            return abi.encode(uint256(bytes32(input[32:64]) == expected ? 1 : 0));
        }
        return abi.encode(uint256(0));
    }
}
