// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

/// @title PQFrozenGateToken (W47GATE) — Default-frozen ERC-20 with post-quantum gated transfers on xOne 5051
/// @notice Every holder is frozen by default: standard `transfer` and `transferFrom` always revert with
///         `AccountFrozen(address)`, so a leaked classical key or a stolen ERC-20 allowance cannot drain a balance.
///         Tokens move only through `gatedTransfer` / `gatedHybridTransfer`, which verify a domain-separated
///         post-quantum (or hybrid ECDSA + PQ) signature, open the gate for exactly one internal transfer, and close it.
/// @dev Only 32-byte key hashes (keccak256(pubKey)) and scheme ids are stored; raw multi-KB PQ public keys never touch storage.
///      Scheme ids: 0 = classical ECDSA co-signer only (gatedEcdsaTransfer), 1 = ML-DSA-44 (0x0114), 2 = ML-DSA-65 (0x0113), 3 = ML-DSA-87 (0x0026), 4 = SLH-DSA-SHA2-128s (0x0115).
///      Route ids:  0 = direct NIST precompile for the scheme, 1 = universal 0x0101 PQ_VERIFY.
contract PQFrozenGateToken {
    string public constant name = "Wave47 Frozen Gate Token";
    string public constant symbol = "W47GATE";
    uint8 public constant decimals = 6;

    address public constant PC_ECRECOVER = address(0x01);
    address public constant PC_MLDSA44 = address(0x0114);
    address public constant PC_MLDSA65 = address(0x0113);
    address public constant PC_MLDSA87 = address(0x0026);
    address public constant PC_SLHDSA128S = address(0x0115);
    address public constant PC_PQ_VERIFY = address(0x0101);

    uint8 public constant SCHEME_MLDSA44 = 1;
    uint8 public constant SCHEME_MLDSA65 = 2;
    uint8 public constant SCHEME_MLDSA87 = 3;
    uint8 public constant SCHEME_SLHDSA128S = 4;
    uint8 public constant ROUTE_DIRECT = 0;
    uint8 public constant ROUTE_UNIVERSAL = 1;

    bytes32 public constant TRANSFER_TYPEHASH = keccak256(
        "Wave47GatedTransfer(address from,address to,uint256 amount,uint256 nonce,uint64 deadline)"
    );
    bytes32 public constant HYBRID_TYPEHASH = keccak256(
        "Wave47HybridGatedTransfer(address from,address to,uint256 amount,uint256 nonce,uint64 deadline)"
    );
    bytes32 public constant ROTATE_TYPEHASH = keccak256(
        "Wave47EmergencyRotate(address account,uint8 newScheme,bytes32 newKeyHash,uint256 nonce,uint64 deadline)"
    );

    /// @dev Transient slot holding the single account whose gate is open during a gated transfer (EIP-1153).
    bytes32 private constant GATE_SLOT = keccak256("xone.wave47.PQFrozenGateToken.gate");

    struct Gate {
        bytes32 pqKeyHash; // keccak256(active PQ public key)
        bytes32 emergencyKeyHash; // keccak256(SLH-DSA-SHA2-128s emergency public key)
        address ecdsaSigner; // classical co-signer for hybrid mode (address(0) = hybrid disabled)
        uint8 scheme; // active PQ scheme id
        bool registered;
        uint256 nonce;
    }

    address public immutable minter;
    uint256 public totalSupply;
    uint256 public totalGatedTransfers;
    uint256 public totalHybridTransfers;
    uint256 public totalEmergencyRotations;

    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;
    mapping(address => Gate) private _gate;

    error OnlyMinter();
    error ZeroAddress();
    error InsufficientBalance();
    error AccountFrozen(address account);
    error ZeroKeyHash();
    error AlreadyRegistered();
    error NotRegistered();
    error InvalidScheme();
    error HybridSchemeNotAllowed();
    error HybridNotEnabled();
    error EcdsaNotEnabled();
    error NotClassicalOnlyGate();
    error InvalidPubKeyLength();
    error InvalidSignatureLength();
    error InvalidRoute();
    error WrongScheme();
    error WrongKeyHash();
    error InvalidPQSignature();
    error InvalidEcdsaSignature();
    error InvalidNonce();
    error DeadlineExpired();
    error SameKey();

    event Transfer(address indexed from, address indexed to, uint256 amount);
    event Approval(address indexed owner, address indexed spender, uint256 amount);
    event GateRegistered(
        address indexed account, uint8 indexed scheme, bytes32 indexed pqKeyHash, bytes32 emergencyKeyHash, address ecdsaSigner
    );
    event HybridEnabled(address indexed account, address indexed ecdsaSigner);
    event GatedTransfer(
        address indexed from,
        address indexed to,
        uint256 amount,
        uint8 indexed scheme,
        uint8 route,
        bool hybrid,
        uint256 nonce,
        uint256 signatureBytes
    );
    event EmergencyKeyRotated(
        address indexed account, uint8 indexed oldScheme, uint8 indexed newScheme, bytes32 oldKeyHash, bytes32 newKeyHash, uint256 nonce
    );

    constructor() {
        minter = address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90);
    }

    // ------------------------------------------------------------------ ERC-20 surface (frozen by default)

    function mint(address to, uint256 amount) external {
        if (msg.sender != minter) revert OnlyMinter();
        if (to == address(0)) revert ZeroAddress();
        totalSupply += amount;
        balanceOf[to] += amount;
        emit Transfer(address(0), to, amount);
    }

    /// @notice Approvals remain possible, but a spender can never use transferFrom while the holder is frozen.
    function approve(address spender, uint256 amount) external returns (bool) {
        allowance[msg.sender][spender] = amount;
        emit Approval(msg.sender, spender, amount);
        return true;
    }

    /// @notice Always reverts unless the gate is transiently open for msg.sender inside a gated transfer.
    function transfer(address to, uint256 amount) external returns (bool) {
        if (_gateOpen() != msg.sender) revert AccountFrozen(msg.sender);
        _move(msg.sender, to, amount);
        return true;
    }

    /// @notice Always reverts unless the gate is transiently open for `from` inside a gated transfer.
    function transferFrom(address from, address to, uint256 amount) external returns (bool) {
        if (_gateOpen() != from) revert AccountFrozen(from);
        uint256 allowed = allowance[from][msg.sender];
        if (allowed != type(uint256).max) allowance[from][msg.sender] = allowed - amount;
        _move(from, to, amount);
        return true;
    }

    /// @notice Every account is frozen by default; returns false only inside the atomic gated-transfer window.
    function isFrozen(address account) external view returns (bool) {
        return _gateOpen() != account;
    }

    // ------------------------------------------------------------------ Registration (hash-only)

    /// @notice Register the caller's PQ key hash, scheme and SLH-DSA-128s emergency key hash. Optionally enable hybrid mode.
    function registerGate(uint8 scheme, bytes calldata pqPubKey, bytes calldata emergencyPubKey, address ecdsaSigner) external {
        Gate storage g = _gate[msg.sender];
        if (g.registered) revert AlreadyRegistered();
        _checkScheme(scheme, pqPubKey);
        if (emergencyPubKey.length != 32) revert InvalidPubKeyLength();
        if (ecdsaSigner != address(0) && scheme != SCHEME_MLDSA44 && scheme != SCHEME_MLDSA65) revert HybridSchemeNotAllowed();
        g.pqKeyHash = keccak256(pqPubKey);
        g.emergencyKeyHash = keccak256(emergencyPubKey);
        g.ecdsaSigner = ecdsaSigner;
        g.scheme = scheme;
        g.registered = true;
        emit GateRegistered(msg.sender, scheme, g.pqKeyHash, g.emergencyKeyHash, ecdsaSigner);
    }

    /// @notice Register an ECDSA-only gate (scheme 0) for accounts still transitioning from classical keys.
    ///         Spends go through gatedEcdsaTransfer; the account stays frozen for transfer/transferFrom.
    function registerClassicalGate(address ecdsaSigner, bytes calldata emergencyPubKey) external {
        Gate storage g = _gate[msg.sender];
        if (g.registered) revert AlreadyRegistered();
        if (ecdsaSigner == address(0)) revert ZeroAddress();
        if (emergencyPubKey.length != 32) revert InvalidPubKeyLength();
        g.emergencyKeyHash = keccak256(emergencyPubKey);
        g.ecdsaSigner = ecdsaSigner;
        g.scheme = 0;
        g.registered = true;
        emit GateRegistered(msg.sender, 0, bytes32(0), g.emergencyKeyHash, ecdsaSigner);
    }

    /// @notice Enable (or change) hybrid dual-signature mode: ECDSA + ML-DSA-44/65, "two signatures, one protected action".
    function enableHybrid(address ecdsaSigner) external {
        Gate storage g = _gate[msg.sender];
        if (!g.registered) revert NotRegistered();
        if (ecdsaSigner == address(0)) revert ZeroAddress();
        if (g.scheme != SCHEME_MLDSA44 && g.scheme != SCHEME_MLDSA65) revert HybridSchemeNotAllowed();
        g.ecdsaSigner = ecdsaSigner;
        emit HybridEnabled(msg.sender, ecdsaSigner);
    }

    // ------------------------------------------------------------------ Gated transfers

    /// @notice Classical-transition path: an account whose registered co-signer is ECDSA-only authorizes one transfer
    ///         with a secp256k1 signature (verified by 0x01 ecrecover) over the same domain-separated digest.
    function gatedEcdsaTransfer(
        address from,
        address to,
        uint256 amount,
        uint256 nonce,
        uint64 deadline,
        bytes calldata ecdsaSig
    ) external returns (bool) {
        Gate storage g = _gate[from];
        if (!g.registered) revert NotRegistered();
        if (g.ecdsaSigner == address(0)) revert EcdsaNotEnabled();
        if (g.scheme != 0) revert NotClassicalOnlyGate(); // PQ-registered accounts must use PQ or hybrid paths
        _checkNonceDeadline(g, nonce, deadline);
        bytes32 digest = transferDigest(from, to, amount, nonce, deadline);
        if (_recover(digest, ecdsaSig) != g.ecdsaSigner) revert InvalidEcdsaSignature();

        g.nonce = nonce + 1;
        totalGatedTransfers += 1;
        _gatedMove(from, to, amount);
        emit GatedTransfer(from, to, amount, 0, ROUTE_DIRECT, false, nonce, ecdsaSig.length);
        return true;
    }

    /// @notice PQ-authorized transfer. Verifies the `from` account's registered PQ key over a digest binding
    ///         chainId, address(this), from, to, amount, nonce and deadline; opens the gate for one transfer; re-freezes.
    function gatedTransfer(
        address from,
        address to,
        uint256 amount,
        uint256 nonce,
        uint64 deadline,
        uint8 route,
        bytes calldata pqPubKey,
        bytes calldata pqSig
    ) external returns (bool) {
        Gate storage g = _gate[from];
        if (!g.registered) revert NotRegistered();
        if (g.scheme == 0) revert WrongScheme();
        _checkNonceDeadline(g, nonce, deadline);
        bytes32 digest = transferDigest(from, to, amount, nonce, deadline);
        _verifyPq(g.scheme, g.pqKeyHash, route, digest, pqPubKey, pqSig);

        g.nonce = nonce + 1;
        totalGatedTransfers += 1;
        _gatedMove(from, to, amount);
        emit GatedTransfer(from, to, amount, g.scheme, route, false, nonce, pqSig.length);
        return true;
    }

    /// @notice Hybrid dual-signature transfer: requires a valid ECDSA signature from the registered classical co-signer
    ///         AND a valid ML-DSA-44/65 signature from the registered PQ key over the same domain-separated digest.
    function gatedHybridTransfer(
        address from,
        address to,
        uint256 amount,
        uint256 nonce,
        uint64 deadline,
        bytes calldata pqPubKey,
        bytes calldata pqSig,
        bytes calldata ecdsaSig
    ) external returns (bool) {
        Gate storage g = _gate[from];
        if (!g.registered) revert NotRegistered();
        if (g.ecdsaSigner == address(0)) revert HybridNotEnabled();
        _checkNonceDeadline(g, nonce, deadline);
        bytes32 digest = hybridDigest(from, to, amount, nonce, deadline);
        if (_recover(digest, ecdsaSig) != g.ecdsaSigner) revert InvalidEcdsaSignature();
        _verifyPq(g.scheme, g.pqKeyHash, ROUTE_DIRECT, digest, pqPubKey, pqSig);

        g.nonce = nonce + 1;
        totalGatedTransfers += 1;
        totalHybridTransfers += 1;
        _gatedMove(from, to, amount);
        emit GatedTransfer(from, to, amount, g.scheme, ROUTE_DIRECT, true, nonce, pqSig.length + ecdsaSig.length);
        return true;
    }

    /// @notice Emergency rotation: the hash-based SLH-DSA-SHA2-128s emergency key replaces a lost or compromised lattice key.
    function emergencyRotate(
        address account,
        uint8 newScheme,
        bytes calldata newPqPubKey,
        uint256 nonce,
        uint64 deadline,
        bytes calldata emergencyPubKey,
        bytes calldata emergencySig
    ) external returns (bool) {
        Gate storage g = _gate[account];
        if (!g.registered) revert NotRegistered();
        _checkNonceDeadline(g, nonce, deadline);
        _checkScheme(newScheme, newPqPubKey);
        bytes32 newHash = keccak256(newPqPubKey);
        if (newHash == g.pqKeyHash) revert SameKey();
        bytes32 digest = rotateDigest(account, newScheme, newHash, nonce, deadline);
        _verifyPq(SCHEME_SLHDSA128S, g.emergencyKeyHash, ROUTE_DIRECT, digest, emergencyPubKey, emergencySig);

        bytes32 oldHash = g.pqKeyHash;
        uint8 oldScheme = g.scheme;
        g.pqKeyHash = newHash;
        g.scheme = newScheme;
        if (g.ecdsaSigner != address(0) && newScheme != SCHEME_MLDSA44 && newScheme != SCHEME_MLDSA65) g.ecdsaSigner = address(0);
        g.nonce = nonce + 1;
        totalEmergencyRotations += 1;
        emit EmergencyKeyRotated(account, oldScheme, newScheme, oldHash, newHash, nonce);
        return true;
    }

    // ------------------------------------------------------------------ Views

    function gateOf(address account)
        external
        view
        returns (bytes32 pqKeyHash, uint8 scheme, bytes32 emergencyKeyHash, address ecdsaSigner, uint256 nonce, bool registered)
    {
        Gate storage g = _gate[account];
        return (g.pqKeyHash, g.scheme, g.emergencyKeyHash, g.ecdsaSigner, g.nonce, g.registered);
    }

    function nonces(address account) external view returns (uint256) {
        return _gate[account].nonce;
    }

    function transferDigest(address from, address to, uint256 amount, uint256 nonce, uint64 deadline) public view returns (bytes32) {
        return keccak256(abi.encode(TRANSFER_TYPEHASH, block.chainid, address(this), from, to, amount, nonce, deadline));
    }

    function hybridDigest(address from, address to, uint256 amount, uint256 nonce, uint64 deadline) public view returns (bytes32) {
        return keccak256(abi.encode(HYBRID_TYPEHASH, block.chainid, address(this), from, to, amount, nonce, deadline));
    }

    function rotateDigest(address account, uint8 newScheme, bytes32 newKeyHash, uint256 nonce, uint64 deadline)
        public
        view
        returns (bytes32)
    {
        return keccak256(abi.encode(ROTATE_TYPEHASH, block.chainid, address(this), account, newScheme, newKeyHash, nonce, deadline));
    }

    // ------------------------------------------------------------------ Internals

    function _checkNonceDeadline(Gate storage g, uint256 nonce, uint64 deadline) private view {
        if (block.timestamp > deadline) revert DeadlineExpired();
        if (nonce != g.nonce) revert InvalidNonce();
    }

    function _checkScheme(uint8 scheme, bytes calldata pk) private pure {
        if (scheme < SCHEME_MLDSA44 || scheme > SCHEME_SLHDSA128S) revert InvalidScheme();
        uint256 want = scheme == SCHEME_MLDSA44 ? 1312 : scheme == SCHEME_MLDSA65 ? 1952 : scheme == SCHEME_MLDSA87 ? 2592 : 32;
        if (pk.length != want) revert InvalidPubKeyLength();
    }

    /// @dev Opens the transient gate for `from`, performs the single transfer, and closes the gate before returning.
    function _gatedMove(address from, address to, uint256 amount) private {
        bytes32 slot = GATE_SLOT;
        assembly {
            tstore(slot, from)
        }
        _move(from, to, amount);
        assembly {
            tstore(slot, 0)
        }
    }

    function _gateOpen() private view returns (address a) {
        bytes32 slot = GATE_SLOT;
        assembly {
            a := tload(slot)
        }
    }

    function _move(address from, address to, uint256 amount) private {
        if (to == address(0)) revert ZeroAddress();
        if (balanceOf[from] < amount) revert InsufficientBalance();
        unchecked {
            balanceOf[from] -= amount;
            balanceOf[to] += amount;
        }
        emit Transfer(from, to, amount);
    }

    function _verifyPq(
        uint8 scheme,
        bytes32 expectedHash,
        uint8 route,
        bytes32 digest,
        bytes calldata pk,
        bytes calldata sig
    ) private view {
        if (route > ROUTE_UNIVERSAL) revert InvalidRoute();
        uint256 wantPk;
        uint256 wantSig;
        uint256 algId;
        if (scheme == SCHEME_MLDSA44) {
            (wantPk, wantSig, algId) = (1312, 2420, 8);
        } else if (scheme == SCHEME_MLDSA65) {
            (wantPk, wantSig, algId) = (1952, 3309, 2);
        } else if (scheme == SCHEME_MLDSA87) {
            (wantPk, wantSig, algId) = (2592, 4627, 3);
        } else if (scheme == SCHEME_SLHDSA128S) {
            (wantPk, wantSig, algId) = (32, 7856, 4);
        } else {
            revert InvalidScheme();
        }
        if (pk.length != wantPk) revert InvalidPubKeyLength();
        if (sig.length != wantSig) revert InvalidSignatureLength();
        if (keccak256(pk) != expectedHash) revert WrongKeyHash();

        bool ok;
        if (route == ROUTE_UNIVERSAL) {
            // 0x0101 PQ_VERIFY: abi.encode(uint256 algId, bytes pk, bytes msg, bytes sig)
            ok = _staticVerify(PC_PQ_VERIFY, abi.encode(algId, pk, abi.encodePacked(digest), sig));
        } else if (scheme == SCHEME_MLDSA44) {
            ok = _staticVerify(PC_MLDSA44, abi.encodePacked(pk, digest, sig)); // pk || msg || sig
        } else if (scheme == SCHEME_MLDSA65) {
            ok = _staticVerify(PC_MLDSA65, abi.encodePacked(pk, sig, digest)); // pk || sig || msg
        } else if (scheme == SCHEME_MLDSA87) {
            ok = _staticVerify(PC_MLDSA87, abi.encodePacked(digest, sig, pk)); // msg || sig || pk
        } else {
            ok = _staticVerify(PC_SLHDSA128S, abi.encodePacked(pk, sig, digest)); // pk || sig || msg
        }
        if (!ok) revert InvalidPQSignature();
    }

    function _staticVerify(address precompile, bytes memory payload) private view returns (bool) {
        (bool ok, bytes memory ret) = precompile.staticcall(payload);
        return ok && ret.length == 32 && abi.decode(ret, (uint256)) == 1;
    }

    function _recover(bytes32 digest, bytes calldata sig) private view returns (address) {
        if (sig.length != 65) revert InvalidSignatureLength();
        bytes32 r;
        bytes32 s;
        uint8 v;
        assembly {
            r := calldataload(sig.offset)
            s := calldataload(add(sig.offset, 32))
            v := byte(0, calldataload(add(sig.offset, 64)))
        }
        if (v < 27) v += 27;
        if (v != 27 && v != 28) return address(0);
        (bool ok, bytes memory ret) = PC_ECRECOVER.staticcall(abi.encodePacked(digest, uint256(v), r, s));
        if (!ok || ret.length != 32) return address(0);
        return address(uint160(uint256(bytes32(ret))));
    }
}
