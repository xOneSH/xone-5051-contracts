// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

/// @title PQWalletPortabilityRegistry — Portable PQ keyring registry with 2-step atomic wallet-app handoff on xOne 5051
/// @notice Stores ONLY 32-byte key hashes (keccak256(pubKey)), scheme id, profile hash and nonce per account.
///         Raw PQ public key bytes are never written to storage.
/// @dev Scheme ids: 1 = ML-DSA-44 (0x0114), 2 = ML-DSA-65 (0x0113), 3 = ML-DSA-87 (0x0026), 4 = SLH-DSA-SHA2-128s (0x0115).
contract PQWalletPortabilityRegistry {
    address public constant PC_MLDSA44 = address(0x0114);
    address public constant PC_MLDSA65 = address(0x0113);
    address public constant PC_MLDSA87 = address(0x0026);
    address public constant PC_SLHDSA128S = address(0x0115);

    uint8 public constant SCHEME_MLDSA44 = 1;
    uint8 public constant SCHEME_MLDSA65 = 2;
    uint8 public constant SCHEME_MLDSA87 = 3;
    uint8 public constant SCHEME_SLHDSA128S = 4;

    bytes32 public constant PROPOSE_TYPEHASH = keccak256(
        "Wave46ProposeHandoff(address account,uint8 newAlg,bytes32 newPkHash,bytes32 newProfileHash,uint64 expiry,uint256 nonce)"
    );
    bytes32 public constant ACCEPT_TYPEHASH =
        keccak256("Wave46AcceptHandoff(address account,bytes32 newPkHash,uint8 newAlg,uint256 nonce)");
    bytes32 public constant CANCEL_TYPEHASH = keccak256("Wave46CancelHandoff(address account,bytes32 pendingPkHash,uint256 nonce)");

    struct Policy {
        bytes32 keyHash;
        bytes32 profileHash;
        uint8 scheme;
        uint64 registeredAt;
        uint256 nonce;
        uint32 handoffCount;
    }

    struct PendingHandoff {
        bytes32 newPkHash;
        bytes32 newProfileHash;
        uint8 newAlg;
        uint64 proposedAt;
        uint64 expiry;
        bool active;
    }

    mapping(address => Policy) private _policy;
    mapping(address => PendingHandoff) private _pending;

    error ZeroAddress();
    error ZeroKeyHash();
    error AlreadyRegistered();
    error NotRegistered();
    error InvalidScheme();
    error InvalidPubKeyLength();
    error InvalidSignatureLength();
    error WrongKeyHash();
    error InvalidPQSignature();
    error HandoffExpiryInvalid();
    error HandoffAlreadyPending();
    error NoPendingHandoff();
    error HandoffExpired();
    error NewKeyHashMismatch();

    event AccountRegistered(address indexed account, uint8 indexed scheme, bytes32 indexed keyHash, bytes32 profileHash);
    event HandoffProposed(
        address indexed account,
        uint8 indexed newAlg,
        bytes32 indexed newPkHash,
        bytes32 newProfileHash,
        uint64 expiry,
        uint256 nonce
    );
    event HandoffAccepted(
        address indexed account,
        uint8 indexed oldAlg,
        uint8 indexed newAlg,
        bytes32 oldKeyHash,
        bytes32 newKeyHash,
        uint256 nonce
    );
    event HandoffCancelled(address indexed account, bytes32 indexed pendingPkHash, uint256 nonce);

    // ---------------------------------------------------------------- registration

    /// @notice Registers msg.sender as a portable PQ account. Only 32-byte hashes are stored.
    function registerAccount(uint8 scheme, bytes32 keyHash, bytes32 profileHash) external {
        if (scheme < SCHEME_MLDSA44 || scheme > SCHEME_SLHDSA128S) revert InvalidScheme();
        if (keyHash == bytes32(0)) revert ZeroKeyHash();
        Policy storage p = _policy[msg.sender];
        if (p.keyHash != bytes32(0)) revert AlreadyRegistered();
        p.keyHash = keyHash;
        p.profileHash = profileHash;
        p.scheme = scheme;
        p.registeredAt = uint64(block.timestamp);
        emit AccountRegistered(msg.sender, scheme, keyHash, profileHash);
    }

    // ---------------------------------------------------------------- views

    /// @notice Current active key hash, scheme, profile hash and nonce for downstream accounts and dApps.
    function activePolicy(address account)
        external
        view
        returns (bytes32 keyHash, uint8 scheme, bytes32 profileHash, uint256 nonce)
    {
        Policy storage p = _policy[account];
        return (p.keyHash, p.scheme, p.profileHash, p.nonce);
    }

    function pendingHandoff(address account)
        external
        view
        returns (bytes32 newPkHash, uint8 newAlg, bytes32 newProfileHash, uint64 expiry, bool active)
    {
        PendingHandoff storage h = _pending[account];
        return (h.newPkHash, h.newAlg, h.newProfileHash, h.expiry, h.active);
    }

    function handoffCount(address account) external view returns (uint32) {
        return _policy[account].handoffCount;
    }

    function proposeDigest(
        address account,
        uint8 newAlg,
        bytes32 newPkHash,
        bytes32 newProfileHash,
        uint64 expiry,
        uint256 nonce
    ) public view returns (bytes32) {
        return keccak256(
            abi.encode(PROPOSE_TYPEHASH, block.chainid, address(this), account, newAlg, newPkHash, newProfileHash, expiry, nonce)
        );
    }

    function acceptDigest(address account, bytes32 newPkHash, uint8 newAlg, uint256 nonce) public view returns (bytes32) {
        return keccak256(abi.encode(ACCEPT_TYPEHASH, block.chainid, address(this), account, newPkHash, newAlg, nonce));
    }

    function cancelDigest(address account, bytes32 pendingPkHash, uint256 nonce) public view returns (bytes32) {
        return keccak256(abi.encode(CANCEL_TYPEHASH, block.chainid, address(this), account, pendingPkHash, nonce));
    }

    // ---------------------------------------------------------------- 2-step handoff

    /// @notice Step 1: the CURRENT active key authorizes a handoff to a new scheme/key hash.
    function proposeHandoff(
        address account,
        uint8 newAlg,
        bytes32 newPkHash,
        bytes32 newProfileHash,
        uint64 expiry,
        bytes calldata currentPk,
        bytes calldata currentSig
    ) external {
        Policy storage p = _policy[account];
        if (p.keyHash == bytes32(0)) revert NotRegistered();
        if (newAlg < SCHEME_MLDSA44 || newAlg > SCHEME_SLHDSA128S) revert InvalidScheme();
        if (newPkHash == bytes32(0)) revert ZeroKeyHash();
        if (expiry <= block.timestamp) revert HandoffExpiryInvalid();
        PendingHandoff storage h = _pending[account];
        if (h.active && block.timestamp <= h.expiry) revert HandoffAlreadyPending();

        uint256 nonce = p.nonce;
        bytes32 digest = proposeDigest(account, newAlg, newPkHash, newProfileHash, expiry, nonce);
        verifyScheme(p.scheme, p.keyHash, digest, currentPk, currentSig);

        p.nonce = nonce + 1;
        _pending[account] = PendingHandoff({
            newPkHash: newPkHash,
            newProfileHash: newProfileHash,
            newAlg: newAlg,
            proposedAt: uint64(block.timestamp),
            expiry: expiry,
            active: true
        });
        emit HandoffProposed(account, newAlg, newPkHash, newProfileHash, expiry, nonce);
    }

    /// @notice Step 2: the INCOMING wallet proves live signing capability with newPk before the rotation commits.
    function acceptHandoff(address account, bytes calldata newPk, bytes calldata newSig) external {
        Policy storage p = _policy[account];
        if (p.keyHash == bytes32(0)) revert NotRegistered();
        PendingHandoff storage h = _pending[account];
        if (!h.active) revert NoPendingHandoff();
        if (block.timestamp > h.expiry) revert HandoffExpired();

        bytes32 newHash = keccak256(newPk);
        if (newHash != h.newPkHash) revert NewKeyHashMismatch();

        uint256 nonce = p.nonce;
        uint8 newAlg = h.newAlg;
        bytes32 digest = acceptDigest(account, newHash, newAlg, nonce);
        verifyScheme(newAlg, newHash, digest, newPk, newSig);

        bytes32 oldHash = p.keyHash;
        uint8 oldAlg = p.scheme;
        p.keyHash = newHash;
        p.scheme = newAlg;
        p.profileHash = h.newProfileHash;
        p.handoffCount += 1;
        p.nonce = nonce + 1;
        delete _pending[account];

        emit HandoffAccepted(account, oldAlg, newAlg, oldHash, newHash, nonce);
    }

    /// @notice Aborts a pending handoff; authorized by the CURRENT active key.
    function cancelHandoff(address account, bytes calldata currentPk, bytes calldata currentSig) external {
        Policy storage p = _policy[account];
        if (p.keyHash == bytes32(0)) revert NotRegistered();
        PendingHandoff storage h = _pending[account];
        if (!h.active) revert NoPendingHandoff();

        uint256 nonce = p.nonce;
        bytes32 pendingHash = h.newPkHash;
        bytes32 digest = cancelDigest(account, pendingHash, nonce);
        verifyScheme(p.scheme, p.keyHash, digest, currentPk, currentSig);

        p.nonce = nonce + 1;
        delete _pending[account];
        emit HandoffCancelled(account, pendingHash, nonce);
    }

    // ---------------------------------------------------------------- verification

    function pkLength(uint8 scheme) public pure returns (uint256) {
        if (scheme == SCHEME_MLDSA44) return 1312;
        if (scheme == SCHEME_MLDSA65) return 1952;
        if (scheme == SCHEME_MLDSA87) return 2592;
        if (scheme == SCHEME_SLHDSA128S) return 32;
        revert InvalidScheme();
    }

    function sigLength(uint8 scheme) public pure returns (uint256) {
        if (scheme == SCHEME_MLDSA44) return 2420;
        if (scheme == SCHEME_MLDSA65) return 3309;
        if (scheme == SCHEME_MLDSA87) return 4627;
        if (scheme == SCHEME_SLHDSA128S) return 7856;
        revert InvalidScheme();
    }

    /// @notice Checks keccak256(pk) == expectedHash, exact lengths, and verifies via the scheme's direct precompile.
    function verifyScheme(
        uint8 scheme,
        bytes32 expectedHash,
        bytes32 digest,
        bytes calldata pk,
        bytes calldata sig
    ) public view {
        if (scheme < SCHEME_MLDSA44 || scheme > SCHEME_SLHDSA128S) revert InvalidScheme();
        if (pk.length != pkLength(scheme)) revert InvalidPubKeyLength();
        if (sig.length != sigLength(scheme)) revert InvalidSignatureLength();
        if (keccak256(pk) != expectedHash) revert WrongKeyHash();

        bool ok;
        if (scheme == SCHEME_MLDSA44) {
            // 0x0114: pk || msg || sig
            ok = _staticVerify(PC_MLDSA44, abi.encodePacked(pk, digest, sig));
        } else if (scheme == SCHEME_MLDSA65) {
            // 0x0113: pk || sig || msg
            ok = _staticVerify(PC_MLDSA65, abi.encodePacked(pk, sig, digest));
        } else if (scheme == SCHEME_MLDSA87) {
            // 0x0026: msg || sig || pk
            ok = _staticVerify(PC_MLDSA87, abi.encodePacked(digest, sig, pk));
        } else {
            // 0x0115: pk || sig || msg
            ok = _staticVerify(PC_SLHDSA128S, abi.encodePacked(pk, sig, digest));
        }
        if (!ok) revert InvalidPQSignature();
    }

    function _staticVerify(address precompile, bytes memory payload) internal view returns (bool) {
        (bool ok, bytes memory ret) = precompile.staticcall(payload);
        if (!ok || ret.length < 32) return false;
        return abi.decode(ret, (uint256)) == 1;
    }
}
