// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {PQFrozenGateToken} from "./PQFrozenGateToken.sol";

/// @title PQAtomicGroupExecutor — Heterogeneous multi-scheme atomic PQ batch execution on xOne 5051
/// @notice Executes exactly six PQFrozenGateToken gated-transfer legs in one transaction:
///         Leg 0 classical ECDSA (0x01) · Leg 1 ML-DSA-44 (0x0114) · Leg 2 ML-DSA-65 (0x0113) ·
///         Leg 3 ML-DSA-87 (0x0026) · Leg 4 SLH-DSA-SHA2-128s (0x0115) · Leg 5 universal 0x0101 PQ_VERIFY.
/// @dev Strict all-or-nothing: any leg with a tampered signature, wrong layout, expired deadline, replayed nonce,
///      or wrong scheme reverts the whole group, so no balance or nonce changes.
contract PQAtomicGroupExecutor {
    uint256 public constant LEG_COUNT = 6;

    uint8 public constant KIND_ECDSA = 0;
    uint8 public constant KIND_MLDSA44 = 1;
    uint8 public constant KIND_MLDSA65 = 2;
    uint8 public constant KIND_MLDSA87 = 3;
    uint8 public constant KIND_SLHDSA128S = 4;
    uint8 public constant KIND_UNIVERSAL = 5;

    /// @dev schemeMask bit layout: bit0 ECDSA · bit1 ML-DSA-44 · bit2 ML-DSA-65 · bit3 ML-DSA-87 · bit4 SLH-DSA-128s · bit5 universal route.
    uint256 public constant FULL_SCHEME_MASK = 0x3f;

    struct Leg {
        uint8 kind; // must equal the leg index (0..5)
        uint8 scheme; // PQ scheme of the sender's gate (0 for classical leg; 1..4 for universal leg)
        address from;
        address to;
        uint256 amount;
        uint256 nonce;
        uint64 deadline;
        bytes pqPubKey; // empty for classical leg
        bytes sig; // PQ signature (ECDSA signature for classical leg)
    }

    PQFrozenGateToken public immutable token;
    uint256 public groupsExecuted;
    uint256 public legsExecuted;
    uint256 public cumulativeSignatureBytes;

    error InvalidLegCount(uint256 got);
    error WrongLegKind(uint256 leg, uint8 expected, uint8 got);
    error LegSchemeMismatch(uint256 leg, uint8 expected, uint8 got);

    event AtomicGroupExecuted(
        address indexed submitter,
        uint256 indexed groupId,
        uint256 legCount,
        uint256 schemeMask,
        uint256 totalSignatureBytes,
        uint256 totalAmount,
        uint256[6] legSignatureBytes
    );

    constructor(PQFrozenGateToken token_) {
        token = token_;
    }

    /// @notice Execute the 6-leg heterogeneous group atomically.
    function executeGroup(Leg[] calldata legs) external returns (uint256 groupId) {
        if (legs.length != LEG_COUNT) revert InvalidLegCount(legs.length);

        uint256 schemeMask;
        uint256 totalSigBytes;
        uint256 totalAmount;
        uint256[6] memory legSigBytes;

        for (uint256 i = 0; i < LEG_COUNT; i++) {
            Leg calldata l = legs[i];
            if (l.kind != uint8(i)) revert WrongLegKind(i, uint8(i), l.kind);

            if (i == KIND_ECDSA) {
                if (l.scheme != 0) revert LegSchemeMismatch(i, 0, l.scheme);
                token.gatedEcdsaTransfer(l.from, l.to, l.amount, l.nonce, l.deadline, l.sig);
                schemeMask |= 1 << 0;
                legSigBytes[i] = l.sig.length;
            } else if (i == KIND_UNIVERSAL) {
                if (l.scheme < 1 || l.scheme > 4) revert LegSchemeMismatch(i, 0, l.scheme);
                _requireGateScheme(i, l.from, l.scheme);
                token.gatedTransfer(l.from, l.to, l.amount, l.nonce, l.deadline, 1, l.pqPubKey, l.sig);
                schemeMask |= (1 << (l.scheme)) | (1 << 5);
                legSigBytes[i] = l.sig.length;
            } else {
                // Legs 1..4 map directly onto scheme ids 1..4 and direct NIST precompiles.
                if (l.scheme != uint8(i)) revert LegSchemeMismatch(i, uint8(i), l.scheme);
                _requireGateScheme(i, l.from, uint8(i));
                token.gatedTransfer(l.from, l.to, l.amount, l.nonce, l.deadline, 0, l.pqPubKey, l.sig);
                schemeMask |= 1 << i;
                legSigBytes[i] = l.sig.length;
            }
            totalSigBytes += legSigBytes[i];
            totalAmount += l.amount;
        }

        groupId = ++groupsExecuted;
        legsExecuted += LEG_COUNT;
        cumulativeSignatureBytes += totalSigBytes;
        emit AtomicGroupExecuted(msg.sender, groupId, LEG_COUNT, schemeMask, totalSigBytes, totalAmount, legSigBytes);
    }

    function _requireGateScheme(uint256 leg, address from, uint8 expected) private view {
        (, uint8 scheme,,,,) = token.gateOf(from);
        if (scheme != expected) revert LegSchemeMismatch(leg, expected, scheme);
    }
}
