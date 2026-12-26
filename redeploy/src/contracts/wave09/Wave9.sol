// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

// ============================================================================
// TRACK 1: Liquid Staking Token (stXDC) + Withdrawal Queue
// ============================================================================
contract LiquidStakingXDC {
    string public constant name = "Staked XDC";
    string public constant symbol = "stXDC";
    uint8 public constant decimals = 18;

    address public immutable admin;
    uint256 public immutable withdrawalDelay;

    uint256 public totalSupply;
    uint256 public totalPooledXDC;
    uint256 public totalQueuedXDC;
    uint256 public nextTicketId;

    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    struct WithdrawalTicket {
        address owner;
        uint256 sharesBurned;
        uint256 xdcAmount;
        uint256 unlockTime;
        bool claimed;
    }
    mapping(uint256 => WithdrawalTicket) public tickets;

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);
    event Staked(address indexed user, uint256 xdcIn, uint256 sharesOut, uint256 exchangeRateE18);
    event RewardsAccrued(address indexed sender, uint256 rewardAmount, uint256 newTotalPooled, uint256 exchangeRateE18);
    event WithdrawalRequested(uint256 indexed ticketId, address indexed owner, uint256 sharesBurned, uint256 xdcAmount, uint256 unlockTime);
    event WithdrawalClaimed(uint256 indexed ticketId, address indexed owner, uint256 xdcAmount);

    error ZeroAmount();
    error InsufficientBalance();
    error InsufficientAllowance();
    error NotTicketOwner();
    error TicketAlreadyClaimed();
    error WithdrawalLocked(uint256 unlockTime, uint256 nowTs);
    error TransferFailed();

    constructor(uint256 _withdrawalDelay) {
        admin = address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90);
        withdrawalDelay = _withdrawalDelay;
    }

    function exchangeRate() public view returns (uint256) {
        if (totalSupply == 0) return 1e18;
        return (totalPooledXDC * 1e18) / totalSupply;
    }

    function stake() external payable returns (uint256 shares) {
        if (msg.value == 0) revert ZeroAmount();
        if (totalSupply == 0 || totalPooledXDC == 0) {
            shares = msg.value;
        } else {
            shares = (msg.value * totalSupply) / totalPooledXDC;
        }
        if (shares == 0) revert ZeroAmount();
        totalPooledXDC += msg.value;
        totalSupply += shares;
        balanceOf[msg.sender] += shares;
        emit Transfer(address(0), msg.sender, shares);
        emit Staked(msg.sender, msg.value, shares, exchangeRate());
    }

    function accrueRewards() external payable {
        if (msg.value == 0) revert ZeroAmount();
        totalPooledXDC += msg.value;
        emit RewardsAccrued(msg.sender, msg.value, totalPooledXDC, exchangeRate());
    }

    function requestWithdrawal(uint256 shares) external returns (uint256 ticketId) {
        if (shares == 0) revert ZeroAmount();
        if (balanceOf[msg.sender] < shares) revert InsufficientBalance();
        uint256 xdcAmount = (shares * totalPooledXDC) / totalSupply;
        if (xdcAmount == 0) revert ZeroAmount();

        balanceOf[msg.sender] -= shares;
        totalSupply -= shares;
        totalPooledXDC -= xdcAmount;
        totalQueuedXDC += xdcAmount;

        ticketId = ++nextTicketId;
        uint256 unlockTime = block.timestamp + withdrawalDelay;
        tickets[ticketId] = WithdrawalTicket({
            owner: msg.sender,
            sharesBurned: shares,
            xdcAmount: xdcAmount,
            unlockTime: unlockTime,
            claimed: false
        });

        emit Transfer(msg.sender, address(0), shares);
        emit WithdrawalRequested(ticketId, msg.sender, shares, xdcAmount, unlockTime);
    }

    function claimWithdrawal(uint256 ticketId) external {
        WithdrawalTicket storage t = tickets[ticketId];
        if (t.owner != msg.sender) revert NotTicketOwner();
        if (t.claimed) revert TicketAlreadyClaimed();
        if (block.timestamp < t.unlockTime) revert WithdrawalLocked(t.unlockTime, block.timestamp);

        t.claimed = true;
        uint256 amount = t.xdcAmount;
        totalQueuedXDC -= amount;
        (bool ok, ) = msg.sender.call{value: amount}("");
        if (!ok) revert TransferFailed();
        emit WithdrawalClaimed(ticketId, msg.sender, amount);
    }

    function approve(address spender, uint256 value) external returns (bool) {
        allowance[msg.sender][spender] = value;
        emit Approval(msg.sender, spender, value);
        return true;
    }

    function transfer(address to, uint256 value) external returns (bool) {
        if (balanceOf[msg.sender] < value) revert InsufficientBalance();
        balanceOf[msg.sender] -= value;
        balanceOf[to] += value;
        emit Transfer(msg.sender, to, value);
        return true;
    }

    function transferFrom(address from, address to, uint256 value) external returns (bool) {
        if (allowance[from][msg.sender] < value) revert InsufficientAllowance();
        if (balanceOf[from] < value) revert InsufficientBalance();
        allowance[from][msg.sender] -= value;
        balanceOf[from] -= value;
        balanceOf[to] += value;
        emit Transfer(from, to, value);
        return true;
    }
}

// ============================================================================
// TRACK 2: Overcollateralized Stablecoin CDP Vault + Stability Pool
// ============================================================================
contract PUSDStablecoin {
    string public constant name = "PQ USD Stablecoin";
    string public constant symbol = "PUSD";
    uint8 public constant decimals = 18;

    address public immutable deployer;
    address public vault;

    uint256 public totalSupply;
    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);

    error OnlyDeployer();
    error OnlyVault();
    error VaultAlreadySet();
    error InsufficientBalance();
    error InsufficientAllowance();

    constructor() {
        deployer = address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90);
    }

    function setVault(address _vault) external {
        if (msg.sender != deployer) revert OnlyDeployer();
        if (vault != address(0)) revert VaultAlreadySet();
        vault = _vault;
    }

    function mint(address to, uint256 amount) external {
        if (msg.sender != vault) revert OnlyVault();
        totalSupply += amount;
        balanceOf[to] += amount;
        emit Transfer(address(0), to, amount);
    }

    function burn(address from, uint256 amount) external {
        if (msg.sender != vault) revert OnlyVault();
        if (balanceOf[from] < amount) revert InsufficientBalance();
        balanceOf[from] -= amount;
        totalSupply -= amount;
        emit Transfer(from, address(0), amount);
    }

    function approve(address spender, uint256 amount) external returns (bool) {
        allowance[msg.sender][spender] = amount;
        emit Approval(msg.sender, spender, amount);
        return true;
    }

    function transfer(address to, uint256 amount) external returns (bool) {
        if (balanceOf[msg.sender] < amount) revert InsufficientBalance();
        balanceOf[msg.sender] -= amount;
        balanceOf[to] += amount;
        emit Transfer(msg.sender, to, amount);
        return true;
    }

    function transferFrom(address from, address to, uint256 amount) external returns (bool) {
        if (allowance[from][msg.sender] < amount) revert InsufficientAllowance();
        if (balanceOf[from] < amount) revert InsufficientBalance();
        allowance[from][msg.sender] -= amount;
        balanceOf[from] -= amount;
        balanceOf[to] += amount;
        emit Transfer(from, to, amount);
        return true;
    }
}

contract CDPVault {
    uint256 public constant MIN_CR_BPS = 15000;       // 150%
    uint256 public constant LIQ_CR_BPS = 11000;       // 110%
    uint256 public constant LIQ_GAS_COMP_BPS = 200;   // 2% liquidator bonus

    PUSDStablecoin public immutable pusd;
    address public immutable oracle;
    uint256 public xdcPriceE8;

    struct Vault {
        uint256 collateral;
        uint256 debt;
    }
    mapping(address => Vault) public vaults;

    uint256 public totalSPDeposits;
    mapping(address => uint256) public spDeposits;
    mapping(address => uint256) public spCollateralGains;
    address[] public spDepositors;
    mapping(address => bool) public isSPDepositor;

    event PriceUpdated(uint256 oldPriceE8, uint256 newPriceE8);
    event CollateralDeposited(address indexed owner, uint256 amount, uint256 totalCollateral);
    event PUSDMinted(address indexed owner, uint256 amount, uint256 totalDebt, uint256 crBps);
    event PUSDRepaid(address indexed owner, uint256 amount, uint256 remainingDebt);
    event CollateralWithdrawn(address indexed owner, uint256 amount, uint256 remainingCollateral);
    event StabilityPoolDeposited(address indexed depositor, uint256 amount, uint256 totalSPDeposits);
    event VaultLiquidated(
        address indexed target,
        address indexed liquidator,
        uint256 debtAbsorbed,
        uint256 collateralSeized,
        uint256 spGain,
        uint256 liquidatorBonus
    );
    event CollateralGainClaimed(address indexed depositor, uint256 amount);

    error OnlyOracle();
    error ZeroAmount();
    error Undercollateralized(uint256 crBps, uint256 minBps);
    error VaultHealthy(uint256 crBps, uint256 liqBps);
    error NoDebt();
    error InsufficientCollateral();
    error InsufficientStabilityPool(uint256 available, uint256 needed);
    error TransferFailed();

    constructor(address _pusd, uint256 _initialPriceE8) {
        pusd = PUSDStablecoin(_pusd);
        oracle = address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90);
        xdcPriceE8 = _initialPriceE8;
    }

    function setPrice(uint256 newPriceE8) external {
        if (msg.sender != oracle) revert OnlyOracle();
        if (newPriceE8 == 0) revert ZeroAmount();
        uint256 old = xdcPriceE8;
        xdcPriceE8 = newPriceE8;
        emit PriceUpdated(old, newPriceE8);
    }

    function collateralRatioBps(address owner) public view returns (uint256) {
        Vault memory v = vaults[owner];
        if (v.debt == 0) return type(uint256).max;
        return (v.collateral * xdcPriceE8 * 10000) / (v.debt * 1e8);
    }

    function depositCollateral() external payable {
        if (msg.value == 0) revert ZeroAmount();
        vaults[msg.sender].collateral += msg.value;
        emit CollateralDeposited(msg.sender, msg.value, vaults[msg.sender].collateral);
    }

    function mintPUSD(uint256 amount) external {
        if (amount == 0) revert ZeroAmount();
        vaults[msg.sender].debt += amount;
        uint256 cr = collateralRatioBps(msg.sender);
        if (cr < MIN_CR_BPS) revert Undercollateralized(cr, MIN_CR_BPS);
        pusd.mint(msg.sender, amount);
        emit PUSDMinted(msg.sender, amount, vaults[msg.sender].debt, cr);
    }

    function repayPUSD(uint256 amount) external {
        if (amount == 0) revert ZeroAmount();
        Vault storage v = vaults[msg.sender];
        uint256 pay = amount > v.debt ? v.debt : amount;
        if (pay == 0) revert NoDebt();
        v.debt -= pay;
        pusd.burn(msg.sender, pay);
        emit PUSDRepaid(msg.sender, pay, v.debt);
    }

    function withdrawCollateral(uint256 amount) external {
        if (amount == 0) revert ZeroAmount();
        Vault storage v = vaults[msg.sender];
        if (v.collateral < amount) revert InsufficientCollateral();
        v.collateral -= amount;
        if (v.debt > 0) {
            uint256 cr = collateralRatioBps(msg.sender);
            if (cr < MIN_CR_BPS) revert Undercollateralized(cr, MIN_CR_BPS);
        }
        (bool ok, ) = msg.sender.call{value: amount}("");
        if (!ok) revert TransferFailed();
        emit CollateralWithdrawn(msg.sender, amount, v.collateral);
    }

    function depositToStabilityPool(uint256 amount) external {
        if (amount == 0) revert ZeroAmount();
        require(pusd.transferFrom(msg.sender, address(this), amount), "pusd transfer failed");
        if (!isSPDepositor[msg.sender]) {
            isSPDepositor[msg.sender] = true;
            spDepositors.push(msg.sender);
        }
        spDeposits[msg.sender] += amount;
        totalSPDeposits += amount;
        emit StabilityPoolDeposited(msg.sender, amount, totalSPDeposits);
    }

    function liquidate(address target) external {
        Vault storage v = vaults[target];
        if (v.debt == 0) revert NoDebt();
        uint256 cr = collateralRatioBps(target);
        if (cr >= LIQ_CR_BPS) revert VaultHealthy(cr, LIQ_CR_BPS);

        uint256 debtToAbsorb = v.debt;
        uint256 colSeized = v.collateral;
        if (totalSPDeposits < debtToAbsorb) {
            revert InsufficientStabilityPool(totalSPDeposits, debtToAbsorb);
        }

        uint256 liqBonus = (colSeized * LIQ_GAS_COMP_BPS) / 10000;
        uint256 spGain = colSeized - liqBonus;

        uint256 snapTotal = totalSPDeposits;
        uint256 remainingDebt = debtToAbsorb;
        uint256 remainingGain = spGain;
        uint256 len = spDepositors.length;
        for (uint256 i = 0; i < len; i++) {
            address dep = spDepositors[i];
            uint256 d = spDeposits[dep];
            if (d == 0) continue;
            uint256 debtShare = (i == len - 1) ? remainingDebt : (debtToAbsorb * d) / snapTotal;
            if (debtShare > d) debtShare = d;
            uint256 gainShare = (i == len - 1) ? remainingGain : (spGain * d) / snapTotal;
            spDeposits[dep] = d - debtShare;
            spCollateralGains[dep] += gainShare;
            remainingDebt -= debtShare;
            remainingGain -= gainShare;
        }
        totalSPDeposits = snapTotal - debtToAbsorb;

        v.collateral = 0;
        v.debt = 0;

        pusd.burn(address(this), debtToAbsorb);
        (bool ok, ) = msg.sender.call{value: liqBonus}("");
        if (!ok) revert TransferFailed();

        emit VaultLiquidated(target, msg.sender, debtToAbsorb, colSeized, spGain, liqBonus);
    }

    function claimCollateralGain() external {
        uint256 gain = spCollateralGains[msg.sender];
        if (gain == 0) revert ZeroAmount();
        spCollateralGains[msg.sender] = 0;
        (bool ok, ) = msg.sender.call{value: gain}("");
        if (!ok) revert TransferFailed();
        emit CollateralGainClaimed(msg.sender, gain);
    }
}

// ============================================================================
// TRACK 3: Binary Prediction Market / Conditional Tokens
// ============================================================================
contract MockPUSDC {
    string public constant name = "Prediction USDC";
    string public constant symbol = "pUSDC";
    uint8 public constant decimals = 18;

    address public immutable minter;
    uint256 public totalSupply;
    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);

    constructor() {
        minter = address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90);
    }

    function mint(address to, uint256 amount) external {
        require(msg.sender == minter, "only minter");
        totalSupply += amount;
        balanceOf[to] += amount;
        emit Transfer(address(0), to, amount);
    }

    function approve(address spender, uint256 amount) external returns (bool) {
        allowance[msg.sender][spender] = amount;
        emit Approval(msg.sender, spender, amount);
        return true;
    }

    function transfer(address to, uint256 amount) external returns (bool) {
        require(balanceOf[msg.sender] >= amount, "bal");
        balanceOf[msg.sender] -= amount;
        balanceOf[to] += amount;
        emit Transfer(msg.sender, to, amount);
        return true;
    }

    function transferFrom(address from, address to, uint256 amount) external returns (bool) {
        require(allowance[from][msg.sender] >= amount, "allow");
        require(balanceOf[from] >= amount, "bal");
        allowance[from][msg.sender] -= amount;
        balanceOf[from] -= amount;
        balanceOf[to] += amount;
        emit Transfer(from, to, amount);
        return true;
    }
}

contract BinaryPredictionMarket {
    enum Outcome {
        Unresolved,
        Yes,
        No
    }

    struct Market {
        string question;
        address oracle;
        Outcome resolvedOutcome;
        uint256 totalCollateral;
        uint256 yesPool;
        uint256 noPool;
    }

    MockPUSDC public immutable collateralToken;
    uint256 public nextMarketId;
    mapping(uint256 => Market) public markets;
    mapping(uint256 => mapping(address => uint256)) public yesShares;
    mapping(uint256 => mapping(address => uint256)) public noShares;

    event MarketCreated(uint256 indexed marketId, string question, address indexed oracle);
    event PositionSplit(uint256 indexed marketId, address indexed user, uint256 amount);
    event PositionMerged(uint256 indexed marketId, address indexed user, uint256 amount);
    event PoolSeeded(uint256 indexed marketId, address indexed provider, uint256 amount);
    event OutcomeSwapped(uint256 indexed marketId, address indexed trader, bool noToYes, uint256 amountIn, uint256 amountOut);
    event MarketResolved(uint256 indexed marketId, Outcome outcome);
    event WinningRedeemed(uint256 indexed marketId, address indexed user, Outcome outcome, uint256 payout);

    error MarketAlreadyResolved();
    error MarketNotResolved();
    error OnlyOracle();
    error InvalidOutcome();
    error InsufficientShares();
    error SlippageExceeded();
    error NoWinningShares();

    constructor(address _collateral) {
        collateralToken = MockPUSDC(_collateral);
    }

    function createMarket(string calldata question, address oracle) external returns (uint256 marketId) {
        marketId = ++nextMarketId;
        markets[marketId] = Market({
            question: question,
            oracle: oracle,
            resolvedOutcome: Outcome.Unresolved,
            totalCollateral: 0,
            yesPool: 0,
            noPool: 0
        });
        emit MarketCreated(marketId, question, oracle);
    }

    function splitPosition(uint256 marketId, uint256 amount) external {
        Market storage m = markets[marketId];
        if (m.resolvedOutcome != Outcome.Unresolved) revert MarketAlreadyResolved();
        require(collateralToken.transferFrom(msg.sender, address(this), amount), "transferFrom");
        m.totalCollateral += amount;
        yesShares[marketId][msg.sender] += amount;
        noShares[marketId][msg.sender] += amount;
        emit PositionSplit(marketId, msg.sender, amount);
    }

    function mergePosition(uint256 marketId, uint256 amount) external {
        Market storage m = markets[marketId];
        if (m.resolvedOutcome != Outcome.Unresolved) revert MarketAlreadyResolved();
        if (yesShares[marketId][msg.sender] < amount || noShares[marketId][msg.sender] < amount) {
            revert InsufficientShares();
        }
        yesShares[marketId][msg.sender] -= amount;
        noShares[marketId][msg.sender] -= amount;
        m.totalCollateral -= amount;
        require(collateralToken.transfer(msg.sender, amount), "transfer");
        emit PositionMerged(marketId, msg.sender, amount);
    }

    function seedPool(uint256 marketId, uint256 amount) external {
        Market storage m = markets[marketId];
        if (m.resolvedOutcome != Outcome.Unresolved) revert MarketAlreadyResolved();
        if (yesShares[marketId][msg.sender] < amount || noShares[marketId][msg.sender] < amount) {
            revert InsufficientShares();
        }
        yesShares[marketId][msg.sender] -= amount;
        noShares[marketId][msg.sender] -= amount;
        m.yesPool += amount;
        m.noPool += amount;
        emit PoolSeeded(marketId, msg.sender, amount);
    }

    function swapNoForYes(uint256 marketId, uint256 noIn, uint256 minYesOut) external returns (uint256 yesOut) {
        Market storage m = markets[marketId];
        if (m.resolvedOutcome != Outcome.Unresolved) revert MarketAlreadyResolved();
        if (noShares[marketId][msg.sender] < noIn) revert InsufficientShares();
        yesOut = (noIn * m.yesPool) / (m.noPool + noIn);
        if (yesOut < minYesOut) revert SlippageExceeded();
        noShares[marketId][msg.sender] -= noIn;
        m.noPool += noIn;
        m.yesPool -= yesOut;
        yesShares[marketId][msg.sender] += yesOut;
        emit OutcomeSwapped(marketId, msg.sender, true, noIn, yesOut);
    }

    function swapYesForNo(uint256 marketId, uint256 yesIn, uint256 minNoOut) external returns (uint256 noOut) {
        Market storage m = markets[marketId];
        if (m.resolvedOutcome != Outcome.Unresolved) revert MarketAlreadyResolved();
        if (yesShares[marketId][msg.sender] < yesIn) revert InsufficientShares();
        noOut = (yesIn * m.noPool) / (m.yesPool + yesIn);
        if (noOut < minNoOut) revert SlippageExceeded();
        yesShares[marketId][msg.sender] -= yesIn;
        m.yesPool += yesIn;
        m.noPool -= noOut;
        noShares[marketId][msg.sender] += noOut;
        emit OutcomeSwapped(marketId, msg.sender, false, yesIn, noOut);
    }

    function resolve(uint256 marketId, Outcome outcome) external {
        Market storage m = markets[marketId];
        if (msg.sender != m.oracle) revert OnlyOracle();
        if (m.resolvedOutcome != Outcome.Unresolved) revert MarketAlreadyResolved();
        if (outcome != Outcome.Yes && outcome != Outcome.No) revert InvalidOutcome();
        m.resolvedOutcome = outcome;
        emit MarketResolved(marketId, outcome);
    }

    function redeem(uint256 marketId) external returns (uint256 payout) {
        Market storage m = markets[marketId];
        if (m.resolvedOutcome == Outcome.Unresolved) revert MarketNotResolved();
        if (m.resolvedOutcome == Outcome.Yes) {
            payout = yesShares[marketId][msg.sender];
            if (payout == 0) revert NoWinningShares();
            yesShares[marketId][msg.sender] = 0;
        } else {
            payout = noShares[marketId][msg.sender];
            if (payout == 0) revert NoWinningShares();
            noShares[marketId][msg.sender] = 0;
        }
        m.totalCollateral -= payout;
        require(collateralToken.transfer(msg.sender, payout), "transfer");
        emit WinningRedeemed(marketId, msg.sender, m.resolvedOutcome, payout);
    }
}

// ============================================================================
// SHARED TARGET COUNTER FOR TRACK 4 & TRACK 5
// ============================================================================
contract Wave9TargetCounter {
    uint256 public count;
    address public lastCaller;

    event CounterIncremented(address indexed caller, uint256 delta, uint256 newCount);

    function increment(uint256 delta) external returns (uint256) {
        count += delta;
        lastCaller = msg.sender;
        emit CounterIncremented(msg.sender, delta, count);
        return count;
    }
}

// ============================================================================
// TRACK 4: Dual-Scheme PQ Social Recovery Wallet (0x0113 ML-DSA-65 + 0x0115 SLH-DSA-128s)
// Uses EIP-8037 pubkey-hash storage (bytes32) with full pubkey passed in calldata.
// ============================================================================
contract DualPQRecoveryWallet {
    address public constant MLDSA65 = address(0x0113);
    address public constant SLHDSA128S = address(0x0115);

    bytes32 public constant DOMAIN_TYPEHASH =
        keccak256("EIP712Domain(string name,string version,uint256 chainId,address verifyingContract)");
    bytes32 public constant EXEC_TYPEHASH =
        keccak256("DualPQExec(address to,uint256 value,bytes32 dataHash,uint256 nonce)");
    bytes32 public constant RECOVER_TYPEHASH =
        keccak256("DualPQRecover(bytes32 newOwnerKeyHash,uint256 recoveryNonce)");
    bytes32 public constant CANCEL_TYPEHASH =
        keccak256("DualPQCancel(uint256 recoveryNonce)");

    bytes32 public immutable DOMAIN_SEPARATOR;
    uint256 public immutable recoveryDelay;

    bytes32 public ownerKeyHash;     // keccak256(1,952-byte ML-DSA-65 pubkey)
    bytes32 public guardianKeyHash;  // keccak256(32-byte SLH-DSA-SHA2-128s pubkey)

    uint256 public execNonce;
    uint256 public recoveryNonce;

    struct PendingRecovery {
        bytes32 newOwnerKeyHash;
        uint256 readyAt;
        bool active;
    }
    PendingRecovery public pendingRecovery;

    event ExecutedWithMLDSA(uint256 indexed nonce, address indexed to, uint256 value, bytes32 digest);
    event RecoveryInitiated(uint256 indexed recoveryNonce, bytes32 indexed newOwnerKeyHash, uint256 readyAt, bytes32 digest);
    event RecoveryCancelled(uint256 indexed recoveryNonce, bytes32 digest);
    event OwnerKeyRotated(bytes32 indexed oldKeyHash, bytes32 indexed newKeyHash);

    error InvalidNonce();
    error InvalidOwnerKey();
    error InvalidGuardianKey();
    error InvalidMLDSASignature();
    error InvalidSLHDSASignature();
    error TargetCallFailed();
    error NoActiveRecovery();
    error RecoveryTimelockActive(uint256 readyAt, uint256 nowTs);

    constructor(bytes32 _ownerKeyHash, bytes32 _guardianKeyHash, uint256 _recoveryDelay) {
        ownerKeyHash = _ownerKeyHash;
        guardianKeyHash = _guardianKeyHash;
        recoveryDelay = _recoveryDelay;
        DOMAIN_SEPARATOR = keccak256(
            abi.encode(DOMAIN_TYPEHASH, keccak256("DualPQRecoveryWallet"), keccak256("1"), block.chainid, address(this))
        );
    }

    receive() external payable {}

    function getExecDigest(address to, uint256 value, bytes calldata data, uint256 _nonce) public view returns (bytes32) {
        bytes32 structHash = keccak256(abi.encode(EXEC_TYPEHASH, to, value, keccak256(data), _nonce));
        return keccak256(abi.encodePacked("\x19\x01", DOMAIN_SEPARATOR, structHash));
    }

    function getRecoveryDigest(bytes32 newOwnerKeyHash, uint256 _rNonce) public view returns (bytes32) {
        bytes32 structHash = keccak256(abi.encode(RECOVER_TYPEHASH, newOwnerKeyHash, _rNonce));
        return keccak256(abi.encodePacked("\x19\x01", DOMAIN_SEPARATOR, structHash));
    }

    function getCancelDigest(uint256 _rNonce) public view returns (bytes32) {
        bytes32 structHash = keccak256(abi.encode(CANCEL_TYPEHASH, _rNonce));
        return keccak256(abi.encodePacked("\x19\x01", DOMAIN_SEPARATOR, structHash));
    }

    function _verifyMLDSA(bytes32 digest, bytes calldata mlPk, bytes calldata mlSig) internal view {
        if (mlPk.length != 1952 || keccak256(mlPk) != ownerKeyHash) revert InvalidOwnerKey();
        if (mlSig.length != 3309) revert InvalidMLDSASignature();
        (bool ok, bytes memory ret) = MLDSA65.staticcall(bytes.concat(mlPk, mlSig, digest));
        if (!ok || ret.length != 32 || abi.decode(ret, (uint256)) != 1) revert InvalidMLDSASignature();
    }

    function _verifySLHDSA(bytes32 digest, bytes calldata slhPk, bytes calldata slhSig) internal view {
        if (slhPk.length != 32 || keccak256(slhPk) != guardianKeyHash) revert InvalidGuardianKey();
        if (slhSig.length != 7856) revert InvalidSLHDSASignature();
        (bool ok, bytes memory ret) = SLHDSA128S.staticcall(bytes.concat(slhPk, slhSig, digest));
        if (!ok || ret.length != 32 || abi.decode(ret, (uint256)) != 1) revert InvalidSLHDSASignature();
    }

    function executeWithMLDSA(
        address to,
        uint256 value,
        bytes calldata data,
        uint256 _nonce,
        bytes calldata mlPk,
        bytes calldata mlSig
    ) external returns (bytes memory result) {
        if (_nonce != execNonce) revert InvalidNonce();
        bytes32 digest = getExecDigest(to, value, data, _nonce);
        _verifyMLDSA(digest, mlPk, mlSig);
        execNonce = _nonce + 1;
        bool ok;
        (ok, result) = to.call{value: value}(data);
        if (!ok) revert TargetCallFailed();
        emit ExecutedWithMLDSA(_nonce, to, value, digest);
    }

    function initiateRecoveryWithSLHDSA(
        bytes32 newOwnerKeyHash,
        uint256 _rNonce,
        bytes calldata slhPk,
        bytes calldata slhSig
    ) external {
        if (_rNonce != recoveryNonce) revert InvalidNonce();
        bytes32 digest = getRecoveryDigest(newOwnerKeyHash, _rNonce);
        _verifySLHDSA(digest, slhPk, slhSig);
        recoveryNonce = _rNonce + 1;
        uint256 readyAt = block.timestamp + recoveryDelay;
        pendingRecovery = PendingRecovery({
            newOwnerKeyHash: newOwnerKeyHash,
            readyAt: readyAt,
            active: true
        });
        emit RecoveryInitiated(_rNonce, newOwnerKeyHash, readyAt, digest);
    }

    function cancelRecoveryWithMLDSA(
        uint256 _rNonce,
        bytes calldata mlPk,
        bytes calldata mlSig
    ) external {
        if (!pendingRecovery.active) revert NoActiveRecovery();
        if (_rNonce != recoveryNonce) revert InvalidNonce();
        bytes32 digest = getCancelDigest(_rNonce);
        _verifyMLDSA(digest, mlPk, mlSig);
        recoveryNonce = _rNonce + 1;
        delete pendingRecovery;
        emit RecoveryCancelled(_rNonce, digest);
    }

    function finalizeRecovery() external {
        if (!pendingRecovery.active) revert NoActiveRecovery();
        if (block.timestamp < pendingRecovery.readyAt) {
            revert RecoveryTimelockActive(pendingRecovery.readyAt, block.timestamp);
        }
        bytes32 oldKey = ownerKeyHash;
        bytes32 newKey = pendingRecovery.newOwnerKeyHash;
        ownerKeyHash = newKey;
        delete pendingRecovery;
        emit OwnerKeyRotated(oldKey, newKey);
    }
}

// ============================================================================
// TRACK 5: ERC-7579 Modular Smart Account + PQ Validator & Batch Executor
// ============================================================================
interface IERC7579Module {
    function onInstall(bytes calldata data) external;
    function onUninstall(bytes calldata data) external;
    function isModuleType(uint256 moduleTypeId) external view returns (bool);
}

interface IPQValidatorModule is IERC7579Module {
    function validatePQ(address account, bytes32 digest, bytes calldata mlPk, bytes calldata mlSig) external view returns (bool);
}

interface IERC7579Account {
    function executeFromExecutor(bytes32 mode, bytes calldata executionCalldata) external returns (bytes[] memory);
}

contract PQMLDSAValidatorModule is IPQValidatorModule {
    address public constant MLDSA65 = address(0x0113);
    mapping(address => bytes32) public accountKeyHash;

    event ValidatorInstalled(address indexed account, bytes32 indexed keyHash);
    event ValidatorUninstalled(address indexed account);

    function onInstall(bytes calldata data) external override {
        bytes32 kh = abi.decode(data, (bytes32));
        accountKeyHash[msg.sender] = kh;
        emit ValidatorInstalled(msg.sender, kh);
    }

    function onUninstall(bytes calldata) external override {
        delete accountKeyHash[msg.sender];
        emit ValidatorUninstalled(msg.sender);
    }

    function isModuleType(uint256 moduleTypeId) external pure override returns (bool) {
        return moduleTypeId == 1;
    }

    function validatePQ(
        address account,
        bytes32 digest,
        bytes calldata mlPk,
        bytes calldata mlSig
    ) external view override returns (bool) {
        bytes32 kh = accountKeyHash[account];
        if (kh == bytes32(0) || mlPk.length != 1952 || keccak256(mlPk) != kh || mlSig.length != 3309) {
            return false;
        }
        (bool ok, bytes memory ret) = MLDSA65.staticcall(bytes.concat(mlPk, mlSig, digest));
        return ok && ret.length == 32 && abi.decode(ret, (uint256)) == 1;
    }
}

contract BatchExecutorModule is IERC7579Module {
    mapping(address => bool) public installed;

    event ExecutorInstalled(address indexed account);
    event ExecutorUninstalled(address indexed account);
    event BatchRelayed(address indexed account, address indexed caller, bytes32 mode);

    function onInstall(bytes calldata) external override {
        installed[msg.sender] = true;
        emit ExecutorInstalled(msg.sender);
    }

    function onUninstall(bytes calldata) external override {
        installed[msg.sender] = false;
        emit ExecutorUninstalled(msg.sender);
    }

    function isModuleType(uint256 moduleTypeId) external pure override returns (bool) {
        return moduleTypeId == 2;
    }

    function executeBatchOnAccount(
        address account,
        bytes32 mode,
        bytes calldata executionCalldata
    ) external returns (bytes[] memory results) {
        results = IERC7579Account(account).executeFromExecutor(mode, executionCalldata);
        emit BatchRelayed(account, msg.sender, mode);
    }
}

contract ERC7579Account is IERC7579Account {
    uint256 public constant MODULE_TYPE_VALIDATOR = 1;
    uint256 public constant MODULE_TYPE_EXECUTOR = 2;
    bytes32 public constant MODE_BATCH = bytes32(uint256(1));

    bytes32 public constant DOMAIN_TYPEHASH =
        keccak256("EIP712Domain(string name,string version,uint256 chainId,address verifyingContract)");
    bytes32 public constant VALIDATED_EXEC_TYPEHASH =
        keccak256("ERC7579ValidatedExec(address validator,bytes32 mode,bytes32 calldataHash,uint256 nonce)");

    struct Execution {
        address target;
        uint256 value;
        bytes callData;
    }

    address public immutable owner;
    bytes32 public immutable DOMAIN_SEPARATOR;
    uint256 public nonce;

    mapping(uint256 => mapping(address => bool)) private modules;

    event ModuleInstalled(uint256 indexed moduleTypeId, address indexed module);
    event ModuleUninstalled(uint256 indexed moduleTypeId, address indexed module);
    event Executed(address indexed caller, bytes32 mode, uint256 callsCount);
    event ExecutedWithValidator(address indexed validator, uint256 indexed nonce, bytes32 digest, uint256 callsCount);

    error OnlyOwner();
    error InvalidModuleType();
    error ModuleAlreadyInstalled();
    error ModuleNotInstalled();
    error UnauthorizedExecutor();
    error UnsupportedMode();
    error InvalidNonce();
    error ValidationFailed();
    error SubcallFailed(uint256 index);

    constructor() {
        owner = address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90);
        DOMAIN_SEPARATOR = keccak256(
            abi.encode(DOMAIN_TYPEHASH, keccak256("ERC7579Account"), keccak256("1"), block.chainid, address(this))
        );
    }

    receive() external payable {}

    function installModule(uint256 moduleTypeId, address module, bytes calldata initData) external {
        if (msg.sender != owner) revert OnlyOwner();
        if (!IERC7579Module(module).isModuleType(moduleTypeId)) revert InvalidModuleType();
        if (modules[moduleTypeId][module]) revert ModuleAlreadyInstalled();
        modules[moduleTypeId][module] = true;
        IERC7579Module(module).onInstall(initData);
        emit ModuleInstalled(moduleTypeId, module);
    }

    function uninstallModule(uint256 moduleTypeId, address module, bytes calldata deInitData) external {
        if (msg.sender != owner) revert OnlyOwner();
        if (!modules[moduleTypeId][module]) revert ModuleNotInstalled();
        modules[moduleTypeId][module] = false;
        IERC7579Module(module).onUninstall(deInitData);
        emit ModuleUninstalled(moduleTypeId, module);
    }

    function isModuleInstalled(uint256 moduleTypeId, address module, bytes calldata) external view returns (bool) {
        return modules[moduleTypeId][module];
    }

    function getValidatedExecDigest(
        address validator,
        bytes32 mode,
        bytes calldata executionCalldata,
        uint256 _nonce
    ) public view returns (bytes32) {
        bytes32 structHash = keccak256(
            abi.encode(VALIDATED_EXEC_TYPEHASH, validator, mode, keccak256(executionCalldata), _nonce)
        );
        return keccak256(abi.encodePacked("\x19\x01", DOMAIN_SEPARATOR, structHash));
    }

    function _execBatch(bytes32 mode, bytes calldata executionCalldata) internal returns (bytes[] memory results) {
        if (mode != MODE_BATCH) revert UnsupportedMode();
        Execution[] memory execs = abi.decode(executionCalldata, (Execution[]));
        results = new bytes[](execs.length);
        for (uint256 i = 0; i < execs.length; i++) {
            (bool ok, bytes memory ret) = execs[i].target.call{value: execs[i].value}(execs[i].callData);
            if (!ok) revert SubcallFailed(i);
            results[i] = ret;
        }
    }

    function execute(bytes32 mode, bytes calldata executionCalldata) external returns (bytes[] memory results) {
        if (msg.sender != owner) revert OnlyOwner();
        results = _execBatch(mode, executionCalldata);
        emit Executed(msg.sender, mode, results.length);
    }

    function executeFromExecutor(bytes32 mode, bytes calldata executionCalldata) external override returns (bytes[] memory results) {
        if (!modules[MODULE_TYPE_EXECUTOR][msg.sender]) revert UnauthorizedExecutor();
        results = _execBatch(mode, executionCalldata);
        emit Executed(msg.sender, mode, results.length);
    }

    function executeWithValidator(
        address validator,
        bytes32 mode,
        bytes calldata executionCalldata,
        uint256 _nonce,
        bytes calldata mlPk,
        bytes calldata mlSig
    ) external returns (bytes[] memory results) {
        if (!modules[MODULE_TYPE_VALIDATOR][validator]) revert ModuleNotInstalled();
        if (_nonce != nonce) revert InvalidNonce();
        bytes32 digest = getValidatedExecDigest(validator, mode, executionCalldata, _nonce);
        if (!IPQValidatorModule(validator).validatePQ(address(this), digest, mlPk, mlSig)) {
            revert ValidationFailed();
        }
        nonce = _nonce + 1;
        results = _execBatch(mode, executionCalldata);
        emit ExecutedWithValidator(validator, _nonce, digest, results.length);
    }
}
