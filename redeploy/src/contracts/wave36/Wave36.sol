// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

/// @title W36USD — Minimal ERC-20 settlement token for Wave 36 finality consumer
contract W36USD {
    string public constant name = "Wave36 Finality USD";
    string public constant symbol = "W36USD";
    uint8 public constant decimals = 18;
    uint256 public totalSupply;

    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);

    error InsufficientBalance();
    error InsufficientAllowance();

    constructor(address initialHolder, uint256 initialSupply) {
        totalSupply = initialSupply;
        balanceOf[initialHolder] = initialSupply;
        emit Transfer(address(0), initialHolder, initialSupply);
    }

    function approve(address spender, uint256 value) external returns (bool) {
        allowance[msg.sender][spender] = value;
        emit Approval(msg.sender, spender, value);
        return true;
    }

    function transfer(address to, uint256 value) external returns (bool) {
        _transfer(msg.sender, to, value);
        return true;
    }

    function transferFrom(address from, address to, uint256 value) external returns (bool) {
        uint256 allowed = allowance[from][msg.sender];
        if (allowed < value) revert InsufficientAllowance();
        unchecked {
            allowance[from][msg.sender] = allowed - value;
        }
        _transfer(from, to, value);
        return true;
    }

    function _transfer(address from, address to, uint256 value) internal {
        uint256 bal = balanceOf[from];
        if (bal < value) revert InsufficientBalance();
        unchecked {
            balanceOf[from] = bal - value;
            balanceOf[to] += value;
        }
        emit Transfer(from, to, value);
    }
}

/// @title PQPrecompileLib — Layout-exact staticcall helper for xOne 5051 calibrated PQ precompiles
library PQPrecompileLib {
    address internal constant PRECOMPILE_MLDSA44 = address(0x0114); // pk(1312) || msg(32) || sig(2420)
    address internal constant PRECOMPILE_MLDSA65 = address(0x0113); // pk(1952) || sig(3309) || msg(32)
    address internal constant PRECOMPILE_SLHDSA128S = address(0x0115); // pk(32) || sig(7856) || msg(32)

    uint8 internal constant SCHEME_MLDSA44 = 1;
    uint8 internal constant SCHEME_MLDSA65 = 2;
    uint8 internal constant SCHEME_SLHDSA128S = 3;

    error UnsupportedScheme();

    function verify(
        uint8 schemeId,
        bytes calldata pubkey,
        bytes calldata signature,
        bytes32 digest
    ) internal view returns (bool) {
        address target;
        bytes memory payload;
        if (schemeId == SCHEME_MLDSA44) {
            if (pubkey.length != 1312 || signature.length != 2420) return false;
            target = PRECOMPILE_MLDSA44;
            payload = abi.encodePacked(pubkey, digest, signature);
        } else if (schemeId == SCHEME_MLDSA65) {
            if (pubkey.length != 1952 || signature.length != 3309) return false;
            target = PRECOMPILE_MLDSA65;
            payload = abi.encodePacked(pubkey, signature, digest);
        } else if (schemeId == SCHEME_SLHDSA128S) {
            if (pubkey.length != 32 || signature.length != 7856) return false;
            target = PRECOMPILE_SLHDSA128S;
            payload = abi.encodePacked(pubkey, signature, digest);
        } else {
            revert UnsupportedScheme();
        }
        (bool ok, bytes memory ret) = target.staticcall(payload);
        if (!ok || ret.length < 32) return false;
        return abi.decode(ret, (uint256)) == 1;
    }
}

/// @title PQValidatorRegistry — EIP-8483-style validator PQ key registration & cutover registry
contract PQValidatorRegistry {
    struct ValidatorRecord {
        address operator;
        uint128 stake;
        uint8 tier; // 1 = Core, 2 = Sampled
        uint8 schemeId; // 1 = ML-DSA-44, 2 = ML-DSA-65, 3 = SLH-DSA-128s
        bool registered;
        bool exited;
        bool slashed;
        bytes32 pubkeyHash;
    }

    address public immutable admin;
    address public lightClient;
    uint256 public immutable cutoverBlock;

    mapping(uint256 => ValidatorRecord) public validators;
    mapping(uint64 => bytes32) public coreRoots;
    mapping(uint64 => uint256) public epochCoreStake;
    mapping(uint64 => uint256) public epochSampledQuorum;

    event ValidatorAdded(uint256 indexed validatorId, address indexed operator, uint128 stake, uint8 tier);
    event PqKeyRegistered(uint256 indexed validatorId, uint8 schemeId, bytes32 pubkeyHash);
    event ValidatorExitedAtCutover(uint256 indexed validatorId);
    event CoreRootAnchored(uint64 indexed epoch, bytes32 coreRoot, uint256 totalCoreStake, uint256 sampledQuorum);
    event ValidatorSlashed(uint256 indexed validatorId, uint64 indexed nextEpoch, bytes32 newCoreRoot);

    error OnlyAdmin();
    error OnlyLightClient();
    error LightClientAlreadySet();
    error ValidatorExists();
    error UnknownValidator();
    error CutoverPassed();
    error CutoverNotReached();
    error AlreadyRegistered();
    error InvalidPossessionProof();
    error InvalidCoreRoot();

    constructor(uint256 _cutoverBlock) {
        admin = address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90);
        cutoverBlock = _cutoverBlock;
    }

    function setLightClient(address _lightClient) external {
        if (msg.sender != admin) revert OnlyAdmin();
        if (lightClient != address(0)) revert LightClientAlreadySet();
        lightClient = _lightClient;
    }

    function addValidator(uint256 validatorId, address operator, uint128 stake, uint8 tier) external {
        if (msg.sender != admin) revert OnlyAdmin();
        if (validators[validatorId].operator != address(0)) revert ValidatorExists();
        validators[validatorId] = ValidatorRecord({
            operator: operator,
            stake: stake,
            tier: tier,
            schemeId: 0,
            registered: false,
            exited: false,
            slashed: false,
            pubkeyHash: bytes32(0)
        });
        emit ValidatorAdded(validatorId, operator, stake, tier);
    }

    function registerPqKey(
        uint256 validatorId,
        uint8 schemeId,
        bytes calldata pubkey,
        bytes calldata possessionSig
    ) external {
        if (block.number >= cutoverBlock) revert CutoverPassed();
        ValidatorRecord storage v = validators[validatorId];
        if (v.operator == address(0)) revert UnknownValidator();
        if (v.registered) revert AlreadyRegistered();

        bytes32 pkHash = keccak256(pubkey);
        bytes32 digest = keccak256(
            abi.encode("W36_POSSESSION", block.chainid, address(this), validatorId, schemeId, pkHash)
        );
        if (!PQPrecompileLib.verify(schemeId, pubkey, possessionSig, digest)) {
            revert InvalidPossessionProof();
        }

        v.schemeId = schemeId;
        v.pubkeyHash = pkHash;
        v.registered = true;
        emit PqKeyRegistered(validatorId, schemeId, pkHash);
    }

    function enforceCutoverExit(uint256 validatorId) external {
        if (block.number < cutoverBlock) revert CutoverNotReached();
        ValidatorRecord storage v = validators[validatorId];
        if (v.operator == address(0)) revert UnknownValidator();
        if (v.registered) revert AlreadyRegistered();
        v.exited = true;
        emit ValidatorExitedAtCutover(validatorId);
    }

    function anchorCoreRoot(
        uint64 epoch,
        bytes32 newCoreRoot,
        uint256 totalCoreStake,
        uint256 sampledQuorum
    ) external {
        if (msg.sender != admin) revert OnlyAdmin();
        if (newCoreRoot == bytes32(0)) revert InvalidCoreRoot();
        coreRoots[epoch] = newCoreRoot;
        epochCoreStake[epoch] = totalCoreStake;
        epochSampledQuorum[epoch] = sampledQuorum;
        emit CoreRootAnchored(epoch, newCoreRoot, totalCoreStake, sampledQuorum);
    }

    function slashValidator(
        uint256 validatorId,
        uint64 nextEpoch,
        bytes32 newCoreRoot,
        uint256 newCoreStake,
        uint256 newSampledQuorum
    ) external {
        if (msg.sender != lightClient) revert OnlyLightClient();
        if (newCoreRoot == bytes32(0)) revert InvalidCoreRoot();
        ValidatorRecord storage v = validators[validatorId];
        if (v.operator == address(0)) revert UnknownValidator();
        v.slashed = true;
        v.exited = true;
        v.stake = 0;
        coreRoots[nextEpoch] = newCoreRoot;
        epochCoreStake[nextEpoch] = newCoreStake;
        epochSampledQuorum[nextEpoch] = newSampledQuorum;
        emit ValidatorSlashed(validatorId, nextEpoch, newCoreRoot);
    }
}

/// @title PQOrbitLightClient — Two-tier (Core + Sampled) prover-free PQ committee light client
contract PQOrbitLightClient {
    struct CoreVote {
        uint256 validatorId;
        uint128 stake;
        uint8 schemeId;
        bytes pubkey;
        bytes signature;
        bytes32[] merkleProof;
    }

    struct SampledVote {
        uint256 validatorId;
        bytes pubkey;
        bytes signature;
    }

    struct Checkpoint {
        uint64 slot;
        bytes32 blockHash;
        bytes32 stateRoot;
        uint256 coreStakeSigned;
        uint256 sampledSigned;
        bool finalized;
    }

    PQValidatorRegistry public immutable registry;
    bytes32 public immutable guardianSlhPubkeyHash;

    bool public frozen;
    uint256 public guardianNonce;
    mapping(uint64 => Checkpoint) public checkpoints;

    event CheckpointFinalized(
        uint64 indexed epoch,
        uint64 slot,
        bytes32 blockHash,
        bytes32 stateRoot,
        uint256 coreStakeSigned,
        uint256 sampledSigned
    );
    event EquivocationSlashed(uint256 indexed validatorId, uint64 indexed epoch, uint64 slot);
    event EmergencyFrozen(uint256 indexed nonce);

    error LightClientFrozen();
    error CoreRootNotSet();
    error CheckpointAlreadyFinalized();
    error UnsortedOrDuplicateSigner();
    error ValidatorInactive();
    error InvalidPubkeyHash();
    error InvalidCoreMerkleProof();
    error InvalidPqSignature();
    error CoreQuorumNotMet();
    error SampledQuorumNotMet();
    error IdenticalBlockHashes();
    error InvalidGuardianNonce();
    error DeadlineExpired();
    error InvalidGuardianSignature();

    constructor(address _registry, bytes32 _guardianSlhPubkeyHash) {
        registry = PQValidatorRegistry(_registry);
        guardianSlhPubkeyHash = _guardianSlhPubkeyHash;
    }

    function checkpointDigest(
        uint64 epoch,
        uint64 slot,
        bytes32 blockHash,
        bytes32 stateRoot
    ) public view returns (bytes32) {
        return keccak256(abi.encode("W36_CHECKPOINT", block.chainid, address(this), epoch, slot, blockHash, stateRoot));
    }

    function _verifyMerkleLeaf(
        bytes32 root,
        bytes32 leaf,
        bytes32[] calldata proof,
        uint256 leafIndex
    ) internal pure returns (bool) {
        bytes32 cur = leaf;
        uint256 idx = leafIndex;
        for (uint256 i = 0; i < proof.length; i++) {
            if (idx & 1 == 0) {
                cur = keccak256(abi.encodePacked(uint8(1), cur, proof[i]));
            } else {
                cur = keccak256(abi.encodePacked(uint8(1), proof[i], cur));
            }
            idx >>= 1;
        }
        return cur == root;
    }

    function finalizeCheckpoint(
        uint64 epoch,
        uint64 slot,
        bytes32 blockHash,
        bytes32 stateRoot,
        CoreVote[] calldata coreVotes,
        uint256[] calldata coreLeafIndices,
        SampledVote[] calldata sampledVotes
    ) external {
        if (frozen) revert LightClientFrozen();
        bytes32 cRoot = registry.coreRoots(epoch);
        if (cRoot == bytes32(0)) revert CoreRootNotSet();
        if (checkpoints[epoch].finalized) revert CheckpointAlreadyFinalized();

        bytes32 digest = checkpointDigest(epoch, slot, blockHash, stateRoot);

        // Tier 1: Core committee verification against core_root
        uint256 prevCoreId = 0;
        uint256 coreStakeSigned = 0;
        for (uint256 i = 0; i < coreVotes.length; i++) {
            CoreVote calldata cv = coreVotes[i];
            if (cv.validatorId <= prevCoreId) revert UnsortedOrDuplicateSigner();
            prevCoreId = cv.validatorId;

            (, , uint8 tier, , bool registered, bool exited, bool slashed, bytes32 pkHash) =
                registry.validators(cv.validatorId);
            if (!registered || exited || slashed || tier != 1) revert ValidatorInactive();
            if (keccak256(cv.pubkey) != pkHash) revert InvalidPubkeyHash();

            bytes32 leaf = keccak256(
                abi.encodePacked(uint8(0), cv.validatorId, cv.stake, cv.schemeId, pkHash)
            );
            if (!_verifyMerkleLeaf(cRoot, leaf, cv.merkleProof, coreLeafIndices[i])) {
                revert InvalidCoreMerkleProof();
            }
            if (!PQPrecompileLib.verify(cv.schemeId, cv.pubkey, cv.signature, digest)) {
                revert InvalidPqSignature();
            }
            coreStakeSigned += cv.stake;
        }
        if (coreStakeSigned * 3 < registry.epochCoreStake(epoch) * 2) revert CoreQuorumNotMet();

        // Tier 2: Sampled committee verification
        uint256 prevSampledId = 0;
        uint256 sampledSigned = 0;
        for (uint256 i = 0; i < sampledVotes.length; i++) {
            SampledVote calldata sv = sampledVotes[i];
            if (sv.validatorId <= prevSampledId) revert UnsortedOrDuplicateSigner();
            prevSampledId = sv.validatorId;

            (, , uint8 tier, uint8 schemeId, bool registered, bool exited, bool slashed, bytes32 pkHash) =
                registry.validators(sv.validatorId);
            if (!registered || exited || slashed || tier != 2) revert ValidatorInactive();
            if (keccak256(sv.pubkey) != pkHash) revert InvalidPubkeyHash();
            if (!PQPrecompileLib.verify(schemeId, sv.pubkey, sv.signature, digest)) {
                revert InvalidPqSignature();
            }
            sampledSigned += 1;
        }
        if (sampledSigned < registry.epochSampledQuorum(epoch)) revert SampledQuorumNotMet();

        checkpoints[epoch] = Checkpoint({
            slot: slot,
            blockHash: blockHash,
            stateRoot: stateRoot,
            coreStakeSigned: coreStakeSigned,
            sampledSigned: sampledSigned,
            finalized: true
        });
        emit CheckpointFinalized(epoch, slot, blockHash, stateRoot, coreStakeSigned, sampledSigned);
    }

    function submitEquivocationSlash(
        uint256 validatorId,
        uint64 epoch,
        uint64 slot,
        bytes32 blockHashA,
        bytes32 stateRootA,
        bytes32 blockHashB,
        bytes32 stateRootB,
        bytes calldata pubkey,
        bytes calldata sigA,
        bytes calldata sigB,
        uint64 nextEpoch,
        bytes32 newCoreRoot,
        uint256 newCoreStake,
        uint256 newSampledQuorum
    ) external {
        if (blockHashA == blockHashB) revert IdenticalBlockHashes();
        (, , , uint8 schemeId, bool registered, bool exited, bool slashed, bytes32 pkHash) =
            registry.validators(validatorId);
        if (!registered || exited || slashed) revert ValidatorInactive();
        if (keccak256(pubkey) != pkHash) revert InvalidPubkeyHash();

        bytes32 digestA = checkpointDigest(epoch, slot, blockHashA, stateRootA);
        bytes32 digestB = checkpointDigest(epoch, slot, blockHashB, stateRootB);
        if (!PQPrecompileLib.verify(schemeId, pubkey, sigA, digestA)) revert InvalidPqSignature();
        if (!PQPrecompileLib.verify(schemeId, pubkey, sigB, digestB)) revert InvalidPqSignature();

        registry.slashValidator(validatorId, nextEpoch, newCoreRoot, newCoreStake, newSampledQuorum);
        emit EquivocationSlashed(validatorId, epoch, slot);
    }

    function emergencyFreeze(
        uint256 nonce,
        uint64 deadline,
        bytes calldata slhPubkey,
        bytes calldata slhSig
    ) external {
        if (nonce != guardianNonce) revert InvalidGuardianNonce();
        if (block.timestamp > deadline) revert DeadlineExpired();
        if (keccak256(slhPubkey) != guardianSlhPubkeyHash) revert InvalidPubkeyHash();

        bytes32 digest = keccak256(
            abi.encode("W36_FREEZE", block.chainid, address(this), nonce, deadline)
        );
        if (!PQPrecompileLib.verify(PQPrecompileLib.SCHEME_SLHDSA128S, slhPubkey, slhSig, digest)) {
            revert InvalidGuardianSignature();
        }
        guardianNonce = nonce + 1;
        frozen = true;
        emit EmergencyFrozen(nonce);
    }

    function isFinalized(uint64 epoch, bytes32 expectedStateRoot) external view returns (bool) {
        Checkpoint memory cp = checkpoints[epoch];
        return cp.finalized && cp.stateRoot == expectedStateRoot;
    }
}

/// @title PQFinalityBridgeConsumer — Downstream escrow releasing W36USD on finalized PQ checkpoints
contract PQFinalityBridgeConsumer {
    W36USD public immutable token;
    PQOrbitLightClient public immutable lightClient;
    mapping(uint256 => bool) public claimed;

    event EscrowClaimed(uint256 indexed transferId, uint64 indexed epoch, address indexed recipient, uint256 amount);

    error CheckpointNotFinalized();
    error TransferAlreadyClaimed();
    error TransferFailed();

    constructor(address _token, address _lightClient) {
        token = W36USD(_token);
        lightClient = PQOrbitLightClient(_lightClient);
    }

    function claimFinalizedTransfer(
        uint64 epoch,
        bytes32 expectedStateRoot,
        address recipient,
        uint256 amount,
        uint256 transferId
    ) external {
        if (!lightClient.isFinalized(epoch, expectedStateRoot)) revert CheckpointNotFinalized();
        if (claimed[transferId]) revert TransferAlreadyClaimed();
        claimed[transferId] = true;
        if (!token.transfer(recipient, amount)) revert TransferFailed();
        emit EscrowClaimed(transferId, epoch, recipient, amount);
    }
}

/// @title MockPQ36 — Layout-aware local Anvil precompile mock for 0x0114, 0x0113, 0x0115
contract MockPQ36 {
    fallback(bytes calldata input) external returns (bytes memory) {
        uint256 len = input.length;
        // 0x0114 ML-DSA-44: pk(1312) || msg(32) || sig(2420) = 3764 B
        if (len == 3764) {
            bytes32 expected = keccak256(abi.encodePacked("MOCK36_MLDSA44", input[0:1312], input[1312:1344]));
            bytes32 got = bytes32(input[1344:1376]);
            return abi.encode(uint256(got == expected ? 1 : 0));
        }
        // 0x0113 ML-DSA-65: pk(1952) || sig(3309) || msg(32) = 5293 B
        if (len == 5293) {
            bytes32 expected = keccak256(abi.encodePacked("MOCK36_MLDSA65", input[0:1952], input[5261:5293]));
            bytes32 got = bytes32(input[1952:1984]);
            return abi.encode(uint256(got == expected ? 1 : 0));
        }
        // 0x0115 SLH-DSA-128s: pk(32) || sig(7856) || msg(32) = 7920 B
        if (len == 7920) {
            bytes32 expected = keccak256(abi.encodePacked("MOCK36_SLHDSA128S", input[0:32], input[7888:7920]));
            bytes32 got = bytes32(input[32:64]);
            return abi.encode(uint256(got == expected ? 1 : 0));
        }
        return abi.encode(uint256(0));
    }
}
