// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

// ============================================================================
// SHARED: Minimal Mintable ERC-20
// ============================================================================
contract Wave12ERC20 {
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

    constructor(string memory _name, string memory _symbol) {
        name = _name;
        symbol = _symbol;
        owner = address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90);
    }

    function setOwner(address newOwner) external {
        if (msg.sender != owner) revert OnlyOwner();
        owner = newOwner;
    }

    function mint(address to, uint256 amount) external {
        if (msg.sender != owner) revert OnlyOwner();
        totalSupply += amount;
        balanceOf[to] += amount;
        emit Transfer(address(0), to, amount);
    }

    function burnFrom(address from, uint256 amount) external {
        if (msg.sender != owner) revert OnlyOwner();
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
        if (balanceOf[from] < amount) revert InsufficientBalance();
        uint256 allowed = allowance[from][msg.sender];
        if (allowed != type(uint256).max) {
            if (allowed < amount) revert InsufficientAllowance();
            allowance[from][msg.sender] = allowed - amount;
        }
        balanceOf[from] -= amount;
        balanceOf[to] += amount;
        emit Transfer(from, to, amount);
        return true;
    }
}

// ============================================================================
// TRACK 1A: Soulbound Credentials (ERC-5192)
// ============================================================================
contract SoulboundCredential5192 {
    string public name = "xOne 5051 Soulbound Credential";
    string public symbol = "xSBT";
    address public immutable issuer;
    uint256 public totalSupply;

    mapping(uint256 => address) private _owners;
    mapping(address => uint256) public balanceOf;
    mapping(uint256 => string) private _tokenURIs;

    event Transfer(address indexed from, address indexed to, uint256 indexed tokenId);
    event Locked(uint256 tokenId);

    error OnlyIssuer();
    error NonexistentToken();
    error SoulboundLocked();

    constructor() {
        issuer = address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90);
    }

    function supportsInterface(bytes4 interfaceId) external pure returns (bool) {
        return
            interfaceId == 0x01ffc9a7 || // ERC-165
            interfaceId == 0x80ac58cd || // ERC-721
            interfaceId == 0xb45a3c0e;   // ERC-5192 Minimal Soulbound
    }

    function ownerOf(uint256 tokenId) public view returns (address) {
        address o = _owners[tokenId];
        if (o == address(0)) revert NonexistentToken();
        return o;
    }

    function tokenURI(uint256 tokenId) external view returns (string memory) {
        if (_owners[tokenId] == address(0)) revert NonexistentToken();
        return _tokenURIs[tokenId];
    }

    function locked(uint256 tokenId) external view returns (bool) {
        if (_owners[tokenId] == address(0)) revert NonexistentToken();
        return true;
    }

    function mint(address to, string calldata uri) external returns (uint256 tokenId) {
        if (msg.sender != issuer) revert OnlyIssuer();
        tokenId = ++totalSupply;
        _owners[tokenId] = to;
        balanceOf[to] += 1;
        _tokenURIs[tokenId] = uri;
        emit Transfer(address(0), to, tokenId);
        emit Locked(tokenId);
    }

    function transferFrom(address, address, uint256) external pure {
        revert SoulboundLocked();
    }

    function safeTransferFrom(address, address, uint256) external pure {
        revert SoulboundLocked();
    }

    function approve(address, uint256) external pure {
        revert SoulboundLocked();
    }

    function setApprovalForAll(address, bool) external pure {
        revert SoulboundLocked();
    }
}

// ============================================================================
// TRACK 1B: EAS-Style On-Chain Attestation Registry with PQ Attester (0x0113)
// ============================================================================
contract PQEASRegistry {
    address public constant MLDSA65 = address(0x0113);
    address public immutable admin;

    struct Schema {
        bytes32 uid;
        address registrar;
        string schema;
        bool revocable;
    }

    struct Attestation {
        bytes32 uid;
        bytes32 schemaId;
        address recipient;
        bytes32 attesterKeyHash;
        uint64 time;
        uint64 revocationTime;
        bytes data;
    }

    mapping(bytes32 => Schema) public schemas;
    mapping(bytes32 => Attestation) public attestations;
    mapping(bytes32 => bool) public authorizedAttesterKeyHash;
    mapping(bytes32 => mapping(uint256 => bool)) public usedNonces;

    event SchemaRegistered(bytes32 indexed schemaId, address indexed registrar, string schema, bool revocable);
    event AttesterAuthorized(bytes32 indexed keyHash, bool authorized);
    event Attested(bytes32 indexed uid, bytes32 indexed schemaId, address indexed recipient, bytes32 attesterKeyHash, uint256 nonce);
    event Revoked(bytes32 indexed uid, address indexed revoker);

    error OnlyAdmin();
    error SchemaAlreadyExists();
    error SchemaNotFound();
    error UnauthorizedAttester();
    error NonceAlreadyUsed();
    error InvalidMLDSASignature();
    error AttestationNotFound();
    error NotRevocable();
    error AlreadyRevoked();

    constructor(bytes32 initialAttesterKeyHash) {
        admin = address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90);
        if (initialAttesterKeyHash != bytes32(0)) {
            authorizedAttesterKeyHash[initialAttesterKeyHash] = true;
            emit AttesterAuthorized(initialAttesterKeyHash, true);
        }
    }

    function setAttesterKeyHash(bytes32 keyHash, bool allowed) external {
        if (msg.sender != admin) revert OnlyAdmin();
        authorizedAttesterKeyHash[keyHash] = allowed;
        emit AttesterAuthorized(keyHash, allowed);
    }

    function registerSchema(string calldata schemaStr, bool revocable) external returns (bytes32 schemaId) {
        schemaId = keccak256(abi.encode(schemaStr, revocable));
        if (schemas[schemaId].uid != bytes32(0)) revert SchemaAlreadyExists();
        schemas[schemaId] = Schema({
            uid: schemaId,
            registrar: msg.sender,
            schema: schemaStr,
            revocable: revocable
        });
        emit SchemaRegistered(schemaId, msg.sender, schemaStr, revocable);
    }

    function getAttestDigest(
        bytes32 schemaId,
        address recipient,
        bytes calldata data,
        uint256 nonce
    ) public view returns (bytes32) {
        return keccak256(
            abi.encode(
                keccak256("XONE-5051-PQ-EAS-ATTEST-V1"),
                block.chainid,
                address(this),
                schemaId,
                recipient,
                keccak256(data),
                nonce
            )
        );
    }

    function attestByMLDSA(
        bytes32 schemaId,
        address recipient,
        bytes calldata data,
        uint256 nonce,
        bytes calldata pubkey,
        bytes calldata sig
    ) external returns (bytes32 uid) {
        if (schemas[schemaId].uid == bytes32(0)) revert SchemaNotFound();
        if (pubkey.length != 1952 || sig.length != 3309) revert InvalidMLDSASignature();

        bytes32 keyHash = keccak256(pubkey);
        if (!authorizedAttesterKeyHash[keyHash]) revert UnauthorizedAttester();
        if (usedNonces[keyHash][nonce]) revert NonceAlreadyUsed();

        bytes32 digest = getAttestDigest(schemaId, recipient, data, nonce);
        (bool ok, bytes memory ret) = MLDSA65.staticcall(bytes.concat(pubkey, sig, digest));
        if (!ok || ret.length != 32 || abi.decode(ret, (uint256)) != 1) revert InvalidMLDSASignature();

        usedNonces[keyHash][nonce] = true;
        uid = keccak256(abi.encode(schemaId, recipient, keyHash, nonce, keccak256(data)));
        attestations[uid] = Attestation({
            uid: uid,
            schemaId: schemaId,
            recipient: recipient,
            attesterKeyHash: keyHash,
            time: uint64(block.timestamp),
            revocationTime: 0,
            data: data
        });
        emit Attested(uid, schemaId, recipient, keyHash, nonce);
    }

    function revoke(bytes32 uid) external {
        Attestation storage a = attestations[uid];
        if (a.time == 0) revert AttestationNotFound();
        Schema storage s = schemas[a.schemaId];
        if (!s.revocable) revert NotRevocable();
        if (msg.sender != admin && msg.sender != s.registrar) revert OnlyAdmin();
        if (a.revocationTime != 0) revert AlreadyRevoked();
        a.revocationTime = uint64(block.timestamp);
        emit Revoked(uid, msg.sender);
    }

    function isValidAttestation(bytes32 uid) external view returns (bool) {
        Attestation storage a = attestations[uid];
        return a.time != 0 && a.revocationTime == 0;
    }
}

// ============================================================================
// TRACK 2: ERC-6909 Multi-Token + Singleton Hooked Pool (EIP-1153 TSTORE/TLOAD)
// ============================================================================
contract ERC6909MultiToken {
    address public immutable owner;

    mapping(address => mapping(uint256 => uint256)) public balanceOf;
    mapping(address => mapping(address => mapping(uint256 => uint256))) public allowance;
    mapping(address => mapping(address => bool)) public isOperator;

    event Transfer(address caller, address indexed sender, address indexed receiver, uint256 indexed id, uint256 amount);
    event Approval(address indexed owner, address indexed spender, uint256 indexed id, uint256 amount);
    event OperatorSet(address indexed owner, address indexed spender, bool approved);

    error OnlyOwner();
    error InsufficientBalance();
    error InsufficientAllowance();

    constructor() {
        owner = address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90);
    }

    function supportsInterface(bytes4 interfaceId) external pure returns (bool) {
        return interfaceId == 0x01ffc9a7 || interfaceId == 0x0f632fb3; // ERC-165 & ERC-6909
    }

    function mint(address to, uint256 id, uint256 amount) external {
        if (msg.sender != owner) revert OnlyOwner();
        balanceOf[to][id] += amount;
        emit Transfer(msg.sender, address(0), to, id, amount);
    }

    function transfer(address receiver, uint256 id, uint256 amount) external returns (bool) {
        if (balanceOf[msg.sender][id] < amount) revert InsufficientBalance();
        balanceOf[msg.sender][id] -= amount;
        balanceOf[receiver][id] += amount;
        emit Transfer(msg.sender, msg.sender, receiver, id, amount);
        return true;
    }

    function transferFrom(address sender, address receiver, uint256 id, uint256 amount) external returns (bool) {
        if (msg.sender != sender && !isOperator[sender][msg.sender]) {
            uint256 allowed = allowance[sender][msg.sender][id];
            if (allowed != type(uint256).max) {
                if (allowed < amount) revert InsufficientAllowance();
                allowance[sender][msg.sender][id] = allowed - amount;
            }
        }
        if (balanceOf[sender][id] < amount) revert InsufficientBalance();
        balanceOf[sender][id] -= amount;
        balanceOf[receiver][id] += amount;
        emit Transfer(msg.sender, sender, receiver, id, amount);
        return true;
    }

    function approve(address spender, uint256 id, uint256 amount) external returns (bool) {
        allowance[msg.sender][spender][id] = amount;
        emit Approval(msg.sender, spender, id, amount);
        return true;
    }

    function setOperator(address operator, bool approved) external returns (bool) {
        isOperator[msg.sender][operator] = approved;
        emit OperatorSet(msg.sender, operator, approved);
        return true;
    }
}

interface IDynamicFeeHook {
    function beforeSwap(address sender, uint256 idIn, uint256 idOut, uint256 amountIn) external returns (uint24 feeBps);
    function afterSwap(address sender, uint256 idIn, uint256 idOut, uint256 amountIn, uint256 amountOut, uint24 feeBps) external;
}

interface IUnlockCallback {
    function unlockCallback(bytes calldata data) external returns (bytes memory);
}

contract DynamicFeeHook is IDynamicFeeHook {
    uint24 public dynamicFeeBps;
    uint256 public beforeSwapCount;
    uint256 public afterSwapCount;
    uint256 public lastAmountIn;
    uint256 public lastAmountOut;
    uint24 public lastFeeBps;

    event BeforeSwapHooked(address indexed sender, uint256 idIn, uint256 idOut, uint256 amountIn, uint24 feeBps);
    event AfterSwapHooked(address indexed sender, uint256 idIn, uint256 idOut, uint256 amountIn, uint256 amountOut, uint24 feeBps);

    constructor(uint24 _initialFeeBps) {
        dynamicFeeBps = _initialFeeBps;
    }

    function setDynamicFeeBps(uint24 newFeeBps) external {
        require(newFeeBps <= 1000, "fee too high");
        dynamicFeeBps = newFeeBps;
    }

    function beforeSwap(address sender, uint256 idIn, uint256 idOut, uint256 amountIn) external returns (uint24 feeBps) {
        beforeSwapCount += 1;
        feeBps = dynamicFeeBps;
        emit BeforeSwapHooked(sender, idIn, idOut, amountIn, feeBps);
    }

    function afterSwap(address sender, uint256 idIn, uint256 idOut, uint256 amountIn, uint256 amountOut, uint24 feeBps) external {
        afterSwapCount += 1;
        lastAmountIn = amountIn;
        lastAmountOut = amountOut;
        lastFeeBps = feeBps;
        emit AfterSwapHooked(sender, idIn, idOut, amountIn, amountOut, feeBps);
    }
}

contract SingletonHookPool {
    ERC6909MultiToken public immutable multiToken;

    // EIP-1153 transient storage slots
    bytes32 private constant LOCK_SLOT = keccak256("xone.wave12.singleton.lock");
    bytes32 private constant NONZERO_DELTAS_SLOT = keccak256("xone.wave12.singleton.nonzero_deltas");
    bytes32 private constant DELTA_PREFIX = keccak256("xone.wave12.singleton.delta");

    struct PoolState {
        uint256 reserve0;
        uint256 reserve1;
        bool initialized;
    }

    mapping(bytes32 => PoolState) public pools;

    event PoolInitialized(bytes32 indexed poolKey, uint256 id0, uint256 id1, address hook, uint256 amount0, uint256 amount1);
    event HookedSwap(bytes32 indexed poolKey, bool zeroForOne, uint256 amountIn, uint256 amountOut, uint24 feeBps);

    error AlreadyUnlocked();
    error NotUnlocked();
    error CurrencyNotSettled();
    error PoolNotInitialized();
    error PoolAlreadyInitialized();
    error InvalidFee();

    constructor(address _multiToken) {
        multiToken = ERC6909MultiToken(_multiToken);
    }

    function getPoolKey(uint256 id0, uint256 id1, address hook) public pure returns (bytes32) {
        return keccak256(abi.encode(id0, id1, hook));
    }

    function initializeAndSeed(
        uint256 id0,
        uint256 id1,
        address hook,
        uint256 amount0,
        uint256 amount1
    ) external returns (bytes32 key) {
        key = getPoolKey(id0, id1, hook);
        if (pools[key].initialized) revert PoolAlreadyInitialized();
        multiToken.transferFrom(msg.sender, address(this), id0, amount0);
        multiToken.transferFrom(msg.sender, address(this), id1, amount1);
        pools[key] = PoolState({reserve0: amount0, reserve1: amount1, initialized: true});
        emit PoolInitialized(key, id0, id1, hook, amount0, amount1);
    }

    function _tloadU256(bytes32 slot) internal view returns (uint256 val) {
        assembly {
            val := tload(slot)
        }
    }

    function _tstoreU256(bytes32 slot, uint256 val) internal {
        assembly {
            tstore(slot, val)
        }
    }

    function _deltaSlot(uint256 id) internal pure returns (bytes32) {
        return keccak256(abi.encode(DELTA_PREFIX, id));
    }

    function _accountDelta(uint256 id, int256 delta) internal {
        if (delta == 0) return;
        bytes32 slot = _deltaSlot(id);
        int256 prev = int256(_tloadU256(slot));
        int256 next = prev + delta;
        _tstoreU256(slot, uint256(next));

        uint256 nz = _tloadU256(NONZERO_DELTAS_SLOT);
        if (prev == 0 && next != 0) {
            _tstoreU256(NONZERO_DELTAS_SLOT, nz + 1);
        } else if (prev != 0 && next == 0) {
            _tstoreU256(NONZERO_DELTAS_SLOT, nz - 1);
        }
    }

    function getTransientNonzeroCount() external view returns (uint256) {
        return _tloadU256(NONZERO_DELTAS_SLOT);
    }

    function unlock(bytes calldata data) external returns (bytes memory result) {
        if (_tloadU256(LOCK_SLOT) != 0) revert AlreadyUnlocked();
        _tstoreU256(LOCK_SLOT, 1);

        result = IUnlockCallback(msg.sender).unlockCallback(data);

        if (_tloadU256(NONZERO_DELTAS_SLOT) != 0) revert CurrencyNotSettled();
        _tstoreU256(LOCK_SLOT, 0);
    }

    function swap(
        uint256 id0,
        uint256 id1,
        address hook,
        bool zeroForOne,
        uint256 amountIn
    ) external returns (uint256 amountOut, uint24 feeBps) {
        if (_tloadU256(LOCK_SLOT) == 0) revert NotUnlocked();
        bytes32 key = getPoolKey(id0, id1, hook);
        PoolState storage p = pools[key];
        if (!p.initialized) revert PoolNotInitialized();

        uint256 idIn = zeroForOne ? id0 : id1;
        uint256 idOut = zeroForOne ? id1 : id0;

        feeBps = IDynamicFeeHook(hook).beforeSwap(msg.sender, idIn, idOut, amountIn);
        if (feeBps > 1000) revert InvalidFee();

        uint256 resIn = zeroForOne ? p.reserve0 : p.reserve1;
        uint256 resOut = zeroForOne ? p.reserve1 : p.reserve0;

        uint256 amountInAfterFee = (amountIn * (10_000 - feeBps)) / 10_000;
        amountOut = (amountInAfterFee * resOut) / (resIn + amountInAfterFee);

        if (zeroForOne) {
            p.reserve0 = resIn + amountIn;
            p.reserve1 = resOut - amountOut;
        } else {
            p.reserve1 = resIn + amountIn;
            p.reserve0 = resOut - amountOut;
        }

        // Negative delta = caller owes pool; Positive delta = pool owes caller
        _accountDelta(idIn, -int256(amountIn));
        _accountDelta(idOut, int256(amountOut));

        IDynamicFeeHook(hook).afterSwap(msg.sender, idIn, idOut, amountIn, amountOut, feeBps);
        emit HookedSwap(key, zeroForOne, amountIn, amountOut, feeBps);
    }

    function settle(uint256 id, uint256 amount) external {
        if (_tloadU256(LOCK_SLOT) == 0) revert NotUnlocked();
        multiToken.transferFrom(msg.sender, address(this), id, amount);
        _accountDelta(id, int256(amount));
    }

    function take(uint256 id, address to, uint256 amount) external {
        if (_tloadU256(LOCK_SLOT) == 0) revert NotUnlocked();
        _accountDelta(id, -int256(amount));
        multiToken.transfer(to, id, amount);
    }
}

contract FlashAccountingRouter is IUnlockCallback {
    SingletonHookPool public immutable pool;
    ERC6909MultiToken public immutable multiToken;

    struct CallbackParams {
        address user;
        uint256 id0;
        uint256 id1;
        address hook;
        bool zeroForOne;
        uint256 amountIn;
        bool settleInput;
    }

    constructor(address _pool) {
        pool = SingletonHookPool(_pool);
        multiToken = pool.multiToken();
        multiToken.setOperator(_pool, true);
    }

    function executeSettledSwap(
        uint256 id0,
        uint256 id1,
        address hook,
        bool zeroForOne,
        uint256 amountIn
    ) external returns (uint256 amountOut, uint24 feeBps) {
        uint256 idIn = zeroForOne ? id0 : id1;
        multiToken.transferFrom(msg.sender, address(this), idIn, amountIn);
        bytes memory ret = pool.unlock(
            abi.encode(CallbackParams(msg.sender, id0, id1, hook, zeroForOne, amountIn, true))
        );
        return abi.decode(ret, (uint256, uint24));
    }

    function executeUnsettledSwap(
        uint256 id0,
        uint256 id1,
        address hook,
        bool zeroForOne,
        uint256 amountIn
    ) external returns (uint256 amountOut, uint24 feeBps) {
        bytes memory ret = pool.unlock(
            abi.encode(CallbackParams(msg.sender, id0, id1, hook, zeroForOne, amountIn, false))
        );
        return abi.decode(ret, (uint256, uint24));
    }

    function unlockCallback(bytes calldata data) external returns (bytes memory) {
        require(msg.sender == address(pool), "only pool");
        CallbackParams memory cp = abi.decode(data, (CallbackParams));
        (uint256 amountOut, uint24 feeBps) = pool.swap(cp.id0, cp.id1, cp.hook, cp.zeroForOne, cp.amountIn);
        uint256 idIn = cp.zeroForOne ? cp.id0 : cp.id1;
        uint256 idOut = cp.zeroForOne ? cp.id1 : cp.id0;

        pool.take(idOut, cp.user, amountOut);
        if (cp.settleInput) {
            pool.settle(idIn, cp.amountIn);
        }
        // If settleInput == false, transient delta for idIn remains -amountIn -> pool.unlock() reverts CurrencyNotSettled()
        return abi.encode(amountOut, feeBps);
    }
}

// ============================================================================
// TRACK 3A: HTLC Atomic Swap
// ============================================================================
contract HTLCAtomicSwap {
    struct Swap {
        address sender;
        address receiver;
        uint256 amount;
        bytes32 hashlock;
        uint256 timelock;
        bool claimed;
        bool refunded;
    }

    uint256 public swapCount;
    mapping(uint256 => Swap) public swaps;

    event Locked(uint256 indexed swapId, address indexed sender, address indexed receiver, uint256 amount, bytes32 hashlock, uint256 timelock);
    event Claimed(uint256 indexed swapId, bytes32 preimage);
    event Refunded(uint256 indexed swapId);

    error InvalidAmount();
    error InvalidPreimage();
    error AlreadySettled();
    error TimelockNotExpired();
    error TransferFailed();

    function lock(bytes32 hashlock, address receiver, uint256 durationSeconds) external payable returns (uint256 swapId) {
        if (msg.value == 0) revert InvalidAmount();
        swapId = ++swapCount;
        uint256 tl = block.timestamp + durationSeconds;
        swaps[swapId] = Swap({
            sender: msg.sender,
            receiver: receiver,
            amount: msg.value,
            hashlock: hashlock,
            timelock: tl,
            claimed: false,
            refunded: false
        });
        emit Locked(swapId, msg.sender, receiver, msg.value, hashlock, tl);
    }

    function claim(uint256 swapId, bytes32 preimage) external {
        Swap storage s = swaps[swapId];
        if (s.amount == 0 || s.claimed || s.refunded) revert AlreadySettled();
        if (sha256(abi.encodePacked(preimage)) != s.hashlock) revert InvalidPreimage();
        s.claimed = true;
        (bool ok, ) = s.receiver.call{value: s.amount}("");
        if (!ok) revert TransferFailed();
        emit Claimed(swapId, preimage);
    }

    function refund(uint256 swapId) external {
        Swap storage s = swaps[swapId];
        if (s.amount == 0 || s.claimed || s.refunded) revert AlreadySettled();
        if (block.timestamp < s.timelock) revert TimelockNotExpired();
        s.refunded = true;
        (bool ok, ) = s.sender.call{value: s.amount}("");
        if (!ok) revert TransferFailed();
        emit Refunded(swapId);
    }
}

// ============================================================================
// TRACK 3B: Sealed-Bid Vickrey (Second-Price) Auction
// ============================================================================
contract VickreyAuction {
    address public immutable seller;
    uint256 public immutable commitEnd;
    uint256 public immutable revealEnd;

    mapping(address => bytes32) public commitments;
    mapping(address => uint256) public deposits;
    mapping(address => bool) public revealed;
    address[] public bidders;

    address public highestBidder;
    uint256 public highestBid;
    uint256 public secondHighestBid;
    uint256 public clearingPrice;
    bool public finalized;

    event Committed(address indexed bidder, bytes32 commitment, uint256 deposit);
    event Revealed(address indexed bidder, uint256 bidAmount);
    event AuctionFinalized(address indexed winner, uint256 highestBid, uint256 clearingPrice);

    error CommitPhaseClosed();
    error RevealPhaseNotOpen();
    error RevealPhaseClosed();
    error AlreadyCommitted();
    error AlreadyRevealed();
    error InvalidReveal();
    error AuctionNotEnded();
    error AlreadyFinalized();
    error TransferFailed();

    constructor(address _seller, uint256 commitDuration, uint256 revealDuration) {
        seller = _seller;
        commitEnd = block.timestamp + commitDuration;
        revealEnd = commitEnd + revealDuration;
    }

    function commit(bytes32 commitment) external payable {
        if (block.timestamp >= commitEnd) revert CommitPhaseClosed();
        if (commitments[msg.sender] != bytes32(0)) revert AlreadyCommitted();
        require(msg.value > 0, "zero deposit");
        commitments[msg.sender] = commitment;
        deposits[msg.sender] = msg.value;
        bidders.push(msg.sender);
        emit Committed(msg.sender, commitment, msg.value);
    }

    function reveal(uint256 bidAmount, bytes32 salt) external {
        if (block.timestamp < commitEnd) revert RevealPhaseNotOpen();
        if (block.timestamp >= revealEnd) revert RevealPhaseClosed();
        if (revealed[msg.sender]) revert AlreadyRevealed();
        bytes32 expected = keccak256(abi.encode(msg.sender, bidAmount, salt));
        if (expected != commitments[msg.sender] || bidAmount > deposits[msg.sender]) {
            revert InvalidReveal();
        }
        revealed[msg.sender] = true;
        if (bidAmount > highestBid) {
            secondHighestBid = highestBid;
            highestBid = bidAmount;
            highestBidder = msg.sender;
        } else if (bidAmount > secondHighestBid) {
            secondHighestBid = bidAmount;
        }
        emit Revealed(msg.sender, bidAmount);
    }

    function finalize() external {
        if (block.timestamp < revealEnd) revert AuctionNotEnded();
        if (finalized) revert AlreadyFinalized();
        finalized = true;

        if (highestBidder != address(0)) {
            clearingPrice = secondHighestBid > 0 ? secondHighestBid : highestBid;
            (bool okSeller, ) = seller.call{value: clearingPrice}("");
            if (!okSeller) revert TransferFailed();
        }

        uint256 len = bidders.length;
        for (uint256 i = 0; i < len; i++) {
            address b = bidders[i];
            uint256 refundAmt = (b == highestBidder) ? (deposits[b] - clearingPrice) : deposits[b];
            if (refundAmt > 0) {
                (bool ok, ) = b.call{value: refundAmt}("");
                if (!ok) revert TransferFailed();
            }
        }
        emit AuctionFinalized(highestBidder, highestBid, clearingPrice);
    }
}

// ============================================================================
// TRACK 4: Principal & Yield Tokenization (Pendle-Style PT/YT)
// ============================================================================
contract YieldBearingVault {
    Wave12ERC20 public immutable underlying;
    string public name = "Yield-Bearing XDC Vault";
    string public symbol = "ybXDC";
    uint8 public constant decimals = 18;
    uint256 public totalSupply;

    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    event Deposited(address indexed user, uint256 assets, uint256 shares);
    event Redeemed(address indexed user, uint256 shares, uint256 assets);
    event YieldAccrued(uint256 extraAssets, uint256 newExchangeRateWad);

    constructor(address _underlying) {
        underlying = Wave12ERC20(_underlying);
    }

    function totalAssets() public view returns (uint256) {
        return underlying.balanceOf(address(this));
    }

    function exchangeRateWad() public view returns (uint256) {
        if (totalSupply == 0) return 1e18;
        return (totalAssets() * 1e18) / totalSupply;
    }

    function approve(address spender, uint256 amount) external returns (bool) {
        allowance[msg.sender][spender] = amount;
        return true;
    }

    function transferFrom(address from, address to, uint256 amount) external returns (bool) {
        require(balanceOf[from] >= amount, "bal");
        uint256 allowed = allowance[from][msg.sender];
        if (allowed != type(uint256).max) {
            require(allowed >= amount, "allow");
            allowance[from][msg.sender] = allowed - amount;
        }
        balanceOf[from] -= amount;
        balanceOf[to] += amount;
        return true;
    }

    function deposit(uint256 assets, address receiver) external returns (uint256 shares) {
        require(assets > 0, "zero");
        shares = (totalSupply == 0) ? assets : (assets * totalSupply) / totalAssets();
        require(underlying.transferFrom(msg.sender, address(this), assets), "tf");
        totalSupply += shares;
        balanceOf[receiver] += shares;
        emit Deposited(receiver, assets, shares);
    }

    function redeem(uint256 shares, address receiver) external returns (uint256 assets) {
        require(shares > 0 && balanceOf[msg.sender] >= shares, "shares");
        assets = (shares * totalAssets()) / totalSupply;
        balanceOf[msg.sender] -= shares;
        totalSupply -= shares;
        require(underlying.transfer(receiver, assets), "t");
        emit Redeemed(receiver, shares, assets);
    }

    function accrueYield(uint256 extraAssets) external {
        require(extraAssets > 0, "zero");
        require(underlying.transferFrom(msg.sender, address(this), extraAssets), "tf");
        emit YieldAccrued(extraAssets, exchangeRateWad());
    }
}

contract PTYTTokenizer {
    Wave12ERC20 public immutable underlying;
    YieldBearingVault public immutable vault;
    Wave12ERC20 public immutable pt;
    Wave12ERC20 public immutable yt;
    uint256 public immutable maturity;

    event Split(address indexed user, uint256 vaultShares, uint256 ptMinted, uint256 ytMinted);
    event YieldClaimed(address indexed ytHolder, uint256 yieldAssets, uint256 vaultSharesBurned);
    event PTRedeemed(address indexed ptHolder, uint256 ptBurned, uint256 underlyingOut);

    error NotMatured();
    error NoYieldAvailable();

    constructor(address _underlying, address _vault, address _pt, address _yt, uint256 maturityDuration) {
        underlying = Wave12ERC20(_underlying);
        vault = YieldBearingVault(_vault);
        pt = Wave12ERC20(_pt);
        yt = Wave12ERC20(_yt);
        maturity = block.timestamp + maturityDuration;
    }

    function split(uint256 vaultShares) external returns (uint256 minted) {
        require(vaultShares > 0, "zero");
        require(vault.transferFrom(msg.sender, address(this), vaultShares), "vtf");
        minted = (vaultShares * vault.exchangeRateWad()) / 1e18;
        pt.mint(msg.sender, minted);
        yt.mint(msg.sender, minted);
        emit Split(msg.sender, vaultShares, minted, minted);
    }

    function availableYield() public view returns (uint256) {
        uint256 sharesHeld = vault.balanceOf(address(this));
        uint256 currentUnderlying = (sharesHeld * vault.exchangeRateWad()) / 1e18;
        uint256 ptLiab = pt.totalSupply();
        return currentUnderlying > ptLiab ? (currentUnderlying - ptLiab) : 0;
    }

    function claimYield() external returns (uint256 userYield) {
        uint256 ytBal = yt.balanceOf(msg.sender);
        uint256 ytSup = yt.totalSupply();
        require(ytBal > 0 && ytSup > 0, "no yt");

        uint256 totalYield = availableYield();
        userYield = (totalYield * ytBal) / ytSup;
        if (userYield == 0) revert NoYieldAvailable();

        uint256 sharesToRedeem = (userYield * vault.totalSupply()) / vault.totalAssets();
        uint256 got = vault.redeem(sharesToRedeem, msg.sender);
        emit YieldClaimed(msg.sender, got, sharesToRedeem);
        return got;
    }

    function redeemPT(uint256 amount) external returns (uint256 underlyingOut) {
        if (block.timestamp < maturity) revert NotMatured();
        require(amount > 0, "zero");
        pt.burnFrom(msg.sender, amount);
        uint256 sharesToRedeem = (amount * vault.totalSupply()) / vault.totalAssets();
        underlyingOut = vault.redeem(sharesToRedeem, msg.sender);
        emit PTRedeemed(msg.sender, amount, underlyingOut);
    }
}

// ============================================================================
// TRACK 5: Consecutive Batch-Mint NFT + On-Chain Base64 SVG + PQ Voucher (0x0113)
// ============================================================================
library Base64Mini {
    bytes internal constant TABLE = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";

    function encode(bytes memory data) internal pure returns (string memory) {
        uint256 len = data.length;
        if (len == 0) return "";
        uint256 encodedLen = 4 * ((len + 2) / 3);
        bytes memory result = new bytes(encodedLen);
        bytes memory table = TABLE;
        uint256 i = 0;
        uint256 j = 0;
        while (i < len) {
            uint256 a = uint8(data[i++]);
            uint256 b = i < len ? uint8(data[i++]) : 0;
            uint256 c = i < len ? uint8(data[i++]) : 0;
            uint256 triple = (a << 16) | (b << 8) | c;
            result[j++] = table[(triple >> 18) & 0x3F];
            result[j++] = table[(triple >> 12) & 0x3F];
            result[j++] = table[(triple >> 6) & 0x3F];
            result[j++] = table[triple & 0x3F];
        }
        uint256 mod = len % 3;
        if (mod == 1) {
            result[encodedLen - 1] = "=";
            result[encodedLen - 2] = "=";
        } else if (mod == 2) {
            result[encodedLen - 1] = "=";
        }
        return string(result);
    }
}

contract PQBatchSVGNFT {
    address public constant MLDSA65 = address(0x0113);
    string public name = "xOne 5051 PQ Batch SVG";
    string public symbol = "xPQSVG";

    bytes32 public immutable voucherSignerKeyHash;
    uint256 public totalSupply;

    // ERC-721A-style consecutive ownership: only startTokenId of each batch is written!
    mapping(uint256 => address) private _ownerships;
    mapping(address => uint256) public balanceOf;
    mapping(uint256 => bool) public usedVoucherNonces;

    event ConsecutiveTransfer(uint256 indexed fromTokenId, uint256 toTokenId, address indexed fromAddress, address indexed toAddress);
    event BatchMinted(address indexed to, uint256 startTokenId, uint256 quantity);
    event PQVoucherMinted(address indexed to, uint256 startTokenId, uint256 quantity, uint256 nonce);

    error ZeroQuantity();
    error NonexistentToken();
    error VoucherAlreadyUsed();
    error InvalidMLDSAVoucher();

    constructor(bytes32 _voucherSignerKeyHash) {
        voucherSignerKeyHash = _voucherSignerKeyHash;
    }

    function ownerOf(uint256 tokenId) public view returns (address) {
        if (tokenId == 0 || tokenId > totalSupply) revert NonexistentToken();
        for (uint256 curr = tokenId; curr >= 1; curr--) {
            address o = _ownerships[curr];
            if (o != address(0)) return o;
        }
        revert NonexistentToken();
    }

    function _mintConsecutive(address to, uint256 qty) internal returns (uint256 startId) {
        if (qty == 0) revert ZeroQuantity();
        startId = totalSupply + 1;
        _ownerships[startId] = to;
        balanceOf[to] += qty;
        totalSupply += qty;
        emit ConsecutiveTransfer(startId, startId + qty - 1, address(0), to);
    }

    function mintBatch(address to, uint256 qty) external returns (uint256 startId) {
        startId = _mintConsecutive(to, qty);
        emit BatchMinted(to, startId, qty);
    }

    function getVoucherDigest(address to, uint256 qty, uint256 nonce) public view returns (bytes32) {
        return keccak256(
            abi.encode(
                keccak256("XONE-5051-PQ-SVG-VOUCHER-V1"),
                block.chainid,
                address(this),
                to,
                qty,
                nonce
            )
        );
    }

    function mintWithPQVoucher(
        address to,
        uint256 qty,
        uint256 nonce,
        bytes calldata pubkey,
        bytes calldata sig
    ) external returns (uint256 startId) {
        if (usedVoucherNonces[nonce]) revert VoucherAlreadyUsed();
        if (pubkey.length != 1952 || sig.length != 3309) revert InvalidMLDSAVoucher();
        if (keccak256(pubkey) != voucherSignerKeyHash) revert InvalidMLDSAVoucher();

        bytes32 digest = getVoucherDigest(to, qty, nonce);
        (bool ok, bytes memory ret) = MLDSA65.staticcall(bytes.concat(pubkey, sig, digest));
        if (!ok || ret.length != 32 || abi.decode(ret, (uint256)) != 1) revert InvalidMLDSAVoucher();

        usedVoucherNonces[nonce] = true;
        startId = _mintConsecutive(to, qty);
        emit PQVoucherMinted(to, startId, qty, nonce);
    }

    function _toString(uint256 v) internal pure returns (string memory) {
        if (v == 0) return "0";
        uint256 tmp = v;
        uint256 digits;
        while (tmp != 0) {
            digits++;
            tmp /= 10;
        }
        bytes memory buf = new bytes(digits);
        while (v != 0) {
            digits -= 1;
            buf[digits] = bytes1(uint8(48 + (v % 10)));
            v /= 10;
        }
        return string(buf);
    }

    function tokenURI(uint256 tokenId) external view returns (string memory) {
        if (tokenId == 0 || tokenId > totalSupply) revert NonexistentToken();
        string memory idStr = _toString(tokenId);
        string memory svg = string.concat(
            '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 320 180">',
            '<rect width="320" height="180" rx="14" fill="#0b1020"/>',
            '<text x="24" y="64" fill="#38bdf8" font-family="monospace" font-size="20">xOne 5051 PQ Batch</text>',
            '<text x="24" y="112" fill="#f8fafc" font-family="monospace" font-size="28">#', idStr, '</text>',
            '<text x="24" y="150" fill="#94a3b8" font-family="monospace" font-size="13">ML-DSA-65 (0x0113) + On-Chain SVG</text>',
            '</svg>'
        );
        string memory svgB64 = Base64Mini.encode(bytes(svg));
        string memory json = string.concat(
            '{"name":"xOne 5051 PQ Batch #', idStr,
            '","description":"Consecutive batch-mint NFT with on-chain SVG and ML-DSA-65 voucher minting on xOne 5051.",',
            '"image":"data:image/svg+xml;base64,', svgB64, '"}'
        );
        return string.concat("data:application/json;base64,", Base64Mini.encode(bytes(json)));
    }
}
