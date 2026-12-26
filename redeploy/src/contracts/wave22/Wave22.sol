// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

/// @dev PQ precompile verification on xOne 5051.
///      Input layout: publicKey || signature || message (32-byte digest).
///      0x0113 = VERIFY_MLDSA65 (FIPS 204, pk 1,952 B, sig 3,309 B)
///      0x0115 = VERIFY_SLHDSA_SHA2_128S (FIPS 205, pk 32 B, sig 7,856 B)
library PQVerify {
    address internal constant MLDSA65 = address(0x0113);
    address internal constant SLHDSA128S = address(0x0115);

    function verifyMLDSA65(bytes calldata pk, bytes calldata sig, bytes32 digest)
        internal
        view
        returns (bool valid, uint256 precompileGas)
    {
        if (pk.length != 1952 || sig.length != 3309) return (false, 0);
        bytes memory payload = bytes.concat(pk, sig, digest);
        uint256 g0 = gasleft();
        (bool ok, bytes memory ret) = MLDSA65.staticcall(payload);
        precompileGas = g0 - gasleft();
        valid = ok && ret.length == 32 && abi.decode(ret, (uint256)) == 1;
    }

    function verifySLHDSA128S(bytes calldata pk, bytes calldata sig, bytes32 digest)
        internal
        view
        returns (bool valid, uint256 precompileGas)
    {
        if (pk.length != 32 || sig.length != 7856) return (false, 0);
        bytes memory payload = bytes.concat(pk, sig, digest);
        uint256 g0 = gasleft();
        (bool ok, bytes memory ret) = SLHDSA128S.staticcall(payload);
        precompileGas = g0 - gasleft();
        valid = ok && ret.length == 32 && abi.decode(ret, (uint256)) == 1;
    }
}

interface IERC20 {
    function balanceOf(address) external view returns (uint256);
    function transfer(address to, uint256 amount) external returns (bool);
    function transferFrom(address from, address to, uint256 amount) external returns (bool);
}

/// @title W22Collateral — 18-decimal collateral ERC-20 for Wave 22
contract W22Collateral {
    string public constant name = "Wave 22 Collateral";
    string public constant symbol = "W22C";
    uint8 public constant decimals = 18;

    address public immutable owner;
    uint256 public totalSupply;
    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);

    error NotOwner();
    error InsufficientBalance();
    error InsufficientAllowance();

    constructor() {
        owner = address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90);
    }

    function mint(address to, uint256 amount) external {
        if (msg.sender != owner) revert NotOwner();
        totalSupply += amount;
        balanceOf[to] += amount;
        emit Transfer(address(0), to, amount);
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
        uint256 a = allowance[from][msg.sender];
        if (a < value) revert InsufficientAllowance();
        if (a != type(uint256).max) allowance[from][msg.sender] = a - value;
        _transfer(from, to, value);
        return true;
    }

    function _transfer(address from, address to, uint256 value) internal {
        if (balanceOf[from] < value) revert InsufficientBalance();
        balanceOf[from] -= value;
        balanceOf[to] += value;
        emit Transfer(from, to, value);
    }
}

/// @title W22Debt — 6-decimal USD stablecoin debt ERC-20 for Wave 22
contract W22Debt {
    string public constant name = "Wave 22 Debt USD";
    string public constant symbol = "W22D";
    uint8 public constant decimals = 6;

    address public immutable owner;
    uint256 public totalSupply;
    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);

    error NotOwner();
    error InsufficientBalance();
    error InsufficientAllowance();

    constructor() {
        owner = address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90);
    }

    function mint(address to, uint256 amount) external {
        if (msg.sender != owner) revert NotOwner();
        totalSupply += amount;
        balanceOf[to] += amount;
        emit Transfer(address(0), to, amount);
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
        uint256 a = allowance[from][msg.sender];
        if (a < value) revert InsufficientAllowance();
        if (a != type(uint256).max) allowance[from][msg.sender] = a - value;
        _transfer(from, to, value);
        return true;
    }

    function _transfer(address from, address to, uint256 value) internal {
        if (balanceOf[from] < value) revert InsufficientBalance();
        balanceOf[from] -= value;
        balanceOf[to] += value;
        emit Transfer(from, to, value);
    }
}

/// @title PQPullOracle — 2-of-3 ML-DSA-65 (0x0113) Pull Oracle + SLH-DSA-SHA2-128s (0x0115) Circuit-Breaker
/// @notice Stores only keccak256(pubkey) for the 3 ML-DSA-65 publishers and 1 SLH-DSA-SHA2-128s risk guardian.
contract PQPullOracle {
    struct PriceData {
        uint256 price;       // 8 decimals, e.g. $2.00 = 200_000_000
        uint64 publishTime;  // monotonic publisher timestamp
        uint64 updatedAt;    // block.timestamp of update
    }

    address public immutable admin;
    bytes32[3] public publisherKeyHash;
    bytes32 public immutable guardianKeyHash;
    bool public paused;
    uint64 public guardianNonce;
    mapping(bytes32 => PriceData) public feeds;

    event PriceUpdated(
        bytes32 indexed feedId,
        uint256 price,
        uint64 publishTime,
        bool isPQ,
        uint256 precompileGas
    );
    event OraclePausedByGuardian(address indexed relayer, uint64 nonce, uint256 precompileGas);
    event PublisherRotatedAndUnpaused(
        uint8 indexed slot,
        bytes32 oldKeyHash,
        bytes32 newKeyHash,
        address indexed relayer,
        uint64 nonce,
        uint256 precompileGas
    );

    error NotAdmin();
    error OraclePaused();
    error NotPaused();
    error InvalidPrice();
    error StalePublishTime(uint64 provided, uint64 last);
    error InvalidPublisherIndices(uint8 idx0, uint8 idx1);
    error PublisherKeyMismatch(uint8 idx);
    error InvalidMLDSASignature(uint8 idx);
    error InvalidSlot(uint8 slot);
    error ZeroHash();
    error InvalidNonce(uint64 provided, uint64 expected);
    error DeadlineExpired(uint64 deadline, uint256 nowTs);
    error GuardianKeyMismatch();
    error InvalidSLHDSASignature();

    constructor(bytes32[3] memory _publisherKeyHashes, bytes32 _guardianKeyHash) {
        if (
            _publisherKeyHashes[0] == bytes32(0) ||
            _publisherKeyHashes[1] == bytes32(0) ||
            _publisherKeyHashes[2] == bytes32(0) ||
            _guardianKeyHash == bytes32(0)
        ) revert ZeroHash();
        admin = address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90);
        publisherKeyHash = _publisherKeyHashes;
        guardianKeyHash = _guardianKeyHash;
    }

    function priceDigest(bytes32 feedId, uint256 price, uint64 publishTime) public view returns (bytes32) {
        return keccak256(
            abi.encode("XONE_W22_PQ_ORACLE_PRICE_V1", block.chainid, address(this), feedId, price, publishTime)
        );
    }

    function pauseDigest(uint64 nonce, uint64 deadline) public view returns (bytes32) {
        return keccak256(
            abi.encode("XONE_W22_PQ_ORACLE_PAUSE_V1", block.chainid, address(this), nonce, deadline)
        );
    }

    function rotateDigest(uint8 slot, bytes32 newPubkeyHash, uint64 nonce, uint64 deadline)
        public
        view
        returns (bytes32)
    {
        return keccak256(
            abi.encode("XONE_W22_PQ_ORACLE_ROTATE_V1", block.chainid, address(this), slot, newPubkeyHash, nonce, deadline)
        );
    }

    /// @notice Classical admin baseline for apples-to-apples gas & calldata comparison on 5051.
    function updatePriceClassical(bytes32 feedId, uint256 price, uint64 publishTime) external {
        if (msg.sender != admin) revert NotAdmin();
        if (paused) revert OraclePaused();
        if (price == 0) revert InvalidPrice();
        uint64 last = feeds[feedId].publishTime;
        if (publishTime <= last) revert StalePublishTime(publishTime, last);
        feeds[feedId] = PriceData(price, publishTime, uint64(block.timestamp));
        emit PriceUpdated(feedId, price, publishTime, false, 0);
    }

    /// @notice Permissionless 2-of-3 ML-DSA-65 pull price update verified via precompile 0x0113.
    function updatePricePQ(
        bytes32 feedId,
        uint256 price,
        uint64 publishTime,
        uint8[2] calldata pubIdx,
        bytes[2] calldata pubkeys,
        bytes[2] calldata sigs
    ) external {
        if (paused) revert OraclePaused();
        if (price == 0) revert InvalidPrice();
        uint64 last = feeds[feedId].publishTime;
        if (publishTime <= last) revert StalePublishTime(publishTime, last);
        if (pubIdx[0] >= pubIdx[1] || pubIdx[1] >= 3) revert InvalidPublisherIndices(pubIdx[0], pubIdx[1]);

        bytes32 digest = priceDigest(feedId, price, publishTime);
        uint256 totalPcGas = 0;

        for (uint256 i = 0; i < 2; i++) {
            uint8 idx = pubIdx[i];
            if (keccak256(pubkeys[i]) != publisherKeyHash[idx]) revert PublisherKeyMismatch(idx);
            (bool ok, uint256 g) = PQVerify.verifyMLDSA65(pubkeys[i], sigs[i], digest);
            if (!ok) revert InvalidMLDSASignature(idx);
            totalPcGas += g;
        }

        feeds[feedId] = PriceData(price, publishTime, uint64(block.timestamp));
        emit PriceUpdated(feedId, price, publishTime, true, totalPcGas);
    }

    /// @notice Break-glass pause signed by the SLH-DSA-SHA2-128s guardian (0x0115), submittable by any relayer.
    function emergencyPause(
        uint64 nonce,
        uint64 deadline,
        bytes calldata guardianPubkey,
        bytes calldata guardianSig
    ) external {
        if (paused) revert OraclePaused();
        if (nonce != guardianNonce) revert InvalidNonce(nonce, guardianNonce);
        if (block.timestamp > deadline) revert DeadlineExpired(deadline, block.timestamp);
        if (keccak256(guardianPubkey) != guardianKeyHash) revert GuardianKeyMismatch();

        bytes32 digest = pauseDigest(nonce, deadline);
        (bool ok, uint256 pcGas) = PQVerify.verifySLHDSA128S(guardianPubkey, guardianSig, digest);
        if (!ok) revert InvalidSLHDSASignature();

        guardianNonce = nonce + 1;
        paused = true;
        emit OraclePausedByGuardian(msg.sender, nonce, pcGas);
    }

    /// @notice Break-glass unpause and compromised-publisher rotation signed by SLH-DSA-SHA2-128s guardian (0x0115).
    function unpauseAndRotatePublisher(
        uint8 slot,
        bytes32 newPubkeyHash,
        uint64 nonce,
        uint64 deadline,
        bytes calldata guardianPubkey,
        bytes calldata guardianSig
    ) external {
        if (!paused) revert NotPaused();
        if (slot >= 3) revert InvalidSlot(slot);
        if (newPubkeyHash == bytes32(0)) revert ZeroHash();
        if (nonce != guardianNonce) revert InvalidNonce(nonce, guardianNonce);
        if (block.timestamp > deadline) revert DeadlineExpired(deadline, block.timestamp);
        if (keccak256(guardianPubkey) != guardianKeyHash) revert GuardianKeyMismatch();

        bytes32 digest = rotateDigest(slot, newPubkeyHash, nonce, deadline);
        (bool ok, uint256 pcGas) = PQVerify.verifySLHDSA128S(guardianPubkey, guardianSig, digest);
        if (!ok) revert InvalidSLHDSASignature();

        guardianNonce = nonce + 1;
        paused = false;
        bytes32 oldHash = publisherKeyHash[slot];
        publisherKeyHash[slot] = newPubkeyHash;
        emit PublisherRotatedAndUnpaused(slot, oldHash, newPubkeyHash, msg.sender, nonce, pcGas);
    }

    function getPrice(bytes32 feedId) external view returns (uint256 price, uint64 publishTime) {
        PriceData memory d = feeds[feedId];
        return (d.price, d.publishTime);
    }
}

/// @title PQLendingEngine — Collateralized lending with atomic 2-of-3 ML-DSA-65 pull-price liquidations
contract PQLendingEngine {
    uint256 public constant MAX_LTV_BPS = 7500;       // 75.00% max borrow LTV
    uint256 public constant LIQ_THRESHOLD_BPS = 8000; // 80.00% liquidation threshold (collateral < debt * 1.25)
    uint256 public constant LIQ_BONUS_BPS = 500;      // 5.00% liquidation bonus
    uint256 public constant BPS = 10000;

    PQPullOracle public immutable oracle;
    IERC20 public immutable collateralToken; // 18 decimals
    IERC20 public immutable debtToken;       // 6 decimals
    bytes32 public immutable feedId;

    mapping(address => uint256) public collateralOf;
    mapping(address => uint256) public debtOf;

    event CollateralDeposited(address indexed user, uint256 amount);
    event DebtBorrowed(address indexed user, uint256 amount, uint256 oraclePrice);
    event LiquidatedWithPQPrice(
        address indexed borrower,
        address indexed liquidator,
        uint256 repayDebt,
        uint256 seizedCollateral,
        uint256 newPrice,
        uint64 publishTime
    );

    error ZeroAmount();
    error OraclePriceUnset();
    error OracleIsPaused();
    error ExceedsMaxLTV(uint256 newDebt, uint256 maxDebt);
    error InvalidRepayAmount();
    error PositionHealthy(uint256 debt, uint256 collateralValueUsd6);

    constructor(address _oracle, address _collateralToken, address _debtToken, bytes32 _feedId) {
        oracle = PQPullOracle(_oracle);
        collateralToken = IERC20(_collateralToken);
        debtToken = IERC20(_debtToken);
        feedId = _feedId;
    }

    function depositCollateral(uint256 amount) external {
        if (amount == 0) revert ZeroAmount();
        require(collateralToken.transferFrom(msg.sender, address(this), amount), "transferFrom");
        collateralOf[msg.sender] += amount;
        emit CollateralDeposited(msg.sender, amount);
    }

    function borrow(uint256 debtAmount) external {
        if (debtAmount == 0) revert ZeroAmount();
        if (oracle.paused()) revert OracleIsPaused();
        (uint256 price,) = oracle.getPrice(feedId);
        if (price == 0) revert OraclePriceUnset();

        uint256 newDebt = debtOf[msg.sender] + debtAmount;
        // collateral (18 dec) * price (8 dec) / 1e20 = USD value in 6 decimals (matching W22D)
        uint256 collValueUsd6 = (collateralOf[msg.sender] * price) / 1e20;
        uint256 maxDebt = (collValueUsd6 * MAX_LTV_BPS) / BPS;
        if (newDebt > maxDebt) revert ExceedsMaxLTV(newDebt, maxDebt);

        debtOf[msg.sender] = newDebt;
        require(debtToken.transfer(msg.sender, debtAmount), "transfer");
        emit DebtBorrowed(msg.sender, debtAmount, price);
    }

    /// @notice Atomically updates PQPullOracle with a fresh 2-of-3 ML-DSA-65 price report and liquidates
    ///         the borrower in a single transaction if the updated price pushes LTV above 80%.
    function liquidateWithPQPrice(
        address borrower,
        uint256 repayDebt,
        uint256 newPrice,
        uint64 publishTime,
        uint8[2] calldata pubIdx,
        bytes[2] calldata pubkeys,
        bytes[2] calldata sigs
    ) external {
        oracle.updatePricePQ(feedId, newPrice, publishTime, pubIdx, pubkeys, sigs);

        uint256 curDebt = debtOf[borrower];
        if (repayDebt == 0 || repayDebt > curDebt) revert InvalidRepayAmount();

        uint256 curColl = collateralOf[borrower];
        uint256 collValueUsd6 = (curColl * newPrice) / 1e20;
        if (curDebt * BPS <= collValueUsd6 * LIQ_THRESHOLD_BPS) {
            revert PositionHealthy(curDebt, collValueUsd6);
        }

        uint256 seize = (repayDebt * 1e20 * (BPS + LIQ_BONUS_BPS)) / (newPrice * BPS);
        if (seize > curColl) seize = curColl;

        debtOf[borrower] = curDebt - repayDebt;
        collateralOf[borrower] = curColl - seize;

        require(debtToken.transferFrom(msg.sender, address(this), repayDebt), "repay");
        require(collateralToken.transfer(msg.sender, seize), "seize");
        emit LiquidatedWithPQPrice(borrower, msg.sender, repayDebt, seize, newPrice, publishTime);
    }

    function positionHealth(address borrower)
        external
        view
        returns (uint256 collateral, uint256 debt, uint256 price, uint256 ltvBps)
    {
        collateral = collateralOf[borrower];
        debt = debtOf[borrower];
        (price,) = oracle.getPrice(feedId);
        if (collateral > 0 && price > 0) {
            uint256 collValueUsd6 = (collateral * price) / 1e20;
            ltvBps = collValueUsd6 > 0 ? (debt * BPS) / collValueUsd6 : type(uint256).max;
        }
    }
}
