// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {PQCryptoAgilityRegistry} from "./PQCryptoAgilityRegistry.sol";

/// @title PQPerpMarginEngine (W48USD) — Post-quantum perpetual margin engine with mid-flight cryptographic agility on xOne 5051
/// @notice Self-contained W48USD (6 decimals) collateral ledger, ML-DSA-87 oracle mark prices, PQ-signed long/short
///         positions (max 10x leverage, 5% maintenance margin, cumulative funding), reduce-only exits during scheme
///         deprecation, in-place scheme rotation that keeps the open position, and permissionless liquidation.
/// @dev Only keccak256(pubkey) hashes are stored for traders, the oracle and the emergency keys; raw PQ public keys
///      are supplied in calldata on every verification and never written to storage.
///      Schemes: 0 ECDSA (0x01) · 1 ML-DSA-44 (0x0114, pk||msg||sig) · 2 ML-DSA-65 (0x0113, pk||sig||msg) ·
///               3 ML-DSA-87 (0x0026, msg||sig||pk) · 4 SLH-DSA-SHA2-128s (0x0115, pk||sig||msg). Route 1 = 0x0101 PQ_VERIFY.
contract PQPerpMarginEngine {
    string public constant name = "Wave48 Perp Margin USD";
    string public constant symbol = "W48USD";
    uint8 public constant decimals = 6;

    address public constant PC_ECRECOVER = address(0x01);
    address public constant PC_MLDSA44 = address(0x0114);
    address public constant PC_MLDSA65 = address(0x0113);
    address public constant PC_MLDSA87 = address(0x0026);
    address public constant PC_SLHDSA128S = address(0x0115);
    address public constant PC_PQ_VERIFY = address(0x0101);

    uint256 public constant MAX_LEVERAGE = 10;
    uint256 public constant MAINTENANCE_BPS = 500; // 5%
    uint256 public constant LIQUIDATION_BONUS_BPS = 250; // 2.5% of closed notional
    uint256 public constant OPEN_FEE_BPS = 5; // 0.05% protocol fee on opened notional
    uint256 public constant BPS = 10_000;
    uint256 public constant FUNDING_SCALE = 1e18;
    uint256 public constant PRICE_SCALE = 1e6;

    bytes32 public constant ORACLE_TYPEHASH =
        keccak256("Wave48OracleMark(uint256 markPrice,int256 fundingRate,uint256 oracleSeq,uint64 attestedAt)");
    bytes32 public constant OPEN_TYPEHASH =
        keccak256("Wave48OpenOrIncrease(address trader,bool isLong,uint256 sizeDelta,uint256 nonce,uint64 deadline)");
    bytes32 public constant REDUCE_TYPEHASH =
        keccak256("Wave48ReduceOrClose(address trader,uint256 sizeDelta,uint256 nonce,uint64 deadline)");
    bytes32 public constant ROTATE_TYPEHASH = keccak256(
        "Wave48RotateTraderScheme(address trader,uint8 newScheme,bytes32 newKeyHash,uint8 authMode,uint256 nonce,uint64 deadline)"
    );

    struct Trader {
        bytes32 keyHash; // keccak256(active key); ECDSA traders: keccak256(abi.encodePacked(signer))
        bytes32 emergencyKeyHash; // keccak256(SLH-DSA-SHA2-128s emergency public key), 0 if none
        address ecdsaSigner;
        uint8 scheme;
        bool registered;
        uint256 nonce;
    }

    struct Position {
        bool isLong;
        uint256 size; // base units, 6 decimals
        uint256 entryPrice; // USD per base, 6 decimals
        uint256 boundNotional; // notional recorded in the registry for this position
        int256 fundingSnapshot; // cumulative funding index at last settlement
    }

    PQCryptoAgilityRegistry public immutable registry;
    bytes32 public immutable oracleKeyHash; // keccak256(ML-DSA-87 oracle public key)
    uint64 public immutable freshnessWindow;
    uint256 public immutable maxJumpBps;

    // ---- W48USD ledger
    uint256 public totalDeposits;
    uint256 public sumTraderCollateral;
    uint256 public insuranceFund;
    uint256 public protocolFees;
    uint256 public totalLiquidatorRewards;
    mapping(address => uint256) public collateralOf;
    mapping(address => uint256) public liquidatorRewards;

    // ---- Oracle
    uint256 public markPrice;
    uint256 public oracleSeq;
    uint64 public lastOracleTimestamp;
    int256 public cumulativeFunding; // 1e18-scaled cumulative funding rate (positive: longs pay shorts)

    mapping(address => Trader) private _traders;
    mapping(address => Position) private _positions;
    uint256 public totalRotations;
    uint256 public totalLiquidations;

    error ZeroAmount();
    error ZeroAddress();
    error ZeroKeyHash();
    error AlreadyRegistered();
    error NotRegistered();
    error InvalidScheme();
    error InvalidPubKeyLength();
    error InvalidSignatureLength();
    error InvalidRoute();
    error WrongKeyHash();
    error InvalidPQSignature();
    error InvalidEcdsaSignature();
    error InvalidNonce();
    error DeadlineExpired();
    error SchemeNotActive(uint8 scheme, uint8 state);
    error SchemeSunset(uint8 scheme);
    error NoOraclePrice();
    error StaleOraclePrice();
    error OracleSeqNotMonotonic(uint256 got, uint256 expected);
    error OracleAttestationStale();
    error PriceJumpTooLarge(uint256 oldPrice, uint256 newPrice);
    error InvalidPrice();
    error SideMismatch();
    error NoPosition();
    error ReduceExceedsSize();
    error LeverageTooHigh(uint256 equity, uint256 notional);
    error MarginUnsafe();
    error InsufficientCollateral();
    error PositionHealthy(address trader, uint256 equity, uint256 maintenance);
    error SameScheme();
    error NewSchemeNotPQ();
    error InvalidAuthMode();
    error EmergencyKeyNotSet();
    error InsuranceInsolvent();

    event Deposit(address indexed trader, uint256 amount);
    event Withdraw(address indexed trader, uint256 amount);
    event InsuranceFunded(address indexed from, uint256 amount);
    event TraderRegistered(address indexed trader, uint8 indexed scheme, bytes32 keyHash, bytes32 emergencyKeyHash);
    event MarkPriceUpdated(uint256 indexed oracleSeq, uint256 oldPrice, uint256 newPrice, int256 fundingRate, int256 cumulativeFunding);
    event PositionOpened(address indexed trader, uint8 indexed scheme, bool isLong, uint256 size, uint256 sizeDelta, uint256 markPrice, uint256 notional, uint256 fee);
    event PositionReduced(address indexed trader, uint8 indexed scheme, uint256 sizeDelta, uint256 remainingSize, int256 realizedPnl, int256 fundingPaid, bool closed);
    event TraderSchemeRotated(address indexed trader, uint8 indexed oldScheme, uint8 indexed newScheme, bytes32 newKeyHash, uint8 authMode, uint256 migratedNotional);
    event Liquidated(address indexed trader, address indexed liquidator, uint256 size, uint256 notional, uint256 bonus, uint256 insuranceCredit, uint256 insuranceDebit);

    constructor(PQCryptoAgilityRegistry registry_, bytes32 oracleKeyHash_, uint64 freshnessWindow_, uint256 maxJumpBps_) {
        if (oracleKeyHash_ == bytes32(0)) revert ZeroKeyHash();
        registry = registry_;
        oracleKeyHash = oracleKeyHash_;
        freshnessWindow = freshnessWindow_;
        maxJumpBps = maxJumpBps_;
    }

    // ------------------------------------------------------------------ W48USD ledger

    /// @notice Credit W48USD collateral to the caller (self-contained ledger accounting unit).
    function deposit(uint256 amount) external {
        if (amount == 0) revert ZeroAmount();
        collateralOf[msg.sender] += amount;
        sumTraderCollateral += amount;
        totalDeposits += amount;
        emit Deposit(msg.sender, amount);
    }

    /// @notice Seed the insurance fund.
    function fundInsurance(uint256 amount) external {
        if (amount == 0) revert ZeroAmount();
        insuranceFund += amount;
        totalDeposits += amount;
        emit InsuranceFunded(msg.sender, amount);
    }

    /// @notice Withdraw free collateral; with an open position the account must keep initial margin (10x max leverage).
    function withdraw(uint256 amount) external {
        if (amount == 0) revert ZeroAmount();
        if (collateralOf[msg.sender] < amount) revert InsufficientCollateral();
        collateralOf[msg.sender] -= amount;
        Position storage p = _positions[msg.sender];
        if (p.size > 0) {
            _requireFreshOracle();
            _settleFunding(msg.sender);
            (uint256 equity,) = _equity(msg.sender);
            uint256 notional = _notional(p.size, markPrice);
            if (equity < notional / MAX_LEVERAGE || equity * BPS < notional * MAINTENANCE_BPS) revert MarginUnsafe();
        }
        sumTraderCollateral -= amount;
        totalDeposits -= amount;
        emit Withdraw(msg.sender, amount);
    }

    function conservationHolds() external view returns (bool) {
        return totalDeposits == sumTraderCollateral + insuranceFund + protocolFees + totalLiquidatorRewards;
    }

    // ------------------------------------------------------------------ Registration (hash-only)

    function registerTrader(uint8 scheme, bytes calldata pqPubKey, bytes calldata emergencyPubKey) external {
        Trader storage t = _traders[msg.sender];
        if (t.registered) revert AlreadyRegistered();
        if (scheme < 1 || scheme > 4) revert InvalidScheme();
        _checkPkLen(scheme, pqPubKey.length);
        t.keyHash = keccak256(pqPubKey);
        t.emergencyKeyHash = _emergencyHash(emergencyPubKey);
        t.scheme = scheme;
        t.registered = true;
        emit TraderRegistered(msg.sender, scheme, t.keyHash, t.emergencyKeyHash);
    }

    /// @notice Register a classical ECDSA trader (scheme 0) during the transition period.
    function registerClassicalTrader(bytes calldata emergencyPubKey) external {
        Trader storage t = _traders[msg.sender];
        if (t.registered) revert AlreadyRegistered();
        t.ecdsaSigner = msg.sender;
        t.keyHash = keccak256(abi.encodePacked(msg.sender));
        t.emergencyKeyHash = _emergencyHash(emergencyPubKey);
        t.scheme = 0;
        t.registered = true;
        emit TraderRegistered(msg.sender, 0, t.keyHash, t.emergencyKeyHash);
    }

    // ------------------------------------------------------------------ Oracle (ML-DSA-87 via 0x0026)

    function updateMarkPrice(
        uint256 newPrice,
        int256 fundingRate,
        uint256 seq,
        uint64 attestedAt,
        bytes calldata oraclePubKey,
        bytes calldata oracleSig
    ) external {
        if (newPrice == 0) revert InvalidPrice();
        if (seq != oracleSeq + 1) revert OracleSeqNotMonotonic(seq, oracleSeq + 1);
        if (attestedAt > block.timestamp || block.timestamp - attestedAt > freshnessWindow) revert OracleAttestationStale();
        uint256 old = markPrice;
        if (old != 0) {
            uint256 diff = newPrice > old ? newPrice - old : old - newPrice;
            if (diff * BPS > old * maxJumpBps) revert PriceJumpTooLarge(old, newPrice);
        }
        if (oraclePubKey.length != 2592) revert InvalidPubKeyLength();
        if (oracleSig.length != 4627) revert InvalidSignatureLength();
        if (keccak256(oraclePubKey) != oracleKeyHash) revert WrongKeyHash();
        bytes32 digest = oracleDigest(newPrice, fundingRate, seq, attestedAt);
        // 0x0026 ML-DSA-87 layout: msg || sig || pk
        if (!_staticVerify(PC_MLDSA87, abi.encodePacked(digest, oracleSig, oraclePubKey))) revert InvalidPQSignature();

        oracleSeq = seq;
        markPrice = newPrice;
        lastOracleTimestamp = uint64(block.timestamp);
        cumulativeFunding += fundingRate;
        emit MarkPriceUpdated(seq, old, newPrice, fundingRate, cumulativeFunding);
    }

    // ------------------------------------------------------------------ Positions

    /// @notice Open or increase a long/short. Requires the trader's scheme to be ACTIVE.
    function openOrIncreasePosition(
        address trader,
        bool isLong,
        uint256 sizeDelta,
        uint256 nonce,
        uint64 deadline,
        uint8 route,
        bytes calldata pubKey,
        bytes calldata sig
    ) external {
        Trader storage t = _traders[trader];
        if (!t.registered) revert NotRegistered();
        uint8 state = registry.schemeState(t.scheme);
        if (state != 1) revert SchemeNotActive(t.scheme, state);
        _checkNonceDeadline(t, nonce, deadline);
        if (sizeDelta == 0) revert ZeroAmount();
        _requireFreshOracle();
        bytes32 digest = openDigest(trader, isLong, sizeDelta, nonce, deadline);
        _verifyTraderKey(t, route, digest, pubKey, sig);
        t.nonce = nonce + 1;

        Position storage p = _positions[trader];
        if (p.size > 0 && p.isLong != isLong) revert SideMismatch();
        _settleFunding(trader);

        uint256 oldBound = p.boundNotional;
        uint256 deltaNotional = _notional(sizeDelta, markPrice);
        if (p.size == 0) {
            p.isLong = isLong;
            p.entryPrice = markPrice;
            p.fundingSnapshot = cumulativeFunding;
        } else {
            p.entryPrice = (p.size * p.entryPrice + sizeDelta * markPrice) / (p.size + sizeDelta);
        }
        p.size += sizeDelta;

        uint256 fee = deltaNotional * OPEN_FEE_BPS / BPS;
        if (collateralOf[trader] < fee) revert InsufficientCollateral();
        collateralOf[trader] -= fee;
        sumTraderCollateral -= fee;
        protocolFees += fee;

        (uint256 equity,) = _equity(trader);
        uint256 notional = _notional(p.size, markPrice);
        if (equity < notional / MAX_LEVERAGE) revert LeverageTooHigh(equity, notional);

        p.boundNotional = oldBound + deltaNotional;
        if (oldBound == 0) {
            registry.addExposure(t.scheme, deltaNotional, true);
        } else {
            registry.remarkExposure(t.scheme, oldBound, p.boundNotional);
        }
        emit PositionOpened(trader, t.scheme, isLong, p.size, sizeDelta, markPrice, notional, fee);
    }

    /// @notice Reduce or close a position. Allowed while the scheme is ACTIVE or DEPRECATED (reduce-only exit); blocked at SUNSET.
    function reduceOrClosePosition(
        address trader,
        uint256 sizeDelta,
        uint256 nonce,
        uint64 deadline,
        uint8 route,
        bytes calldata pubKey,
        bytes calldata sig
    ) external {
        Trader storage t = _traders[trader];
        if (!t.registered) revert NotRegistered();
        if (registry.schemeState(t.scheme) == 3) revert SchemeSunset(t.scheme);
        _checkNonceDeadline(t, nonce, deadline);
        _requireFreshOracle();
        bytes32 digest = reduceDigest(trader, sizeDelta, nonce, deadline);
        _verifyTraderKey(t, route, digest, pubKey, sig);
        t.nonce = nonce + 1;

        Position storage p = _positions[trader];
        if (p.size == 0) revert NoPosition();
        if (sizeDelta == 0 || sizeDelta > p.size) revert ReduceExceedsSize();
        int256 fundingPaid = _settleFunding(trader);
        int256 pnl = _pnlFor(p, sizeDelta, markPrice);
        _applyToTrader(trader, pnl);

        uint256 oldBound = p.boundNotional;
        p.size -= sizeDelta;
        bool closed = p.size == 0;
        uint256 newBound = closed ? 0 : oldBound * p.size / (p.size + sizeDelta);
        p.boundNotional = newBound;
        if (closed) {
            registry.removeExposure(t.scheme, oldBound, true);
            p.entryPrice = 0;
        } else {
            registry.remarkExposure(t.scheme, oldBound, newBound);
            (uint256 equity,) = _equity(trader);
            if (equity * BPS < _notional(p.size, markPrice) * MAINTENANCE_BPS) revert MarginUnsafe();
        }
        emit PositionReduced(trader, t.scheme, sizeDelta, p.size, pnl, fundingPaid, closed);
    }

    /// @notice Mid-flight cryptographic agility: move a trader to a new ACTIVE PQ scheme without touching the open position.
    /// @param authMode 0 = authorized by the trader's current key, 1 = authorized by the SLH-DSA-128s emergency key.
    function rotateTraderScheme(
        address trader,
        uint8 newScheme,
        bytes calldata newPubKey,
        uint8 authMode,
        uint8 authRoute,
        bytes calldata authPubKey,
        bytes calldata authSig,
        uint8 newRoute,
        bytes calldata newSig,
        uint256 nonce,
        uint64 deadline
    ) external {
        Trader storage t = _traders[trader];
        if (!t.registered) revert NotRegistered();
        if (registry.schemeState(t.scheme) == 3) revert SchemeSunset(t.scheme);
        if (newScheme < 1 || newScheme > 4) revert NewSchemeNotPQ();
        uint8 newState = registry.schemeState(newScheme);
        if (newState != 1) revert SchemeNotActive(newScheme, newState);
        if (newScheme == t.scheme) revert SameScheme();
        _checkPkLen(newScheme, newPubKey.length);
        _checkNonceDeadline(t, nonce, deadline);
        bytes32 newHash = keccak256(newPubKey);
        bytes32 digest = rotateDigest(trader, newScheme, newHash, authMode, nonce, deadline);

        if (authMode == 0) {
            _verifyTraderKey(t, authRoute, digest, authPubKey, authSig);
        } else if (authMode == 1) {
            if (t.emergencyKeyHash == bytes32(0)) revert EmergencyKeyNotSet();
            _verifyPq(4, t.emergencyKeyHash, authRoute, digest, authPubKey, authSig);
        } else {
            revert InvalidAuthMode();
        }
        // Proof of possession of the new active PQ key.
        _verifyPq(newScheme, newHash, newRoute, digest, newPubKey, newSig);
        t.nonce = nonce + 1;

        uint8 oldScheme = t.scheme;
        Position storage p = _positions[trader];
        uint256 migrated = 0;
        if (p.size > 0) {
            migrated = p.boundNotional;
            registry.migrateExposure(oldScheme, newScheme, migrated);
        }
        t.scheme = newScheme;
        t.keyHash = newHash;
        t.ecdsaSigner = address(0);
        totalRotations += 1;
        emit TraderSchemeRotated(trader, oldScheme, newScheme, newHash, authMode, migrated);
    }

    /// @notice Permissionless liquidation of a position whose equity is below 5% maintenance margin.
    function liquidate(address trader) external {
        Position storage p = _positions[trader];
        if (p.size == 0) revert NoPosition();
        _requireFreshOracle();
        _settleFunding(trader);
        (uint256 equity, bool solvent) = _equity(trader);
        uint256 size = p.size;
        uint256 notional = _notional(size, markPrice);
        uint256 maintenance = notional * MAINTENANCE_BPS / BPS;
        if (solvent && equity >= maintenance) revert PositionHealthy(trader, equity, maintenance);

        int256 pnl = _pnlFor(p, size, markPrice);
        _applyToTrader(trader, pnl);
        uint256 bonus = notional * LIQUIDATION_BONUS_BPS / BPS;
        uint256 col = collateralOf[trader];
        uint256 insCredit;
        uint256 insDebit;
        if (col >= bonus) {
            collateralOf[trader] = 0;
            sumTraderCollateral -= col;
            insCredit = col - bonus;
            insuranceFund += insCredit;
        } else {
            collateralOf[trader] = 0;
            sumTraderCollateral -= col;
            insDebit = bonus - col;
            if (insuranceFund < insDebit) revert InsuranceInsolvent();
            insuranceFund -= insDebit;
        }
        liquidatorRewards[msg.sender] += bonus;
        totalLiquidatorRewards += bonus;

        uint8 scheme = _traders[trader].scheme;
        registry.removeExposure(scheme, p.boundNotional, true);
        p.size = 0;
        p.entryPrice = 0;
        p.boundNotional = 0;
        totalLiquidations += 1;
        emit Liquidated(trader, msg.sender, size, notional, bonus, insCredit, insDebit);
    }

    // ------------------------------------------------------------------ Views

    function traderOf(address trader)
        external
        view
        returns (bytes32 keyHash, uint8 scheme, bytes32 emergencyKeyHash, address ecdsaSigner, uint256 nonce, bool registered)
    {
        Trader storage t = _traders[trader];
        return (t.keyHash, t.scheme, t.emergencyKeyHash, t.ecdsaSigner, t.nonce, t.registered);
    }

    function positionOf(address trader)
        external
        view
        returns (bool isLong, uint256 size, uint256 entryPrice, uint256 boundNotional, int256 fundingSnapshot)
    {
        Position storage p = _positions[trader];
        return (p.isLong, p.size, p.entryPrice, p.boundNotional, p.fundingSnapshot);
    }

    /// @return equity account equity (0 if insolvent), solvent false if losses exceed collateral
    function accountEquity(address trader) external view returns (uint256 equity, bool solvent, uint256 notional, uint256 maintenance) {
        Position storage p = _positions[trader];
        int256 e = int256(collateralOf[trader]);
        if (p.size > 0) {
            int256 delta = cumulativeFunding - p.fundingSnapshot;
            int256 pay = int256(_notional(p.size, markPrice)) * delta / int256(FUNDING_SCALE);
            e += p.isLong ? -pay : pay;
            e += _pnlFor(p, p.size, markPrice);
            notional = _notional(p.size, markPrice);
        }
        solvent = e >= 0;
        equity = e >= 0 ? uint256(e) : 0;
        maintenance = notional * MAINTENANCE_BPS / BPS;
    }

    function oracleDigest(uint256 price, int256 fundingRate, uint256 seq, uint64 attestedAt) public view returns (bytes32) {
        return keccak256(abi.encode(ORACLE_TYPEHASH, block.chainid, address(this), price, fundingRate, seq, attestedAt));
    }

    function openDigest(address trader, bool isLong, uint256 sizeDelta, uint256 nonce, uint64 deadline) public view returns (bytes32) {
        return keccak256(abi.encode(OPEN_TYPEHASH, block.chainid, address(this), trader, isLong, sizeDelta, nonce, deadline));
    }

    function reduceDigest(address trader, uint256 sizeDelta, uint256 nonce, uint64 deadline) public view returns (bytes32) {
        return keccak256(abi.encode(REDUCE_TYPEHASH, block.chainid, address(this), trader, sizeDelta, nonce, deadline));
    }

    function rotateDigest(address trader, uint8 newScheme, bytes32 newKeyHash, uint8 authMode, uint256 nonce, uint64 deadline)
        public
        view
        returns (bytes32)
    {
        return keccak256(
            abi.encode(ROTATE_TYPEHASH, block.chainid, address(this), trader, newScheme, newKeyHash, authMode, nonce, deadline)
        );
    }

    // ------------------------------------------------------------------ Internals

    function _notional(uint256 size, uint256 price) private pure returns (uint256) {
        return size * price / PRICE_SCALE;
    }

    function _pnlFor(Position storage p, uint256 size, uint256 price) private view returns (int256) {
        int256 diff = int256(price) - int256(p.entryPrice);
        int256 pnl = int256(size) * diff / int256(PRICE_SCALE);
        return p.isLong ? pnl : -pnl;
    }

    /// @dev Equity net of unsettled funding and unrealized PnL.
    function _equity(address trader) private view returns (uint256 equity, bool solvent) {
        Position storage p = _positions[trader];
        int256 e = int256(collateralOf[trader]);
        if (p.size > 0) {
            int256 delta = cumulativeFunding - p.fundingSnapshot;
            int256 pay = int256(_notional(p.size, markPrice)) * delta / int256(FUNDING_SCALE);
            e += p.isLong ? -pay : pay;
            e += _pnlFor(p, p.size, markPrice);
        }
        if (e < 0) return (0, false);
        return (uint256(e), true);
    }

    /// @dev Settle accrued funding into collateral; the insurance fund is the funding counterparty.
    function _settleFunding(address trader) private returns (int256 paid) {
        Position storage p = _positions[trader];
        if (p.size == 0) return 0;
        int256 delta = cumulativeFunding - p.fundingSnapshot;
        p.fundingSnapshot = cumulativeFunding;
        if (delta == 0) return 0;
        int256 pay = int256(_notional(p.size, markPrice)) * delta / int256(FUNDING_SCALE);
        paid = p.isLong ? pay : -pay;
        _applyToTrader(trader, -paid);
    }

    /// @dev Credit (delta > 0) or debit (delta < 0) trader collateral against the insurance fund, conserving deposits.
    function _applyToTrader(address trader, int256 delta) private {
        if (delta > 0) {
            uint256 amt = uint256(delta);
            if (insuranceFund < amt) revert InsuranceInsolvent();
            insuranceFund -= amt;
            collateralOf[trader] += amt;
            sumTraderCollateral += amt;
        } else if (delta < 0) {
            uint256 amt = uint256(-delta);
            uint256 col = collateralOf[trader];
            uint256 take = amt > col ? col : amt;
            collateralOf[trader] = col - take;
            sumTraderCollateral -= take;
            insuranceFund += take;
            // Uncovered losses beyond collateral are socialized as zero (bad debt absorbed by the position close).
        }
    }

    function _requireFreshOracle() private view {
        if (markPrice == 0) revert NoOraclePrice();
        if (block.timestamp - lastOracleTimestamp > freshnessWindow) revert StaleOraclePrice();
    }

    function _checkNonceDeadline(Trader storage t, uint256 nonce, uint64 deadline) private view {
        if (block.timestamp > deadline) revert DeadlineExpired();
        if (nonce != t.nonce) revert InvalidNonce();
    }

    function _emergencyHash(bytes calldata emergencyPubKey) private pure returns (bytes32) {
        if (emergencyPubKey.length == 0) return bytes32(0);
        if (emergencyPubKey.length != 32) revert InvalidPubKeyLength();
        return keccak256(emergencyPubKey);
    }

    function _checkPkLen(uint8 scheme, uint256 len) private pure {
        uint256 want = scheme == 1 ? 1312 : scheme == 2 ? 1952 : scheme == 3 ? 2592 : 32;
        if (len != want) revert InvalidPubKeyLength();
    }

    function _verifyTraderKey(Trader storage t, uint8 route, bytes32 digest, bytes calldata pk, bytes calldata sig) private view {
        if (t.scheme == 0) {
            if (_recover(digest, sig) != t.ecdsaSigner) revert InvalidEcdsaSignature();
        } else {
            _verifyPq(t.scheme, t.keyHash, route, digest, pk, sig);
        }
    }

    function _verifyPq(uint8 scheme, bytes32 expectedHash, uint8 route, bytes32 digest, bytes calldata pk, bytes calldata sig)
        private
        view
    {
        if (route > 1) revert InvalidRoute();
        _checkPkLen(scheme, pk.length);
        uint256 wantSig = scheme == 1 ? 2420 : scheme == 2 ? 3309 : scheme == 3 ? 4627 : 7856;
        if (sig.length != wantSig) revert InvalidSignatureLength();
        if (keccak256(pk) != expectedHash) revert WrongKeyHash();

        bool ok;
        if (route == 1) {
            uint256 algId = scheme == 1 ? 8 : scheme;
            ok = _staticVerify(PC_PQ_VERIFY, abi.encode(algId, pk, abi.encodePacked(digest), sig));
        } else if (scheme == 1) {
            ok = _staticVerify(PC_MLDSA44, abi.encodePacked(pk, digest, sig));
        } else if (scheme == 2) {
            ok = _staticVerify(PC_MLDSA65, abi.encodePacked(pk, sig, digest));
        } else if (scheme == 3) {
            ok = _staticVerify(PC_MLDSA87, abi.encodePacked(digest, sig, pk));
        } else {
            ok = _staticVerify(PC_SLHDSA128S, abi.encodePacked(pk, sig, digest));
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
