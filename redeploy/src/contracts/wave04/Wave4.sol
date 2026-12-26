// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

interface IERC20 {
    function balanceOf(address) external view returns (uint256);
    function transfer(address, uint256) external returns (bool);
    function transferFrom(address, address, uint256) external returns (bool);
}

library SafeTok {
    function safeTransfer(IERC20 t, address to, uint256 a) internal {
        (bool ok, bytes memory d) = address(t).call(abi.encodeWithSelector(IERC20.transfer.selector, to, a));
        require(ok && (d.length == 0 || abi.decode(d, (bool))), "TRANSFER_FAILED");
    }
    function safeTransferFrom(IERC20 t, address f, address to, uint256 a) internal {
        (bool ok, bytes memory d) = address(t).call(abi.encodeWithSelector(IERC20.transferFrom.selector, f, to, a));
        require(ok && (d.length == 0 || abi.decode(d, (bool))), "TRANSFER_FROM_FAILED");
    }
}

/// 1. Collateralized lending & borrowing pool (Aave/Compound-style, single market)
contract SimpleLendingPool {
    using SafeTok for IERC20;
    uint256 public constant WAD = 1e18;
    uint256 public constant BPS = 10_000;
    uint256 public constant SECONDS_PER_YEAR = 365 days;

    IERC20 public immutable collateralToken; // XFA
    IERC20 public immutable debtToken;       // XFB
    address public owner;
    uint256 public ltvBps;                   // 7500 = 75%
    uint256 public liquidationThresholdBps;  // 8000 = 80%
    uint256 public liquidationBonusBps;      // 500 = 5%
    uint256 public borrowRatePerYearWad;     // 0.10e18 = 10% APR simple

    uint256 public collateralPrice; // price of 1e18 collateral units in WAD
    uint256 public debtPrice;       // price of 1e18 debt units in WAD

    uint256 public totalLiquidity;  // debt-token supplied by LPs (accounting)
    uint256 public totalBorrows;    // sum of current debts
    mapping(address => uint256) public collateralOf;
    mapping(address => uint256) public scaledDebtOf;
    uint256 public borrowIndex = WAD;
    uint256 public lastAccrual;

    event LiquiditySupplied(address indexed provider, uint256 amount);
    event DepositCollateral(address indexed user, uint256 amount, uint256 totalCollateral);
    event WithdrawCollateral(address indexed user, uint256 amount, uint256 remainingCollateral);
    event Borrow(address indexed user, uint256 amount, uint256 totalDebt);
    event Repay(address indexed user, address indexed payer, uint256 amount, uint256 remainingDebt);
    event InterestAccrued(uint256 borrowIndex, uint256 totalBorrows, uint256 elapsed);
    event PriceUpdated(uint256 collateralPrice, uint256 debtPrice);
    event Liquidate(address indexed liquidator, address indexed borrower, uint256 debtRepaid, uint256 collateralSeized);

    error NotOwner();
    error ZeroAmount();
    error ExceedsLTV(uint256 requestedDebtValue, uint256 maxDebtValue);
    error InsufficientCollateral();
    error HealthFactorTooLow(uint256 healthFactor);
    error HealthyPosition(uint256 healthFactor);
    error RepayTooLarge();

    modifier onlyOwner() { if (msg.sender != owner) revert NotOwner(); _; }

    constructor(address _collateral, address _debt, uint256 _collPrice, uint256 _debtPrice,
                uint256 _ltv, uint256 _liqThr, uint256 _bonus, uint256 _ratePerYear) {
        collateralToken = IERC20(_collateral);
        debtToken = IERC20(_debt);
        owner = address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90);
        collateralPrice = _collPrice;
        debtPrice = _debtPrice;
        ltvBps = _ltv;
        liquidationThresholdBps = _liqThr;
        liquidationBonusBps = _bonus;
        borrowRatePerYearWad = _ratePerYear;
        lastAccrual = block.timestamp;
    }

    function setPrices(uint256 _collPrice, uint256 _debtPrice) external onlyOwner {
        _accrue();
        collateralPrice = _collPrice;
        debtPrice = _debtPrice;
        emit PriceUpdated(_collPrice, _debtPrice);
    }

    function currentBorrowIndex() public view returns (uint256) {
        uint256 elapsed = block.timestamp - lastAccrual;
        return borrowIndex + (borrowIndex * borrowRatePerYearWad * elapsed) / (SECONDS_PER_YEAR * WAD);
    }

    function _accrue() internal {
        uint256 elapsed = block.timestamp - lastAccrual;
        if (elapsed == 0) return;
        uint256 idx = currentBorrowIndex();
        // rescale total borrows by index growth
        if (borrowIndex > 0) totalBorrows = (totalBorrows * idx) / borrowIndex;
        borrowIndex = idx;
        lastAccrual = block.timestamp;
        emit InterestAccrued(idx, totalBorrows, elapsed);
    }

    function accrueInterest() external { _accrue(); }

    function debtOf(address user) public view returns (uint256) {
        return (scaledDebtOf[user] * currentBorrowIndex()) / WAD;
    }

    function supplyLiquidity(uint256 amount) external {
        if (amount == 0) revert ZeroAmount();
        debtToken.safeTransferFrom(msg.sender, address(this), amount);
        totalLiquidity += amount;
        emit LiquiditySupplied(msg.sender, amount);
    }

    function depositCollateral(uint256 amount) external {
        if (amount == 0) revert ZeroAmount();
        collateralToken.safeTransferFrom(msg.sender, address(this), amount);
        collateralOf[msg.sender] += amount;
        emit DepositCollateral(msg.sender, amount, collateralOf[msg.sender]);
    }

    function collateralValue(address user) public view returns (uint256) {
        return (collateralOf[user] * collateralPrice) / WAD;
    }

    function debtValue(address user) public view returns (uint256) {
        return (debtOf(user) * debtPrice) / WAD;
    }

    /// health factor in WAD: collateralValue * liqThreshold / debtValue
    function healthFactor(address user) public view returns (uint256) {
        uint256 dv = debtValue(user);
        if (dv == 0) return type(uint256).max;
        return (collateralValue(user) * liquidationThresholdBps * WAD) / (dv * BPS);
    }

    function borrow(uint256 amount) external {
        if (amount == 0) revert ZeroAmount();
        _accrue();
        uint256 newDebt = debtOf(msg.sender) + amount;
        uint256 newDebtValue = (newDebt * debtPrice) / WAD;
        uint256 maxDebtValue = (collateralValue(msg.sender) * ltvBps) / BPS;
        if (newDebtValue > maxDebtValue) revert ExceedsLTV(newDebtValue, maxDebtValue);
        scaledDebtOf[msg.sender] = (newDebt * WAD) / borrowIndex;
        totalBorrows += amount;
        debtToken.safeTransfer(msg.sender, amount);
        emit Borrow(msg.sender, amount, newDebt);
    }

    function repay(uint256 amount) external returns (uint256 paid) {
        _accrue();
        uint256 debt = debtOf(msg.sender);
        paid = amount > debt ? debt : amount;
        if (paid == 0) revert ZeroAmount();
        debtToken.safeTransferFrom(msg.sender, address(this), paid);
        uint256 remaining = debt - paid;
        scaledDebtOf[msg.sender] = (remaining * WAD) / borrowIndex;
        totalBorrows -= paid;
        emit Repay(msg.sender, msg.sender, paid, remaining);
    }

    function withdrawCollateral(uint256 amount) external {
        if (amount == 0 || amount > collateralOf[msg.sender]) revert InsufficientCollateral();
        _accrue();
        collateralOf[msg.sender] -= amount;
        uint256 hf = healthFactor(msg.sender);
        if (hf < WAD) {
            collateralOf[msg.sender] += amount;
            revert HealthFactorTooLow(hf);
        }
        collateralToken.safeTransfer(msg.sender, amount);
        emit WithdrawCollateral(msg.sender, amount, collateralOf[msg.sender]);
    }

    /// Liquidator repays `repayAmount` of borrower's debt and seizes collateral + bonus.
    function liquidate(address borrower, uint256 repayAmount) external returns (uint256 seized) {
        _accrue();
        uint256 hf = healthFactor(borrower);
        if (hf >= WAD) revert HealthyPosition(hf);
        uint256 debt = debtOf(borrower);
        if (repayAmount == 0 || repayAmount > debt) revert RepayTooLarge();
        uint256 repayValue = (repayAmount * debtPrice) / WAD;
        seized = (repayValue * (BPS + liquidationBonusBps) * WAD) / (BPS * collateralPrice);
        if (seized > collateralOf[borrower]) seized = collateralOf[borrower];
        debtToken.safeTransferFrom(msg.sender, address(this), repayAmount);
        uint256 remaining = debt - repayAmount;
        scaledDebtOf[borrower] = (remaining * WAD) / borrowIndex;
        totalBorrows -= repayAmount;
        collateralOf[borrower] -= seized;
        collateralToken.safeTransfer(msg.sender, seized);
        emit Liquidate(msg.sender, borrower, repayAmount, seized);
    }
}

/// 2. Time-weighted staking & rewards (Synthetix StakingRewards-style)
contract StakingRewards {
    using SafeTok for IERC20;
    IERC20 public immutable stakingToken; // XFA
    IERC20 public immutable rewardsToken; // XFB
    address public owner;
    uint256 public rewardsDuration;
    uint256 public periodFinish;
    uint256 public rewardRate;
    uint256 public lastUpdateTime;
    uint256 public rewardPerTokenStored;
    mapping(address => uint256) public userRewardPerTokenPaid;
    mapping(address => uint256) public rewards;
    uint256 public totalSupply;
    mapping(address => uint256) public balanceOf;

    event Staked(address indexed user, uint256 amount);
    event Withdrawn(address indexed user, uint256 amount);
    event RewardPaid(address indexed user, uint256 reward);
    event RewardAdded(uint256 reward, uint256 rewardRate, uint256 periodFinish);

    error NotOwner();
    error ZeroAmount();
    error InsufficientStake();
    error RewardTooHigh();

    modifier onlyOwner() { if (msg.sender != owner) revert NotOwner(); _; }

    modifier updateReward(address account) {
        rewardPerTokenStored = rewardPerToken();
        lastUpdateTime = lastTimeRewardApplicable();
        if (account != address(0)) {
            rewards[account] = earned(account);
            userRewardPerTokenPaid[account] = rewardPerTokenStored;
        }
        _;
    }

    constructor(address _staking, address _rewards, uint256 _duration) {
        stakingToken = IERC20(_staking);
        rewardsToken = IERC20(_rewards);
        owner = address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90);
        rewardsDuration = _duration;
    }

    function lastTimeRewardApplicable() public view returns (uint256) {
        return block.timestamp < periodFinish ? block.timestamp : periodFinish;
    }

    function rewardPerToken() public view returns (uint256) {
        if (totalSupply == 0) return rewardPerTokenStored;
        return rewardPerTokenStored + ((lastTimeRewardApplicable() - lastUpdateTime) * rewardRate * 1e18) / totalSupply;
    }

    function earned(address account) public view returns (uint256) {
        return (balanceOf[account] * (rewardPerToken() - userRewardPerTokenPaid[account])) / 1e18 + rewards[account];
    }

    function notifyRewardAmount(uint256 reward) external onlyOwner updateReward(address(0)) {
        if (block.timestamp >= periodFinish) {
            rewardRate = reward / rewardsDuration;
        } else {
            uint256 remaining = (periodFinish - block.timestamp) * rewardRate;
            rewardRate = (reward + remaining) / rewardsDuration;
        }
        if (rewardRate == 0 || rewardRate * rewardsDuration > rewardsToken.balanceOf(address(this))) revert RewardTooHigh();
        lastUpdateTime = block.timestamp;
        periodFinish = block.timestamp + rewardsDuration;
        emit RewardAdded(reward, rewardRate, periodFinish);
    }

    function stake(uint256 amount) external updateReward(msg.sender) {
        if (amount == 0) revert ZeroAmount();
        totalSupply += amount;
        balanceOf[msg.sender] += amount;
        stakingToken.safeTransferFrom(msg.sender, address(this), amount);
        emit Staked(msg.sender, amount);
    }

    function withdraw(uint256 amount) public updateReward(msg.sender) {
        if (amount == 0 || amount > balanceOf[msg.sender]) revert InsufficientStake();
        totalSupply -= amount;
        balanceOf[msg.sender] -= amount;
        stakingToken.safeTransfer(msg.sender, amount);
        emit Withdrawn(msg.sender, amount);
    }

    function getReward() public updateReward(msg.sender) {
        uint256 reward = rewards[msg.sender];
        if (reward > 0) {
            rewards[msg.sender] = 0;
            rewardsToken.safeTransfer(msg.sender, reward);
            emit RewardPaid(msg.sender, reward);
        }
    }

    function exit() external { withdraw(balanceOf[msg.sender]); getReward(); }
}

/// 3. Linear vesting with cliff (escrow)
contract LinearCliffVesting {
    using SafeTok for IERC20;
    struct Schedule {
        address beneficiary;
        IERC20 token;
        uint64 start;
        uint64 cliffDuration;
        uint64 totalDuration;
        uint256 totalAmount;
        uint256 released;
        bool revoked;
    }
    address public owner;
    uint256 public scheduleCount;
    mapping(uint256 => Schedule) public schedules;

    event ScheduleCreated(uint256 indexed id, address indexed beneficiary, address indexed token, uint256 totalAmount, uint64 start, uint64 cliffDuration, uint64 totalDuration);
    event TokensReleased(uint256 indexed id, address indexed beneficiary, uint256 amount);

    error NotOwner();
    error NotBeneficiary();
    error BadSchedule();
    error NothingToRelease();
    error CliffNotReached(uint256 nowTs, uint256 cliffTs);

    constructor() { owner = address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90); }

    function createSchedule(address beneficiary, address token, uint64 start, uint64 cliffDuration, uint64 totalDuration, uint256 totalAmount)
        external returns (uint256 id)
    {
        if (beneficiary == address(0) || totalAmount == 0 || totalDuration == 0 || cliffDuration > totalDuration) revert BadSchedule();
        IERC20(token).safeTransferFrom(msg.sender, address(this), totalAmount);
        id = scheduleCount++;
        schedules[id] = Schedule(beneficiary, IERC20(token), start, cliffDuration, totalDuration, totalAmount, 0, false);
        emit ScheduleCreated(id, beneficiary, token, totalAmount, start, cliffDuration, totalDuration);
    }

    function vestedAmount(uint256 id, uint256 ts) public view returns (uint256) {
        Schedule storage s = schedules[id];
        if (ts < uint256(s.start) + s.cliffDuration) return 0;
        if (ts >= uint256(s.start) + s.totalDuration) return s.totalAmount;
        return (s.totalAmount * (ts - s.start)) / s.totalDuration;
    }

    function releasable(uint256 id) public view returns (uint256) {
        return vestedAmount(id, block.timestamp) - schedules[id].released;
    }

    function release(uint256 id) external {
        Schedule storage s = schedules[id];
        if (msg.sender != s.beneficiary && msg.sender != owner) revert NotBeneficiary();
        uint256 cliffTs = uint256(s.start) + s.cliffDuration;
        if (block.timestamp < cliffTs) revert CliffNotReached(block.timestamp, cliffTs);
        uint256 amount = vestedAmount(id, block.timestamp) - s.released;
        if (amount == 0) revert NothingToRelease();
        s.released += amount;
        s.token.safeTransfer(s.beneficiary, amount);
        emit TokensReleased(id, s.beneficiary, amount);
    }

    function getSchedule(uint256 id) external view returns (address beneficiary, address token, uint64 start, uint64 cliffDuration, uint64 totalDuration, uint256 totalAmount, uint256 released) {
        Schedule storage s = schedules[id];
        return (s.beneficiary, address(s.token), s.start, s.cliffDuration, s.totalDuration, s.totalAmount, s.released);
    }
}
