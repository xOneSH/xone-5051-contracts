// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

/// @dev ML-DSA-65 (FIPS 204) verification via native precompile 0x0113.
///      Input layout: publicKey (1,952 B) || signature (3,309 B) || message (32 B).
///      Returns a 32-byte word == 1 for a valid signature.
library MLDSA65 {
    address internal constant VERIFY = address(0x0113);

    function verify(bytes calldata pk, bytes calldata sig, bytes32 digest)
        internal
        view
        returns (bool valid, uint256 precompileGas)
    {
        if (pk.length != 1952 || sig.length != 3309) return (false, 0);
        bytes memory payload = bytes.concat(pk, sig, digest);
        uint256 g0 = gasleft();
        (bool ok, bytes memory ret) = VERIFY.staticcall(payload);
        precompileGas = g0 - gasleft();
        valid = ok && ret.length == 32 && abi.decode(ret, (uint256)) == 1;
    }
}

interface IERC20Min {
    function transfer(address to, uint256 value) external returns (bool);
    function transferFrom(address from, address to, uint256 value) external returns (bool);
}

/// @title W20USDC — minimal 6-decimal ERC-20 test stablecoin
contract W20USDC {
    string public constant name = "Wave20 USD";
    string public constant symbol = "W20USD";
    uint8 public constant decimals = 6;
    uint256 public totalSupply;
    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);

    function mint(address to, uint256 value) external {
        totalSupply += value;
        balanceOf[to] += value;
        emit Transfer(address(0), to, value);
    }

    function transfer(address to, uint256 value) external returns (bool) {
        _transfer(msg.sender, to, value);
        return true;
    }

    function approve(address spender, uint256 value) external returns (bool) {
        allowance[msg.sender][spender] = value;
        emit Approval(msg.sender, spender, value);
        return true;
    }

    function transferFrom(address from, address to, uint256 value) external returns (bool) {
        uint256 a = allowance[from][msg.sender];
        require(a >= value, "allowance");
        if (a != type(uint256).max) allowance[from][msg.sender] = a - value;
        _transfer(from, to, value);
        return true;
    }

    function _transfer(address from, address to, uint256 value) internal {
        require(balanceOf[from] >= value, "balance");
        balanceOf[from] -= value;
        balanceOf[to] += value;
        emit Transfer(from, to, value);
    }
}

/// @title PQAgentPaymentVault — post-quantum automated payment policy vault
/// @notice A funded W20USDC vault that lets an automated payment client pay allowlisted merchants
///         only with a valid ML-DSA-65 signature from the registered agent key, within a per-tx cap
///         and a rolling epoch cap. The owner can allowlist merchants, rotate the agent key,
///         freeze the vault and withdraw funds. Payments are relayed by anyone.
contract PQAgentPaymentVault {
    address public immutable owner;
    IERC20Min public immutable token;

    bytes32 public agentPubKeyHash; // keccak256 of the 1,952 B ML-DSA-65 agent public key
    uint256 public perTxCap;
    uint256 public epochCap;
    uint256 public epochDuration;
    uint256 public epochStart;
    uint256 public epochSpent;
    uint256 public nonce;
    bool public frozen;
    mapping(address => bool) public allowedMerchant;

    event MerchantSet(address indexed merchant, bool allowed);
    event AgentKeyRotated(bytes32 oldKeyHash, bytes32 newKeyHash);
    event FrozenSet(bool frozen);
    event LimitsSet(uint256 perTxCap, uint256 epochCap, uint256 epochDuration);
    event Withdrawn(address indexed to, uint256 amount);
    event AgentPaymentExecuted(
        uint256 indexed nonce,
        address indexed merchant,
        uint256 indexed invoiceId,
        uint256 amount,
        uint256 epochSpent,
        bytes32 digest,
        uint256 precompileGas
    );

    error NotOwner();
    error VaultFrozen();
    error MerchantNotAllowed(address merchant);
    error DeadlineExpired(uint256 deadline, uint256 nowTs);
    error InvalidAmount(uint256 amount);
    error PerTxCapExceeded(uint256 amount, uint256 cap);
    error EpochCapExceeded(uint256 requested, uint256 remaining);
    error AgentKeyMismatch();
    error InvalidMLDSASignature();
    error TransferFailed();

    modifier onlyOwner() {
        if (msg.sender != owner) revert NotOwner();
        _;
    }

    constructor(address _token) {
        owner = address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90);
        token = IERC20Min(_token);
        epochStart = block.timestamp;
    }

    function setMerchant(address merchant, bool allowed) external onlyOwner {
        allowedMerchant[merchant] = allowed;
        emit MerchantSet(merchant, allowed);
    }

    function setLimits(uint256 _perTxCap, uint256 _epochCap, uint256 _epochDuration) external onlyOwner {
        perTxCap = _perTxCap;
        epochCap = _epochCap;
        epochDuration = _epochDuration;
        epochStart = block.timestamp;
        epochSpent = 0;
        emit LimitsSet(_perTxCap, _epochCap, _epochDuration);
    }

    function rotateAgentKey(bytes32 newPubKeyHash) external onlyOwner {
        emit AgentKeyRotated(agentPubKeyHash, newPubKeyHash);
        agentPubKeyHash = newPubKeyHash;
    }

    function setFrozen(bool _frozen) external onlyOwner {
        frozen = _frozen;
        emit FrozenSet(_frozen);
    }

    function withdraw(address to, uint256 amount) external onlyOwner {
        if (!token.transfer(to, amount)) revert TransferFailed();
        emit Withdrawn(to, amount);
    }

    /// @notice Domain-separated digest the agent ML-DSA-65 key signs for a payment.
    function paymentDigest(address merchant, uint256 amount, uint256 invoiceId, uint256 deadline, uint256 _nonce)
        public
        view
        returns (bytes32)
    {
        return keccak256(
            abi.encode("XONE-5051-W20-AGENT-PAY", block.chainid, address(this), merchant, amount, invoiceId, deadline, _nonce)
        );
    }

    /// @notice Timestamp at which the current epoch window rolls over.
    function epochEnd() external view returns (uint256) {
        return epochStart + epochDuration;
    }

    function payWithMLDSA(
        address merchant,
        uint256 amount,
        uint256 invoiceId,
        uint256 deadline,
        bytes calldata pubkey,
        bytes calldata sig
    ) external {
        if (frozen) revert VaultFrozen();
        if (!allowedMerchant[merchant]) revert MerchantNotAllowed(merchant);
        if (block.timestamp > deadline) revert DeadlineExpired(deadline, block.timestamp);
        if (amount == 0) revert InvalidAmount(amount);
        if (amount > perTxCap) revert PerTxCapExceeded(amount, perTxCap);
        if (block.timestamp >= epochStart + epochDuration) {
            epochStart = block.timestamp;
            epochSpent = 0;
        }
        uint256 spent = epochSpent;
        if (spent + amount > epochCap) revert EpochCapExceeded(spent + amount, epochCap);
        if (keccak256(pubkey) != agentPubKeyHash) revert AgentKeyMismatch();
        uint256 n = nonce;
        bytes32 digest = paymentDigest(merchant, amount, invoiceId, deadline, n);
        (bool ok, uint256 pg) = MLDSA65.verify(pubkey, sig, digest);
        if (!ok) revert InvalidMLDSASignature();
        nonce = n + 1;
        epochSpent = spent + amount;
        if (!token.transfer(merchant, amount)) revert TransferFailed();
        emit AgentPaymentExecuted(n, merchant, invoiceId, amount, spent + amount, digest, pg);
    }
}

/// @title PQPaymentChannel — post-quantum unidirectional ERC-20 micro-payment channel
/// @notice The owner funds a channel with W20USDC for one merchant and one ML-DSA-65 agent key.
///         The agent signs cumulative vouchers off-chain; the merchant settles the latest voucher
///         on-chain and receives only the delta. The owner (or merchant + owner co-signature path)
///         closes the channel and the exact unused deposit returns to the owner.
contract PQPaymentChannel {
    struct Channel {
        address owner;
        address merchant;
        bytes32 agentPubKeyHash;
        uint256 deposit;
        uint256 settledAmount;
        uint256 lastVoucherNonce;
        uint64 expiry;
        bool open;
    }

    IERC20Min public immutable token;
    uint256 public channelCount;
    mapping(uint256 => Channel) private _channels;

    event ChannelOpened(uint256 indexed channelId, address indexed owner, address indexed merchant,
        bytes32 agentPubKeyHash, uint256 deposit, uint64 expiry);
    event VoucherSettled(uint256 indexed channelId, uint256 indexed voucherNonce, uint256 cumulativeAmount,
        uint256 delta, uint256 settledAmount, uint256 precompileGas);
    event ChannelClosed(uint256 indexed channelId, address indexed closedBy, uint256 paidTotal, uint256 refund);

    error NotChannelOwner();
    error ChannelNotOpen(uint256 channelId);
    error ChannelExpired(uint64 expiry, uint256 nowTs);
    error StaleCumulative(uint256 cumulativeAmount, uint256 settledAmount);
    error StaleVoucherNonce(uint256 voucherNonce, uint256 lastVoucherNonce);
    error ExceedsDeposit(uint256 cumulativeAmount, uint256 deposit);
    error AgentKeyMismatch();
    error InvalidMLDSASignature();
    error BadExpiry();
    error TransferFailed();

    constructor(address _token) {
        token = IERC20Min(_token);
    }

    function getChannel(uint256 channelId)
        external
        view
        returns (address owner_, address merchant_, bytes32 agentPubKeyHash_, uint256 deposit_,
            uint256 settledAmount_, uint256 lastVoucherNonce_, uint64 expiry_, bool open_)
    {
        Channel storage c = _channels[channelId];
        return (c.owner, c.merchant, c.agentPubKeyHash, c.deposit, c.settledAmount, c.lastVoucherNonce, c.expiry, c.open);
    }

    function openChannel(address merchant, bytes32 agentPubKeyHash, uint256 deposit, uint64 expiry)
        external
        returns (uint256 channelId)
    {
        if (expiry <= block.timestamp) revert BadExpiry();
        channelId = ++channelCount;
        _channels[channelId] = Channel({
            owner: msg.sender,
            merchant: merchant,
            agentPubKeyHash: agentPubKeyHash,
            deposit: deposit,
            settledAmount: 0,
            lastVoucherNonce: 0,
            expiry: expiry,
            open: true
        });
        if (!token.transferFrom(msg.sender, address(this), deposit)) revert TransferFailed();
        emit ChannelOpened(channelId, msg.sender, merchant, agentPubKeyHash, deposit, expiry);
    }

    function voucherDigest(uint256 channelId, address merchant, uint256 cumulativeAmount, uint256 voucherNonce)
        public
        view
        returns (bytes32)
    {
        return keccak256(
            abi.encode("XONE-5051-W20-CHANNEL-VOUCHER", block.chainid, address(this), channelId, merchant, cumulativeAmount, voucherNonce)
        );
    }

    /// @notice Settle a cumulative voucher signed by the channel's ML-DSA-65 agent key.
    ///         Pays merchant delta = cumulativeAmount - settledAmount.
    function settle(
        uint256 channelId,
        uint256 cumulativeAmount,
        uint256 voucherNonce,
        bytes calldata pubkey,
        bytes calldata sig
    ) external {
        Channel storage c = _channels[channelId];
        if (!c.open) revert ChannelNotOpen(channelId);
        if (block.timestamp > c.expiry) revert ChannelExpired(c.expiry, block.timestamp);
        if (cumulativeAmount <= c.settledAmount) revert StaleCumulative(cumulativeAmount, c.settledAmount);
        if (voucherNonce <= c.lastVoucherNonce) revert StaleVoucherNonce(voucherNonce, c.lastVoucherNonce);
        if (cumulativeAmount > c.deposit) revert ExceedsDeposit(cumulativeAmount, c.deposit);
        if (keccak256(pubkey) != c.agentPubKeyHash) revert AgentKeyMismatch();
        bytes32 digest = voucherDigest(channelId, c.merchant, cumulativeAmount, voucherNonce);
        (bool ok, uint256 pg) = MLDSA65.verify(pubkey, sig, digest);
        if (!ok) revert InvalidMLDSASignature();
        uint256 delta = cumulativeAmount - c.settledAmount;
        c.settledAmount = cumulativeAmount;
        c.lastVoucherNonce = voucherNonce;
        if (!token.transfer(c.merchant, delta)) revert TransferFailed();
        emit VoucherSettled(channelId, voucherNonce, cumulativeAmount, delta, cumulativeAmount, pg);
    }

    /// @notice Owner closes the channel; unused deposit (deposit - settledAmount) returns to the owner.
    function close(uint256 channelId) external {
        Channel storage c = _channels[channelId];
        if (!c.open) revert ChannelNotOpen(channelId);
        if (msg.sender != c.owner) revert NotChannelOwner();
        _close(channelId, c);
    }

    /// @notice Cooperative close: the owner signs the final cumulative amount off-chain with the
    ///         agent key and the merchant triggers the close; the unused deposit returns to the owner.
    function cooperativeClose(
        uint256 channelId,
        uint256 cumulativeAmount,
        uint256 voucherNonce,
        bytes calldata pubkey,
        bytes calldata sig
    ) external {
        Channel storage c = _channels[channelId];
        if (!c.open) revert ChannelNotOpen(channelId);
        if (cumulativeAmount < c.settledAmount) revert StaleCumulative(cumulativeAmount, c.settledAmount);
        if (cumulativeAmount > c.deposit) revert ExceedsDeposit(cumulativeAmount, c.deposit);
        if (keccak256(pubkey) != c.agentPubKeyHash) revert AgentKeyMismatch();
        bytes32 digest = voucherDigest(channelId, c.merchant, cumulativeAmount, voucherNonce);
        (bool ok,) = MLDSA65.verify(pubkey, sig, digest);
        if (!ok) revert InvalidMLDSASignature();
        uint256 delta = cumulativeAmount - c.settledAmount;
        c.settledAmount = cumulativeAmount;
        if (delta > 0) {
            if (!token.transfer(c.merchant, delta)) revert TransferFailed();
        }
        _close(channelId, c);
    }

    function _close(uint256 channelId, Channel storage c) internal {
        uint256 refund = c.deposit - c.settledAmount;
        address o = c.owner;
        uint256 paid = c.settledAmount;
        c.open = false;
        c.deposit = 0;
        if (refund > 0) {
            if (!token.transfer(o, refund)) revert TransferFailed();
        }
        emit ChannelClosed(channelId, msg.sender, paid, refund);
    }
}
