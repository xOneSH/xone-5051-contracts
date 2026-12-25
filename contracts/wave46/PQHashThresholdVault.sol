// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import "./W46USD.sol";
import "./PQWalletPortabilityRegistry.sol";

/// @title PQHashThresholdVault — Portable PQ treasury, 2-of-3 SLH-DSA-128s threshold & ERC-1271 continuity on xOne 5051
/// @notice Routine tier (<= routineLimit): 1-of-1 active portable lattice key read live from PQWalletPortabilityRegistry.
///         High-value tier (> routineLimit) and routine-limit updates: 2-of-3 hash-based SLH-DSA-SHA2-128s guardians.
///         Only 32-byte guardian key hashes are stored.
contract PQHashThresholdVault {
    struct GuardianSig {
        uint8 idx;
        bytes pk;
        bytes sig;
    }

    bytes32 public constant ROUTINE_TYPEHASH = keccak256(
        "Wave46RoutineTransfer(address vault,address asset,address to,uint256 amount,uint256 nonce,uint64 deadline)"
    );
    bytes32 public constant THRESHOLD_TYPEHASH = keccak256(
        "Wave46ThresholdTransfer(address vault,address asset,address to,uint256 amount,uint256 nonce,uint64 deadline)"
    );
    bytes32 public constant LIMIT_TYPEHASH =
        keccak256("Wave46UpdateRoutineLimit(address vault,uint256 newLimit,uint256 nonce,uint64 deadline)");
    bytes32 public constant ERC1271_TYPEHASH = keccak256("Wave46ERC1271(address vault,bytes32 hash)");

    bytes4 public constant ERC1271_MAGIC = 0x1626ba7e;
    bytes4 public constant ERC1271_INVALID = 0xffffffff;

    uint8 public constant ACTION_ROUTINE = 1;
    uint8 public constant ACTION_THRESHOLD = 2;
    uint8 public constant ACTION_LIMIT = 3;

    PQWalletPortabilityRegistry public immutable registry;
    W46USD public immutable token;
    uint256 public immutable maxSigBudget;

    bytes32[3] private _guardianKeyHash;
    uint256 public routineLimit;
    uint256 public execNonce;
    uint256 public totalRoutineTransfers;
    uint256 public totalThresholdTransfers;
    uint256 public totalLimitUpdates;
    mapping(uint8 => uint256) public sigUsed;

    error ZeroAddress();
    error ZeroAmount();
    error ZeroLimit();
    error InvalidGuardianIndex();
    error DuplicateGuardianKey();
    error InvalidAsset();
    error InvalidNonce();
    error DeadlineExpired();
    error RoutineLimitExceeded();
    error WrongScheme();
    error WrongKeyHash();
    error InvalidPQSignature();
    error InsufficientThreshold();
    error DuplicateSigner();
    error SigBudgetExceeded();
    error TransferFailed();

    event VaultRegistered(bytes32 indexed keyHash, uint8 indexed scheme, uint256 routineLimit, uint256 maxSigBudget);
    event RoutineTransferExecuted(
        address indexed asset,
        address indexed to,
        uint256 amount,
        uint8 indexed scheme,
        bytes32 activeKeyHash,
        uint256 nonce
    );
    event ThresholdTransferExecuted(
        address indexed asset,
        address indexed to,
        uint256 amount,
        uint8 idx0,
        uint8 idx1,
        uint256 nonce
    );
    event RoutineLimitUpdated(uint256 oldLimit, uint256 newLimit, uint8 idx0, uint8 idx1, uint256 nonce);

    constructor(
        address _registry,
        address _token,
        uint8 initialScheme,
        bytes32 initialKeyHash,
        bytes32 initialProfileHash,
        bytes32[3] memory guardianHashes,
        uint256 _routineLimit,
        uint256 _maxSigBudget
    ) {
        if (_registry == address(0) || _token == address(0)) revert ZeroAddress();
        if (_routineLimit == 0) revert ZeroLimit();
        if (_maxSigBudget == 0) revert ZeroLimit();
        for (uint256 i = 0; i < 3; i++) {
            if (guardianHashes[i] == bytes32(0)) revert ZeroAddress();
            for (uint256 j = 0; j < i; j++) {
                if (guardianHashes[j] == guardianHashes[i]) revert DuplicateGuardianKey();
            }
            _guardianKeyHash[i] = guardianHashes[i];
        }
        registry = PQWalletPortabilityRegistry(_registry);
        token = W46USD(_token);
        routineLimit = _routineLimit;
        maxSigBudget = _maxSigBudget;

        // The vault registers itself: msg.sender at the registry is address(this).
        PQWalletPortabilityRegistry(_registry).registerAccount(initialScheme, initialKeyHash, initialProfileHash);
        emit VaultRegistered(initialKeyHash, initialScheme, _routineLimit, _maxSigBudget);
    }

    receive() external payable {}

    // ---------------------------------------------------------------- views

    function guardianKeyHash(uint8 idx) external view returns (bytes32) {
        if (idx >= 3) revert InvalidGuardianIndex();
        return _guardianKeyHash[idx];
    }

    function sigRemaining(uint8 idx) external view returns (uint256) {
        if (idx >= 3) revert InvalidGuardianIndex();
        uint256 used = sigUsed[idx];
        return used >= maxSigBudget ? 0 : maxSigBudget - used;
    }

    function routineDigest(
        address asset,
        address to,
        uint256 amount,
        uint256 nonce,
        uint64 deadline
    ) public view returns (bytes32) {
        return keccak256(
            abi.encode(ROUTINE_TYPEHASH, block.chainid, address(this), asset, to, amount, nonce, deadline)
        );
    }

    function thresholdDigest(
        address asset,
        address to,
        uint256 amount,
        uint256 nonce,
        uint64 deadline
    ) public view returns (bytes32) {
        return keccak256(
            abi.encode(THRESHOLD_TYPEHASH, block.chainid, address(this), asset, to, amount, nonce, deadline)
        );
    }

    function limitDigest(uint256 newLimit, uint256 nonce, uint64 deadline) public view returns (bytes32) {
        return keccak256(abi.encode(LIMIT_TYPEHASH, block.chainid, address(this), newLimit, nonce, deadline));
    }

    /// @notice Domain-separated digest that the active portable key signs for ERC-1271 checks.
    function erc1271Digest(bytes32 hash) public view returns (bytes32) {
        return keccak256(abi.encode(ERC1271_TYPEHASH, block.chainid, address(this), hash));
    }

    // ---------------------------------------------------------------- routine tier (1-of-1 portable lattice key)

    /// @param asset address(0) for native XDC, or address(token) for W46USD.
    function routineTransfer(
        address asset,
        address payable to,
        uint256 amount,
        uint256 nonce,
        uint64 deadline,
        bytes calldata pk,
        bytes calldata sig
    ) external {
        if (to == address(0)) revert ZeroAddress();
        if (amount == 0) revert ZeroAmount();
        if (amount > routineLimit) revert RoutineLimitExceeded();
        if (block.timestamp > deadline) revert DeadlineExpired();
        if (nonce != execNonce) revert InvalidNonce();

        (bytes32 keyHash, uint8 scheme, , ) = registry.activePolicy(address(this));
        if (scheme == registry.SCHEME_SLHDSA128S()) revert WrongScheme();

        bytes32 digest = routineDigest(asset, to, amount, nonce, deadline);
        registry.verifyScheme(scheme, keyHash, digest, pk, sig);

        execNonce = nonce + 1;
        totalRoutineTransfers += 1;
        _payout(asset, to, amount);

        emit RoutineTransferExecuted(asset, to, amount, scheme, keyHash, nonce);
    }

    // ---------------------------------------------------------------- high-value tier (2-of-3 SLH-DSA-128s)

    function thresholdTransfer(
        address asset,
        address payable to,
        uint256 amount,
        uint256 nonce,
        uint64 deadline,
        GuardianSig[] calldata sigs
    ) external {
        if (to == address(0)) revert ZeroAddress();
        if (amount == 0) revert ZeroAmount();
        if (block.timestamp > deadline) revert DeadlineExpired();
        if (nonce != execNonce) revert InvalidNonce();

        bytes32 digest = thresholdDigest(asset, to, amount, nonce, deadline);
        (uint8 i0, uint8 i1) = _verifyThreshold(digest, sigs);

        execNonce = nonce + 1;
        totalThresholdTransfers += 1;
        _payout(asset, to, amount);

        emit ThresholdTransferExecuted(asset, to, amount, i0, i1, nonce);
    }

    function updateRoutineLimit(uint256 newLimit, uint256 nonce, uint64 deadline, GuardianSig[] calldata sigs) external {
        if (newLimit == 0) revert ZeroLimit();
        if (block.timestamp > deadline) revert DeadlineExpired();
        if (nonce != execNonce) revert InvalidNonce();

        bytes32 digest = limitDigest(newLimit, nonce, deadline);
        (uint8 i0, uint8 i1) = _verifyThreshold(digest, sigs);

        uint256 old = routineLimit;
        routineLimit = newLimit;
        execNonce = nonce + 1;
        totalLimitUpdates += 1;

        emit RoutineLimitUpdated(old, newLimit, i0, i1, nonce);
    }

    function _verifyThreshold(bytes32 digest, GuardianSig[] calldata sigs) internal returns (uint8, uint8) {
        if (sigs.length < 2) revert InsufficientThreshold();
        if (sigs.length > 3) revert InsufficientThreshold();
        bool[3] memory seen;
        for (uint256 k = 0; k < sigs.length; k++) {
            uint8 idx = sigs[k].idx;
            if (idx >= 3) revert InvalidGuardianIndex();
            if (seen[idx]) revert DuplicateSigner();
            seen[idx] = true;
            if (sigUsed[idx] >= maxSigBudget) revert SigBudgetExceeded();
            // SLH-DSA-SHA2-128s via 0x0115; reverts WrongKeyHash / InvalidPQSignature / length errors.
            registry.verifyScheme(4, _guardianKeyHash[idx], digest, sigs[k].pk, sigs[k].sig);
            sigUsed[idx] += 1;
        }
        return (sigs[0].idx, sigs[1].idx);
    }

    function _payout(address asset, address payable to, uint256 amount) internal {
        if (asset == address(0)) {
            (bool ok, ) = to.call{value: amount}("");
            if (!ok) revert TransferFailed();
        } else if (asset == address(token)) {
            if (!token.transfer(to, amount)) revert TransferFailed();
        } else {
            revert InvalidAsset();
        }
    }

    // ---------------------------------------------------------------- ERC-1271

    /// @notice ERC-1271 check bound to the CURRENT portable key in the registry, so it keeps working
    ///         across wallet-app handoffs (e.g. ML-DSA-65 -> ML-DSA-44) with no vault address change.
    /// @param signature abi.encode(bytes pk, bytes sig)
    function isValidSignature(bytes32 hash, bytes calldata signature) external view returns (bytes4) {
        (bytes32 keyHash, uint8 scheme, , ) = registry.activePolicy(address(this));
        if (keyHash == bytes32(0) || signature.length < 64) return ERC1271_INVALID;
        (bytes memory pk, bytes memory sig) = abi.decode(signature, (bytes, bytes));
        if (scheme < 1 || scheme > 4) return ERC1271_INVALID;
        if (pk.length != registry.pkLength(scheme) || sig.length != registry.sigLength(scheme)) return ERC1271_INVALID;
        if (keccak256(pk) != keyHash) return ERC1271_INVALID;
        try registry.verifyScheme(scheme, keyHash, erc1271Digest(hash), pk, sig) {
            return ERC1271_MAGIC;
        } catch {
            return ERC1271_INVALID;
        }
    }
}
