// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

interface IERC20 {
    function balanceOf(address) external view returns (uint256);
    function transfer(address to, uint256 amount) external returns (bool);
}

interface IPQVerifier {
    function verify(bytes32 digest, bytes calldata pubkey, bytes calldata sig) external view returns (bool);
}

/// @title W24USD — Minimal 6-decimal ERC-20 for Wave 24 live sweep accounting
contract W24USD {
    string public constant name = "Wave 24 Sweep USD";
    string public constant symbol = "W24USD";
    uint8 public constant decimals = 6;

    address public immutable owner;
    uint256 public totalSupply;
    mapping(address => uint256) public balanceOf;

    event Transfer(address indexed from, address indexed to, uint256 value);

    error NotOwner();
    error InsufficientBalance();

    constructor() {
        owner = address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90);
    }

    function mint(address to, uint256 amount) external {
        if (msg.sender != owner) revert NotOwner();
        totalSupply += amount;
        balanceOf[to] += amount;
        emit Transfer(address(0), to, amount);
    }

    function transfer(address to, uint256 value) external returns (bool) {
        if (balanceOf[msg.sender] < value) revert InsufficientBalance();
        unchecked {
            balanceOf[msg.sender] -= value;
            balanceOf[to] += value;
        }
        emit Transfer(msg.sender, to, value);
        return true;
    }
}

/// @title MLDSA65Adapter — IPQVerifier adapter for xOne 5051 precompile 0x0113 (FIPS 204 ML-DSA-65)
contract MLDSA65Adapter is IPQVerifier {
    address internal constant PRECOMPILE = address(0x0113);

    function verify(bytes32 digest, bytes calldata pubkey, bytes calldata sig) external view returns (bool) {
        if (pubkey.length != 1952 || sig.length != 3309) return false;
        (bool ok, bytes memory ret) = PRECOMPILE.staticcall(bytes.concat(pubkey, sig, digest));
        return ok && ret.length == 32 && abi.decode(ret, (uint256)) == 1;
    }
}

/// @title SLHDSA128sAdapter — IPQVerifier adapter for xOne 5051 precompile 0x0115 (FIPS 205 SLH-DSA-SHA2-128s)
contract SLHDSA128sAdapter is IPQVerifier {
    address internal constant PRECOMPILE = address(0x0115);

    function verify(bytes32 digest, bytes calldata pubkey, bytes calldata sig) external view returns (bool) {
        if (pubkey.length != 32 || sig.length != 7856) return false;
        (bool ok, bytes memory ret) = PRECOMPILE.staticcall(bytes.concat(pubkey, sig, digest));
        return ok && ret.length == 32 && abi.decode(ret, (uint256)) == 1;
    }
}

/// @title HybridDualPQAdapter — Atomic AND verifier requiring BOTH ML-DSA-65 (0x0113) AND SLH-DSA-SHA2-128s (0x0115)
contract HybridDualPQAdapter is IPQVerifier {
    address internal constant MLDSA65 = address(0x0113);
    address internal constant SLHDSA128S = address(0x0115);

    /// @dev pubkey layout: mldsaPk (1,952 B) || slhPk (32 B) = 1,984 B.
    ///      sig layout:    mldsaSig (3,309 B) || slhSig (7,856 B) = 11,165 B.
    function verify(bytes32 digest, bytes calldata pubkey, bytes calldata sig) external view returns (bool) {
        if (pubkey.length != 1984 || sig.length != 11165) return false;

        (bool ok1, bytes memory ret1) = MLDSA65.staticcall(bytes.concat(pubkey[:1952], sig[:3309], digest));
        if (!(ok1 && ret1.length == 32 && abi.decode(ret1, (uint256)) == 1)) return false;

        (bool ok2, bytes memory ret2) = SLHDSA128S.staticcall(bytes.concat(pubkey[1952:1984], sig[3309:11165], digest));
        return ok2 && ret2.length == 32 && abi.decode(ret2, (uint256)) == 1;
    }
}

/// @title PQVerifierRegistry — Crypto-agile PQ scheme registry with deprecation and direct-vs-registry gas benchmarks
contract PQVerifierRegistry {
    address internal constant MLDSA65_PRECOMPILE = address(0x0113);

    struct Scheme {
        address adapter;
        bool active;
        bool deprecated;
        bytes32 label;
    }

    address public immutable admin;
    uint256 public benchCount;
    mapping(uint8 => Scheme) public schemes;

    event SchemeRegistered(uint8 indexed schemeId, address indexed adapter, bytes32 label);
    event SchemeDeprecatedEvent(uint8 indexed schemeId, address indexed adapter);
    event BenchMeasured(bool indexed viaRegistry, uint8 indexed schemeId, uint256 verifyGas, uint256 benchCount);

    error NotAdmin();
    error InvalidInput();
    error SchemeAlreadyRegistered();
    error SchemeNotActive();
    error SchemeDeprecated();
    error PQVerificationFailed();

    constructor() {
        admin = address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90);
        benchCount = 1; // keep slot non-zero so direct vs registry benchmark SSTORE is warm & identical
    }

    function registerScheme(uint8 schemeId, address adapter, bytes32 label) external {
        if (msg.sender != admin) revert NotAdmin();
        if (schemeId == 0 || adapter == address(0)) revert InvalidInput();
        if (schemes[schemeId].adapter != address(0)) revert SchemeAlreadyRegistered();
        schemes[schemeId] = Scheme({adapter: adapter, active: true, deprecated: false, label: label});
        emit SchemeRegistered(schemeId, adapter, label);
    }

    function deprecateScheme(uint8 schemeId) external {
        if (msg.sender != admin) revert NotAdmin();
        Scheme storage s = schemes[schemeId];
        if (s.adapter == address(0)) revert SchemeNotActive();
        s.active = false;
        s.deprecated = true;
        emit SchemeDeprecatedEvent(schemeId, s.adapter);
    }

    function isSchemeActive(uint8 schemeId) external view returns (bool) {
        Scheme memory s = schemes[schemeId];
        return s.active && !s.deprecated && s.adapter != address(0);
    }

    function verify(uint8 schemeId, bytes32 digest, bytes calldata pubkey, bytes calldata sig)
        external
        view
        returns (bool)
    {
        return _verifyViaRegistry(schemeId, digest, pubkey, sig);
    }

    function verifyDirectMLDSA(bytes32 digest, bytes calldata pubkey, bytes calldata sig)
        external
        view
        returns (bool)
    {
        return _verifyDirectMLDSA(digest, pubkey, sig);
    }

    /// @notice Metered state-writing benchmark: direct 0x0113 precompile call (matching calldata shape to benchRegistryMLDSA)
    function benchDirectMLDSA(uint8 schemeId, bytes32 digest, bytes calldata pubkey, bytes calldata sig)
        external
        returns (bool ok)
    {
        if (schemeId == 0) revert InvalidInput();
        uint256 g0 = gasleft();
        ok = _verifyDirectMLDSA(digest, pubkey, sig);
        uint256 vGas = g0 - gasleft();
        if (!ok) revert PQVerificationFailed();
        unchecked {
            benchCount += 1;
        }
        emit BenchMeasured(false, schemeId, vGas, benchCount);
    }

    /// @notice Metered state-writing benchmark: registry lookup + IPQVerifier adapter staticcall -> 0x0113
    function benchRegistryMLDSA(uint8 schemeId, bytes32 digest, bytes calldata pubkey, bytes calldata sig)
        external
        returns (bool ok)
    {
        uint256 g0 = gasleft();
        ok = _verifyViaRegistry(schemeId, digest, pubkey, sig);
        uint256 vGas = g0 - gasleft();
        if (!ok) revert PQVerificationFailed();
        unchecked {
            benchCount += 1;
        }
        emit BenchMeasured(true, schemeId, vGas, benchCount);
    }

    function _verifyDirectMLDSA(bytes32 digest, bytes calldata pubkey, bytes calldata sig) internal view returns (bool) {
        if (pubkey.length != 1952 || sig.length != 3309) return false;
        (bool ok, bytes memory ret) = MLDSA65_PRECOMPILE.staticcall(bytes.concat(pubkey, sig, digest));
        return ok && ret.length == 32 && abi.decode(ret, (uint256)) == 1;
    }

    function _verifyViaRegistry(uint8 schemeId, bytes32 digest, bytes calldata pubkey, bytes calldata sig)
        internal
        view
        returns (bool)
    {
        Scheme memory s = schemes[schemeId];
        if (s.deprecated) revert SchemeDeprecated();
        if (!s.active || s.adapter == address(0)) revert SchemeNotActive();
        return IPQVerifier(s.adapter).verify(digest, pubkey, sig);
    }
}

/// @title PQCommitRevealVault — Mempool-safe Commit-Reveal Gasless Emergency Sweep Vault wired to PQVerifierRegistry
contract PQCommitRevealVault {
    PQVerifierRegistry public immutable registry;
    IERC20 public immutable token;

    uint8 public activeSchemeId;
    bytes32 public activePubkeyHash;
    uint256 public immutable minCommitDelay;
    uint256 public immutable maxRelayerFee;
    uint256 public nonce;

    mapping(bytes32 => uint256) public commitBlock;
    mapping(bytes32 => bool) public commitConsumed;

    event SweepCommitted(bytes32 indexed commitHash, address indexed committer, uint256 blockNumber);
    event SweepExecuted(
        bytes32 indexed commitHash,
        uint8 indexed schemeId,
        uint256 indexed nonceUsed,
        address recipient,
        address relayer,
        uint256 tokenAmount,
        uint256 xdcAmount,
        uint256 relayerFee
    );
    event SchemeRotated(uint8 indexed oldSchemeId, uint8 indexed newSchemeId, bytes32 newPubkeyHash, uint256 nonceUsed);

    error InvalidInput();
    error CommitmentAlreadyExists();
    error CommitmentMismatch();
    error CommitmentAlreadyUsed();
    error CommitTooYoung();
    error InvalidNonce();
    error RelayerFeeExceedsCap();
    error PubkeyHashMismatch();
    error SchemeNotActive();
    error PQVerificationFailed();
    error TransferFailed();

    constructor(
        address _registry,
        address _token,
        uint8 _initialSchemeId,
        bytes32 _initialPubkeyHash,
        uint256 _minCommitDelay,
        uint256 _maxRelayerFee
    ) {
        if (_registry == address(0) || _token == address(0) || _initialPubkeyHash == bytes32(0)) {
            revert InvalidInput();
        }
        registry = PQVerifierRegistry(_registry);
        token = IERC20(_token);
        if (!registry.isSchemeActive(_initialSchemeId)) revert SchemeNotActive();
        activeSchemeId = _initialSchemeId;
        activePubkeyHash = _initialPubkeyHash;
        minCommitDelay = _minCommitDelay;
        maxRelayerFee = _maxRelayerFee;
    }

    receive() external payable {}

    function computeCommitHash(
        address recipient,
        uint256 tokenAmount,
        uint256 xdcAmount,
        uint256 relayerFee,
        uint256 expectedNonce,
        bytes32 salt
    ) public view returns (bytes32) {
        return keccak256(
            abi.encode(block.chainid, address(this), recipient, tokenAmount, xdcAmount, relayerFee, expectedNonce, salt)
        );
    }

    function sweepDigest(
        bytes32 commitHash,
        uint8 schemeId,
        uint256 expectedNonce,
        address recipient,
        uint256 tokenAmount,
        uint256 xdcAmount,
        uint256 relayerFee
    ) public view returns (bytes32) {
        return keccak256(
            abi.encode(
                "XONE_W24_SWEEP",
                block.chainid,
                address(this),
                commitHash,
                schemeId,
                expectedNonce,
                recipient,
                tokenAmount,
                xdcAmount,
                relayerFee
            )
        );
    }

    function rotateDigest(uint8 currentSchemeId, uint8 newSchemeId, bytes32 newPubkeyHash, uint256 expectedNonce)
        public
        view
        returns (bytes32)
    {
        return keccak256(
            abi.encode(
                "XONE_W24_ROTATE",
                block.chainid,
                address(this),
                currentSchemeId,
                newSchemeId,
                newPubkeyHash,
                expectedNonce
            )
        );
    }

    function commitSweep(bytes32 commitHash) external {
        if (commitHash == bytes32(0)) revert InvalidInput();
        if (commitBlock[commitHash] != 0) revert CommitmentAlreadyExists();
        commitBlock[commitHash] = block.number;
        emit SweepCommitted(commitHash, msg.sender, block.number);
    }

    function revealAndSweep(
        address recipient,
        uint256 tokenAmount,
        uint256 xdcAmount,
        uint256 relayerFee,
        uint256 expectedNonce,
        bytes32 salt,
        bytes calldata pubkey,
        bytes calldata sig
    ) external {
        if (recipient == address(0)) revert InvalidInput();
        if (relayerFee > maxRelayerFee) revert RelayerFeeExceedsCap();

        bytes32 commitHash = computeCommitHash(recipient, tokenAmount, xdcAmount, relayerFee, expectedNonce, salt);
        uint256 cb = commitBlock[commitHash];
        if (cb == 0) revert CommitmentMismatch();
        if (commitConsumed[commitHash]) revert CommitmentAlreadyUsed();
        if (expectedNonce != nonce) revert InvalidNonce();
        if (block.number < cb + minCommitDelay) revert CommitTooYoung();

        uint8 schemeId = activeSchemeId;
        if (_computePubkeyHash(schemeId, pubkey) != activePubkeyHash) revert PubkeyHashMismatch();

        bytes32 digest = sweepDigest(commitHash, schemeId, expectedNonce, recipient, tokenAmount, xdcAmount, relayerFee);
        if (!registry.verify(schemeId, digest, pubkey, sig)) revert PQVerificationFailed();

        commitConsumed[commitHash] = true;
        unchecked {
            nonce = expectedNonce + 1;
        }

        if (tokenAmount > 0) {
            if (!token.transfer(recipient, tokenAmount)) revert TransferFailed();
        }
        if (relayerFee > 0) {
            if (!token.transfer(msg.sender, relayerFee)) revert TransferFailed();
        }
        if (xdcAmount > 0) {
            (bool sent,) = payable(recipient).call{value: xdcAmount}("");
            if (!sent) revert TransferFailed();
        }

        emit SweepExecuted(commitHash, schemeId, expectedNonce, recipient, msg.sender, tokenAmount, xdcAmount, relayerFee);
    }

    function rotateScheme(
        uint8 newSchemeId,
        bytes32 newPubkeyHash,
        uint256 expectedNonce,
        bytes calldata pubkey,
        bytes calldata sig
    ) external {
        if (newPubkeyHash == bytes32(0)) revert InvalidInput();
        if (expectedNonce != nonce) revert InvalidNonce();
        if (!registry.isSchemeActive(newSchemeId)) revert SchemeNotActive();

        uint8 oldScheme = activeSchemeId;
        if (_computePubkeyHash(oldScheme, pubkey) != activePubkeyHash) revert PubkeyHashMismatch();

        bytes32 digest = rotateDigest(oldScheme, newSchemeId, newPubkeyHash, expectedNonce);
        if (!registry.verify(oldScheme, digest, pubkey, sig)) revert PQVerificationFailed();

        activeSchemeId = newSchemeId;
        activePubkeyHash = newPubkeyHash;
        unchecked {
            nonce = expectedNonce + 1;
        }

        emit SchemeRotated(oldScheme, newSchemeId, newPubkeyHash, expectedNonce);
    }

    function _computePubkeyHash(uint8 schemeId, bytes calldata pubkey) internal pure returns (bytes32) {
        if (schemeId == 3) {
            if (pubkey.length != 1984) revert PubkeyHashMismatch();
            return keccak256(abi.encode(keccak256(pubkey[:1952]), keccak256(pubkey[1952:1984])));
        }
        return keccak256(pubkey);
    }
}
