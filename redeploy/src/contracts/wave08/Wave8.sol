// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

// ============================================================================
// Shared ERC-20 & 0x0113 ML-DSA-65 Verification Library
// ============================================================================

library MLDSA65Verifier {
    address internal constant PRECOMPILE = address(0x0113);

    function verify(bytes memory pk, bytes calldata sig, bytes32 digest) internal view returns (bool) {
        if (pk.length != 1952 || sig.length != 3309) return false;
        (bool ok, bytes memory ret) = PRECOMPILE.staticcall(bytes.concat(pk, sig, digest));
        return ok && ret.length == 32 && abi.decode(ret, (uint256)) == 1;
    }
}

contract Wave8ERC20 {
    string public name;
    string public symbol;
    uint8 public constant decimals = 18;
    uint256 public totalSupply;
    address public owner;

    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);

    error OnlyOwner();
    error InsufficientBalance();
    error InsufficientAllowance();

    constructor(string memory _name, string memory _symbol, uint256 initialSupply) {
        name = _name;
        symbol = _symbol;
        owner = address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90);
        if (initialSupply > 0) {
            totalSupply = initialSupply;
            balanceOf[address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90)] = initialSupply;
            emit Transfer(address(0), address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90), initialSupply);
        }
    }

    function mint(address to, uint256 amount) external {
        if (msg.sender != owner) revert OnlyOwner();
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
        unchecked {
            balanceOf[msg.sender] -= amount;
            balanceOf[to] += amount;
        }
        emit Transfer(msg.sender, to, amount);
        return true;
    }

    function transferFrom(address from, address to, uint256 amount) external returns (bool) {
        uint256 allowed = allowance[from][msg.sender];
        if (allowed < amount) revert InsufficientAllowance();
        if (balanceOf[from] < amount) revert InsufficientBalance();
        unchecked {
            if (allowed != type(uint256).max) allowance[from][msg.sender] = allowed - amount;
            balanceOf[from] -= amount;
            balanceOf[to] += amount;
        }
        emit Transfer(from, to, amount);
        return true;
    }
}

// ============================================================================
// TRACK 1: Cross-Chain Lock-and-Mint Bridge with 0x0113 ML-DSA-65 2-of-3 Quorum
// ============================================================================

contract WrappedBridgeToken {
    string public constant name = "Wrapped xOne Bridge Token";
    string public constant symbol = "wXBS";
    uint8 public constant decimals = 18;
    uint256 public totalSupply;
    address public bridge;
    address public admin;

    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);
    event BridgeSet(address indexed bridge);

    error OnlyAdmin();
    error OnlyBridge();
    error InsufficientBalance();
    error InsufficientAllowance();

    constructor() {
        admin = address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90);
    }

    function setBridge(address _bridge) external {
        if (msg.sender != admin) revert OnlyAdmin();
        bridge = _bridge;
        emit BridgeSet(_bridge);
    }

    function mint(address to, uint256 amount) external {
        if (msg.sender != bridge) revert OnlyBridge();
        totalSupply += amount;
        balanceOf[to] += amount;
        emit Transfer(address(0), to, amount);
    }

    function burnFromBridge(address from, uint256 amount) external {
        if (msg.sender != bridge) revert OnlyBridge();
        if (balanceOf[from] < amount) revert InsufficientBalance();
        unchecked {
            balanceOf[from] -= amount;
            totalSupply -= amount;
        }
        emit Transfer(from, address(0), amount);
    }

    function approve(address spender, uint256 amount) external returns (bool) {
        allowance[msg.sender][spender] = amount;
        emit Approval(msg.sender, spender, amount);
        return true;
    }

    function transfer(address to, uint256 amount) external returns (bool) {
        if (balanceOf[msg.sender] < amount) revert InsufficientBalance();
        unchecked {
            balanceOf[msg.sender] -= amount;
            balanceOf[to] += amount;
        }
        emit Transfer(msg.sender, to, amount);
        return true;
    }
}

contract PQGuardianBridge {
    Wave8ERC20 public immutable sourceToken;
    WrappedBridgeToken public immutable wrappedToken;
    uint256 public immutable threshold;

    bytes[3] private guardianPubkeys;
    uint256 public lockNonce;
    uint256 public burnNonce;
    mapping(bytes32 => bool) public executed;

    event Locked(uint256 indexed nonce, address indexed sender, address indexed recipient, uint256 amount, uint256 dstChainId);
    event MintedWithQuorum(uint256 indexed srcChainId, uint256 indexed srcNonce, address indexed recipient, uint256 amount, uint256 signerMask);
    event Burned(uint256 indexed nonce, address indexed sender, address indexed dstRecipient, uint256 amount, uint256 dstChainId);

    error InvalidPubkeyLength();
    error InvalidThreshold();
    error ZeroAmount();
    error AlreadyExecuted();
    error QuorumNotMet();
    error InvalidGuardianId();
    error DuplicateGuardian();
    error InvalidPQSignature();

    constructor(
        address _sourceToken,
        address _wrappedToken,
        bytes memory g0,
        bytes memory g1,
        bytes memory g2,
        uint256 _threshold
    ) {
        if (g0.length != 1952 || g1.length != 1952 || g2.length != 1952) revert InvalidPubkeyLength();
        if (_threshold == 0 || _threshold > 3) revert InvalidThreshold();
        sourceToken = Wave8ERC20(_sourceToken);
        wrappedToken = WrappedBridgeToken(_wrappedToken);
        guardianPubkeys[0] = g0;
        guardianPubkeys[1] = g1;
        guardianPubkeys[2] = g2;
        threshold = _threshold;
    }

    function getGuardianPubkeyHash(uint8 id) external view returns (bytes32) {
        if (id >= 3) revert InvalidGuardianId();
        return keccak256(guardianPubkeys[id]);
    }

    function getMintDigest(
        uint256 srcChainId,
        uint256 srcNonce,
        address recipient,
        uint256 amount
    ) public view returns (bytes32) {
        return keccak256(
            abi.encode("XONE_PQ_BRIDGE_MINT_V1", block.chainid, address(this), srcChainId, srcNonce, recipient, amount)
        );
    }

    function lock(address recipient, uint256 amount, uint256 dstChainId) external returns (uint256 nonce) {
        if (amount == 0) revert ZeroAmount();
        require(sourceToken.transferFrom(msg.sender, address(this), amount), "transferFrom failed");
        nonce = lockNonce++;
        emit Locked(nonce, msg.sender, recipient, amount, dstChainId);
    }

    function mintWithQuorum(
        uint256 srcChainId,
        uint256 srcNonce,
        address recipient,
        uint256 amount,
        uint8[] calldata guardianIds,
        bytes[] calldata sigs
    ) external {
        if (amount == 0) revert ZeroAmount();
        bytes32 replayKey = keccak256(abi.encode(srcChainId, srcNonce));
        if (executed[replayKey]) revert AlreadyExecuted();
        if (guardianIds.length < threshold || guardianIds.length != sigs.length) revert QuorumNotMet();

        bytes32 digest = getMintDigest(srcChainId, srcNonce, recipient, amount);
        uint256 seenMask = 0;

        for (uint256 i = 0; i < guardianIds.length; i++) {
            uint8 gid = guardianIds[i];
            if (gid >= 3) revert InvalidGuardianId();
            uint256 bit = 1 << gid;
            if ((seenMask & bit) != 0) revert DuplicateGuardian();
            seenMask |= bit;

            if (!MLDSA65Verifier.verify(guardianPubkeys[gid], sigs[i], digest)) {
                revert InvalidPQSignature();
            }
        }

        executed[replayKey] = true;
        wrappedToken.mint(recipient, amount);
        emit MintedWithQuorum(srcChainId, srcNonce, recipient, amount, seenMask);
    }

    function burn(uint256 amount, address dstRecipient, uint256 dstChainId) external returns (uint256 nonce) {
        if (amount == 0) revert ZeroAmount();
        wrappedToken.burnFromBridge(msg.sender, amount);
        nonce = burnNonce++;
        emit Burned(nonce, msg.sender, dstRecipient, amount, dstChainId);
    }
}

// ============================================================================
// TRACK 2: EIP-7702 Batch Executor + Scoped PQ Session Keys (0x0113 ML-DSA-65)
// ============================================================================

contract SessionTargetVault {
    mapping(address => uint256) public credits;
    mapping(address => uint256) public callCount;
    string public lastNote;
    address public lastCaller;

    event Credited(address indexed caller, address indexed recipient, uint256 amount);
    event NoteRecorded(address indexed caller, string note);

    function credit(address recipient, uint256 amount) external {
        credits[recipient] += amount;
        callCount[msg.sender] += 1;
        lastCaller = msg.sender;
        emit Credited(msg.sender, recipient, amount);
    }

    function recordNote(string calldata note) external {
        lastNote = note;
        callCount[msg.sender] += 1;
        lastCaller = msg.sender;
        emit NoteRecorded(msg.sender, note);
    }
}

contract PQSession7702Executor {
    struct Call {
        address target;
        uint256 value;
        bytes data;
    }

    struct SessionKey {
        bytes pubkey;
        uint64 validUntil;
        uint256 spendLimit;
        uint256 spent;
        address allowedTarget;
        bool active;
    }

    mapping(bytes32 => SessionKey) private sessions;
    uint256 public pqNonce;

    event SessionRegistered(bytes32 indexed sessionId, uint64 validUntil, uint256 spendLimit, address allowedTarget);
    event BatchExecuted(uint256 callCount);
    event SessionBatchExecuted(bytes32 indexed sessionId, uint256 indexed nonce, uint256 callCount, uint256 totalSpend);

    error OnlySelf();
    error InvalidPubkeyLength();
    error SessionNotActive();
    error SessionExpired();
    error DeadlineExpired();
    error SpendLimitExceeded();
    error TargetNotAllowed();
    error InvalidPQSignature();
    error SubcallFailed(uint256 index);

    receive() external payable {}

    function registerSession(
        bytes calldata pubkey,
        uint64 validUntil,
        uint256 spendLimit,
        address allowedTarget
    ) external returns (bytes32 sessionId) {
        if (msg.sender != address(this)) revert OnlySelf();
        if (pubkey.length != 1952) revert InvalidPubkeyLength();
        sessionId = keccak256(pubkey);
        sessions[sessionId] = SessionKey({
            pubkey: pubkey,
            validUntil: validUntil,
            spendLimit: spendLimit,
            spent: 0,
            allowedTarget: allowedTarget,
            active: true
        });
        emit SessionRegistered(sessionId, validUntil, spendLimit, allowedTarget);
    }

    function getSessionInfo(bytes32 sessionId)
        external
        view
        returns (uint64 validUntil, uint256 spendLimit, uint256 spent, address allowedTarget, bool active)
    {
        SessionKey storage s = sessions[sessionId];
        return (s.validUntil, s.spendLimit, s.spent, s.allowedTarget, s.active);
    }

    function getSessionBatchDigest(
        bytes32 sessionId,
        uint256 nonce,
        uint256 totalSpend,
        uint256 deadline,
        Call[] calldata calls
    ) public view returns (bytes32) {
        bytes32 callsHash = keccak256(abi.encode(calls));
        return keccak256(
            abi.encode("XONE_7702_PQ_SESSION_V1", block.chainid, address(this), sessionId, nonce, totalSpend, deadline, callsHash)
        );
    }

    function executeBatch(Call[] calldata calls) external {
        if (msg.sender != address(this)) revert OnlySelf();
        for (uint256 i = 0; i < calls.length; i++) {
            (bool ok, ) = calls[i].target.call{value: calls[i].value}(calls[i].data);
            if (!ok) revert SubcallFailed(i);
        }
        emit BatchExecuted(calls.length);
    }

    function executeBatchWithSession(
        bytes32 sessionId,
        Call[] calldata calls,
        uint256 totalSpend,
        uint256 deadline,
        bytes calldata pqSig
    ) external {
        SessionKey storage s = sessions[sessionId];
        if (!s.active) revert SessionNotActive();
        if (block.timestamp > s.validUntil) revert SessionExpired();
        if (block.timestamp > deadline) revert DeadlineExpired();
        if (s.spent + totalSpend > s.spendLimit) revert SpendLimitExceeded();

        for (uint256 i = 0; i < calls.length; i++) {
            if (s.allowedTarget != address(0) && calls[i].target != s.allowedTarget) {
                revert TargetNotAllowed();
            }
        }

        uint256 nonce = pqNonce;
        bytes32 digest = getSessionBatchDigest(sessionId, nonce, totalSpend, deadline, calls);
        if (!MLDSA65Verifier.verify(s.pubkey, pqSig, digest)) {
            revert InvalidPQSignature();
        }

        unchecked {
            pqNonce = nonce + 1;
            s.spent += totalSpend;
        }

        for (uint256 i = 0; i < calls.length; i++) {
            (bool ok, ) = calls[i].target.call{value: calls[i].value}(calls[i].data);
            if (!ok) revert SubcallFailed(i);
        }
        emit SessionBatchExecuted(sessionId, nonce, calls.length, totalSpend);
    }
}

// ============================================================================
// TRACK 3: ERC-4337-Style EntryPoint + Verifying PQ Paymaster (0x0113 ML-DSA-65)
// ============================================================================

interface IPQ4337Account {
    function validateUserOp(bytes32 userOpHash, uint256 expectedNonce, bytes calldata sig) external returns (bool);
}

interface IPQPaymaster {
    function validatePaymasterUserOp(bytes32 userOpHash, uint64 validUntil, bytes calldata sig) external view returns (bool);
}

contract PQEntryPoint {
    struct PQUserOp {
        address sender;
        uint256 nonce;
        bytes callData;
        uint256 callGasLimit;
        uint256 maxFeePerGas;
        address paymaster;
        uint64 validUntil;
        bytes paymasterSig;
        bytes senderSig;
    }

    mapping(address => uint256) public deposits;

    event Deposited(address indexed account, uint256 amount, uint256 totalDeposit);
    event Withdrawn(address indexed account, address indexed to, uint256 amount);
    event UserOperationEvent(
        bytes32 indexed userOpHash,
        address indexed sender,
        address indexed paymaster,
        uint256 nonce,
        bool success,
        uint256 actualGasCost
    );

    error InsufficientDeposit();
    error InvalidSenderSignature();
    error InvalidPaymasterSignature();
    error PaymasterExpired();
    error TransferFailed();

    function balanceOf(address account) external view returns (uint256) {
        return deposits[account];
    }

    function depositTo(address account) external payable {
        deposits[account] += msg.value;
        emit Deposited(account, msg.value, deposits[account]);
    }

    function withdrawTo(address payable to, uint256 amount) external {
        if (deposits[msg.sender] < amount) revert InsufficientDeposit();
        unchecked {
            deposits[msg.sender] -= amount;
        }
        (bool ok, ) = to.call{value: amount}("");
        if (!ok) revert TransferFailed();
        emit Withdrawn(msg.sender, to, amount);
    }

    function getUserOpHash(
        address sender,
        uint256 nonce,
        bytes calldata callData,
        uint256 callGasLimit,
        uint256 maxFeePerGas,
        address paymaster,
        uint64 validUntil
    ) public view returns (bytes32) {
        return keccak256(
            abi.encode(
                "XONE_PQ_4337_USEROP_V1",
                block.chainid,
                address(this),
                sender,
                nonce,
                keccak256(callData),
                callGasLimit,
                maxFeePerGas,
                paymaster,
                validUntil
            )
        );
    }

    function handleOps(PQUserOp[] calldata ops, address payable beneficiary) external {
        for (uint256 i = 0; i < ops.length; i++) {
            uint256 gasStart = gasleft();
            PQUserOp calldata op = ops[i];
            if (block.timestamp > op.validUntil) revert PaymasterExpired();

            bytes32 userOpHash = getUserOpHash(
                op.sender,
                op.nonce,
                op.callData,
                op.callGasLimit,
                op.maxFeePerGas,
                op.paymaster,
                op.validUntil
            );

            bool senderOk = IPQ4337Account(op.sender).validateUserOp(userOpHash, op.nonce, op.senderSig);
            if (!senderOk) revert InvalidSenderSignature();

            bool pmOk = IPQPaymaster(op.paymaster).validatePaymasterUserOp(userOpHash, op.validUntil, op.paymasterSig);
            if (!pmOk) revert InvalidPaymasterSignature();

            (bool execOk, ) = op.sender.call{gas: op.callGasLimit}(op.callData);

            uint256 gasConsumed = (gasStart - gasleft()) + 35_000;
            uint256 effectivePrice = tx.gasprice < op.maxFeePerGas ? tx.gasprice : op.maxFeePerGas;
            uint256 charge = gasConsumed * effectivePrice;
            if (deposits[op.paymaster] < charge) revert InsufficientDeposit();

            unchecked {
                deposits[op.paymaster] -= charge;
            }
            (bool paid, ) = beneficiary.call{value: charge}("");
            if (!paid) revert TransferFailed();

            emit UserOperationEvent(userOpHash, op.sender, op.paymaster, op.nonce, execOk, charge);
        }
    }
}

contract PQVerifyingPaymaster is IPQPaymaster {
    address public immutable entryPoint;
    bytes private verifierPubkey;

    error InvalidPubkeyLength();

    constructor(address _entryPoint, bytes memory _verifierPubkey) {
        if (_verifierPubkey.length != 1952) revert InvalidPubkeyLength();
        entryPoint = _entryPoint;
        verifierPubkey = _verifierPubkey;
    }

    function getPaymasterDigest(bytes32 userOpHash, uint64 validUntil) public view returns (bytes32) {
        return keccak256(abi.encode("XONE_PQ_PAYMASTER_V1", block.chainid, address(this), userOpHash, validUntil));
    }

    function validatePaymasterUserOp(
        bytes32 userOpHash,
        uint64 validUntil,
        bytes calldata sig
    ) external view returns (bool) {
        if (block.timestamp > validUntil) return false;
        bytes32 digest = getPaymasterDigest(userOpHash, validUntil);
        return MLDSA65Verifier.verify(verifierPubkey, sig, digest);
    }
}

contract PQ4337Account is IPQ4337Account {
    address public immutable entryPoint;
    bytes private ownerPubkey;
    uint256 public nonce;

    event Executed(address indexed target, uint256 value, bytes data);

    error OnlyEntryPoint();
    error InvalidPubkeyLength();
    error InvalidNonce();
    error CallFailed();

    constructor(address _entryPoint, bytes memory _ownerPubkey) {
        if (_ownerPubkey.length != 1952) revert InvalidPubkeyLength();
        entryPoint = _entryPoint;
        ownerPubkey = _ownerPubkey;
    }

    function validateUserOp(
        bytes32 userOpHash,
        uint256 expectedNonce,
        bytes calldata sig
    ) external returns (bool) {
        if (msg.sender != entryPoint) revert OnlyEntryPoint();
        if (expectedNonce != nonce) revert InvalidNonce();
        if (!MLDSA65Verifier.verify(ownerPubkey, sig, userOpHash)) {
            return false;
        }
        unchecked {
            nonce = expectedNonce + 1;
        }
        return true;
    }

    function execute(address target, uint256 value, bytes calldata data) external {
        if (msg.sender != entryPoint) revert OnlyEntryPoint();
        (bool ok, ) = target.call{value: value}(data);
        if (!ok) revert CallFailed();
        emit Executed(target, value, data);
    }
}

// ============================================================================
// TRACK 4: On-Chain Limit Order Book (CLOB) + Perpetual Funding Clearinghouse
// ============================================================================

contract SimpleCLOB {
    Wave8ERC20 public immutable baseToken;
    Wave8ERC20 public immutable quoteToken;

    struct Order {
        uint256 id;
        address maker;
        bool isBid;
        uint256 price;     // quote per 1e18 base
        uint256 amount;    // original base amount
        uint256 remaining; // remaining base amount
        bool active;
    }

    uint256 public nextOrderId = 1;
    mapping(uint256 => Order) public orders;
    uint256[] public bidIds;
    uint256[] public askIds;

    event OrderPlaced(uint256 indexed orderId, address indexed maker, bool isBid, uint256 price, uint256 amount);
    event OrderMatched(uint256 indexed makerOrderId, uint256 indexed takerOrderId, address maker, address taker, uint256 price, uint256 baseFilled, uint256 quoteFilled);
    event OrderCancelled(uint256 indexed orderId, address indexed maker, uint256 refundedAmount);

    error ZeroAmount();
    error ZeroPrice();
    error NotMaker();
    error OrderInactive();

    constructor(address _baseToken, address _quoteToken) {
        baseToken = Wave8ERC20(_baseToken);
        quoteToken = Wave8ERC20(_quoteToken);
    }

    function placeLimitOrder(bool isBid, uint256 price, uint256 amount) external returns (uint256 orderId) {
        if (amount == 0) revert ZeroAmount();
        if (price == 0) revert ZeroPrice();

        orderId = nextOrderId++;
        uint256 remaining = amount;

        if (isBid) {
            uint256 maxQuoteEscrow = (amount * price) / 1e18;
            require(quoteToken.transferFrom(msg.sender, address(this), maxQuoteEscrow), "quote pull failed");
            uint256 quoteSpent = 0;

            // Match against lowest-price resting asks (price-time priority)
            while (remaining > 0) {
                uint256 bestIdx = type(uint256).max;
                uint256 bestPrice = type(uint256).max;
                for (uint256 i = 0; i < askIds.length; i++) {
                    Order storage ask = orders[askIds[i]];
                    if (ask.active && ask.remaining > 0 && ask.price <= price && ask.price < bestPrice) {
                        bestPrice = ask.price;
                        bestIdx = i;
                    }
                }
                if (bestIdx == type(uint256).max) break;

                Order storage m = orders[askIds[bestIdx]];
                uint256 fillBase = remaining < m.remaining ? remaining : m.remaining;
                uint256 fillQuote = (fillBase * m.price) / 1e18;

                m.remaining -= fillBase;
                if (m.remaining == 0) m.active = false;
                remaining -= fillBase;
                quoteSpent += fillQuote;

                require(baseToken.transfer(msg.sender, fillBase), "base send failed");
                require(quoteToken.transfer(m.maker, fillQuote), "quote send failed");
                emit OrderMatched(m.id, orderId, m.maker, msg.sender, m.price, fillBase, fillQuote);
            }

            // Refund price-improvement savings for filled portion
            uint256 remainingEscrowNeeded = (remaining * price) / 1e18;
            uint256 refund = maxQuoteEscrow - quoteSpent - remainingEscrowNeeded;
            if (refund > 0) {
                require(quoteToken.transfer(msg.sender, refund), "quote refund failed");
            }

            orders[orderId] = Order(orderId, msg.sender, true, price, amount, remaining, remaining > 0);
            if (remaining > 0) bidIds.push(orderId);
        } else {
            require(baseToken.transferFrom(msg.sender, address(this), amount), "base pull failed");

            // Match against highest-price resting bids (price-time priority)
            while (remaining > 0) {
                uint256 bestIdx = type(uint256).max;
                uint256 bestPrice = 0;
                for (uint256 i = 0; i < bidIds.length; i++) {
                    Order storage bid = orders[bidIds[i]];
                    if (bid.active && bid.remaining > 0 && bid.price >= price && bid.price > bestPrice) {
                        bestPrice = bid.price;
                        bestIdx = i;
                    }
                }
                if (bestIdx == type(uint256).max) break;

                Order storage m = orders[bidIds[bestIdx]];
                uint256 fillBase = remaining < m.remaining ? remaining : m.remaining;
                uint256 fillQuote = (fillBase * m.price) / 1e18;

                m.remaining -= fillBase;
                if (m.remaining == 0) m.active = false;
                remaining -= fillBase;

                require(baseToken.transfer(m.maker, fillBase), "base send failed");
                require(quoteToken.transfer(msg.sender, fillQuote), "quote send failed");
                emit OrderMatched(m.id, orderId, m.maker, msg.sender, m.price, fillBase, fillQuote);
            }

            orders[orderId] = Order(orderId, msg.sender, false, price, amount, remaining, remaining > 0);
            if (remaining > 0) askIds.push(orderId);
        }

        emit OrderPlaced(orderId, msg.sender, isBid, price, amount);
    }

    function cancelOrder(uint256 orderId) external {
        Order storage o = orders[orderId];
        if (!o.active || o.remaining == 0) revert OrderInactive();
        if (o.maker != msg.sender) revert NotMaker();

        uint256 rem = o.remaining;
        o.remaining = 0;
        o.active = false;

        if (o.isBid) {
            uint256 quoteRefund = (rem * o.price) / 1e18;
            require(quoteToken.transfer(msg.sender, quoteRefund), "quote refund failed");
            emit OrderCancelled(orderId, msg.sender, quoteRefund);
        } else {
            require(baseToken.transfer(msg.sender, rem), "base refund failed");
            emit OrderCancelled(orderId, msg.sender, rem);
        }
    }
}

contract PerpClearinghouse {
    Wave8ERC20 public immutable collateralToken;
    address public oracleAdmin;

    uint256 public markPrice; // scaled 1e18
    int256 public fundingRatePerSec; // quote per 1e18 unit per second (scaled 1e18)
    int256 public cumulativeFundingPerUnit; // scaled 1e18
    uint256 public lastFundingTime;

    uint256 public constant MAX_LEVERAGE = 10;
    uint256 public constant MAINTENANCE_MARGIN_BPS = 500; // 5%
    uint256 public constant LIQUIDATION_REWARD_BPS = 250; // 2.5%

    struct Position {
        int256 size; // +long, -short (1e18 units)
        uint256 entryPrice; // 1e18
        uint256 collateral; // 1e18
        int256 entryFunding; // snapshot of cumulativeFundingPerUnit
    }

    mapping(address => Position) public positions;

    event CollateralDeposited(address indexed trader, uint256 amount, uint256 newCollateral);
    event PositionOpened(address indexed trader, int256 sizeDelta, int256 newSize, uint256 entryPrice);
    event FundingAccrued(uint256 elapsed, int256 deltaFunding, int256 cumulativeFunding);
    event MarkPriceUpdated(uint256 oldPrice, uint256 newPrice);
    event Liquidated(address indexed trader, address indexed liquidator, int256 closedSize, uint256 markPrice, uint256 reward, uint256 remainingCollateral);

    error OnlyOracle();
    error ZeroAmount();
    error ExceedsMaxLeverage();
    error NotLiquidatable();
    error NoPosition();

    constructor(address _collateralToken, uint256 _initialMarkPrice, int256 _fundingRatePerSec) {
        collateralToken = Wave8ERC20(_collateralToken);
        oracleAdmin = address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90);
        markPrice = _initialMarkPrice;
        fundingRatePerSec = _fundingRatePerSec;
        lastFundingTime = block.timestamp;
    }

    function accrueFunding() public {
        uint256 elapsed = block.timestamp - lastFundingTime;
        if (elapsed > 0) {
            int256 delta = fundingRatePerSec * int256(elapsed);
            cumulativeFundingPerUnit += delta;
            lastFundingTime = block.timestamp;
            emit FundingAccrued(elapsed, delta, cumulativeFundingPerUnit);
        }
    }

    function setMarkPrice(uint256 newPrice) external {
        if (msg.sender != oracleAdmin) revert OnlyOracle();
        accrueFunding();
        uint256 old = markPrice;
        markPrice = newPrice;
        emit MarkPriceUpdated(old, newPrice);
    }

    function depositCollateral(uint256 amount) external {
        if (amount == 0) revert ZeroAmount();
        require(collateralToken.transferFrom(msg.sender, address(this), amount), "collateral pull failed");
        positions[msg.sender].collateral += amount;
        emit CollateralDeposited(msg.sender, amount, positions[msg.sender].collateral);
    }

    function openPosition(int256 sizeDelta) external {
        if (sizeDelta == 0) revert ZeroAmount();
        accrueFunding();
        Position storage p = positions[msg.sender];
        p.size += sizeDelta;
        p.entryPrice = markPrice;
        p.entryFunding = cumulativeFundingPerUnit;

        uint256 absSize = p.size >= 0 ? uint256(p.size) : uint256(-p.size);
        uint256 notional = (absSize * markPrice) / 1e18;
        if (notional > p.collateral * MAX_LEVERAGE) revert ExceedsMaxLeverage();

        emit PositionOpened(msg.sender, sizeDelta, p.size, p.entryPrice);
    }

    function getEquity(address trader) public view returns (int256) {
        Position storage p = positions[trader];
        if (p.size == 0) return int256(p.collateral);
        int256 priceDiff = int256(markPrice) - int256(p.entryPrice);
        int256 pnl = (p.size * priceDiff) / 1e18;
        int256 pendingFunding = cumulativeFundingPerUnit + fundingRatePerSec * int256(block.timestamp - lastFundingTime);
        int256 fundingOwed = (p.size * (pendingFunding - p.entryFunding)) / 1e18;
        return int256(p.collateral) + pnl - fundingOwed;
    }

    function isLiquidatable(address trader) public view returns (bool) {
        Position storage p = positions[trader];
        if (p.size == 0) return false;
        uint256 absSize = p.size >= 0 ? uint256(p.size) : uint256(-p.size);
        uint256 notional = (absSize * markPrice) / 1e18;
        int256 maintenanceReq = int256((notional * MAINTENANCE_MARGIN_BPS) / 10_000);
        return getEquity(trader) < maintenanceReq;
    }

    function liquidate(address trader) external {
        accrueFunding();
        Position storage p = positions[trader];
        if (p.size == 0) revert NoPosition();
        if (!isLiquidatable(trader)) revert NotLiquidatable();

        int256 closedSize = p.size;
        int256 eq = getEquity(trader);
        uint256 absSize = closedSize >= 0 ? uint256(closedSize) : uint256(-closedSize);
        uint256 notional = (absSize * markPrice) / 1e18;
        uint256 targetReward = (notional * LIQUIDATION_REWARD_BPS) / 10_000;

        uint256 available = eq > 0 ? uint256(eq) : 0;
        uint256 reward = targetReward < available ? targetReward : available;
        uint256 remaining = available > reward ? available - reward : 0;

        p.size = 0;
        p.entryPrice = 0;
        p.entryFunding = 0;
        p.collateral = remaining;

        if (reward > 0) {
            require(collateralToken.transfer(msg.sender, reward), "reward transfer failed");
        }
        emit Liquidated(trader, msg.sender, closedSize, markPrice, reward, remaining);
    }
}
