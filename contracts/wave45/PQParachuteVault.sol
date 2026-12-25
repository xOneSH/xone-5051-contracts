// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import "./W45USD.sol";
import "./PQParachuteRegistry.sol";

/// @title PQParachuteVault — Dormant PQ Emergency Parachute Vault with 2-Phase Commit-Reveal on xOne 5051
contract PQParachuteVault {
    struct PendingCommit {
        bytes32 revealHash;
        address committer;
        uint64 commitBlock;
        uint64 commitTime;
        uint64 expiresAt;
    }

    bytes32 public constant CLASSICAL_SPEND_TYPEHASH =
        keccak256("Wave45ClassicalSpend(address vault,address token,address to,uint256 amount,uint256 nonce,uint64 deadline)");
    bytes32 public constant PARACHUTE_EXEC_TYPEHASH =
        keccak256("Wave45ParachuteExec(address vault,address destination,uint256 nonce,bytes32 revealHash)");
    bytes32 public constant PARACHUTE_CANCEL_TYPEHASH =
        keccak256("Wave45ParachuteCancel(address vault,bytes32 revealHash,bytes32 newCommitment,uint256 nonce,uint64 deadline)");

    PQParachuteRegistry public immutable registry;
    W45USD public immutable token;
    address public immutable classicalOwner;
    uint64 public immutable minCommitDelayBlocks;
    uint64 public immutable minCommitDelaySeconds;
    uint64 public immutable commitWindowSeconds;

    bool public classicalFrozen;
    bool public evacuated;
    uint256 public classicalNonce;
    uint256 public parachuteNonce;
    uint256 public cancelNonce;
    uint256 public totalClassicalSpends;
    uint256 public totalParachuteSweeps;
    uint256 public totalCancels;
    PendingCommit public pendingCommit;

    error ZeroAddress();
    error ZeroAmount();
    error ZeroRevealHash();
    error VaultFrozen();
    error CommitAlreadyActive();
    error NoActiveCommit();
    error CommitNotMature();
    error CommitExpired();
    error CommitHashMismatch();
    error InvalidClassicalSignature();
    error InvalidNonce();
    error DeadlineExpired();
    error TransferFailed();
    error NothingToSweep();

    event ClassicalSpendExecuted(address indexed token, address indexed to, uint256 amount, uint256 nonce);
    event ParachuteCommitted(
        bytes32 indexed revealHash,
        address indexed committer,
        uint64 commitBlock,
        uint64 commitTime,
        uint64 expiresAt
    );
    event ParachuteExecuted(
        address indexed destination,
        uint8 indexed pqAlg,
        bool usedUniversal0101,
        uint256 nativeSwept,
        uint256 tokenSwept,
        uint256 nonce
    );
    event ParachuteCancelled(
        bytes32 indexed revealHash,
        bool byGuardian,
        bytes32 newCommitment,
        uint256 nonce
    );

    constructor(
        address _registry,
        address _token,
        address _classicalOwner,
        uint64 _minCommitDelayBlocks,
        uint64 _minCommitDelaySeconds,
        uint64 _commitWindowSeconds
    ) {
        if (_registry == address(0) || _token == address(0) || _classicalOwner == address(0)) {
            revert ZeroAddress();
        }
        registry = PQParachuteRegistry(_registry);
        token = W45USD(_token);
        classicalOwner = _classicalOwner;
        minCommitDelayBlocks = _minCommitDelayBlocks;
        minCommitDelaySeconds = _minCommitDelaySeconds;
        commitWindowSeconds = _commitWindowSeconds;
    }

    receive() external payable {}

    function computeRevealHash(
        address committer,
        address destination,
        uint256 nonce,
        bytes32 secretSalt
    ) public view returns (bytes32) {
        return keccak256(abi.encode(committer, address(this), destination, nonce, secretSalt));
    }

    function classicalSpendDigest(
        address asset,
        address to,
        uint256 amount,
        uint256 nonce,
        uint64 deadline
    ) public view returns (bytes32) {
        return keccak256(
            abi.encode(CLASSICAL_SPEND_TYPEHASH, block.chainid, address(this), asset, to, amount, nonce, deadline)
        );
    }

    function parachuteDigest(
        address destination,
        uint256 nonce,
        bytes32 revealHash
    ) public view returns (bytes32) {
        return keccak256(
            abi.encode(PARACHUTE_EXEC_TYPEHASH, block.chainid, address(this), destination, nonce, revealHash)
        );
    }

    function cancelDigest(
        bytes32 revealHash,
        bytes32 newCommitment,
        uint256 nonce,
        uint64 deadline
    ) public view returns (bytes32) {
        return keccak256(
            abi.encode(PARACHUTE_CANCEL_TYPEHASH, block.chainid, address(this), revealHash, newCommitment, nonce, deadline)
        );
    }

    /// @notice Normal classical hot-key spend (0x01 ecrecover) while unfrozen.
    /// @param asset address(0) for native XDC, or address(token) for W45USD.
    function classicalSpend(
        address asset,
        address payable to,
        uint256 amount,
        uint256 nonce,
        uint64 deadline,
        uint8 v,
        bytes32 r,
        bytes32 s
    ) external {
        if (classicalFrozen) revert VaultFrozen();
        if (to == address(0)) revert ZeroAddress();
        if (amount == 0) revert ZeroAmount();
        if (block.timestamp > deadline) revert DeadlineExpired();
        if (nonce != classicalNonce) revert InvalidNonce();

        bytes32 digest = classicalSpendDigest(asset, to, amount, nonce, deadline);
        address recovered = ecrecover(digest, v, r, s);
        if (recovered == address(0) || recovered != classicalOwner) {
            revert InvalidClassicalSignature();
        }

        classicalNonce = nonce + 1;
        totalClassicalSpends += 1;

        if (asset == address(0)) {
            (bool ok, ) = to.call{value: amount}("");
            if (!ok) revert TransferFailed();
        } else {
            if (!W45USD(asset).transfer(to, amount)) revert TransferFailed();
        }

        emit ClassicalSpendExecuted(asset, to, amount, nonce);
    }

    /// @notice Phase 1: Commit a blinded revealHash and immediately freeze classical spends.
    function commitParachute(bytes32 revealHash) external {
        if (revealHash == bytes32(0)) revert ZeroRevealHash();
        if (registry.parachuteCommitment(address(this)) == bytes32(0)) {
            revert PQParachuteRegistry.NotRegistered();
        }
        if (pendingCommit.revealHash != bytes32(0) && block.timestamp <= pendingCommit.expiresAt) {
            revert CommitAlreadyActive();
        }

        uint64 nowBlock = uint64(block.number);
        uint64 nowTime = uint64(block.timestamp);
        uint64 exp = nowTime + commitWindowSeconds;

        pendingCommit = PendingCommit({
            revealHash: revealHash,
            committer: msg.sender,
            commitBlock: nowBlock,
            commitTime: nowTime,
            expiresAt: exp
        });
        classicalFrozen = true;

        emit ParachuteCommitted(revealHash, msg.sender, nowBlock, nowTime, exp);
    }

    /// @notice Phase 2: Reveal PQ pubkey, commitment salt, destination, and PQ signature after maturity.
    function executeParachute(
        uint8 pqAlg,
        bool useUniversal0101,
        bytes calldata pqPubKey,
        bytes32 commitmentSalt,
        address payable destination,
        bytes32 secretSalt,
        bytes calldata pqSig
    ) external returns (uint256 nativeSwept, uint256 tokenSwept) {
        PendingCommit memory c = pendingCommit;
        if (c.revealHash == bytes32(0)) revert NoActiveCommit();
        if (block.timestamp > c.expiresAt) revert CommitExpired();
        if (
            block.number < uint256(c.commitBlock) + uint256(minCommitDelayBlocks) ||
            block.timestamp < uint256(c.commitTime) + uint256(minCommitDelaySeconds)
        ) {
            revert CommitNotMature();
        }
        if (destination == address(0)) revert ZeroAddress();

        uint256 nonce = parachuteNonce;
        bytes32 expectedReveal = computeRevealHash(msg.sender, destination, nonce, secretSalt);
        if (msg.sender != c.committer || expectedReveal != c.revealHash) {
            revert CommitHashMismatch();
        }

        bytes32 digest = parachuteDigest(destination, nonce, c.revealHash);
        registry.verifyParachuteProof(
            address(this),
            pqAlg,
            useUniversal0101,
            pqPubKey,
            commitmentSalt,
            digest,
            pqSig
        );

        nativeSwept = address(this).balance;
        tokenSwept = token.balanceOf(address(this));
        if (nativeSwept == 0 && tokenSwept == 0) revert NothingToSweep();

        delete pendingCommit;
        parachuteNonce = nonce + 1;
        totalParachuteSweeps += 1;
        evacuated = true;
        classicalFrozen = true;

        if (tokenSwept > 0) {
            if (!token.transfer(destination, tokenSwept)) revert TransferFailed();
        }
        if (nativeSwept > 0) {
            (bool ok, ) = destination.call{value: nativeSwept}("");
            if (!ok) revert TransferFailed();
        }

        emit ParachuteExecuted(destination, pqAlg, useUniversal0101, nativeSwept, tokenSwept, nonce);
    }

    /// @notice Guardian ML-DSA-87 (0x0026) cancels a grief/false-alarm commit and unfreezes classical spends.
    function cancelParachuteByGuardian(
        uint256 nonce,
        uint64 deadline,
        bytes32 newCommitment,
        bytes calldata guardianPk,
        bytes calldata guardianSig
    ) external {
        PendingCommit memory c = pendingCommit;
        if (c.revealHash == bytes32(0)) revert NoActiveCommit();
        if (block.timestamp > deadline) revert DeadlineExpired();
        if (nonce != cancelNonce) revert InvalidNonce();

        bytes32 digest = cancelDigest(c.revealHash, newCommitment, nonce, deadline);
        registry.verifyGuardianProof(address(this), digest, guardianPk, guardianSig);

        delete pendingCommit;
        cancelNonce = nonce + 1;
        totalCancels += 1;
        classicalFrozen = false;

        if (newCommitment != bytes32(0)) {
            registry.rotateParachuteFromVault(newCommitment);
        }

        emit ParachuteCancelled(c.revealHash, true, newCommitment, nonce);
    }

    /// @notice Owner PQ proof cancels a grief/false-alarm commit and optionally rotates the dormant commitment.
    function cancelParachuteByOwnerPQ(
        uint8 pqAlg,
        bool useUniversal0101,
        uint256 nonce,
        uint64 deadline,
        bytes32 newCommitment,
        bytes calldata pqPubKey,
        bytes32 commitmentSalt,
        bytes calldata pqSig
    ) external {
        PendingCommit memory c = pendingCommit;
        if (c.revealHash == bytes32(0)) revert NoActiveCommit();
        if (block.timestamp > deadline) revert DeadlineExpired();
        if (nonce != cancelNonce) revert InvalidNonce();

        bytes32 digest = cancelDigest(c.revealHash, newCommitment, nonce, deadline);
        registry.verifyParachuteProof(
            address(this),
            pqAlg,
            useUniversal0101,
            pqPubKey,
            commitmentSalt,
            digest,
            pqSig
        );

        delete pendingCommit;
        cancelNonce = nonce + 1;
        totalCancels += 1;
        classicalFrozen = false;

        if (newCommitment != bytes32(0)) {
            registry.rotateParachuteFromVault(newCommitment);
        }

        emit ParachuteCancelled(c.revealHash, false, newCommitment, nonce);
    }
}
