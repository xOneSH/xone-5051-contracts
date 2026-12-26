// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

// ============================================================================
// Shared Minimal ERC-20 for Wave 11
// ============================================================================
contract Wave11ERC20 {
    string public name;
    string public symbol;
    uint8 public immutable decimals = 18;
    uint256 public totalSupply;
    address public immutable admin;

    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);

    error OnlyAdmin();
    error InsufficientBalance();
    error InsufficientAllowance();

    constructor(string memory _name, string memory _symbol) {
        name = _name;
        symbol = _symbol;
        admin = address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90);
    }

    function mint(address to, uint256 amount) external {
        if (msg.sender != admin) revert OnlyAdmin();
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
        return _transfer(msg.sender, to, amount);
    }

    function transferFrom(address from, address to, uint256 amount) external returns (bool) {
        uint256 allowed = allowance[from][msg.sender];
        if (allowed != type(uint256).max) {
            if (allowed < amount) revert InsufficientAllowance();
            unchecked { allowance[from][msg.sender] = allowed - amount; }
        }
        return _transfer(from, to, amount);
    }

    function _transfer(address from, address to, uint256 amount) internal returns (bool) {
        uint256 bal = balanceOf[from];
        if (bal < amount) revert InsufficientBalance();
        unchecked { balanceOf[from] = bal - amount; }
        balanceOf[to] += amount;
        emit Transfer(from, to, amount);
        return true;
    }
}

// ============================================================================
// TRACK 1: Concentrated Liquidity AMM (Uniswap v3-style)
// Discrete ticks (tickSpacing = 60), WAD sqrtPrice, tick-crossing swaps,
// per-position feeGrowthInside accounting & collect().
// ============================================================================
contract ConcentratedPool {
    uint256 public constant WAD = 1e18;
    int24 public constant TICK_SPACING = 60;
    int24 public constant MIN_TICK = -6000;
    int24 public constant MAX_TICK = 6000;
    uint256 public constant FEE_BPS = 30; // 0.30%
    uint256 public constant BPS_DENOM = 10_000;

    // 1.0001^(60/2) = 1.0001^30 = 1.003004354217654565 in WAD
    uint256 public constant STEP60_WAD = 1_003_004_354_217_654_565;

    Wave11ERC20 public immutable token0;
    Wave11ERC20 public immutable token1;

    uint256 public sqrtPriceWad;
    int24 public currentTick;
    uint128 public liquidity;

    uint256 public feeGrowthGlobal0Wad;
    uint256 public feeGrowthGlobal1Wad;

    struct TickInfo {
        uint128 liquidityGross;
        int128 liquidityNet;
        uint256 feeGrowthOutside0Wad;
        uint256 feeGrowthOutside1Wad;
        bool initialized;
    }

    struct Position {
        address owner;
        int24 tickLower;
        int24 tickUpper;
        uint128 liquidity;
        uint256 feeGrowthInside0Last;
        uint256 feeGrowthInside1Last;
        uint256 tokensOwed0;
        uint256 tokensOwed1;
    }

    mapping(int24 => TickInfo) public ticks;
    mapping(uint256 => Position) public positions;
    uint256 public positionCount;

    event Mint(
        uint256 indexed positionId,
        address indexed owner,
        int24 tickLower,
        int24 tickUpper,
        uint128 liquidity,
        uint256 amount0,
        uint256 amount1
    );
    event Swap(
        address indexed sender,
        bool zeroForOne,
        uint256 amountIn,
        uint256 amountOut,
        uint256 sqrtPriceWadAfter,
        int24 tickAfter,
        uint128 liquidityAfter,
        uint256 ticksCrossed
    );
    event Collect(uint256 indexed positionId, address indexed owner, uint256 amount0, uint256 amount1);

    error InvalidTicks();
    error ZeroLiquidity();
    error ZeroAmount();
    error NotPositionOwner();
    error OutOfLiquidity();

    constructor(address _token0, address _token1) {
        token0 = Wave11ERC20(_token0);
        token1 = Wave11ERC20(_token1);
        sqrtPriceWad = WAD; // tick 0 => price 1.0
        currentTick = 0;
    }

    /// @notice Exact sqrt(1.0001^tick) in WAD for any tick that is a multiple of 60.
    function getSqrtPriceAtTick(int24 tick) public pure returns (uint256) {
        if (tick < MIN_TICK || tick > MAX_TICK || tick % TICK_SPACING != 0) revert InvalidTicks();
        int24 steps = tick / TICK_SPACING;
        uint256 n = steps >= 0 ? uint256(uint24(steps)) : uint256(uint24(-steps));
        uint256 ratio = WAD;
        uint256 base = STEP60_WAD;
        while (n > 0) {
            if ((n & 1) == 1) {
                ratio = (ratio * base) / WAD;
            }
            n >>= 1;
            if (n > 0) {
                base = (base * base) / WAD;
            }
        }
        if (steps < 0) {
            return (WAD * WAD) / ratio;
        }
        return ratio;
    }

    function _amount0ForRange(uint256 sqrtA, uint256 sqrtB, uint128 L) internal pure returns (uint256) {
        if (sqrtA > sqrtB) (sqrtA, sqrtB) = (sqrtB, sqrtA);
        // L * (sqrtB - sqrtA) * WAD / (sqrtA * sqrtB)
        return ((((uint256(L) * (sqrtB - sqrtA)) / sqrtB) * WAD) / sqrtA);
    }

    function _amount1ForRange(uint256 sqrtA, uint256 sqrtB, uint128 L) internal pure returns (uint256) {
        if (sqrtA > sqrtB) (sqrtA, sqrtB) = (sqrtB, sqrtA);
        return (uint256(L) * (sqrtB - sqrtA)) / WAD;
    }

    function _updateTick(int24 tick, int128 liquidityDelta, bool upper) internal {
        TickInfo storage info = ticks[tick];
        if (!info.initialized) {
            info.initialized = true;
            if (tick <= currentTick) {
                info.feeGrowthOutside0Wad = feeGrowthGlobal0Wad;
                info.feeGrowthOutside1Wad = feeGrowthGlobal1Wad;
            }
        }
        info.liquidityGross = uint128(int128(info.liquidityGross) + liquidityDelta);
        if (upper) {
            info.liquidityNet -= liquidityDelta;
        } else {
            info.liquidityNet += liquidityDelta;
        }
    }

    function getFeeGrowthInside(int24 tickLower, int24 tickUpper)
        public
        view
        returns (uint256 feeGrowthInside0, uint256 feeGrowthInside1)
    {
        TickInfo storage lower = ticks[tickLower];
        TickInfo storage upper = ticks[tickUpper];

        uint256 feeGrowthBelow0;
        uint256 feeGrowthBelow1;
        if (currentTick >= tickLower) {
            feeGrowthBelow0 = lower.feeGrowthOutside0Wad;
            feeGrowthBelow1 = lower.feeGrowthOutside1Wad;
        } else {
            feeGrowthBelow0 = feeGrowthGlobal0Wad - lower.feeGrowthOutside0Wad;
            feeGrowthBelow1 = feeGrowthGlobal1Wad - lower.feeGrowthOutside1Wad;
        }

        uint256 feeGrowthAbove0;
        uint256 feeGrowthAbove1;
        if (currentTick < tickUpper) {
            feeGrowthAbove0 = upper.feeGrowthOutside0Wad;
            feeGrowthAbove1 = upper.feeGrowthOutside1Wad;
        } else {
            feeGrowthAbove0 = feeGrowthGlobal0Wad - upper.feeGrowthOutside0Wad;
            feeGrowthAbove1 = feeGrowthGlobal1Wad - upper.feeGrowthOutside1Wad;
        }

        feeGrowthInside0 = feeGrowthGlobal0Wad - feeGrowthBelow0 - feeGrowthAbove0;
        feeGrowthInside1 = feeGrowthGlobal1Wad - feeGrowthBelow1 - feeGrowthAbove1;
    }

    function mint(int24 tickLower, int24 tickUpper, uint128 amount)
        external
        returns (uint256 positionId, uint256 amount0, uint256 amount1)
    {
        if (tickLower >= tickUpper || tickLower < MIN_TICK || tickUpper > MAX_TICK) revert InvalidTicks();
        if (tickLower % TICK_SPACING != 0 || tickUpper % TICK_SPACING != 0) revert InvalidTicks();
        if (amount == 0) revert ZeroLiquidity();

        uint256 sqrtA = getSqrtPriceAtTick(tickLower);
        uint256 sqrtB = getSqrtPriceAtTick(tickUpper);

        if (sqrtPriceWad <= sqrtA) {
            amount0 = _amount0ForRange(sqrtA, sqrtB, amount);
        } else if (sqrtPriceWad < sqrtB) {
            amount0 = _amount0ForRange(sqrtPriceWad, sqrtB, amount);
            amount1 = _amount1ForRange(sqrtA, sqrtPriceWad, amount);
            liquidity += amount;
        } else {
            amount1 = _amount1ForRange(sqrtA, sqrtB, amount);
        }

        _updateTick(tickLower, int128(amount), false);
        _updateTick(tickUpper, int128(amount), true);

        (uint256 fg0, uint256 fg1) = getFeeGrowthInside(tickLower, tickUpper);

        positionId = ++positionCount;
        positions[positionId] = Position({
            owner: msg.sender,
            tickLower: tickLower,
            tickUpper: tickUpper,
            liquidity: amount,
            feeGrowthInside0Last: fg0,
            feeGrowthInside1Last: fg1,
            tokensOwed0: 0,
            tokensOwed1: 0
        });

        if (amount0 > 0) require(token0.transferFrom(msg.sender, address(this), amount0), "t0 transfer");
        if (amount1 > 0) require(token1.transferFrom(msg.sender, address(this), amount1), "t1 transfer");

        emit Mint(positionId, msg.sender, tickLower, tickUpper, amount, amount0, amount1);
    }

    function swap(bool zeroForOne, uint256 amountIn) external returns (uint256 amountOut) {
        if (amountIn == 0) revert ZeroAmount();
        if (liquidity == 0) revert OutOfLiquidity();

        if (zeroForOne) {
            require(token0.transferFrom(msg.sender, address(this), amountIn), "t0 in");
        } else {
            require(token1.transferFrom(msg.sender, address(this), amountIn), "t1 in");
        }

        uint256 remaining = amountIn;
        uint256 crossed = 0;

        while (remaining > 0) {
            if (liquidity == 0) revert OutOfLiquidity();

            if (!zeroForOne) {
                // token1 in -> token0 out, price rises toward next initialized tick > currentTick
                int24 nextTick = _nextTickUp(currentTick);
                uint256 sqrtNext = getSqrtPriceAtTick(nextTick);
                uint256 maxEffectiveIn1 = _amount1ForRange(sqrtPriceWad, sqrtNext, liquidity);
                uint256 maxGrossIn1 = (maxEffectiveIn1 * BPS_DENOM) / (BPS_DENOM - FEE_BPS) + 1;

                if (remaining >= maxGrossIn1) {
                    uint256 fee1 = maxGrossIn1 - maxEffectiveIn1;
                    uint256 stepOut0 = _amount0ForRange(sqrtPriceWad, sqrtNext, liquidity);
                    feeGrowthGlobal1Wad += (fee1 * WAD) / uint256(liquidity);
                    amountOut += stepOut0;
                    remaining -= maxGrossIn1;

                    // Cross nextTick upward
                    sqrtPriceWad = sqrtNext;
                    currentTick = nextTick;
                    TickInfo storage ti = ticks[nextTick];
                    ti.feeGrowthOutside0Wad = feeGrowthGlobal0Wad - ti.feeGrowthOutside0Wad;
                    ti.feeGrowthOutside1Wad = feeGrowthGlobal1Wad - ti.feeGrowthOutside1Wad;
                    liquidity = uint128(int128(liquidity) + ti.liquidityNet);
                    crossed++;
                } else {
                    uint256 fee1 = (remaining * FEE_BPS) / BPS_DENOM;
                    uint256 effIn1 = remaining - fee1;
                    uint256 sqrtTarget = sqrtPriceWad + (effIn1 * WAD) / uint256(liquidity);
                    if (sqrtTarget > sqrtNext) sqrtTarget = sqrtNext;
                    uint256 stepOut0 = _amount0ForRange(sqrtPriceWad, sqrtTarget, liquidity);
                    feeGrowthGlobal1Wad += (fee1 * WAD) / uint256(liquidity);
                    amountOut += stepOut0;
                    sqrtPriceWad = sqrtTarget;
                    remaining = 0;
                }
            } else {
                // token0 in -> token1 out, price falls toward next initialized tick <= currentTick
                int24 nextTick = _nextTickDown(currentTick);
                uint256 sqrtNext = getSqrtPriceAtTick(nextTick);
                uint256 maxEffectiveIn0 = _amount0ForRange(sqrtNext, sqrtPriceWad, liquidity);
                uint256 maxGrossIn0 = (maxEffectiveIn0 * BPS_DENOM) / (BPS_DENOM - FEE_BPS) + 1;

                if (remaining >= maxGrossIn0) {
                    uint256 fee0 = maxGrossIn0 - maxEffectiveIn0;
                    uint256 stepOut1 = _amount1ForRange(sqrtNext, sqrtPriceWad, liquidity);
                    feeGrowthGlobal0Wad += (fee0 * WAD) / uint256(liquidity);
                    amountOut += stepOut1;
                    remaining -= maxGrossIn0;

                    // Cross nextTick downward
                    sqrtPriceWad = sqrtNext;
                    TickInfo storage ti = ticks[nextTick];
                    ti.feeGrowthOutside0Wad = feeGrowthGlobal0Wad - ti.feeGrowthOutside0Wad;
                    ti.feeGrowthOutside1Wad = feeGrowthGlobal1Wad - ti.feeGrowthOutside1Wad;
                    liquidity = uint128(int128(liquidity) - ti.liquidityNet);
                    currentTick = nextTick - TICK_SPACING;
                    crossed++;
                } else {
                    uint256 fee0 = (remaining * FEE_BPS) / BPS_DENOM;
                    uint256 effIn0 = remaining - fee0;
                    // 1/sqrtTarget = 1/sqrtPrice + effIn0/L => sqrtTarget = (L * sqrtPrice) / (L + effIn0 * sqrtPrice / WAD)
                    uint256 denom = uint256(liquidity) + (effIn0 * sqrtPriceWad) / WAD;
                    uint256 sqrtTarget = (uint256(liquidity) * sqrtPriceWad) / denom;
                    if (sqrtTarget < sqrtNext) sqrtTarget = sqrtNext;
                    uint256 stepOut1 = _amount1ForRange(sqrtTarget, sqrtPriceWad, liquidity);
                    feeGrowthGlobal0Wad += (fee0 * WAD) / uint256(liquidity);
                    amountOut += stepOut1;
                    sqrtPriceWad = sqrtTarget;
                    remaining = 0;
                }
            }
        }

        if (zeroForOne) {
            require(token1.transfer(msg.sender, amountOut), "t1 out");
        } else {
            require(token0.transfer(msg.sender, amountOut), "t0 out");
        }

        emit Swap(msg.sender, zeroForOne, amountIn, amountOut, sqrtPriceWad, currentTick, liquidity, crossed);
    }

    function _nextTickUp(int24 tick) internal view returns (int24) {
        int24 t = ((tick / TICK_SPACING) + 1) * TICK_SPACING;
        while (t <= MAX_TICK) {
            if (ticks[t].initialized) return t;
            t += TICK_SPACING;
        }
        return MAX_TICK;
    }

    function _nextTickDown(int24 tick) internal view returns (int24) {
        int24 t = (tick / TICK_SPACING) * TICK_SPACING;
        while (t >= MIN_TICK) {
            if (ticks[t].initialized) return t;
            t -= TICK_SPACING;
        }
        return MIN_TICK;
    }

    function collect(uint256 positionId) external returns (uint256 amount0, uint256 amount1) {
        Position storage p = positions[positionId];
        if (p.owner != msg.sender) revert NotPositionOwner();

        (uint256 fg0, uint256 fg1) = getFeeGrowthInside(p.tickLower, p.tickUpper);
        uint256 owed0 = p.tokensOwed0 + ((fg0 - p.feeGrowthInside0Last) * uint256(p.liquidity)) / WAD;
        uint256 owed1 = p.tokensOwed1 + ((fg1 - p.feeGrowthInside1Last) * uint256(p.liquidity)) / WAD;

        p.feeGrowthInside0Last = fg0;
        p.feeGrowthInside1Last = fg1;
        p.tokensOwed0 = 0;
        p.tokensOwed1 = 0;

        amount0 = owed0;
        amount1 = owed1;
        if (amount0 > 0) require(token0.transfer(msg.sender, amount0), "collect0");
        if (amount1 > 0) require(token1.transfer(msg.sender, amount1), "collect1");

        emit Collect(positionId, msg.sender, amount0, amount1);
    }
}

// ============================================================================
// TRACK 2A: Clearing-Price Dutch Auction with Early-Bidder Rebate
// ============================================================================
contract ClearingDutchAuction {
    address public immutable seller;
    uint256 public immutable startPrice;
    uint256 public immutable reservePrice;
    uint256 public immutable startTime;
    uint256 public immutable duration;
    uint256 public immutable maxSupply;

    uint256 public totalSold;
    uint256 public lowestBidPrice;
    uint256 public clearingPrice;
    bool public finalized;
    bool public proceedsWithdrawn;

    mapping(address => uint256) public qtyBought;
    mapping(address => uint256) public totalPaid;
    mapping(address => bool) public rebateClaimed;

    event BidPlaced(address indexed bidder, uint256 qty, uint256 unitPrice, uint256 paid);
    event AuctionFinalized(uint256 clearingPrice, uint256 totalSold);
    event RebateClaimed(address indexed bidder, uint256 rebate);

    error AuctionEnded();
    error AuctionNotEnded();
    error ExceedsSupply();
    error InsufficientPayment();
    error AlreadyFinalized();
    error NotFinalized();
    error NothingToRebate();
    error AlreadyClaimed();
    error TransferFailed();

    constructor(uint256 _startPrice, uint256 _reservePrice, uint256 _duration, uint256 _maxSupply) {
        require(_startPrice > _reservePrice && _duration > 0 && _maxSupply > 0, "bad params");
        seller = address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90);
        startPrice = _startPrice;
        reservePrice = _reservePrice;
        startTime = block.timestamp;
        duration = _duration;
        maxSupply = _maxSupply;
        lowestBidPrice = _startPrice;
    }

    function currentPrice() public view returns (uint256) {
        if (block.timestamp <= startTime) return startPrice;
        uint256 elapsed = block.timestamp - startTime;
        if (elapsed >= duration) return reservePrice;
        uint256 drop = ((startPrice - reservePrice) * elapsed) / duration;
        return startPrice - drop;
    }

    function bid(uint256 qty) external payable {
        if (finalized || block.timestamp >= startTime + duration) revert AuctionEnded();
        if (qty == 0 || totalSold + qty > maxSupply) revert ExceedsSupply();
        uint256 price = currentPrice();
        uint256 requiredCost = price * qty;
        if (msg.value < requiredCost) revert InsufficientPayment();

        qtyBought[msg.sender] += qty;
        totalPaid[msg.sender] += msg.value;
        totalSold += qty;
        if (price < lowestBidPrice) {
            lowestBidPrice = price;
        }
        emit BidPlaced(msg.sender, qty, price, msg.value);
    }

    function finalize() external {
        if (finalized) revert AlreadyFinalized();
        if (block.timestamp < startTime + duration && totalSold < maxSupply) revert AuctionNotEnded();
        finalized = true;
        clearingPrice = totalSold > 0 ? lowestBidPrice : reservePrice;
        emit AuctionFinalized(clearingPrice, totalSold);
    }

    function claimRebate() external returns (uint256 rebate) {
        if (!finalized) revert NotFinalized();
        if (rebateClaimed[msg.sender]) revert AlreadyClaimed();
        uint256 owed = qtyBought[msg.sender] * clearingPrice;
        uint256 paid = totalPaid[msg.sender];
        if (paid <= owed) revert NothingToRebate();
        rebate = paid - owed;
        rebateClaimed[msg.sender] = true;
        (bool ok, ) = payable(msg.sender).call{value: rebate}("");
        if (!ok) revert TransferFailed();
        emit RebateClaimed(msg.sender, rebate);
    }
}

// ============================================================================
// TRACK 2B: PQ-Delegated Merkle Airdrop Distributor (0x0113 ML-DSA-65 + Bitmap)
// ============================================================================
contract PQMerkleDistributor {
    address public constant MLDSA65 = address(0x0113);

    Wave11ERC20 public immutable token;
    bytes32 public immutable merkleRoot;
    mapping(uint256 => uint256) private claimedBitMap;

    event Claimed(uint256 indexed index, address indexed account, address indexed recipient, uint256 amount, bool pqDelegated);

    error AlreadyClaimed();
    error InvalidProof();
    error NotAccount();
    error InvalidMLDSASignature();

    constructor(address _token, bytes32 _merkleRoot) {
        token = Wave11ERC20(_token);
        merkleRoot = _merkleRoot;
    }

    function isClaimed(uint256 index) public view returns (bool) {
        uint256 wordIndex = index / 256;
        uint256 bitIndex = index % 256;
        uint256 word = claimedBitMap[wordIndex];
        uint256 mask = (1 << bitIndex);
        return (word & mask) == mask;
    }

    function _setClaimed(uint256 index) internal {
        uint256 wordIndex = index / 256;
        uint256 bitIndex = index % 256;
        claimedBitMap[wordIndex] = claimedBitMap[wordIndex] | (1 << bitIndex);
    }

    function _verifyProof(bytes32[] calldata proof, bytes32 leaf) internal view returns (bool) {
        bytes32 computed = leaf;
        for (uint256 i = 0; i < proof.length; i++) {
            bytes32 p = proof[i];
            if (computed <= p) {
                computed = keccak256(abi.encodePacked(computed, p));
            } else {
                computed = keccak256(abi.encodePacked(p, computed));
            }
        }
        return computed == merkleRoot;
    }

    function getPQClaimDigest(uint256 index, address account, address recipient, uint256 amount)
        public
        view
        returns (bytes32)
    {
        return keccak256(
            abi.encodePacked("XONE_PQ_MERKLE_CLAIM_V1", block.chainid, address(this), index, account, recipient, amount)
        );
    }

    function claim(
        uint256 index,
        address account,
        uint256 amount,
        bytes32 pqKeyHash,
        bytes32[] calldata proof
    ) external {
        if (msg.sender != account) revert NotAccount();
        if (isClaimed(index)) revert AlreadyClaimed();
        bytes32 leaf = keccak256(abi.encode(index, account, amount, pqKeyHash));
        if (!_verifyProof(proof, leaf)) revert InvalidProof();
        _setClaimed(index);
        require(token.transfer(account, amount), "airdrop transfer");
        emit Claimed(index, account, account, amount, false);
    }

    function claimByMLDSA(
        uint256 index,
        address account,
        address recipient,
        uint256 amount,
        bytes32[] calldata proof,
        bytes calldata mlPk,
        bytes calldata mlSig
    ) external {
        if (isClaimed(index)) revert AlreadyClaimed();
        if (mlPk.length != 1952 || mlSig.length != 3309) revert InvalidMLDSASignature();

        bytes32 pqKeyHash = keccak256(mlPk);
        bytes32 leaf = keccak256(abi.encode(index, account, amount, pqKeyHash));
        if (!_verifyProof(proof, leaf)) revert InvalidProof();

        bytes32 digest = getPQClaimDigest(index, account, recipient, amount);
        (bool ok, bytes memory ret) = MLDSA65.staticcall(bytes.concat(mlPk, mlSig, digest));
        if (!ok || ret.length != 32 || abi.decode(ret, (uint256)) != 1) revert InvalidMLDSASignature();

        _setClaimed(index);
        require(token.transfer(recipient, amount), "pq airdrop transfer");
        emit Claimed(index, account, recipient, amount, true);
    }
}

// ============================================================================
// TRACK 3: European Options / Covered Call Settlement Vault
// ============================================================================
contract CoveredCallVault {
    address public immutable oracle;
    uint256 public seriesCount;

    struct Series {
        address writer;
        address holder;
        uint256 strikePrice;   // 8 decimals (e.g. 8_000_000 = $0.08)
        uint256 expiry;
        uint256 collateral;    // native XDC locked
        uint256 premium;
        uint256 spotAtExpiry;
        bool purchased;
        bool settled;
        bool holderClaimed;
        bool writerClaimed;
    }

    mapping(uint256 => Series) public series;

    event SeriesCreated(uint256 indexed id, address indexed writer, uint256 strikePrice, uint256 expiry, uint256 collateral, uint256 premium);
    event OptionPurchased(uint256 indexed id, address indexed holder, uint256 premium);
    event SeriesSettled(uint256 indexed id, uint256 spotPrice, bool inTheMoney);
    event Exercised(uint256 indexed id, address indexed holder, uint256 payout);
    event CollateralReclaimed(uint256 indexed id, address indexed writer, uint256 amount);

    error OnlyOracle();
    error InvalidSeries();
    error AlreadyPurchased();
    error Expired();
    error NotExpired();
    error AlreadySettled();
    error NotSettled();
    error NotHolder();
    error NotWriter();
    error OutOfTheMoney();
    error AlreadyClaimed();
    error WrongPremium();
    error TransferFailed();

    constructor(address _oracle) {
        oracle = _oracle;
    }

    function createSeries(uint256 strikePrice, uint256 duration, uint256 premium)
        external
        payable
        returns (uint256 id)
    {
        require(msg.value > 0 && strikePrice > 0 && duration > 0, "bad series");
        id = ++seriesCount;
        series[id] = Series({
            writer: msg.sender,
            holder: address(0),
            strikePrice: strikePrice,
            expiry: block.timestamp + duration,
            collateral: msg.value,
            premium: premium,
            spotAtExpiry: 0,
            purchased: false,
            settled: false,
            holderClaimed: false,
            writerClaimed: false
        });
        emit SeriesCreated(id, msg.sender, strikePrice, block.timestamp + duration, msg.value, premium);
    }

    function buyOption(uint256 id) external payable {
        Series storage s = series[id];
        if (s.writer == address(0)) revert InvalidSeries();
        if (s.purchased) revert AlreadyPurchased();
        if (block.timestamp >= s.expiry) revert Expired();
        if (msg.value != s.premium) revert WrongPremium();

        s.purchased = true;
        s.holder = msg.sender;
        (bool ok, ) = payable(s.writer).call{value: msg.value}("");
        if (!ok) revert TransferFailed();
        emit OptionPurchased(id, msg.sender, msg.value);
    }

    function settleSeries(uint256 id, uint256 spotPrice) external {
        if (msg.sender != oracle) revert OnlyOracle();
        Series storage s = series[id];
        if (s.writer == address(0)) revert InvalidSeries();
        if (s.settled) revert AlreadySettled();
        if (block.timestamp < s.expiry) revert NotExpired();

        s.settled = true;
        s.spotAtExpiry = spotPrice;
        emit SeriesSettled(id, spotPrice, spotPrice > s.strikePrice);
    }

    function exercise(uint256 id) external returns (uint256 payout) {
        Series storage s = series[id];
        if (!s.settled) revert NotSettled();
        if (msg.sender != s.holder) revert NotHolder();
        if (s.holderClaimed) revert AlreadyClaimed();
        if (s.spotAtExpiry <= s.strikePrice) revert OutOfTheMoney();

        s.holderClaimed = true;
        payout = (s.collateral * (s.spotAtExpiry - s.strikePrice)) / s.spotAtExpiry;
        (bool ok, ) = payable(msg.sender).call{value: payout}("");
        if (!ok) revert TransferFailed();
        emit Exercised(id, msg.sender, payout);
    }

    function reclaimCollateral(uint256 id) external returns (uint256 amount) {
        Series storage s = series[id];
        if (!s.settled) revert NotSettled();
        if (msg.sender != s.writer) revert NotWriter();
        if (s.writerClaimed) revert AlreadyClaimed();

        s.writerClaimed = true;
        if (s.purchased && s.spotAtExpiry > s.strikePrice) {
            uint256 holderPayout = (s.collateral * (s.spotAtExpiry - s.strikePrice)) / s.spotAtExpiry;
            amount = s.collateral - holderPayout;
        } else {
            amount = s.collateral;
        }
        (bool ok, ) = payable(msg.sender).call{value: amount}("");
        if (!ok) revert TransferFailed();
        emit CollateralReclaimed(id, msg.sender, amount);
    }
}

// ============================================================================
// TRACK 4: On-Chain Trade Finance / Milestone Escrow with PQ Arbiter (0x0113)
// Uses EIP-8037 pubkey-hash storage (keccak256(mlDsa65Pubkey)).
// ============================================================================
contract TradeFinancePQEscrow {
    address public constant MLDSA65 = address(0x0113);
    bytes32 public immutable arbiterKeyHash;
    uint256 public dealCount;

    struct Deal {
        address buyer;
        address seller;
        uint256[3] milestones;
        bool[3] released;
        uint256 remaining;
        bool disputed;
        bool closed;
        uint256 nonce;
    }

    mapping(uint256 => Deal) public deals;

    event DealCreated(uint256 indexed dealId, address indexed buyer, address indexed seller, uint256 totalAmount);
    event MilestoneReleased(uint256 indexed dealId, uint8 index, uint256 amount);
    event DisputeRaised(uint256 indexed dealId, address indexed by, uint256 remaining);
    event DisputeResolvedPQ(uint256 indexed dealId, uint16 buyerBps, uint16 sellerBps, uint256 buyerAmt, uint256 sellerAmt, address relayer);

    error OnlyBuyer();
    error OnlyParty();
    error BadMilestones();
    error AlreadyReleased();
    error DealDisputed();
    error NotDisputed();
    error DealClosed();
    error InvalidSplit();
    error InvalidNonce();
    error InvalidPubkeyHash();
    error InvalidMLDSASignature();
    error TransferFailed();

    constructor(bytes32 _arbiterKeyHash) {
        arbiterKeyHash = _arbiterKeyHash;
    }

    function createDeal(address seller, uint256[3] calldata milestones) external payable returns (uint256 dealId) {
        uint256 sum = milestones[0] + milestones[1] + milestones[2];
        if (sum == 0 || msg.value != sum || seller == address(0)) revert BadMilestones();

        dealId = ++dealCount;
        Deal storage d = deals[dealId];
        d.buyer = msg.sender;
        d.seller = seller;
        d.milestones = milestones;
        d.remaining = sum;
        emit DealCreated(dealId, msg.sender, seller, sum);
    }

    function releaseMilestone(uint256 dealId, uint8 idx) external {
        Deal storage d = deals[dealId];
        if (msg.sender != d.buyer) revert OnlyBuyer();
        if (d.closed) revert DealClosed();
        if (d.disputed) revert DealDisputed();
        if (idx >= 3 || d.released[idx]) revert AlreadyReleased();

        uint256 amt = d.milestones[idx];
        d.released[idx] = true;
        d.remaining -= amt;
        if (d.remaining == 0) d.closed = true;

        (bool ok, ) = payable(d.seller).call{value: amt}("");
        if (!ok) revert TransferFailed();
        emit MilestoneReleased(dealId, idx, amt);
    }

    function raiseDispute(uint256 dealId) external {
        Deal storage d = deals[dealId];
        if (msg.sender != d.buyer && msg.sender != d.seller) revert OnlyParty();
        if (d.closed) revert DealClosed();
        d.disputed = true;
        emit DisputeRaised(dealId, msg.sender, d.remaining);
    }

    function getAwardDigest(uint256 dealId, uint16 buyerBps, uint16 sellerBps, uint256 nonce)
        public
        view
        returns (bytes32)
    {
        return keccak256(
            abi.encodePacked("XONE_PQ_ARBITRATION_V1", block.chainid, address(this), dealId, buyerBps, sellerBps, nonce)
        );
    }

    function resolveDisputeByMLDSA(
        uint256 dealId,
        uint16 buyerBps,
        uint16 sellerBps,
        uint256 nonce,
        bytes calldata mlPk,
        bytes calldata mlSig
    ) external {
        Deal storage d = deals[dealId];
        if (!d.disputed) revert NotDisputed();
        if (d.closed) revert DealClosed();
        if (uint256(buyerBps) + uint256(sellerBps) != 10_000) revert InvalidSplit();
        if (nonce != d.nonce) revert InvalidNonce();
        if (mlPk.length != 1952 || keccak256(mlPk) != arbiterKeyHash) revert InvalidPubkeyHash();
        if (mlSig.length != 3309) revert InvalidMLDSASignature();

        bytes32 digest = getAwardDigest(dealId, buyerBps, sellerBps, nonce);
        (bool ok, bytes memory ret) = MLDSA65.staticcall(bytes.concat(mlPk, mlSig, digest));
        if (!ok || ret.length != 32 || abi.decode(ret, (uint256)) != 1) revert InvalidMLDSASignature();

        d.nonce = nonce + 1;
        d.closed = true;
        uint256 rem = d.remaining;
        d.remaining = 0;

        uint256 buyerAmt = (rem * buyerBps) / 10_000;
        uint256 sellerAmt = rem - buyerAmt;

        if (buyerAmt > 0) {
            (bool ok1, ) = payable(d.buyer).call{value: buyerAmt}("");
            if (!ok1) revert TransferFailed();
        }
        if (sellerAmt > 0) {
            (bool ok2, ) = payable(d.seller).call{value: sellerAmt}("");
            if (!ok2) revert TransferFailed();
        }
        emit DisputeResolvedPQ(dealId, buyerBps, sellerBps, buyerAmt, sellerAmt, msg.sender);
    }

    function getDealSummary(uint256 dealId)
        external
        view
        returns (address buyer, address seller, uint256 remaining, bool disputed, bool closed, uint256 nonce)
    {
        Deal storage d = deals[dealId];
        return (d.buyer, d.seller, d.remaining, d.disputed, d.closed, d.nonce);
    }
}

// ============================================================================
// TRACK 5A: ERC-4626 Multi-Strategy Yield Aggregator (Virtual-Offset Protection)
// ============================================================================
contract MockYieldStrategy {
    Wave11ERC20 public immutable asset;
    address public vault;
    address public immutable admin;
    string public label;

    error OnlyVault();
    error OnlyAdmin();

    constructor(address _asset, string memory _label) {
        asset = Wave11ERC20(_asset);
        admin = address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90);
        label = _label;
    }

    function setVault(address _vault) external {
        if (msg.sender != admin) revert OnlyAdmin();
        vault = _vault;
    }

    function totalAssets() external view returns (uint256) {
        return asset.balanceOf(address(this));
    }

    function deposit(uint256 amount) external {
        if (msg.sender != vault) revert OnlyVault();
        require(asset.transferFrom(msg.sender, address(this), amount), "strat dep");
    }

    function withdraw(uint256 amount, address to) external {
        if (msg.sender != vault) revert OnlyVault();
        require(asset.transfer(to, amount), "strat wd");
    }
}

contract MultiStrategyERC4626Vault {
    string public constant name = "xOne Multi-Strategy Vault";
    string public constant symbol = "xvUSDC";
    uint8 public constant decimals = 21; // 18 + 3 virtual decimals offset
    uint256 public constant VIRTUAL_SHARES = 1000; // 10^3 virtual offset
    uint256 public constant VIRTUAL_ASSETS = 1;

    Wave11ERC20 public immutable asset;
    MockYieldStrategy public immutable strategyA;
    MockYieldStrategy public immutable strategyB;
    address public immutable manager;

    uint256 public totalSupply;
    mapping(address => uint256) public balanceOf;
    uint256 public harvestCount;
    uint256 public lastHarvestTotalAssets;

    event Deposit(address indexed caller, address indexed owner, uint256 assets, uint256 shares);
    event Withdraw(address indexed caller, address indexed receiver, address indexed owner, uint256 assets, uint256 shares);
    event Allocated(address indexed strategy, uint256 amount);
    event Harvested(uint256 harvestId, uint256 totalAssets, uint256 idle, uint256 stratA, uint256 stratB);

    error OnlyManager();
    error InvalidStrategy();
    error InsufficientShares();
    error ZeroAmount();

    constructor(address _asset, address _strategyA, address _strategyB) {
        asset = Wave11ERC20(_asset);
        strategyA = MockYieldStrategy(_strategyA);
        strategyB = MockYieldStrategy(_strategyB);
        manager = address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90);
    }

    function totalAssets() public view returns (uint256) {
        return asset.balanceOf(address(this)) + strategyA.totalAssets() + strategyB.totalAssets();
    }

    function convertToShares(uint256 assets) public view returns (uint256) {
        return (assets * (totalSupply + VIRTUAL_SHARES)) / (totalAssets() + VIRTUAL_ASSETS);
    }

    function convertToAssets(uint256 shares) public view returns (uint256) {
        return (shares * (totalAssets() + VIRTUAL_ASSETS)) / (totalSupply + VIRTUAL_SHARES);
    }

    function deposit(uint256 assets, address receiver) external returns (uint256 shares) {
        if (assets == 0) revert ZeroAmount();
        shares = convertToShares(assets);
        require(shares > 0, "zero shares");
        require(asset.transferFrom(msg.sender, address(this), assets), "vault dep");
        totalSupply += shares;
        balanceOf[receiver] += shares;
        emit Deposit(msg.sender, receiver, assets, shares);
    }

    function allocate(address strategy, uint256 amount) external {
        if (msg.sender != manager) revert OnlyManager();
        if (strategy != address(strategyA) && strategy != address(strategyB)) revert InvalidStrategy();
        require(asset.approve(strategy, amount), "approve strat");
        MockYieldStrategy(strategy).deposit(amount);
        emit Allocated(strategy, amount);
    }

    function harvest() external returns (uint256 tot) {
        if (msg.sender != manager) revert OnlyManager();
        uint256 idle = asset.balanceOf(address(this));
        uint256 a = strategyA.totalAssets();
        uint256 b = strategyB.totalAssets();
        tot = idle + a + b;
        harvestCount++;
        lastHarvestTotalAssets = tot;
        emit Harvested(harvestCount, tot, idle, a, b);
    }

    function redeem(uint256 shares, address receiver, address owner) external returns (uint256 assets) {
        if (shares == 0) revert ZeroAmount();
        if (msg.sender != owner) revert InsufficientShares();
        if (balanceOf[owner] < shares) revert InsufficientShares();

        assets = convertToAssets(shares);
        balanceOf[owner] -= shares;
        totalSupply -= shares;

        uint256 idle = asset.balanceOf(address(this));
        if (idle < assets) {
            uint256 need = assets - idle;
            uint256 fromA = strategyA.totalAssets();
            if (fromA > 0) {
                uint256 pullA = need < fromA ? need : fromA;
                strategyA.withdraw(pullA, address(this));
                need -= pullA;
            }
            if (need > 0) {
                strategyB.withdraw(need, address(this));
            }
        }
        require(asset.transfer(receiver, assets), "vault wd");
        emit Withdraw(msg.sender, receiver, owner, assets, shares);
    }
}

// ============================================================================
// TRACK 5B: TypeScript SDK Target Contract (deployed via ethers v6 + viem v2)
// ============================================================================
contract TSCounterBox {
    uint256 public count;
    address public lastCaller;
    string public lastTag;

    event Incremented(address indexed caller, uint256 delta, uint256 newCount, string tag);

    constructor(uint256 initialCount) {
        count = initialCount;
        lastCaller = address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90);
        lastTag = "init";
    }

    function increment(uint256 delta, string calldata tag) external returns (uint256) {
        count += delta;
        lastCaller = msg.sender;
        lastTag = tag;
        emit Incremented(msg.sender, delta, count, tag);
        return count;
    }
}
