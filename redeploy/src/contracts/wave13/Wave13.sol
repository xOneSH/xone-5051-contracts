// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

// ============================================================================
// TRACK 1: Post-Quantum "Send with Undo" / Reversible Transfer Vault (0x0113)
// Uses EIP-8037 pubkey-hash storage (bytes32) with full ML-DSA-65 pubkey in calldata.
// ============================================================================
contract PQReversibleVault {
    address public constant MLDSA65 = address(0x0113);

    bytes32 public constant DOMAIN_TYPEHASH =
        keccak256("EIP712Domain(string name,string version,uint256 chainId,address verifyingContract)");
    bytes32 public constant CLAWBACK_TYPEHASH =
        keccak256("Clawback(uint256 transferId,address sender,address recipient,uint256 amount)");

    bytes32 public immutable DOMAIN_SEPARATOR;

    enum Status {
        Pending,
        Finalized,
        ClawedBack
    }

    struct TransferRecord {
        address sender;
        address recipient;
        uint256 amount;
        uint256 unlockAt;
        bytes32 senderKeyHash;
        Status status;
    }

    uint256 public nextTransferId;
    mapping(uint256 => TransferRecord) public transfers;

    event TransferDeposited(
        uint256 indexed transferId,
        address indexed sender,
        address indexed recipient,
        uint256 amount,
        uint256 unlockAt,
        bytes32 senderKeyHash
    );
    event TransferClawedBack(uint256 indexed transferId, address indexed sender, uint256 amount);
    event TransferFinalized(uint256 indexed transferId, address indexed recipient, uint256 amount);

    error ZeroAmount();
    error InvalidRecipient();
    error InvalidWindow();
    error InvalidKeyHash();
    error TransferNotFound();
    error NotPending();
    error UndoWindowExpired(uint256 unlockAt, uint256 nowTs);
    error UndoWindowActive(uint256 unlockAt, uint256 nowTs);
    error NotRecipient();
    error InvalidMLDSASignature();
    error NativeTransferFailed();

    constructor() {
        DOMAIN_SEPARATOR = keccak256(
            abi.encode(
                DOMAIN_TYPEHASH,
                keccak256("PQReversibleVault"),
                keccak256("1"),
                block.chainid,
                address(this)
            )
        );
    }

    function depositReversible(
        address recipient,
        uint256 undoWindowSecs,
        bytes32 senderKeyHash
    ) external payable returns (uint256 transferId) {
        if (msg.value == 0) revert ZeroAmount();
        if (recipient == address(0)) revert InvalidRecipient();
        if (undoWindowSecs == 0) revert InvalidWindow();
        if (senderKeyHash == bytes32(0)) revert InvalidKeyHash();

        transferId = ++nextTransferId;
        uint256 unlockAt = block.timestamp + undoWindowSecs;
        transfers[transferId] = TransferRecord({
            sender: msg.sender,
            recipient: recipient,
            amount: msg.value,
            unlockAt: unlockAt,
            senderKeyHash: senderKeyHash,
            status: Status.Pending
        });

        emit TransferDeposited(transferId, msg.sender, recipient, msg.value, unlockAt, senderKeyHash);
    }

    function clawbackDigest(uint256 transferId) public view returns (bytes32) {
        TransferRecord storage t = transfers[transferId];
        if (t.sender == address(0)) revert TransferNotFound();
        bytes32 structHash = keccak256(
            abi.encode(CLAWBACK_TYPEHASH, transferId, t.sender, t.recipient, t.amount)
        );
        return keccak256(abi.encodePacked("\x19\x01", DOMAIN_SEPARATOR, structHash));
    }

    function clawbackWithMLDSA(
        uint256 transferId,
        bytes calldata mlPk,
        bytes calldata mlSig
    ) external {
        TransferRecord storage t = transfers[transferId];
        if (t.sender == address(0)) revert TransferNotFound();
        if (t.status != Status.Pending) revert NotPending();
        if (block.timestamp >= t.unlockAt) revert UndoWindowExpired(t.unlockAt, block.timestamp);
        if (mlPk.length != 1952 || keccak256(mlPk) != t.senderKeyHash || mlSig.length != 3309) {
            revert InvalidMLDSASignature();
        }

        bytes32 digest = clawbackDigest(transferId);
        (bool ok, bytes memory ret) = MLDSA65.staticcall(bytes.concat(mlPk, mlSig, digest));
        if (!ok || ret.length != 32 || abi.decode(ret, (uint256)) != 1) {
            revert InvalidMLDSASignature();
        }

        t.status = Status.ClawedBack;
        uint256 amount = t.amount;
        (bool sent, ) = payable(t.sender).call{value: amount}("");
        if (!sent) revert NativeTransferFailed();
        emit TransferClawedBack(transferId, t.sender, amount);
    }

    function finalize(uint256 transferId) external {
        TransferRecord storage t = transfers[transferId];
        if (t.sender == address(0)) revert TransferNotFound();
        if (t.status != Status.Pending) revert NotPending();
        if (msg.sender != t.recipient) revert NotRecipient();
        if (block.timestamp < t.unlockAt) revert UndoWindowActive(t.unlockAt, block.timestamp);

        t.status = Status.Finalized;
        uint256 amount = t.amount;
        (bool sent, ) = payable(t.recipient).call{value: amount}("");
        if (!sent) revert NativeTransferFailed();
        emit TransferFinalized(transferId, t.recipient, amount);
    }
}

// ============================================================================
// TRACK 2: Hybrid Threshold PQ Treasury (2-of-3 across 0x0113 + 0x0115)
// Scheme 0 = ML-DSA-65 (0x0113), Scheme 1 = SLH-DSA-SHA2-128s (0x0115).
// ============================================================================
contract HybridPQTreasury {
    address public constant MLDSA65 = address(0x0113);
    address public constant SLHDSA128S = address(0x0115);

    bytes32 public constant DOMAIN_TYPEHASH =
        keccak256("EIP712Domain(string name,string version,uint256 chainId,address verifyingContract)");
    bytes32 public constant SPEND_TYPEHASH =
        keccak256("TreasurySpend(address to,uint256 amount,uint256 nonce)");

    bytes32 public immutable DOMAIN_SEPARATOR;
    uint256 public immutable threshold;
    uint256 public immutable dailyCap;

    struct Guardian {
        bytes32 keyHash;
        uint8 scheme; // 0 = ML-DSA-65, 1 = SLH-DSA-SHA2-128s
    }

    Guardian[3] public guardians;
    uint256 public nonce;
    uint256 public currentDay;
    uint256 public dailySpent;

    event TreasuryFunded(address indexed sender, uint256 amount);
    event TreasurySpend(
        uint256 indexed spendNonce,
        address indexed to,
        uint256 amount,
        uint256 dailySpentAfter,
        uint256 signerMask
    );

    error InvalidConfig();
    error UnderThreshold(uint256 got, uint256 required);
    error ArrayLengthMismatch();
    error InvalidGuardianId(uint8 gid);
    error DuplicateSigner(uint8 gid);
    error InvalidGuardianSignature(uint8 gid, uint8 scheme);
    error DailyCapExceeded(uint256 dailySpentSoFar, uint256 requested, uint256 cap);
    error InsufficientTreasuryBalance();
    error NativeTransferFailed();

    constructor(
        bytes32[3] memory _keyHashes,
        uint8[3] memory _schemes,
        uint256 _threshold,
        uint256 _dailyCap
    ) {
        if (_threshold == 0 || _threshold > 3 || _dailyCap == 0) revert InvalidConfig();
        for (uint256 i = 0; i < 3; i++) {
            if (_keyHashes[i] == bytes32(0) || _schemes[i] > 1) revert InvalidConfig();
            guardians[i] = Guardian({keyHash: _keyHashes[i], scheme: _schemes[i]});
        }
        threshold = _threshold;
        dailyCap = _dailyCap;
        currentDay = block.timestamp / 1 days;
        DOMAIN_SEPARATOR = keccak256(
            abi.encode(
                DOMAIN_TYPEHASH,
                keccak256("HybridPQTreasury"),
                keccak256("1"),
                block.chainid,
                address(this)
            )
        );
    }

    receive() external payable {
        emit TreasuryFunded(msg.sender, msg.value);
    }

    function spendDigest(address to, uint256 amount, uint256 _nonce) public view returns (bytes32) {
        bytes32 structHash = keccak256(abi.encode(SPEND_TYPEHASH, to, amount, _nonce));
        return keccak256(abi.encodePacked("\x19\x01", DOMAIN_SEPARATOR, structHash));
    }

    function executeSpend(
        address payable to,
        uint256 amount,
        uint8[] calldata guardianIds,
        bytes[] calldata pubkeys,
        bytes[] calldata sigs
    ) external {
        uint256 n = guardianIds.length;
        if (n < threshold) revert UnderThreshold(n, threshold);
        if (pubkeys.length != n || sigs.length != n) revert ArrayLengthMismatch();
        if (address(this).balance < amount) revert InsufficientTreasuryBalance();

        uint256 day = block.timestamp / 1 days;
        if (day > currentDay) {
            currentDay = day;
            dailySpent = 0;
        }
        if (dailySpent + amount > dailyCap) {
            revert DailyCapExceeded(dailySpent, amount, dailyCap);
        }

        uint256 currentNonce = nonce;
        bytes32 digest = spendDigest(to, amount, currentNonce);
        uint256 seenMask = 0;

        for (uint256 i = 0; i < n; i++) {
            uint8 gid = guardianIds[i];
            if (gid >= 3) revert InvalidGuardianId(gid);
            uint256 bit = uint256(1) << gid;
            if ((seenMask & bit) != 0) revert DuplicateSigner(gid);
            seenMask |= bit;

            Guardian memory g = guardians[gid];
            bytes calldata pk = pubkeys[i];
            bytes calldata sig = sigs[i];
            if (keccak256(pk) != g.keyHash) revert InvalidGuardianSignature(gid, g.scheme);

            if (g.scheme == 0) {
                if (pk.length != 1952 || sig.length != 3309) revert InvalidGuardianSignature(gid, 0);
                (bool ok, bytes memory ret) = MLDSA65.staticcall(bytes.concat(pk, sig, digest));
                if (!ok || ret.length != 32 || abi.decode(ret, (uint256)) != 1) {
                    revert InvalidGuardianSignature(gid, 0);
                }
            } else {
                if (pk.length != 32 || sig.length != 7856) revert InvalidGuardianSignature(gid, 1);
                (bool ok, bytes memory ret) = SLHDSA128S.staticcall(bytes.concat(pk, sig, digest));
                if (!ok || ret.length != 32 || abi.decode(ret, (uint256)) != 1) {
                    revert InvalidGuardianSignature(gid, 1);
                }
            }
        }

        nonce = currentNonce + 1;
        dailySpent += amount;

        (bool sent, ) = to.call{value: amount}("");
        if (!sent) revert NativeTransferFailed();
        emit TreasurySpend(currentNonce, to, amount, dailySpent, seenMask);
    }
}

// ============================================================================
// TRACK 3: On-Chain Subscription & Pull-Payment Billing Protocol
// ============================================================================
contract SubBillingToken {
    string public constant name = "Sub Billing USD";
    string public constant symbol = "sbUSD";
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
        uint256 allowed = allowance[from][msg.sender];
        if (allowed < amount) revert InsufficientAllowance();
        if (balanceOf[from] < amount) revert InsufficientBalance();
        if (allowed != type(uint256).max) {
            allowance[from][msg.sender] = allowed - amount;
        }
        balanceOf[from] -= amount;
        balanceOf[to] += amount;
        emit Transfer(from, to, amount);
        return true;
    }
}

interface IERC20Minimal {
    function transferFrom(address from, address to, uint256 amount) external returns (bool);
    function transfer(address to, uint256 amount) external returns (bool);
    function approve(address spender, uint256 amount) external returns (bool);
    function balanceOf(address account) external view returns (uint256);
}

contract SubscriptionBilling {
    struct Subscription {
        address subscriber;
        address merchant;
        address token;
        uint256 maxPerPeriod;
        uint256 intervalSecs;
        uint256 maxTotalCap;
        uint256 totalPulled;
        uint256 lastPullAt;
        bool active;
    }

    uint256 public nextSubId;
    mapping(uint256 => Subscription) public subscriptions;

    event Subscribed(
        uint256 indexed subId,
        address indexed subscriber,
        address indexed merchant,
        address token,
        uint256 maxPerPeriod,
        uint256 intervalSecs,
        uint256 maxTotalCap
    );
    event SubscriptionPulled(
        uint256 indexed subId,
        address indexed merchant,
        uint256 amount,
        uint256 totalPulled
    );
    event SubscriptionCancelled(uint256 indexed subId, address indexed subscriber);

    error InvalidParams();
    error NotFound();
    error NotMerchant();
    error NotSubscriber();
    error InactiveSubscription();
    error ExceedsPeriodCap(uint256 amount, uint256 maxPerPeriod);
    error ExceedsTotalCap(uint256 projected, uint256 maxTotalCap);
    error IntervalNotElapsed(uint256 nextAllowedAt, uint256 nowTs);
    error TransferFromFailed();

    function subscribe(
        address merchant,
        address token,
        uint256 maxPerPeriod,
        uint256 intervalSecs,
        uint256 maxTotalCap
    ) external returns (uint256 subId) {
        if (
            merchant == address(0) ||
            token == address(0) ||
            maxPerPeriod == 0 ||
            intervalSecs == 0 ||
            maxTotalCap < maxPerPeriod
        ) revert InvalidParams();

        subId = ++nextSubId;
        subscriptions[subId] = Subscription({
            subscriber: msg.sender,
            merchant: merchant,
            token: token,
            maxPerPeriod: maxPerPeriod,
            intervalSecs: intervalSecs,
            maxTotalCap: maxTotalCap,
            totalPulled: 0,
            lastPullAt: 0,
            active: true
        });

        emit Subscribed(subId, msg.sender, merchant, token, maxPerPeriod, intervalSecs, maxTotalCap);
    }

    function pull(uint256 subId, uint256 amount) external {
        Subscription storage s = subscriptions[subId];
        if (s.subscriber == address(0)) revert NotFound();
        if (!s.active) revert InactiveSubscription();
        if (msg.sender != s.merchant) revert NotMerchant();
        if (amount == 0 || amount > s.maxPerPeriod) revert ExceedsPeriodCap(amount, s.maxPerPeriod);
        if (s.totalPulled + amount > s.maxTotalCap) revert ExceedsTotalCap(s.totalPulled + amount, s.maxTotalCap);
        if (s.lastPullAt != 0 && block.timestamp < s.lastPullAt + s.intervalSecs) {
            revert IntervalNotElapsed(s.lastPullAt + s.intervalSecs, block.timestamp);
        }

        s.lastPullAt = block.timestamp;
        s.totalPulled += amount;

        bool ok = IERC20Minimal(s.token).transferFrom(s.subscriber, s.merchant, amount);
        if (!ok) revert TransferFromFailed();
        emit SubscriptionPulled(subId, s.merchant, amount, s.totalPulled);
    }

    function cancel(uint256 subId) external {
        Subscription storage s = subscriptions[subId];
        if (s.subscriber == address(0)) revert NotFound();
        if (msg.sender != s.subscriber) revert NotSubscriber();
        if (!s.active) revert InactiveSubscription();
        s.active = false;
        emit SubscriptionCancelled(subId, msg.sender);
    }
}

// ============================================================================
// TRACK 4: Bonding Curve Token Launchpad with Auto-Graduation to AMM Liquidity
// ============================================================================
contract LaunchToken {
    string public constant name = "Wave13 Launch Token";
    string public constant symbol = "W13L";
    uint8 public constant decimals = 18;

    address public immutable owner;
    address public minter;

    uint256 public totalSupply;
    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);
    event MinterSet(address indexed minter);

    error NotOwner();
    error NotMinter();
    error InsufficientBalance();
    error InsufficientAllowance();

    constructor() {
        owner = address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90);
    }

    function setMinter(address _minter) external {
        if (msg.sender != owner) revert NotOwner();
        minter = _minter;
        emit MinterSet(_minter);
    }

    function mint(address to, uint256 amount) external {
        if (msg.sender != minter) revert NotMinter();
        totalSupply += amount;
        balanceOf[to] += amount;
        emit Transfer(address(0), to, amount);
    }

    function burnFrom(address from, uint256 amount) external {
        if (msg.sender != minter) revert NotMinter();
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
        uint256 allowed = allowance[from][msg.sender];
        if (allowed < amount) revert InsufficientAllowance();
        if (balanceOf[from] < amount) revert InsufficientBalance();
        if (allowed != type(uint256).max) {
            allowance[from][msg.sender] = allowed - amount;
        }
        balanceOf[from] -= amount;
        balanceOf[to] += amount;
        emit Transfer(from, to, amount);
        return true;
    }
}

contract CurveAMM {
    address public immutable token;
    uint256 public reserveXdc;
    uint256 public reserveToken;
    uint256 public totalLpSupply;
    mapping(address => uint256) public lpBalanceOf;

    event LiquidityInitialized(address indexed lpRecipient, uint256 xdcIn, uint256 tokenIn, uint256 lpMinted);
    event SwapXdcForTokens(address indexed trader, uint256 xdcIn, uint256 tokensOut);

    constructor(address _token) { token = _token; }

    function addInitialLiquidity(uint256 tokenAmount, address lpRecipient) external payable returns (uint256 lpMinted) {
        require(totalLpSupply == 0 && msg.value > 0 && tokenAmount > 0);
        require(IERC20Minimal(token).transferFrom(msg.sender, address(this), tokenAmount));
        reserveXdc = msg.value;
        reserveToken = tokenAmount;
        unchecked {
            uint256 y = msg.value * tokenAmount;
            uint256 z = y;
            uint256 x = y / 2 + 1;
            while (x < z) { z = x; x = (y / x + x) / 2; }
            lpMinted = z;
        }
        totalLpSupply = lpMinted;
        lpBalanceOf[lpRecipient] = lpMinted;
        emit LiquidityInitialized(lpRecipient, msg.value, tokenAmount, lpMinted);
    }

    function swapXdcForTokens(uint256 minTokensOut) external payable returns (uint256 tokensOut) {
        require(totalLpSupply > 0 && msg.value > 0);
        unchecked {
            uint256 xdcInFee = msg.value * 997;
            tokensOut = (xdcInFee * reserveToken) / (reserveXdc * 1000 + xdcInFee);
        }
        require(tokensOut >= minTokensOut);
        reserveXdc += msg.value;
        reserveToken -= tokensOut;
        require(IERC20Minimal(token).transfer(msg.sender, tokensOut));
        emit SwapXdcForTokens(msg.sender, msg.value, tokensOut);
    }
}

contract BondingCurveLaunchpad {
    uint256 internal constant BASE_PRICE = 1e14;
    uint256 internal constant SLOPE = 1e11;
    uint256 internal constant GRADUATION_THRESHOLD = 0.5 ether;

    LaunchToken public immutable token;
    CurveAMM public immutable amm;

    uint256 public curveSupply;
    uint256 public curveReserve;
    bool public graduated;

    event CurveBuy(address indexed buyer, uint256 xdcIn, uint256 tokensOut);
    event CurveSell(address indexed seller, uint256 tokensIn, uint256 xdcOut);
    event Graduated(address indexed amm, uint256 xdcSeeded, uint256 tokensSeeded, uint256 lpLocked);

    constructor(address _token, address _amm) {
        token = LaunchToken(_token);
        amm = CurveAMM(_amm);
    }

    function buy(uint256 minTokensOut) external payable returns (uint256 tokensOut) {
        require(!graduated && msg.value > 0);
        unchecked {
            uint256 b = curveSupply + 1000e18;
            uint256 y = b * b + msg.value * 2e25;
            uint256 z = y;
            uint256 x = y / 2 + 1;
            while (x < z) { z = x; x = (y / x + x) / 2; }
            tokensOut = z - b;
        }
        require(tokensOut >= minTokensOut && tokensOut > 0);
        curveSupply += tokensOut;
        curveReserve += msg.value;
        token.mint(msg.sender, tokensOut);
        emit CurveBuy(msg.sender, msg.value, tokensOut);

        if (curveReserve >= GRADUATION_THRESHOLD) {
            graduated = true;
            uint256 xdcSeed = curveReserve;
            curveReserve = 0;
            uint256 tokSeed;
            unchecked {
                uint256 spot = BASE_PRICE + (SLOPE * curveSupply) / 1e18;
                tokSeed = (xdcSeed * 1e18) / spot;
            }
            token.mint(address(this), tokSeed);
            token.approve(address(amm), tokSeed);
            uint256 lp = amm.addInitialLiquidity{value: xdcSeed}(tokSeed, address(0x000000000000000000000000000000000000dEaD));
            emit Graduated(address(amm), xdcSeed, tokSeed, lp);
        }
    }

    function sell(uint256 tokenAmount, uint256 minXdcOut) external returns (uint256 xdcOut) {
        require(!graduated && tokenAmount > 0 && tokenAmount <= curveSupply);
        unchecked {
            uint256 bNew = (curveSupply - tokenAmount) + 1000e18;
            xdcOut = (tokenAmount * (2 * bNew + tokenAmount)) / 2e25;
        }
        if (xdcOut > curveReserve) xdcOut = curveReserve;
        require(xdcOut >= minXdcOut && xdcOut > 0);
        curveSupply -= tokenAmount;
        curveReserve -= xdcOut;
        token.burnFrom(msg.sender, tokenAmount);
        (bool ok, ) = payable(msg.sender).call{value: xdcOut}("");
        require(ok);
        emit CurveSell(msg.sender, tokenAmount, xdcOut);
    }
}

// ============================================================================
// TRACK 5: EIP-1167 Minimal Clones Factory + ERC-1967 UpgradeableBeacon
// ============================================================================
interface IBeacon {
    function implementation() external view returns (address);
}

contract CounterImplV1 {
    uint256 public count;
    event Incremented(address indexed caller, uint256 newCount, uint256 version);
    function version() external pure returns (uint256) { return 1; }
    function increment() external { count += 1; emit Incremented(msg.sender, count, 1); }
}

contract CounterImplV2 {
    uint256 public count;
    event Incremented(address indexed caller, uint256 newCount, uint256 version);
    function version() external pure returns (uint256) { return 2; }
    function increment() external { count += 10; emit Incremented(msg.sender, count, 2); }
}

contract UpgradeableBeacon is IBeacon {
    address private immutable _owner;
    address private _impl;
    event Upgraded(address indexed implementation);

    constructor(address initialImpl) {
        _owner = address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90);
        _impl = initialImpl;
        emit Upgraded(initialImpl);
    }

    function implementation() external view override returns (address) { return _impl; }

    function upgradeTo(address newImpl) external {
        require(msg.sender == _owner && newImpl.code.length > 0);
        _impl = newImpl;
        emit Upgraded(newImpl);
    }
}

contract BeaconProxy {
    address private immutable _beacon;
    constructor(address beacon_) { _beacon = beacon_; }

    fallback() external {
        address impl = IBeacon(_beacon).implementation();
        assembly {
            calldatacopy(0, 0, calldatasize())
            let ok := delegatecall(gas(), impl, 0, calldatasize(), 0, 0)
            returndatacopy(0, 0, returndatasize())
            if iszero(ok) { revert(0, returndatasize()) }
            return(0, returndatasize())
        }
    }
}

contract BeaconCloneFactory {
    address private immutable _tpl;
    uint256 public cloneCount;
    mapping(uint256 => address) public clones;
    event CloneDeployed(address indexed clone, uint256 indexed index);

    constructor(address tpl_) { _tpl = tpl_; }

    function deployClone() external returns (address clone) {
        address target = _tpl;
        assembly {
            let ptr := mload(0x40)
            mstore(ptr, 0x3d602d80600a3d3981f3363d3d373d3d3d363d73000000000000000000000000)
            mstore(add(ptr, 0x14), shl(0x60, target))
            mstore(add(ptr, 0x28), 0x5af43d82803e903d91602b57fd5bf30000000000000000000000000000000000)
            clone := create(0, ptr, 0x37)
        }
        uint256 idx = cloneCount;
        unchecked { cloneCount = idx + 1; }
        clones[idx] = clone;
        emit CloneDeployed(clone, idx);
    }
}