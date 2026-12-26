// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

/// @title PQCryptoAgilityRegistry — Signature-scheme lifecycle, exposure accounting & "Time-to-Swap" sunset guard on xOne 5051
/// @notice Tracks five signature schemes used by the perpetual margin engine:
///         0 = classical ECDSA (0x01), 1 = ML-DSA-44 (0x0114), 2 = ML-DSA-65 (0x0113),
///         3 = ML-DSA-87 (0x0026), 4 = SLH-DSA-SHA2-128s (0x0115); PQ schemes may also be verified through
///         the universal 0x0101 PQ_VERIFY entry (route = 1, algId 8/2/3/4).
///         Lifecycle: ACTIVE (1) -> DEPRECATED (2: reduce-only + rotation allowed, no new exposure) -> SUNSET (3: disabled).
/// @dev The guardian is authorized by an SLH-DSA-SHA2-128s signature; only keccak256(guardianPubKey) is stored.
///      exposureByScheme / activeAccountsByScheme are updated only by the authorized margin engine.
contract PQCryptoAgilityRegistry {
    address public constant PC_SLHDSA128S = address(0x0115);

    uint8 public constant SCHEME_ECDSA = 0;
    uint8 public constant SCHEME_MLDSA44 = 1;
    uint8 public constant SCHEME_MLDSA65 = 2;
    uint8 public constant SCHEME_MLDSA87 = 3;
    uint8 public constant SCHEME_SLHDSA128S = 4;
    uint8 public constant SCHEME_COUNT = 5;

    uint8 public constant STATE_ACTIVE = 1;
    uint8 public constant STATE_DEPRECATED = 2;
    uint8 public constant STATE_SUNSET = 3;

    bytes32 public constant DEPRECATE_TYPEHASH = keccak256("Wave48DeprecateScheme(uint8 scheme,uint256 nonce,uint64 deadline)");
    bytes32 public constant SUNSET_TYPEHASH = keccak256("Wave48FinalizeSunset(uint8 scheme,uint256 nonce,uint64 deadline)");

    struct SchemeRecord {
        uint8 state;
        uint64 deprecateBlock;
        uint64 deprecateTimestamp;
        uint64 sunsetBlock;
        uint64 sunsetTimestamp;
        uint256 blocksToSwap;
        uint256 secondsToSwap;
    }

    address public immutable admin;
    address public engine;
    bytes32 public immutable guardianKeyHash; // keccak256(SLH-DSA-SHA2-128s guardian public key)
    uint256 public guardianNonce;

    mapping(uint8 => SchemeRecord) private _schemes;
    mapping(uint8 => uint256) public exposureByScheme; // open notional (USD, 6 decimals) bound to each scheme
    mapping(uint8 => uint256) public activeAccountsByScheme; // accounts with an open position bound to each scheme

    error OnlyAdmin();
    error EngineAlreadySet();
    error OnlyEngine();
    error ZeroAddress();
    error ZeroKeyHash();
    error InvalidScheme();
    error InvalidState(uint8 scheme, uint8 state);
    error InvalidNonce();
    error DeadlineExpired();
    error InvalidPubKeyLength();
    error InvalidSignatureLength();
    error WrongKeyHash();
    error InvalidGuardianSignature();
    error NonZeroExposure(uint8 scheme, uint256 exposure);
    error ExposureUnderflow();
    error SchemeNotActiveForExposure(uint8 scheme, uint8 state);

    event EngineSet(address indexed engine);
    event ExposureUpdated(uint8 indexed scheme, uint256 exposure, uint256 activeAccounts);
    event ExposureMigrated(uint8 indexed fromScheme, uint8 indexed toScheme, uint256 notional);
    event SchemeDeprecated(uint8 indexed scheme, uint256 deprecateBlock, uint256 deprecateTimestamp, uint256 exposure, uint256 guardianNonce);
    event SchemeSunset(
        uint8 indexed scheme,
        uint256 sunsetBlock,
        uint256 sunsetTimestamp,
        uint256 blocksToSwap,
        uint256 secondsToSwap,
        uint256 guardianNonce
    );

    constructor(bytes32 guardianKeyHash_) {
        if (guardianKeyHash_ == bytes32(0)) revert ZeroKeyHash();
        admin = address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90);
        guardianKeyHash = guardianKeyHash_;
        for (uint8 i = 0; i < SCHEME_COUNT; i++) {
            _schemes[i].state = STATE_ACTIVE;
        }
    }

    /// @notice Bind the margin engine once; only it may update exposure accounting.
    function setEngine(address engine_) external {
        if (msg.sender != admin) revert OnlyAdmin();
        if (engine != address(0)) revert EngineAlreadySet();
        if (engine_ == address(0)) revert ZeroAddress();
        engine = engine_;
        emit EngineSet(engine_);
    }

    // ------------------------------------------------------------------ Engine accounting

    function addExposure(uint8 scheme, uint256 notional, bool newAccount) external {
        _onlyEngine();
        _checkScheme(scheme);
        SchemeRecord storage r = _schemes[scheme];
        if (r.state != STATE_ACTIVE) revert SchemeNotActiveForExposure(scheme, r.state);
        exposureByScheme[scheme] += notional;
        if (newAccount) activeAccountsByScheme[scheme] += 1;
        emit ExposureUpdated(scheme, exposureByScheme[scheme], activeAccountsByScheme[scheme]);
    }

    function removeExposure(uint8 scheme, uint256 notional, bool closedAccount) external {
        _onlyEngine();
        _checkScheme(scheme);
        uint256 cur = exposureByScheme[scheme];
        if (notional > cur) revert ExposureUnderflow();
        exposureByScheme[scheme] = cur - notional;
        if (closedAccount) activeAccountsByScheme[scheme] -= 1;
        emit ExposureUpdated(scheme, exposureByScheme[scheme], activeAccountsByScheme[scheme]);
    }

    /// @notice Move an open position's notional from one scheme to another active scheme (in-place key rotation).
    function migrateExposure(uint8 fromScheme, uint8 toScheme, uint256 notional) external {
        _onlyEngine();
        _checkScheme(fromScheme);
        _checkScheme(toScheme);
        SchemeRecord storage to = _schemes[toScheme];
        if (to.state != STATE_ACTIVE) revert SchemeNotActiveForExposure(toScheme, to.state);
        uint256 cur = exposureByScheme[fromScheme];
        if (notional > cur) revert ExposureUnderflow();
        exposureByScheme[fromScheme] = cur - notional;
        activeAccountsByScheme[fromScheme] -= 1;
        exposureByScheme[toScheme] += notional;
        activeAccountsByScheme[toScheme] += 1;
        emit ExposureMigrated(fromScheme, toScheme, notional);
        emit ExposureUpdated(fromScheme, exposureByScheme[fromScheme], activeAccountsByScheme[fromScheme]);
        emit ExposureUpdated(toScheme, exposureByScheme[toScheme], activeAccountsByScheme[toScheme]);
    }

    /// @notice Re-mark an open position's notional after a size or mark-price change (allowed in any lifecycle state).
    function remarkExposure(uint8 scheme, uint256 oldNotional, uint256 newNotional) external {
        _onlyEngine();
        _checkScheme(scheme);
        uint256 cur = exposureByScheme[scheme];
        if (oldNotional > cur) revert ExposureUnderflow();
        exposureByScheme[scheme] = cur - oldNotional + newNotional;
        emit ExposureUpdated(scheme, exposureByScheme[scheme], activeAccountsByScheme[scheme]);
    }

    // ------------------------------------------------------------------ Guardian lifecycle (SLH-DSA-SHA2-128s)

    /// @notice Guardian deprecates a scheme: no new exposure; reduce-only exits and rotation remain possible.
    function deprecateScheme(
        uint8 scheme,
        uint256 nonce,
        uint64 deadline,
        bytes calldata guardianPubKey,
        bytes calldata guardianSig
    ) external {
        _checkScheme(scheme);
        SchemeRecord storage r = _schemes[scheme];
        if (r.state != STATE_ACTIVE) revert InvalidState(scheme, r.state);
        _checkGuardianNonceDeadline(nonce, deadline);
        bytes32 digest = deprecateDigest(scheme, nonce, deadline);
        _verifyGuardian(digest, guardianPubKey, guardianSig);

        guardianNonce = nonce + 1;
        r.state = STATE_DEPRECATED;
        r.deprecateBlock = uint64(block.number);
        r.deprecateTimestamp = uint64(block.timestamp);
        emit SchemeDeprecated(scheme, block.number, block.timestamp, exposureByScheme[scheme], nonce);
    }

    /// @notice Guardian finalizes sunset once no open exposure remains on the scheme; records on-chain Time-to-Swap.
    function finalizeSunset(
        uint8 scheme,
        uint256 nonce,
        uint64 deadline,
        bytes calldata guardianPubKey,
        bytes calldata guardianSig
    ) external {
        _checkScheme(scheme);
        SchemeRecord storage r = _schemes[scheme];
        if (r.state != STATE_DEPRECATED) revert InvalidState(scheme, r.state);
        uint256 exposure = exposureByScheme[scheme];
        if (exposure > 0) revert NonZeroExposure(scheme, exposure);
        _checkGuardianNonceDeadline(nonce, deadline);
        bytes32 digest = sunsetDigest(scheme, nonce, deadline);
        _verifyGuardian(digest, guardianPubKey, guardianSig);

        guardianNonce = nonce + 1;
        r.state = STATE_SUNSET;
        r.sunsetBlock = uint64(block.number);
        r.sunsetTimestamp = uint64(block.timestamp);
        r.blocksToSwap = block.number - r.deprecateBlock;
        r.secondsToSwap = block.timestamp - r.deprecateTimestamp;
        emit SchemeSunset(scheme, block.number, block.timestamp, r.blocksToSwap, r.secondsToSwap, nonce);
    }

    // ------------------------------------------------------------------ Views

    function schemeState(uint8 scheme) external view returns (uint8) {
        _checkScheme(scheme);
        return _schemes[scheme].state;
    }

    function schemeRecord(uint8 scheme)
        external
        view
        returns (
            uint8 state,
            uint64 deprecateBlock,
            uint64 deprecateTimestamp,
            uint64 sunsetBlock,
            uint64 sunsetTimestamp,
            uint256 blocksToSwap,
            uint256 secondsToSwap
        )
    {
        _checkScheme(scheme);
        SchemeRecord storage r = _schemes[scheme];
        return (r.state, r.deprecateBlock, r.deprecateTimestamp, r.sunsetBlock, r.sunsetTimestamp, r.blocksToSwap, r.secondsToSwap);
    }

    function deprecateDigest(uint8 scheme, uint256 nonce, uint64 deadline) public view returns (bytes32) {
        return keccak256(abi.encode(DEPRECATE_TYPEHASH, block.chainid, address(this), scheme, nonce, deadline));
    }

    function sunsetDigest(uint8 scheme, uint256 nonce, uint64 deadline) public view returns (bytes32) {
        return keccak256(abi.encode(SUNSET_TYPEHASH, block.chainid, address(this), scheme, nonce, deadline));
    }

    // ------------------------------------------------------------------ Internals

    function _onlyEngine() private view {
        if (msg.sender != engine) revert OnlyEngine();
    }

    function _checkScheme(uint8 scheme) private pure {
        if (scheme >= SCHEME_COUNT) revert InvalidScheme();
    }

    function _checkGuardianNonceDeadline(uint256 nonce, uint64 deadline) private view {
        if (block.timestamp > deadline) revert DeadlineExpired();
        if (nonce != guardianNonce) revert InvalidNonce();
    }

    function _verifyGuardian(bytes32 digest, bytes calldata pk, bytes calldata sig) private view {
        if (pk.length != 32) revert InvalidPubKeyLength();
        if (sig.length != 7856) revert InvalidSignatureLength();
        if (keccak256(pk) != guardianKeyHash) revert WrongKeyHash();
        // 0x0115 SLH-DSA-SHA2-128s layout: pk || sig || msg
        (bool ok, bytes memory ret) = PC_SLHDSA128S.staticcall(abi.encodePacked(pk, sig, digest));
        if (!(ok && ret.length == 32 && abi.decode(ret, (uint256)) == 1)) revert InvalidGuardianSignature();
    }
}
