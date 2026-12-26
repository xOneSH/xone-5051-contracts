// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

/// @title Wave 18: top x402 HTTP 402 payment patterns on xOne 5051
/// @notice X402USD (ERC-20 + EIP-3009), X402Facilitator, X402PQFacilitator (0x0113 / 0x0115),
///         X402MeteredTab, X402RevenueSplit, X402PaywallPass, X402Escrow.

interface IERC20Min {
    function transfer(address to, uint256 amount) external returns (bool);
    function transferFrom(address from, address to, uint256 amount) external returns (bool);
    function balanceOf(address account) external view returns (uint256);
}

library ECDSALib {
    function recover(bytes32 digest, uint8 v, bytes32 r, bytes32 s) internal pure returns (address) {
        if (uint256(s) > 0x7FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFF5D576E7357A4501DDFE92F46681B20A0) return address(0);
        if (v != 27 && v != 28) return address(0);
        return ecrecover(digest, v, r, s);
    }
}

/// @notice ERC-20 settlement asset with EIP-712 and EIP-3009 transferWithAuthorization.
contract X402USD {
    string public constant name = "x402 USD on xOne 5051";
    string public constant version = "1";
    string public constant symbol = "X402USD";
    uint8 public constant decimals = 6;

    uint256 public totalSupply;
    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;
    mapping(address => mapping(bytes32 => bool)) public authorizationState;

    bytes32 public immutable DOMAIN_SEPARATOR;
    bytes32 public constant DOMAIN_TYPEHASH =
        keccak256("EIP712Domain(string name,string version,uint256 chainId,address verifyingContract)");
    bytes32 public constant TRANSFER_WITH_AUTHORIZATION_TYPEHASH =
        keccak256("TransferWithAuthorization(address from,address to,uint256 value,uint256 validAfter,uint256 validBefore,bytes32 nonce)");

    address public immutable minter;

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);
    event AuthorizationUsed(address indexed authorizer, bytes32 indexed nonce);

    error AuthorizationAlreadyUsed();
    error AuthorizationNotYetValid();
    error AuthorizationExpired();
    error InvalidAuthorization();
    error InsufficientBalance();
    error InsufficientAllowance();
    error NotMinter();

    constructor(uint256 initialSupply) {
        minter = address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90);
        DOMAIN_SEPARATOR = keccak256(
            abi.encode(DOMAIN_TYPEHASH, keccak256(bytes(name)), keccak256(bytes(version)), block.chainid, address(this))
        );
        _mint(address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90), initialSupply);
    }

    function mint(address to, uint256 amount) external {
        if (msg.sender != minter) revert NotMinter();
        _mint(to, amount);
    }

    function transfer(address to, uint256 amount) external returns (bool) {
        _transfer(msg.sender, to, amount);
        return true;
    }

    function approve(address spender, uint256 amount) external returns (bool) {
        allowance[msg.sender][spender] = amount;
        emit Approval(msg.sender, spender, amount);
        return true;
    }

    function transferFrom(address from, address to, uint256 amount) external returns (bool) {
        uint256 allowed = allowance[from][msg.sender];
        if (allowed != type(uint256).max) {
            if (allowed < amount) revert InsufficientAllowance();
            allowance[from][msg.sender] = allowed - amount;
        }
        _transfer(from, to, amount);
        return true;
    }

    /// @notice EIP-3009: move `value` from `from` to `to` with a signature from `from`.
    function transferWithAuthorization(
        address from,
        address to,
        uint256 value,
        uint256 validAfter,
        uint256 validBefore,
        bytes32 nonce,
        uint8 v,
        bytes32 r,
        bytes32 s
    ) public {
        if (block.timestamp <= validAfter) revert AuthorizationNotYetValid();
        if (block.timestamp >= validBefore) revert AuthorizationExpired();
        if (authorizationState[from][nonce]) revert AuthorizationAlreadyUsed();
        bytes32 digest = authorizationDigest(from, to, value, validAfter, validBefore, nonce);
        address signer = ECDSALib.recover(digest, v, r, s);
        if (signer == address(0) || signer != from) revert InvalidAuthorization();
        authorizationState[from][nonce] = true;
        emit AuthorizationUsed(from, nonce);
        _transfer(from, to, value);
    }

    function authorizationDigest(
        address from,
        address to,
        uint256 value,
        uint256 validAfter,
        uint256 validBefore,
        bytes32 nonce
    ) public view returns (bytes32) {
        bytes32 structHash = keccak256(
            abi.encode(TRANSFER_WITH_AUTHORIZATION_TYPEHASH, from, to, value, validAfter, validBefore, nonce)
        );
        return keccak256(abi.encodePacked("\x19\x01", DOMAIN_SEPARATOR, structHash));
    }

    function _mint(address to, uint256 amount) internal {
        totalSupply += amount;
        balanceOf[to] += amount;
        emit Transfer(address(0), to, amount);
    }

    function _transfer(address from, address to, uint256 amount) internal {
        if (balanceOf[from] < amount) revert InsufficientBalance();
        balanceOf[from] -= amount;
        balanceOf[to] += amount;
        emit Transfer(from, to, amount);
    }
}

/// @notice Pattern 1: settles an HTTP 402 API call paid with an EIP-3009 authorization.
contract X402Facilitator {
    X402USD public immutable token;

    event X402PaymentSettled(
        bytes32 indexed resourceId,
        address indexed payer,
        address indexed payTo,
        uint256 amount,
        bytes32 nonce,
        address relayer
    );

    constructor(X402USD _token) {
        token = _token;
    }

    function settle(
        bytes32 resourceId,
        address from,
        address to,
        uint256 value,
        uint256 validAfter,
        uint256 validBefore,
        bytes32 nonce,
        uint8 v,
        bytes32 r,
        bytes32 s
    ) external {
        token.transferWithAuthorization(from, to, value, validAfter, validBefore, nonce, v, r, s);
        emit X402PaymentSettled(resourceId, from, to, value, nonce, msg.sender);
    }
}

library PQVerify {
    address internal constant MLDSA65 = address(0x0113);
    address internal constant SLHDSA128S = address(0x0115);

    function verify(uint8 scheme, bytes32 expectedKeyHash, bytes calldata pk, bytes calldata sig, bytes32 digest)
        internal
        view
        returns (bool valid, uint256 precompileGas)
    {
        if (keccak256(pk) != expectedKeyHash) return (false, 0);
        address precompile;
        if (scheme == 0) {
            if (pk.length != 1952 || sig.length != 3309) return (false, 0);
            precompile = MLDSA65;
        } else if (scheme == 1) {
            if (pk.length != 32 || sig.length != 7856) return (false, 0);
            precompile = SLHDSA128S;
        } else {
            return (false, 0);
        }
        bytes memory payload = bytes.concat(pk, sig, digest);
        uint256 g0 = gasleft();
        (bool ok, bytes memory ret) = precompile.staticcall(payload);
        uint256 g1 = gasleft();
        precompileGas = g0 > g1 ? g0 - g1 : 0;
        valid = ok && ret.length == 32 && abi.decode(ret, (uint256)) == 1;
    }
}

/// @notice Pattern 2: x402 settlement authorized by ML-DSA-65 (0x0113) or SLH-DSA-SHA2-128s (0x0115).
/// Payers are identified by keccak256(PQ public key); no ECDSA key is involved in authorizing payment.
contract X402PQFacilitator {
    IERC20Min public immutable token;
    bytes32 public immutable DOMAIN_SEPARATOR;
    bytes32 public constant DOMAIN_TYPEHASH =
        keccak256("EIP712Domain(string name,string version,uint256 chainId,address verifyingContract)");
    bytes32 public constant PQ_PAYMENT_TYPEHASH = keccak256(
        "PQPayment(bytes32 payerKeyHash,address payTo,uint256 value,bytes32 resourceId,uint256 nonce,uint256 validBefore)"
    );

    mapping(bytes32 => uint256) public balanceOfKey;
    mapping(bytes32 => uint256) public nonceOfKey;

    event PQDeposit(bytes32 indexed payerKeyHash, address indexed from, uint256 amount);
    event PQX402PaymentSettled(
        bytes32 indexed resourceId,
        bytes32 indexed payerKeyHash,
        address indexed payTo,
        uint8 scheme,
        uint256 value,
        uint256 nonce,
        uint256 precompileGas
    );

    error InvalidPQSignature(uint8 scheme);
    error PQAuthorizationExpired();
    error InsufficientPQBalance();
    error TransferFailed();

    constructor(IERC20Min _token) {
        token = _token;
        DOMAIN_SEPARATOR = keccak256(
            abi.encode(
                DOMAIN_TYPEHASH, keccak256("X402PQFacilitator"), keccak256("1"), block.chainid, address(this)
            )
        );
    }

    function deposit(bytes32 payerKeyHash, uint256 amount) external {
        if (!token.transferFrom(msg.sender, address(this), amount)) revert TransferFailed();
        balanceOfKey[payerKeyHash] += amount;
        emit PQDeposit(payerKeyHash, msg.sender, amount);
    }

    function paymentDigest(
        bytes32 payerKeyHash,
        address payTo,
        uint256 value,
        bytes32 resourceId,
        uint256 nonce,
        uint256 validBefore
    ) public view returns (bytes32) {
        bytes32 structHash =
            keccak256(abi.encode(PQ_PAYMENT_TYPEHASH, payerKeyHash, payTo, value, resourceId, nonce, validBefore));
        return keccak256(abi.encodePacked("\x19\x01", DOMAIN_SEPARATOR, structHash));
    }

    function settlePQ(
        uint8 scheme,
        bytes32 payerKeyHash,
        address payTo,
        uint256 value,
        bytes32 resourceId,
        uint256 validBefore,
        bytes calldata pk,
        bytes calldata sig
    ) external {
        if (block.timestamp >= validBefore) revert PQAuthorizationExpired();
        uint256 nonce = nonceOfKey[payerKeyHash];
        bytes32 digest = paymentDigest(payerKeyHash, payTo, value, resourceId, nonce, validBefore);
        (bool valid, uint256 precompileGas) = PQVerify.verify(scheme, payerKeyHash, pk, sig, digest);
        if (!valid) revert InvalidPQSignature(scheme);
        if (balanceOfKey[payerKeyHash] < value) revert InsufficientPQBalance();
        balanceOfKey[payerKeyHash] -= value;
        nonceOfKey[payerKeyHash] = nonce + 1;
        if (!token.transfer(payTo, value)) revert TransferFailed();
        emit PQX402PaymentSettled(resourceId, payerKeyHash, payTo, scheme, value, nonce, precompileGas);
    }
}

/// @notice Pattern 3: prepaid metered tab. Deposit once, settle signed per-call debits, refund the rest.
contract X402MeteredTab {
    IERC20Min public immutable token;
    address public immutable settler;
    bytes32 public immutable DOMAIN_SEPARATOR;
    bytes32 public constant DEBIT_TYPEHASH =
        keccak256("TabDebit(address payer,address provider,uint256 amount,uint256 calls,uint256 nonce)");

    mapping(address => uint256) public credit;
    mapping(address => uint256) public nonceOf;
    mapping(address => uint256) public settledTotal;

    event TabDeposited(address indexed payer, uint256 amount);
    event TabDebited(address indexed payer, address indexed provider, uint256 amount, uint256 calls, uint256 nonce);
    event TabRefunded(address indexed payer, uint256 amount);

    error InvalidDebitSignature();
    error DebitExceedsCredit();
    error TransferFailed();

    constructor(IERC20Min _token, address _settler) {
        token = _token;
        settler = _settler;
        DOMAIN_SEPARATOR = keccak256(
            abi.encode(
                keccak256("EIP712Domain(string name,string version,uint256 chainId,address verifyingContract)"),
                keccak256("X402MeteredTab"),
                keccak256("1"),
                block.chainid,
                address(this)
            )
        );
    }

    function deposit(uint256 amount) external {
        if (!token.transferFrom(msg.sender, address(this), amount)) revert TransferFailed();
        credit[msg.sender] += amount;
        emit TabDeposited(msg.sender, amount);
    }

    function debitDigest(address payer, address provider, uint256 amount, uint256 calls, uint256 nonce)
        public
        view
        returns (bytes32)
    {
        bytes32 structHash = keccak256(abi.encode(DEBIT_TYPEHASH, payer, provider, amount, calls, nonce));
        return keccak256(abi.encodePacked("\x19\x01", DOMAIN_SEPARATOR, structHash));
    }

    /// @notice Settles a batch of metered calls. The payer signs the cumulative debit off-chain.
    function settleDebit(
        address payer,
        address provider,
        uint256 amount,
        uint256 calls,
        uint8 v,
        bytes32 r,
        bytes32 s
    ) external {
        uint256 nonce = nonceOf[payer];
        address signer = ECDSALib.recover(debitDigest(payer, provider, amount, calls, nonce), v, r, s);
        if (signer == address(0) || signer != payer) revert InvalidDebitSignature();
        if (credit[payer] < amount) revert DebitExceedsCredit();
        credit[payer] -= amount;
        nonceOf[payer] = nonce + 1;
        settledTotal[provider] += amount;
        if (!token.transfer(provider, amount)) revert TransferFailed();
        emit TabDebited(payer, provider, amount, calls, nonce);
    }

    function refund() external {
        uint256 amount = credit[msg.sender];
        credit[msg.sender] = 0;
        if (amount > 0 && !token.transfer(msg.sender, amount)) revert TransferFailed();
        emit TabRefunded(msg.sender, amount);
    }
}

/// @notice Pattern 4: one x402 payment split atomically 70% provider / 25% creator / 5% facilitator.
contract X402RevenueSplit {
    X402USD public immutable token;
    address public immutable provider;
    address public immutable creator;
    address public immutable facilitator;
    uint16 public constant PROVIDER_BPS = 7000;
    uint16 public constant CREATOR_BPS = 2500;
    uint16 public constant FACILITATOR_BPS = 500;

    event X402SplitSettled(
        bytes32 indexed resourceId,
        address indexed payer,
        uint256 amount,
        uint256 providerAmount,
        uint256 creatorAmount,
        uint256 facilitatorAmount
    );

    constructor(X402USD _token, address _provider, address _creator, address _facilitator) {
        token = _token;
        provider = _provider;
        creator = _creator;
        facilitator = _facilitator;
    }

    function settleAndSplit(
        bytes32 resourceId,
        address from,
        uint256 value,
        uint256 validAfter,
        uint256 validBefore,
        bytes32 nonce,
        uint8 v,
        bytes32 r,
        bytes32 s
    ) external {
        token.transferWithAuthorization(from, address(this), value, validAfter, validBefore, nonce, v, r, s);
        uint256 providerAmount = (value * PROVIDER_BPS) / 10000;
        uint256 creatorAmount = (value * CREATOR_BPS) / 10000;
        uint256 facilitatorAmount = value - providerAmount - creatorAmount;
        token.transfer(provider, providerAmount);
        token.transfer(creator, creatorAmount);
        token.transfer(facilitator, facilitatorAmount);
        emit X402SplitSettled(resourceId, from, value, providerAmount, creatorAmount, facilitatorAmount);
    }
}

/// @notice Pattern 5: permanent per-resource unlock and expiring time-boxed access pass.
contract X402PaywallPass {
    IERC20Min public immutable token;
    address public immutable merchant;
    uint256 public immutable unlockPrice;
    uint256 public immutable passPricePerSecond;

    mapping(address => mapping(bytes32 => bool)) public unlocked;
    mapping(address => uint256) public passExpiry;

    event ResourceUnlocked(address indexed buyer, bytes32 indexed resourceId, uint256 price);
    event PassPurchased(address indexed buyer, uint256 duration, uint256 price, uint256 expiry);

    error TransferFailed();

    constructor(IERC20Min _token, address _merchant, uint256 _unlockPrice, uint256 _passPricePerSecond) {
        token = _token;
        merchant = _merchant;
        unlockPrice = _unlockPrice;
        passPricePerSecond = _passPricePerSecond;
    }

    function unlockResource(bytes32 resourceId) external {
        if (!token.transferFrom(msg.sender, merchant, unlockPrice)) revert TransferFailed();
        unlocked[msg.sender][resourceId] = true;
        emit ResourceUnlocked(msg.sender, resourceId, unlockPrice);
    }

    function buyPass(uint256 duration) external {
        uint256 price = duration * passPricePerSecond;
        if (!token.transferFrom(msg.sender, merchant, price)) revert TransferFailed();
        uint256 start = passExpiry[msg.sender] > block.timestamp ? passExpiry[msg.sender] : block.timestamp;
        passExpiry[msg.sender] = start + duration;
        emit PassPurchased(msg.sender, duration, price, passExpiry[msg.sender]);
    }

    function hasAccess(address user, bytes32 resourceId) external view returns (bool) {
        return unlocked[user][resourceId] || passExpiry[user] > block.timestamp;
    }
}

/// @notice Pattern 6: SLA-backed escrow. Provider claims with a delivery hash, buyer refunds after the deadline.
contract X402Escrow {
    IERC20Min public immutable token;

    struct Job {
        address buyer;
        address provider;
        uint128 amount;
        uint64 deadline;
        uint8 status; // 0 none, 1 locked, 2 fulfilled, 3 refunded
        bytes32 deliveryHash;
    }

    mapping(bytes32 => Job) public jobs;

    event JobLocked(bytes32 indexed jobId, address indexed buyer, address indexed provider, uint256 amount, uint64 deadline);
    event JobFulfilled(bytes32 indexed jobId, address indexed provider, bytes32 deliveryHash, uint256 amount);
    event JobRefunded(bytes32 indexed jobId, address indexed buyer, uint256 amount);

    error BadJob();
    error NotProvider();
    error NotBuyer();
    error DeadlinePassed();
    error DeadlineNotPassed();
    error TransferFailed();

    constructor(IERC20Min _token) {
        token = _token;
    }

    function lock(bytes32 jobId, address provider, uint64 deadline, uint256 amount) external {
        if (jobs[jobId].status != 0 || deadline <= block.timestamp || amount == 0) revert BadJob();
        if (!token.transferFrom(msg.sender, address(this), amount)) revert TransferFailed();
        jobs[jobId] = Job(msg.sender, provider, uint128(amount), deadline, 1, bytes32(0));
        emit JobLocked(jobId, msg.sender, provider, amount, deadline);
    }

    function fulfill(bytes32 jobId, bytes32 deliveryHash) external {
        Job storage j = jobs[jobId];
        if (j.status != 1) revert BadJob();
        if (msg.sender != j.provider) revert NotProvider();
        if (block.timestamp > j.deadline) revert DeadlinePassed();
        j.status = 2;
        j.deliveryHash = deliveryHash;
        if (!token.transfer(j.provider, j.amount)) revert TransferFailed();
        emit JobFulfilled(jobId, msg.sender, deliveryHash, j.amount);
    }

    function refund(bytes32 jobId) external {
        Job storage j = jobs[jobId];
        if (j.status != 1) revert BadJob();
        if (msg.sender != j.buyer) revert NotBuyer();
        if (block.timestamp <= j.deadline) revert DeadlineNotPassed();
        j.status = 3;
        if (!token.transfer(j.buyer, j.amount)) revert TransferFailed();
        emit JobRefunded(jobId, msg.sender, j.amount);
    }
}
