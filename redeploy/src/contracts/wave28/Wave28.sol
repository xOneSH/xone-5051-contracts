// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

interface IERC20 {
    function transfer(address to, uint256 amount) external returns (bool);
    function transferFrom(address from, address to, uint256 amount) external returns (bool);
}

/// @title Wave28Token — Minimal 6-decimal ERC-20 governance token (W28GOV)
contract Wave28Token {
    string public constant name = "Wave 28 PQ Governance Token";
    string public constant symbol = "W28GOV";
    uint8 public constant decimals = 6;
    address internal immutable owner;
    uint256 public totalSupply;
    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;
    event Transfer(address indexed from, address indexed to, uint256 value);

    constructor() { owner = address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90); }

    function mint(address to, uint256 amt) external {
        require(msg.sender == owner);
        totalSupply += amt;
        balanceOf[to] += amt;
        emit Transfer(address(0), to, amt);
    }

    function approve(address spender, uint256 amt) external returns (bool) {
        allowance[msg.sender][spender] = amt;
        return true;
    }

    function transfer(address to, uint256 amt) external returns (bool) {
        balanceOf[msg.sender] -= amt;
        unchecked { balanceOf[to] += amt; }
        emit Transfer(msg.sender, to, amt);
        return true;
    }

    function transferFrom(address from, address to, uint256 amt) external returns (bool) {
        allowance[from][msg.sender] -= amt;
        balanceOf[from] -= amt;
        unchecked { balanceOf[to] += amt; }
        emit Transfer(from, to, amt);
        return true;
    }
}

/// @title SSTORE2PQKeyRegistry — Stores 1,952-byte ML-DSA-65 public keys once as SSTORE2 runtime bytecode
contract SSTORE2PQKeyRegistry {
    mapping(bytes32 => address) public pointerOf;
    event PubkeyRegistered(bytes32 indexed keyId, address indexed pointer);

    error InvalidPubkeyLength();
    error KeyAlreadyRegistered();
    error SSTORE2DeployFailed();

    function registerPubkey(bytes calldata pubkey) external returns (bytes32 keyId, address ptr) {
        if (pubkey.length != 1952) revert InvalidPubkeyLength();
        keyId = keccak256(pubkey);
        if (pointerOf[keyId] != address(0)) revert KeyAlreadyRegistered();
        // Initcode: PUSH2 0x07a1 (1953) DUP1 PUSH1 0x0a RETURNDATASIZE CODECOPY RETURNDATASIZE RETURN | 0x00 (STOP) || pubkey
        bytes memory code = abi.encodePacked(hex"6107a180600a3d393df300", pubkey);
        assembly { ptr := create(0, add(code, 0x20), mload(code)) }
        if (ptr == address(0)) revert SSTORE2DeployFailed();
        pointerOf[keyId] = ptr;
        emit PubkeyRegistered(keyId, ptr);
    }
}

/// @title PQMerkleAirdropAndVesting — Post-Quantum Merkle Airdrop & Cliff/Linear Token Vesting Engine
contract PQMerkleAirdropAndVesting {
    struct VestingSchedule {
        bytes32 beneficiaryKeyId;
        uint256 totalAmount;
        uint256 releasedAmount;
        uint64 startTime;
        uint64 cliffDuration;
        uint64 duration;
        uint64 revokedAt;
        bool revoked;
        bool exists;
    }

    IERC20 public immutable token;
    SSTORE2PQKeyRegistry public immutable registry;
    bytes32 public immutable campaignId;
    bytes32 public immutable merkleRoot;
    bytes32 public immutable guardianKeyHash;

    bool public airdropPaused;
    uint256 public currentGuardianNonce;
    uint256 public totalAirdropClaims;
    uint256 public totalVestingReleases;

    mapping(uint256 => bool) public claimed;
    mapping(uint256 => VestingSchedule) public schedules;
    mapping(uint256 => uint256) public scheduleNonces;

    event AirdropClaimed(uint256 indexed index, bytes32 indexed keyId, address indexed recipient, uint256 netAmount, uint256 relayerFee, uint8 mode);
    event VestingScheduleCreated(uint256 indexed scheduleId, bytes32 indexed beneficiaryKeyId, uint256 totalAmount, uint64 startTime, uint64 cliffDuration, uint64 duration);
    event VestedReleased(uint256 indexed scheduleId, address indexed recipient, uint256 netAmount, uint256 relayerFee, uint256 nonce);
    event VestingRevoked(uint256 indexed scheduleId, address indexed treasury, uint256 vestedAtRevoke, uint256 unvestedClawedBack, uint256 guardianNonce);
    event AirdropPauseChanged(bool paused, uint256 guardianNonce);
    event PQVerifyGas(bytes32 indexed tag, uint256 precompileGas);

    error AlreadyClaimed();
    error InvalidProof();
    error AirdropPaused();
    error InvalidPQSignature();
    error RelayerFeeExceedsCap();
    error DeadlineExpired();
    error InvalidNonce();
    error NothingToRelease();
    error AlreadyRevoked();
    error InvalidGuardianPubkey();
    error InvalidGuardianSignature();
    error InvalidGuardianNonce();
    error KeyNotRegistered();
    error TransferFailed();
    error InvalidSchedule();

    constructor(
        address _token,
        address _registry,
        bytes32 _campaignId,
        bytes32 _merkleRoot,
        bytes32 _guardianKeyHash
    ) {
        token = IERC20(_token);
        registry = SSTORE2PQKeyRegistry(_registry);
        campaignId = _campaignId;
        merkleRoot = _merkleRoot;
        guardianKeyHash = _guardianKeyHash;
    }

    function _verifyMerkleProof(bytes32 leaf, bytes32[] calldata proof) internal view returns (bool) {
        bytes32 computed = leaf;
        for (uint256 i = 0; i < proof.length; ++i) {
            bytes32 p = proof[i];
            if (computed <= p) {
                computed = keccak256(abi.encodePacked(computed, p));
            } else {
                computed = keccak256(abi.encodePacked(p, computed));
            }
        }
        return computed == merkleRoot;
    }

    function _ptr(bytes32 keyId) internal view returns (address ptr) {
        ptr = registry.pointerOf(keyId);
        if (ptr == address(0)) revert KeyNotRegistered();
    }

    function _mldsaRaw(bytes calldata pk, bytes calldata sig, bytes32 digest) internal view returns (bool ok, uint256 vg) {
        if (pk.length != 1952 || sig.length != 3309) return (false, 0);
        assembly {
            let buf := mload(0x40)
            calldatacopy(buf, pk.offset, 1952)
            calldatacopy(add(buf, 1952), sig.offset, 3309)
            mstore(add(buf, 5261), digest)
            let g0 := gas()
            let s := staticcall(gas(), 0x0113, buf, 5293, 0x00, 0x20)
            vg := sub(g0, gas())
            ok := and(and(s, eq(returndatasize(), 0x20)), eq(mload(0x00), 1))
        }
    }

    function _mldsaPtr(address ptr, bytes calldata sig, bytes32 digest) internal view returns (bool ok, uint256 vg) {
        if (sig.length != 3309) return (false, 0);
        assembly {
            let buf := mload(0x40)
            extcodecopy(ptr, buf, 1, 1952)
            calldatacopy(add(buf, 1952), sig.offset, 3309)
            mstore(add(buf, 5261), digest)
            let g0 := gas()
            let s := staticcall(gas(), 0x0113, buf, 5293, 0x00, 0x20)
            vg := sub(g0, gas())
            ok := and(and(s, eq(returndatasize(), 0x20)), eq(mload(0x00), 1))
        }
    }

    function _verifyGuardianSLHDSA(bytes32 digest, uint256 guardianNonce, uint256 deadline, bytes calldata slhPubkey, bytes calldata slhSig) internal returns (uint256 vg) {
        if (block.timestamp > deadline) revert DeadlineExpired();
        if (guardianNonce != currentGuardianNonce) revert InvalidGuardianNonce();
        if (slhPubkey.length != 32 || keccak256(slhPubkey) != guardianKeyHash) revert InvalidGuardianPubkey();
        if (slhSig.length != 7856) revert InvalidGuardianSignature();
        bool ok;
        assembly {
            let buf := mload(0x40)
            calldatacopy(buf, slhPubkey.offset, 32)
            calldatacopy(add(buf, 32), slhSig.offset, 7856)
            mstore(add(buf, 7888), digest)
            let g0 := gas()
            let s := staticcall(gas(), 0x0115, buf, 7920, 0x00, 0x20)
            vg := sub(g0, gas())
            ok := and(and(s, eq(returndatasize(), 0x20)), eq(mload(0x00), 1))
        }
        if (!ok) revert InvalidGuardianSignature();
        currentGuardianNonce = guardianNonce + 1;
    }

    // ==================== MERKLE AIRDROP ====================

    function claimAirdropClassical(
        uint256 index,
        uint256 amount,
        bytes32[] calldata proof
    ) external {
        if (airdropPaused) revert AirdropPaused();
        if (claimed[index]) revert AlreadyClaimed();
        bytes32 leaf = keccak256(abi.encode(campaignId, index, bytes32(0), msg.sender, amount));
        if (!_verifyMerkleProof(leaf, proof)) revert InvalidProof();
        claimed[index] = true;
        totalAirdropClaims += 1;
        if (!token.transfer(msg.sender, amount)) revert TransferFailed();
        emit AirdropClaimed(index, bytes32(0), msg.sender, amount, 0, 0);
    }

    function claimAirdropRaw(
        uint256 index,
        bytes32 keyId,
        uint256 amount,
        address recipient,
        uint256 relayerFee,
        uint256 maxRelayerFee,
        uint256 deadline,
        bytes32[] calldata proof,
        bytes calldata pubkey,
        bytes calldata sig
    ) external {
        if (airdropPaused) revert AirdropPaused();
        if (claimed[index]) revert AlreadyClaimed();
        if (block.timestamp > deadline) revert DeadlineExpired();
        if (relayerFee > maxRelayerFee || relayerFee > amount) revert RelayerFeeExceedsCap();
        bytes32 leaf = keccak256(abi.encode(campaignId, index, keyId, address(0), amount));
        if (!_verifyMerkleProof(leaf, proof)) revert InvalidProof();
        if (pubkey.length != 1952 || keccak256(pubkey) != keyId) revert InvalidPQSignature();
        bytes32 digest = keccak256(abi.encode(
            bytes32("XONE_W28_AIRDROP_CLAIM_V1"), block.chainid, address(this),
            campaignId, index, keyId, amount, recipient, maxRelayerFee, deadline
        ));
        (bool ok, uint256 vg) = _mldsaRaw(pubkey, sig, digest);
        if (!ok) revert InvalidPQSignature();
        claimed[index] = true;
        totalAirdropClaims += 1;
        uint256 netAmount = amount - relayerFee;
        if (!token.transfer(recipient, netAmount)) revert TransferFailed();
        if (relayerFee > 0 && !token.transfer(msg.sender, relayerFee)) revert TransferFailed();
        emit PQVerifyGas("AIRDROP_RAW_MLDSA65", vg);
        emit AirdropClaimed(index, keyId, recipient, netAmount, relayerFee, 1);
    }

    function claimAirdropSSTORE2(
        uint256 index,
        bytes32 keyId,
        uint256 amount,
        address recipient,
        uint256 relayerFee,
        uint256 maxRelayerFee,
        uint256 deadline,
        bytes32[] calldata proof,
        bytes calldata sig
    ) external {
        if (airdropPaused) revert AirdropPaused();
        if (claimed[index]) revert AlreadyClaimed();
        if (block.timestamp > deadline) revert DeadlineExpired();
        if (relayerFee > maxRelayerFee || relayerFee > amount) revert RelayerFeeExceedsCap();
        bytes32 leaf = keccak256(abi.encode(campaignId, index, keyId, address(0), amount));
        if (!_verifyMerkleProof(leaf, proof)) revert InvalidProof();
        bytes32 digest = keccak256(abi.encode(
            bytes32("XONE_W28_AIRDROP_CLAIM_V1"), block.chainid, address(this),
            campaignId, index, keyId, amount, recipient, maxRelayerFee, deadline
        ));
        (bool ok, uint256 vg) = _mldsaPtr(_ptr(keyId), sig, digest);
        if (!ok) revert InvalidPQSignature();
        claimed[index] = true;
        totalAirdropClaims += 1;
        uint256 netAmount = amount - relayerFee;
        if (!token.transfer(recipient, netAmount)) revert TransferFailed();
        if (relayerFee > 0 && !token.transfer(msg.sender, relayerFee)) revert TransferFailed();
        emit PQVerifyGas("AIRDROP_SSTORE2_MLDSA65", vg);
        emit AirdropClaimed(index, keyId, recipient, netAmount, relayerFee, 2);
    }

    // ==================== CLIFF + LINEAR VESTING ====================

    function createVestingSchedule(
        uint256 scheduleId,
        bytes32 beneficiaryKeyId,
        uint256 totalAmount,
        uint64 startTime,
        uint64 cliffDuration,
        uint64 duration
    ) external {
        if (schedules[scheduleId].exists || totalAmount == 0 || duration == 0 || cliffDuration > duration) {
            revert InvalidSchedule();
        }
        if (!token.transferFrom(msg.sender, address(this), totalAmount)) revert TransferFailed();
        schedules[scheduleId] = VestingSchedule({
            beneficiaryKeyId: beneficiaryKeyId,
            totalAmount: totalAmount,
            releasedAmount: 0,
            startTime: startTime,
            cliffDuration: cliffDuration,
            duration: duration,
            revokedAt: 0,
            revoked: false,
            exists: true
        });
        emit VestingScheduleCreated(scheduleId, beneficiaryKeyId, totalAmount, startTime, cliffDuration, duration);
    }

    function vestedAmount(uint256 scheduleId, uint256 timestamp) public view returns (uint256) {
        VestingSchedule storage s = schedules[scheduleId];
        if (!s.exists) return 0;
        uint256 t = s.revoked ? uint256(s.revokedAt) : timestamp;
        if (t < uint256(s.startTime) + uint256(s.cliffDuration)) {
            return 0;
        }
        if (t >= uint256(s.startTime) + uint256(s.duration)) {
            return s.totalAmount;
        }
        return (s.totalAmount * (t - uint256(s.startTime))) / uint256(s.duration);
    }

    function releasableAmount(uint256 scheduleId) public view returns (uint256) {
        uint256 v = vestedAmount(scheduleId, block.timestamp);
        uint256 rel = schedules[scheduleId].releasedAmount;
        return v > rel ? v - rel : 0;
    }

    function releaseVestedSSTORE2(
        uint256 scheduleId,
        address recipient,
        uint256 relayerFee,
        uint256 maxRelayerFee,
        uint256 nonce,
        uint256 deadline,
        bytes calldata sig
    ) external {
        VestingSchedule storage s = schedules[scheduleId];
        if (!s.exists) revert InvalidSchedule();
        if (block.timestamp > deadline) revert DeadlineExpired();
        if (nonce != scheduleNonces[scheduleId]) revert InvalidNonce();
        if (relayerFee > maxRelayerFee) revert RelayerFeeExceedsCap();
        uint256 releasable = releasableAmount(scheduleId);
        if (releasable == 0) revert NothingToRelease();
        if (relayerFee > releasable) revert RelayerFeeExceedsCap();
        bytes32 digest = keccak256(abi.encode(
            bytes32("XONE_W28_VEST_RELEASE_V1"), block.chainid, address(this),
            scheduleId, s.beneficiaryKeyId, recipient, maxRelayerFee, nonce, deadline
        ));
        (bool ok, uint256 vg) = _mldsaPtr(_ptr(s.beneficiaryKeyId), sig, digest);
        if (!ok) revert InvalidPQSignature();
        scheduleNonces[scheduleId] = nonce + 1;
        s.releasedAmount += releasable;
        totalVestingReleases += 1;
        uint256 netAmount = releasable - relayerFee;
        if (!token.transfer(recipient, netAmount)) revert TransferFailed();
        if (relayerFee > 0 && !token.transfer(msg.sender, relayerFee)) revert TransferFailed();
        emit PQVerifyGas("VEST_RELEASE_MLDSA65", vg);
        emit VestedReleased(scheduleId, recipient, netAmount, relayerFee, nonce);
    }

    // ==================== SLH-DSA-128s GOVERNANCE BREAK-GLASS ====================

    function revokeVestingSLHDSA(
        uint256 scheduleId,
        address treasury,
        uint256 guardianNonce,
        uint256 deadline,
        bytes calldata slhPubkey,
        bytes calldata slhSig
    ) external {
        VestingSchedule storage s = schedules[scheduleId];
        if (!s.exists) revert InvalidSchedule();
        if (s.revoked) revert AlreadyRevoked();
        bytes32 digest = keccak256(abi.encode(
            bytes32("XONE_W28_REVOKE_VEST_V1"), block.chainid, address(this),
            scheduleId, treasury, guardianNonce, deadline
        ));
        uint256 vg = _verifyGuardianSLHDSA(digest, guardianNonce, deadline, slhPubkey, slhSig);
        uint256 vestedAtRevoke = vestedAmount(scheduleId, block.timestamp);
        uint256 unvested = s.totalAmount - vestedAtRevoke;
        s.revoked = true;
        s.revokedAt = uint64(block.timestamp);
        if (unvested > 0 && !token.transfer(treasury, unvested)) revert TransferFailed();
        emit PQVerifyGas("REVOKE_VEST_SLHDSA", vg);
        emit VestingRevoked(scheduleId, treasury, vestedAtRevoke, unvested, guardianNonce);
    }

    function pauseAirdropSLHDSA(
        bool paused,
        uint256 guardianNonce,
        uint256 deadline,
        bytes calldata slhPubkey,
        bytes calldata slhSig
    ) external {
        bytes32 digest = keccak256(abi.encode(
            bytes32("XONE_W28_PAUSE_AIRDROP_V1"), block.chainid, address(this),
            paused, guardianNonce, deadline
        ));
        uint256 vg = _verifyGuardianSLHDSA(digest, guardianNonce, deadline, slhPubkey, slhSig);
        airdropPaused = paused;
        emit PQVerifyGas("PAUSE_AIRDROP_SLHDSA", vg);
        emit AirdropPauseChanged(paused, guardianNonce);
    }
}
