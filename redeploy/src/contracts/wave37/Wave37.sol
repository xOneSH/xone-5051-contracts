// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

/// @title PQPrecompileLib37 — Direct calls to calibrated NIST PQ precompiles on xOne 5051
library PQPrecompileLib37 {
    // 0x0026: ML-DSA-87 (FIPS 204), layout msg(32) || sig(4627) || pk(2592) = 7,251 B
    address internal constant PC_MLDSA87 = address(0x0026);
    // 0x0113: ML-DSA-65 (FIPS 204), layout pk(1952) || sig(3309) || msg(32) = 5,293 B
    address internal constant PC_MLDSA65 = address(0x0113);
    // 0x0115: SLH-DSA-SHA2-128s (FIPS 205), layout pk(32) || sig(7856) || msg(32) = 7,920 B
    address internal constant PC_SLHDSA128S = address(0x0115);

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

/// @title W37USD — 6-decimal post-quantum clearing stablecoin with 100% supply conservation
contract W37USD {
    string public constant name = "Wave 37 Clearing USD";
    string public constant symbol = "W37USD";
    uint8 public constant decimals = 6;
    uint256 public immutable totalSupply;

    address public immutable admin;
    address public clearinghouse;

    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);
    event ClearinghouseSet(address indexed clearinghouse);

    error OnlyAdmin();
    error OnlyClearinghouse();
    error ClearinghouseAlreadySet();
    error InsufficientBalance();
    error InsufficientAllowance();
    error ZeroAddress();

    constructor(uint256 initialSupply) {
        admin = address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90);
        totalSupply = initialSupply;
        balanceOf[address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90)] = initialSupply;
        emit Transfer(address(0), address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90), initialSupply);
    }

    function setClearinghouse(address _clearinghouse) external {
        if (msg.sender != admin) revert OnlyAdmin();
        if (clearinghouse != address(0)) revert ClearinghouseAlreadySet();
        if (_clearinghouse == address(0)) revert ZeroAddress();
        clearinghouse = _clearinghouse;
        emit ClearinghouseSet(_clearinghouse);
    }

    function approve(address spender, uint256 amount) external returns (bool) {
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
        if (allowed != type(uint256).max) {
            allowance[from][msg.sender] = allowed - amount;
        }
        _transfer(from, to, amount);
        return true;
    }

    function clearingPull(address from, uint256 amount) external returns (bool) {
        if (msg.sender != clearinghouse) revert OnlyClearinghouse();
        _transfer(from, clearinghouse, amount);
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

/// @title PQClearingParticipantRegistry — Hash-only institutional PQ clearing registry
contract PQClearingParticipantRegistry {
    struct Participant {
        uint32 domainId;
        bytes32 mlDsa65PkHash;
        uint256 exposureCap;
        uint256 keyRotationNonce;
        bool active;
        bool exists;
    }

    address public immutable admin;
    bytes32 public immutable engineMlDsa87PkHash;
    bytes32 public immutable guardianSlhPkHash;

    mapping(address => Participant) private _participants;

    event ParticipantRegistered(
        address indexed account,
        uint32 indexed domainId,
        bytes32 mlDsa65PkHash,
        uint256 exposureCap
    );
    event ParticipantKeyRotated(
        address indexed account,
        bytes32 newMlDsa65PkHash,
        uint256 rotationNonce
    );
    event ParticipantStatusUpdated(address indexed account, bool active);

    error OnlyAdmin();
    error OnlyAdminOrParticipant();
    error ZeroAddress();
    error ZeroHash();
    error ZeroCap();
    error ParticipantAlreadyExists();
    error UnknownParticipant();

    constructor(bytes32 _engineMlDsa87PkHash, bytes32 _guardianSlhPkHash) {
        if (_engineMlDsa87PkHash == bytes32(0) || _guardianSlhPkHash == bytes32(0)) {
            revert ZeroHash();
        }
        admin = address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90);
        engineMlDsa87PkHash = _engineMlDsa87PkHash;
        guardianSlhPkHash = _guardianSlhPkHash;
    }

    function registerParticipant(
        address account,
        uint32 domainId,
        bytes32 mlDsa65PkHash,
        uint256 exposureCap
    ) external {
        if (msg.sender != admin) revert OnlyAdmin();
        if (account == address(0)) revert ZeroAddress();
        if (mlDsa65PkHash == bytes32(0)) revert ZeroHash();
        if (exposureCap == 0) revert ZeroCap();
        if (_participants[account].exists) revert ParticipantAlreadyExists();

        _participants[account] = Participant({
            domainId: domainId,
            mlDsa65PkHash: mlDsa65PkHash,
            exposureCap: exposureCap,
            keyRotationNonce: 0,
            active: true,
            exists: true
        });
        emit ParticipantRegistered(account, domainId, mlDsa65PkHash, exposureCap);
    }

    function rotateParticipantKey(address account, bytes32 newMlDsa65PkHash) external {
        if (msg.sender != admin && msg.sender != account) revert OnlyAdminOrParticipant();
        if (newMlDsa65PkHash == bytes32(0)) revert ZeroHash();
        Participant storage p = _participants[account];
        if (!p.exists) revert UnknownParticipant();
        p.mlDsa65PkHash = newMlDsa65PkHash;
        p.keyRotationNonce += 1;
        emit ParticipantKeyRotated(account, newMlDsa65PkHash, p.keyRotationNonce);
    }

    function setParticipantActive(address account, bool active) external {
        if (msg.sender != admin) revert OnlyAdmin();
        Participant storage p = _participants[account];
        if (!p.exists) revert UnknownParticipant();
        p.active = active;
        emit ParticipantStatusUpdated(account, active);
    }

    function getParticipant(address account) external view returns (Participant memory) {
        return _participants[account];
    }
}

/// @title PQNettingClearinghouse — ML-DSA-87 gross & multilateral net clearing + ML-DSA-65 custody + SLH-DSA-128s circuit breaker
contract PQNettingClearinghouse {
    uint256 public constant EXIT_TIMELOCK_BLOCKS = 10;

    struct NetDelta {
        address participant;
        int256 delta;
    }

    struct ExitRequest {
        uint256 amount;
        uint256 unlockBlock;
        bool pending;
    }

    struct EpochReceipt {
        uint64 epochId;
        uint32 grossCount;
        uint256 grossVolume;
        bytes32 transfersRoot;
        bytes32 deltasHash;
    }

    W37USD public immutable token;
    PQClearingParticipantRegistry public immutable registry;

    bool public halted;
    uint64 public lastEpochId;
    uint256 public guardianNonce;
    uint256 public totalCustody;

    mapping(address => uint256) public clearingBalance;
    mapping(bytes32 => bool) public settledTransfer;
    mapping(address => uint256) public withdrawalNonce;
    mapping(address => ExitRequest) public exitRequests;
    mapping(uint64 => EpochReceipt) public epochs;

    event PrefundDeposited(address indexed participant, uint256 amount, uint256 newBalance);
    event GrossSettled(
        bytes32 indexed transferId,
        uint32 sourceDomain,
        uint32 destDomain,
        address indexed from,
        address indexed to,
        uint256 amount
    );
    event NetBatchSettled(
        uint64 indexed epochId,
        uint32 grossCount,
        uint256 grossVolume,
        bytes32 transfersRoot,
        bytes32 deltasHash
    );
    event ParticipantWithdrawn(
        address indexed participant,
        address indexed recipient,
        uint256 amount,
        uint256 nonce
    );
    event EmergencyExitRequested(address indexed participant, uint256 amount, uint256 unlockBlock);
    event EmergencyExitExecuted(address indexed participant, address indexed recipient, uint256 amount);
    event ClearingHaltedByGuardian(uint256 indexed nonce);
    event ClearingResumedByGuardian(uint256 indexed nonce);

    error InvalidClearingSignature();
    error InvalidClearingPubkeyHash();
    error TransferAlreadySettled();
    error DeadlineExpired();
    error NetDeltasNotBalanced();
    error DuplicateOrUnsortedParticipant();
    error InsufficientClearingBalance();
    error ExposureCapExceeded();
    error InvalidEpoch();
    error ClearingHalted();
    error InvalidParticipantSignature();
    error InvalidParticipantPubkeyHash();
    error InvalidWithdrawalNonce();
    error ExitTimelockActive();
    error InvalidGuardianSignature();
    error InvalidGuardianPubkeyHash();
    error InvalidGuardianNonce();
    error ParticipantNotActive();
    error NoPendingExit();
    error ExitAlreadyPending();
    error ZeroAmount();
    error EmptyBatch();
    error SelfTransfer();
    error TransferFailed();

    constructor(address _token, address _registry) {
        token = W37USD(_token);
        registry = PQClearingParticipantRegistry(_registry);
    }

    function depositPrefund(uint256 amount) external {
        if (amount == 0) revert ZeroAmount();
        PQClearingParticipantRegistry.Participant memory p = registry.getParticipant(msg.sender);
        if (!p.active) revert ParticipantNotActive();
        if (!token.clearingPull(msg.sender, amount)) revert TransferFailed();
        clearingBalance[msg.sender] += amount;
        totalCustody += amount;
        emit PrefundDeposited(msg.sender, amount, clearingBalance[msg.sender]);
    }

    function grossDigest(
        uint32 sourceDomain,
        uint32 destDomain,
        bytes32 transferId,
        address from,
        address to,
        uint256 amount,
        uint64 deadline
    ) public view returns (bytes32) {
        return keccak256(
            abi.encode(
                "W37_GROSS_SETTLE",
                block.chainid,
                address(this),
                sourceDomain,
                destDomain,
                transferId,
                from,
                to,
                amount,
                deadline
            )
        );
    }

    /// @notice Path A: On-demand gross clearing authorized by ML-DSA-87 (0x0026)
    function settleGrossMLDSA87(
        uint32 sourceDomain,
        uint32 destDomain,
        bytes32 transferId,
        address from,
        address to,
        uint256 amount,
        uint64 deadline,
        bytes calldata enginePk,
        bytes calldata engineSig
    ) external {
        if (halted) revert ClearingHalted();
        if (block.timestamp > deadline) revert DeadlineExpired();
        if (settledTransfer[transferId]) revert TransferAlreadySettled();
        if (amount == 0) revert ZeroAmount();
        if (from == to) revert SelfTransfer();

        PQClearingParticipantRegistry.Participant memory pFrom = registry.getParticipant(from);
        PQClearingParticipantRegistry.Participant memory pTo = registry.getParticipant(to);
        if (!pFrom.active || !pTo.active) revert ParticipantNotActive();
        if (amount > pFrom.exposureCap) revert ExposureCapExceeded();
        if (clearingBalance[from] < amount) revert InsufficientClearingBalance();
        if (keccak256(enginePk) != registry.engineMlDsa87PkHash()) revert InvalidClearingPubkeyHash();

        bytes32 digest = grossDigest(sourceDomain, destDomain, transferId, from, to, amount, deadline);
        if (!PQPrecompileLib37.verifyMLDSA87(enginePk, engineSig, digest)) {
            revert InvalidClearingSignature();
        }

        settledTransfer[transferId] = true;
        clearingBalance[from] -= amount;
        clearingBalance[to] += amount;
        emit GrossSettled(transferId, sourceDomain, destDomain, from, to, amount);
    }

    function netBatchDigest(
        uint64 epochId,
        uint32 grossCount,
        uint256 grossVolume,
        bytes32 transfersRoot,
        bytes32 deltasHash,
        uint64 deadline
    ) public view returns (bytes32) {
        return keccak256(
            abi.encode(
                "W37_NET_BATCH",
                block.chainid,
                address(this),
                epochId,
                grossCount,
                grossVolume,
                transfersRoot,
                deltasHash,
                deadline
            )
        );
    }

    /// @notice Path B: Multilateral net settlement batch authorized by ONE ML-DSA-87 (0x0026) attestation
    function settleNetBatchMLDSA87(
        uint64 epochId,
        uint32 grossCount,
        uint256 grossVolume,
        bytes32 transfersRoot,
        NetDelta[] calldata deltas,
        uint64 deadline,
        bytes calldata enginePk,
        bytes calldata engineSig
    ) external {
        if (halted) revert ClearingHalted();
        if (block.timestamp > deadline) revert DeadlineExpired();
        if (epochId <= lastEpochId) revert InvalidEpoch();
        if (deltas.length == 0 || grossCount == 0) revert EmptyBatch();
        if (keccak256(enginePk) != registry.engineMlDsa87PkHash()) revert InvalidClearingPubkeyHash();

        int256 netSum = 0;
        address prev = address(0);
        for (uint256 i = 0; i < deltas.length; i++) {
            NetDelta calldata d = deltas[i];
            if (i > 0 && d.participant <= prev) revert DuplicateOrUnsortedParticipant();
            prev = d.participant;

            PQClearingParticipantRegistry.Participant memory p = registry.getParticipant(d.participant);
            if (!p.active) revert ParticipantNotActive();

            netSum += d.delta;
            if (d.delta < 0) {
                uint256 debit = uint256(-d.delta);
                if (debit > p.exposureCap) revert ExposureCapExceeded();
                if (clearingBalance[d.participant] < debit) revert InsufficientClearingBalance();
            }
        }
        if (netSum != 0) revert NetDeltasNotBalanced();

        bytes32 deltasHash = keccak256(abi.encode(deltas));
        bytes32 digest = netBatchDigest(epochId, grossCount, grossVolume, transfersRoot, deltasHash, deadline);
        if (!PQPrecompileLib37.verifyMLDSA87(enginePk, engineSig, digest)) {
            revert InvalidClearingSignature();
        }

        for (uint256 i = 0; i < deltas.length; i++) {
            NetDelta calldata d = deltas[i];
            if (d.delta < 0) {
                clearingBalance[d.participant] -= uint256(-d.delta);
            } else if (d.delta > 0) {
                clearingBalance[d.participant] += uint256(d.delta);
            }
        }

        lastEpochId = epochId;
        epochs[epochId] = EpochReceipt({
            epochId: epochId,
            grossCount: grossCount,
            grossVolume: grossVolume,
            transfersRoot: transfersRoot,
            deltasHash: deltasHash
        });
        emit NetBatchSettled(epochId, grossCount, grossVolume, transfersRoot, deltasHash);
    }

    function withdrawDigest(
        address participant,
        address recipient,
        uint256 amount,
        uint256 nonce,
        uint64 deadline
    ) public view returns (bytes32) {
        return keccak256(
            abi.encode(
                "W37_WITHDRAW",
                block.chainid,
                address(this),
                participant,
                recipient,
                amount,
                nonce,
                deadline
            )
        );
    }

    /// @notice Path C1: Participant custody withdrawal authorized by ML-DSA-65 (0x0113)
    function withdrawWithMLDSA65(
        address participant,
        address recipient,
        uint256 amount,
        uint256 nonce,
        uint64 deadline,
        bytes calldata participantPk,
        bytes calldata participantSig
    ) external {
        if (halted) revert ClearingHalted();
        if (block.timestamp > deadline) revert DeadlineExpired();
        if (nonce != withdrawalNonce[participant]) revert InvalidWithdrawalNonce();
        if (amount == 0) revert ZeroAmount();

        PQClearingParticipantRegistry.Participant memory p = registry.getParticipant(participant);
        if (!p.active) revert ParticipantNotActive();
        if (clearingBalance[participant] < amount) revert InsufficientClearingBalance();
        if (keccak256(participantPk) != p.mlDsa65PkHash) revert InvalidParticipantPubkeyHash();

        bytes32 digest = withdrawDigest(participant, recipient, amount, nonce, deadline);
        if (!PQPrecompileLib37.verifyMLDSA65(participantPk, participantSig, digest)) {
            revert InvalidParticipantSignature();
        }

        withdrawalNonce[participant] = nonce + 1;
        clearingBalance[participant] -= amount;
        totalCustody -= amount;
        if (!token.transfer(recipient, amount)) revert TransferFailed();
        emit ParticipantWithdrawn(participant, recipient, amount, nonce);
    }

    /// @notice Path C2: Timelocked emergency exit (works even while halted)
    function requestEmergencyExit(uint256 amount) external {
        if (amount == 0) revert ZeroAmount();
        if (exitRequests[msg.sender].pending) revert ExitAlreadyPending();
        if (clearingBalance[msg.sender] < amount) revert InsufficientClearingBalance();

        clearingBalance[msg.sender] -= amount;
        uint256 unlockBlock = block.number + EXIT_TIMELOCK_BLOCKS;
        exitRequests[msg.sender] = ExitRequest({
            amount: amount,
            unlockBlock: unlockBlock,
            pending: true
        });
        emit EmergencyExitRequested(msg.sender, amount, unlockBlock);
    }

    function executeEmergencyExit(address recipient) external {
        ExitRequest memory req = exitRequests[msg.sender];
        if (!req.pending) revert NoPendingExit();
        if (block.number < req.unlockBlock) revert ExitTimelockActive();

        delete exitRequests[msg.sender];
        totalCustody -= req.amount;
        if (!token.transfer(recipient, req.amount)) revert TransferFailed();
        emit EmergencyExitExecuted(msg.sender, recipient, req.amount);
    }

    /// @notice Path D1: Break-glass halt authorized by SLH-DSA-SHA2-128s (0x0115)
    function haltClearingWithSLH(
        uint256 nonce,
        uint64 deadline,
        bytes calldata guardianPk,
        bytes calldata guardianSig
    ) external {
        if (nonce != guardianNonce) revert InvalidGuardianNonce();
        if (block.timestamp > deadline) revert DeadlineExpired();
        if (keccak256(guardianPk) != registry.guardianSlhPkHash()) revert InvalidGuardianPubkeyHash();

        bytes32 digest = keccak256(
            abi.encode("W37_HALT", block.chainid, address(this), nonce, deadline)
        );
        if (!PQPrecompileLib37.verifySLHDSA128S(guardianPk, guardianSig, digest)) {
            revert InvalidGuardianSignature();
        }
        guardianNonce = nonce + 1;
        halted = true;
        emit ClearingHaltedByGuardian(nonce);
    }

    /// @notice Path D2: Break-glass resume authorized by SLH-DSA-SHA2-128s (0x0115)
    function resumeClearingWithSLH(
        uint256 nonce,
        uint64 deadline,
        bytes calldata guardianPk,
        bytes calldata guardianSig
    ) external {
        if (nonce != guardianNonce) revert InvalidGuardianNonce();
        if (block.timestamp > deadline) revert DeadlineExpired();
        if (keccak256(guardianPk) != registry.guardianSlhPkHash()) revert InvalidGuardianPubkeyHash();

        bytes32 digest = keccak256(
            abi.encode("W37_RESUME", block.chainid, address(this), nonce, deadline)
        );
        if (!PQPrecompileLib37.verifySLHDSA128S(guardianPk, guardianSig, digest)) {
            revert InvalidGuardianSignature();
        }
        guardianNonce = nonce + 1;
        halted = false;
        emit ClearingResumedByGuardian(nonce);
    }
}

/// @title MockPQ37 — Layout-aware local Anvil precompile mock for 0x0026, 0x0113, 0x0115
contract MockPQ37 {
    fallback(bytes calldata input) external returns (bytes memory) {
        uint256 len = input.length;
        // 0x0026 ML-DSA-87: msg(32) || sig(4627) || pk(2592) = 7251 B
        if (len == 7251) {
            bytes32 expected = keccak256(
                abi.encodePacked("MOCK37_MLDSA87", input[4659:7251], input[0:32])
            );
            bytes32 got = bytes32(input[32:64]);
            return abi.encode(uint256(got == expected ? 1 : 0));
        }
        // 0x0113 ML-DSA-65: pk(1952) || sig(3309) || msg(32) = 5293 B
        if (len == 5293) {
            bytes32 expected = keccak256(
                abi.encodePacked("MOCK37_MLDSA65", input[0:1952], input[5261:5293])
            );
            bytes32 got = bytes32(input[1952:1984]);
            return abi.encode(uint256(got == expected ? 1 : 0));
        }
        // 0x0115 SLH-DSA-128s: pk(32) || sig(7856) || msg(32) = 7920 B
        if (len == 7920) {
            bytes32 expected = keccak256(
                abi.encodePacked("MOCK37_SLHDSA128S", input[0:32], input[7888:7920])
            );
            bytes32 got = bytes32(input[32:64]);
            return abi.encode(uint256(got == expected ? 1 : 0));
        }
        return abi.encode(uint256(0));
    }
}
