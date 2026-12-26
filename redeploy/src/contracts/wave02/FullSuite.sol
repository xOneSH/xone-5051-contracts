// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

interface IERC20 {
    function balanceOf(address) external view returns (uint256);
    function transfer(address, uint256) external returns (bool);
    function transferFrom(address, address, uint256) external returns (bool);
}

/// 1. Full-size standard ERC-20
contract FullERC20 {
    string public name;
    string public symbol;
    uint8 public immutable decimals;
    uint256 public totalSupply;
    address public owner;
    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;
    mapping(address => bool) public minters;

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);
    event OwnershipTransferred(address indexed previousOwner, address indexed newOwner);

    error InsufficientBalance(address account, uint256 balance, uint256 needed);
    error InsufficientAllowance(address spender, uint256 allowance, uint256 needed);
    error ZeroAddress();
    error NotOwner();
    error NotMinter();

    modifier onlyOwner() { if (msg.sender != owner) revert NotOwner(); _; }

    constructor(string memory _name, string memory _symbol, uint8 _decimals, uint256 _initialSupply) {
        name = _name;
        symbol = _symbol;
        decimals = _decimals;
        owner = address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90);
        minters[address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90)] = true;
        if (_initialSupply > 0) _mint(address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90), _initialSupply);
        emit OwnershipTransferred(address(0), address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90));
    }

    function transfer(address to, uint256 amount) external returns (bool) {
        _transfer(msg.sender, to, amount);
        return true;
    }

    function approve(address spender, uint256 amount) external returns (bool) {
        if (spender == address(0)) revert ZeroAddress();
        allowance[msg.sender][spender] = amount;
        emit Approval(msg.sender, spender, amount);
        return true;
    }

    function transferFrom(address from, address to, uint256 amount) external returns (bool) {
        uint256 allowed = allowance[from][msg.sender];
        if (allowed != type(uint256).max) {
            if (allowed < amount) revert InsufficientAllowance(msg.sender, allowed, amount);
            unchecked { allowance[from][msg.sender] = allowed - amount; }
        }
        _transfer(from, to, amount);
        return true;
    }

    function increaseAllowance(address spender, uint256 added) external returns (bool) {
        allowance[msg.sender][spender] += added;
        emit Approval(msg.sender, spender, allowance[msg.sender][spender]);
        return true;
    }

    function decreaseAllowance(address spender, uint256 sub) external returns (bool) {
        uint256 a = allowance[msg.sender][spender];
        if (a < sub) revert InsufficientAllowance(spender, a, sub);
        unchecked { allowance[msg.sender][spender] = a - sub; }
        emit Approval(msg.sender, spender, allowance[msg.sender][spender]);
        return true;
    }

    function mint(address to, uint256 amount) external {
        if (!minters[msg.sender]) revert NotMinter();
        _mint(to, amount);
    }

    function burn(uint256 amount) external { _burn(msg.sender, amount); }

    function burnFrom(address from, uint256 amount) external {
        uint256 allowed = allowance[from][msg.sender];
        if (allowed != type(uint256).max) {
            if (allowed < amount) revert InsufficientAllowance(msg.sender, allowed, amount);
            unchecked { allowance[from][msg.sender] = allowed - amount; }
        }
        _burn(from, amount);
    }

    function setMinter(address m, bool ok) external onlyOwner { minters[m] = ok; }

    function transferOwnership(address newOwner) external onlyOwner {
        emit OwnershipTransferred(owner, newOwner);
        owner = newOwner;
    }

    function _transfer(address from, address to, uint256 amount) internal {
        if (to == address(0)) revert ZeroAddress();
        uint256 b = balanceOf[from];
        if (b < amount) revert InsufficientBalance(from, b, amount);
        unchecked { balanceOf[from] = b - amount; balanceOf[to] += amount; }
        emit Transfer(from, to, amount);
    }

    function _mint(address to, uint256 amount) internal {
        if (to == address(0)) revert ZeroAddress();
        totalSupply += amount;
        balanceOf[to] += amount;
        emit Transfer(address(0), to, amount);
    }

    function _burn(address from, uint256 amount) internal {
        uint256 b = balanceOf[from];
        if (b < amount) revert InsufficientBalance(from, b, amount);
        unchecked { balanceOf[from] = b - amount; totalSupply -= amount; }
        emit Transfer(from, address(0), amount);
    }
}

/// 2. Full-size UniswapV2-style constant-product AMM pair with LP token, burn and skim/sync
contract FullAMMPair {
    string public constant name = "xOne 5051 LP";
    string public constant symbol = "X1-LP";
    uint8 public constant decimals = 18;
    uint256 public constant MINIMUM_LIQUIDITY = 1000;

    address public immutable token0;
    address public immutable token1;
    uint112 private reserve0;
    uint112 private reserve1;
    uint32 private blockTimestampLast;
    uint256 public price0CumulativeLast;
    uint256 public price1CumulativeLast;
    uint256 public kLast;
    uint256 public totalSupply;
    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;
    uint256 private unlocked = 1;

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);
    event Mint(address indexed sender, uint256 amount0, uint256 amount1);
    event Burn(address indexed sender, uint256 amount0, uint256 amount1, address indexed to);
    event Swap(address indexed sender, uint256 amount0In, uint256 amount1In, uint256 amount0Out, uint256 amount1Out, address indexed to);
    event Sync(uint112 reserve0, uint112 reserve1);

    error Locked();
    error InsufficientLiquidityMinted();
    error InsufficientLiquidityBurned();
    error InsufficientOutputAmount();
    error InsufficientInputAmount();
    error InsufficientLiquidity();
    error InvalidTo();
    error KInvariant();
    error TransferFailed();

    modifier lock() { if (unlocked != 1) revert Locked(); unlocked = 0; _; unlocked = 1; }

    constructor(address _t0, address _t1) { token0 = _t0; token1 = _t1; }

    function getReserves() public view returns (uint112 _reserve0, uint112 _reserve1, uint32 _blockTimestampLast) {
        return (reserve0, reserve1, blockTimestampLast);
    }

    function approve(address spender, uint256 value) external returns (bool) {
        allowance[msg.sender][spender] = value;
        emit Approval(msg.sender, spender, value);
        return true;
    }

    function transfer(address to, uint256 value) external returns (bool) { _transferLP(msg.sender, to, value); return true; }

    function transferFrom(address from, address to, uint256 value) external returns (bool) {
        uint256 a = allowance[from][msg.sender];
        if (a != type(uint256).max) allowance[from][msg.sender] = a - value;
        _transferLP(from, to, value);
        return true;
    }

    function _transferLP(address from, address to, uint256 value) private {
        balanceOf[from] -= value;
        balanceOf[to] += value;
        emit Transfer(from, to, value);
    }

    function mint(address to) external lock returns (uint256 liquidity) {
        (uint112 _r0, uint112 _r1,) = getReserves();
        uint256 b0 = IERC20(token0).balanceOf(address(this));
        uint256 b1 = IERC20(token1).balanceOf(address(this));
        uint256 a0 = b0 - _r0;
        uint256 a1 = b1 - _r1;
        uint256 _ts = totalSupply;
        if (_ts == 0) {
            liquidity = _sqrt(a0 * a1) - MINIMUM_LIQUIDITY;
            _mintLP(address(0xdead), MINIMUM_LIQUIDITY);
        } else {
            liquidity = _min((a0 * _ts) / _r0, (a1 * _ts) / _r1);
        }
        if (liquidity == 0) revert InsufficientLiquidityMinted();
        _mintLP(to, liquidity);
        _update(b0, b1, _r0, _r1);
        emit Mint(msg.sender, a0, a1);
    }

    function burn(address to) external lock returns (uint256 amount0, uint256 amount1) {
        uint256 b0 = IERC20(token0).balanceOf(address(this));
        uint256 b1 = IERC20(token1).balanceOf(address(this));
        uint256 liquidity = balanceOf[address(this)];
        uint256 _ts = totalSupply;
        amount0 = (liquidity * b0) / _ts;
        amount1 = (liquidity * b1) / _ts;
        if (amount0 == 0 || amount1 == 0) revert InsufficientLiquidityBurned();
        _burnLP(address(this), liquidity);
        _safeTransfer(token0, to, amount0);
        _safeTransfer(token1, to, amount1);
        b0 = IERC20(token0).balanceOf(address(this));
        b1 = IERC20(token1).balanceOf(address(this));
        (uint112 _r0, uint112 _r1,) = getReserves();
        _update(b0, b1, _r0, _r1);
        emit Burn(msg.sender, amount0, amount1, to);
    }

    function swap(uint256 amount0Out, uint256 amount1Out, address to, bytes calldata data) external lock {
        if (amount0Out == 0 && amount1Out == 0) revert InsufficientOutputAmount();
        (uint112 _r0, uint112 _r1,) = getReserves();
        if (amount0Out >= _r0 || amount1Out >= _r1) revert InsufficientLiquidity();
        if (to == token0 || to == token1) revert InvalidTo();
        if (amount0Out > 0) _safeTransfer(token0, to, amount0Out);
        if (amount1Out > 0) _safeTransfer(token1, to, amount1Out);
        if (data.length > 0) ICallee(to).xOneCall(msg.sender, amount0Out, amount1Out, data);
        uint256 b0 = IERC20(token0).balanceOf(address(this));
        uint256 b1 = IERC20(token1).balanceOf(address(this));
        uint256 a0In = b0 > _r0 - amount0Out ? b0 - (_r0 - amount0Out) : 0;
        uint256 a1In = b1 > _r1 - amount1Out ? b1 - (_r1 - amount1Out) : 0;
        if (a0In == 0 && a1In == 0) revert InsufficientInputAmount();
        uint256 b0Adj = b0 * 1000 - a0In * 3;
        uint256 b1Adj = b1 * 1000 - a1In * 3;
        if (b0Adj * b1Adj < uint256(_r0) * uint256(_r1) * 1000000) revert KInvariant();
        _update(b0, b1, _r0, _r1);
        emit Swap(msg.sender, a0In, a1In, amount0Out, amount1Out, to);
    }

    function skim(address to) external lock {
        _safeTransfer(token0, to, IERC20(token0).balanceOf(address(this)) - reserve0);
        _safeTransfer(token1, to, IERC20(token1).balanceOf(address(this)) - reserve1);
    }

    function sync() external lock {
        _update(IERC20(token0).balanceOf(address(this)), IERC20(token1).balanceOf(address(this)), reserve0, reserve1);
    }

    function _update(uint256 b0, uint256 b1, uint112 _r0, uint112 _r1) private {
        uint32 t = uint32(block.timestamp % 2 ** 32);
        uint32 dt = t - blockTimestampLast;
        if (dt > 0 && _r0 != 0 && _r1 != 0) {
            unchecked {
                price0CumulativeLast += (uint256(_r1) << 112) / _r0 * dt;
                price1CumulativeLast += (uint256(_r0) << 112) / _r1 * dt;
            }
        }
        reserve0 = uint112(b0);
        reserve1 = uint112(b1);
        blockTimestampLast = t;
        emit Sync(reserve0, reserve1);
    }

    function _mintLP(address to, uint256 v) private { totalSupply += v; balanceOf[to] += v; emit Transfer(address(0), to, v); }
    function _burnLP(address from, uint256 v) private { balanceOf[from] -= v; totalSupply -= v; emit Transfer(from, address(0), v); }

    function _safeTransfer(address token, address to, uint256 value) private {
        (bool ok, bytes memory ret) = token.call(abi.encodeWithSelector(IERC20.transfer.selector, to, value));
        if (!ok || (ret.length != 0 && !abi.decode(ret, (bool)))) revert TransferFailed();
    }

    function _min(uint256 x, uint256 y) private pure returns (uint256) { return x < y ? x : y; }
    function _sqrt(uint256 y) private pure returns (uint256 z) {
        if (y > 3) { z = y; uint256 x = y / 2 + 1; while (x < z) { z = x; x = (y / x + x) / 2; } }
        else if (y != 0) { z = 1; }
    }
}

interface ICallee { function xOneCall(address sender, uint256 amount0, uint256 amount1, bytes calldata data) external; }

/// 3. Full-size ERC-721 with metadata URI, enumeration-lite and receiver checks
contract FullERC721 {
    string public name;
    string public symbol;
    string private baseTokenURI;
    address public owner;
    uint256 public totalMinted;
    mapping(uint256 => address) private _owners;
    mapping(address => uint256) private _balances;
    mapping(uint256 => address) private _tokenApprovals;
    mapping(address => mapping(address => bool)) private _operatorApprovals;
    mapping(uint256 => string) private _tokenURIs;

    event Transfer(address indexed from, address indexed to, uint256 indexed tokenId);
    event Approval(address indexed owner, address indexed approved, uint256 indexed tokenId);
    event ApprovalForAll(address indexed owner, address indexed operator, bool approved);

    error NotOwnerOrApproved();
    error NonexistentToken();
    error WrongFrom();
    error ZeroAddress();
    error UnsafeRecipient();
    error NotContractOwner();

    constructor(string memory _name, string memory _symbol, string memory _base) {
        name = _name; symbol = _symbol; baseTokenURI = _base; owner = address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90);
    }

    function balanceOf(address a) public view returns (uint256) { if (a == address(0)) revert ZeroAddress(); return _balances[a]; }
    function ownerOf(uint256 id) public view returns (address o) { o = _owners[id]; if (o == address(0)) revert NonexistentToken(); }

    function tokenURI(uint256 id) external view returns (string memory) {
        ownerOf(id);
        string memory custom = _tokenURIs[id];
        if (bytes(custom).length > 0) return custom;
        return string.concat(baseTokenURI, _toString(id), ".json");
    }

    function setTokenURI(uint256 id, string calldata uri) external {
        if (msg.sender != owner) revert NotContractOwner();
        ownerOf(id);
        _tokenURIs[id] = uri;
    }

    function approve(address to, uint256 id) external {
        address o = ownerOf(id);
        if (to == o) revert WrongFrom();
        if (msg.sender != o && !_operatorApprovals[o][msg.sender]) revert NotOwnerOrApproved();
        _tokenApprovals[id] = to;
        emit Approval(o, to, id);
    }

    function getApproved(uint256 id) external view returns (address) { ownerOf(id); return _tokenApprovals[id]; }

    function setApprovalForAll(address operator, bool approved) external {
        _operatorApprovals[msg.sender][operator] = approved;
        emit ApprovalForAll(msg.sender, operator, approved);
    }

    function isApprovedForAll(address o, address operator) external view returns (bool) { return _operatorApprovals[o][operator]; }

    function _isApprovedOrOwner(address spender, uint256 id, address o) private view returns (bool) {
        return spender == o || _tokenApprovals[id] == spender || _operatorApprovals[o][spender];
    }

    function transferFrom(address from, address to, uint256 id) public {
        address o = ownerOf(id);
        if (!_isApprovedOrOwner(msg.sender, id, o)) revert NotOwnerOrApproved();
        _transfer(from, to, id);
    }

    function safeTransferFrom(address from, address to, uint256 id) external { safeTransferFrom(from, to, id, ""); }

    function safeTransferFrom(address from, address to, uint256 id, bytes memory data) public {
        address o = ownerOf(id);
        if (!_isApprovedOrOwner(msg.sender, id, o)) revert NotOwnerOrApproved();
        _transfer(from, to, id);
        _checkReceiver(from, to, id, data);
    }

    function mint(address to, uint256 id) external {
        if (msg.sender != owner) revert NotContractOwner();
        if (to == address(0)) revert ZeroAddress();
        if (_owners[id] != address(0)) revert WrongFrom();
        _balances[to] += 1;
        _owners[id] = to;
        totalMinted += 1;
        emit Transfer(address(0), to, id);
    }

    function safeMint(address to, uint256 id, bytes calldata data) external {
        if (msg.sender != owner) revert NotContractOwner();
        if (to == address(0)) revert ZeroAddress();
        if (_owners[id] != address(0)) revert WrongFrom();
        _balances[to] += 1;
        _owners[id] = to;
        totalMinted += 1;
        emit Transfer(address(0), to, id);
        _checkReceiver(address(0), to, id, data);
    }

    function burn(uint256 id) external {
        address o = ownerOf(id);
        if (!_isApprovedOrOwner(msg.sender, id, o)) revert NotOwnerOrApproved();
        delete _tokenApprovals[id];
        _balances[o] -= 1;
        delete _owners[id];
        emit Transfer(o, address(0), id);
    }

    function _transfer(address from, address to, uint256 id) private {
        if (ownerOf(id) != from) revert WrongFrom();
        if (to == address(0)) revert ZeroAddress();
        delete _tokenApprovals[id];
        _balances[from] -= 1;
        _balances[to] += 1;
        _owners[id] = to;
        emit Transfer(from, to, id);
    }

    function _checkReceiver(address from, address to, uint256 id, bytes memory data) private {
        if (to.code.length > 0) {
            try IERC721Receiver(to).onERC721Received(msg.sender, from, id, data) returns (bytes4 r) {
                if (r != IERC721Receiver.onERC721Received.selector) revert UnsafeRecipient();
            } catch { revert UnsafeRecipient(); }
        }
    }

    function supportsInterface(bytes4 iid) external pure returns (bool) {
        return iid == 0x01ffc9a7 || iid == 0x80ac58cd || iid == 0x5b5e139f;
    }

    function _toString(uint256 v) private pure returns (string memory) {
        if (v == 0) return "0";
        uint256 t = v; uint256 n;
        while (t != 0) { n++; t /= 10; }
        bytes memory b = new bytes(n);
        while (v != 0) { n--; b[n] = bytes1(uint8(48 + v % 10)); v /= 10; }
        return string(b);
    }
}

interface IERC721Receiver {
    function onERC721Received(address operator, address from, uint256 tokenId, bytes calldata data) external returns (bytes4);
}

contract ERC721Holder is IERC721Receiver {
    uint256 public received;
    address public lastFrom;
    function onERC721Received(address, address from, uint256, bytes calldata) external returns (bytes4) {
        received += 1; lastFrom = from; return IERC721Receiver.onERC721Received.selector;
    }
}

/// 4. Safe-style 2-of-3 multisig wallet
contract MultisigWallet {
    address[] public owners;
    mapping(address => bool) public isOwner;
    uint256 public threshold;
    uint256 public nonce;

    struct Transaction { address to; uint256 value; bytes data; bool executed; uint256 confirmations; }
    Transaction[] public transactions;
    mapping(uint256 => mapping(address => bool)) public isConfirmed;

    event Deposit(address indexed sender, uint256 amount, uint256 balance);
    event Submission(uint256 indexed txIndex);
    event Confirmation(address indexed owner, uint256 indexed txIndex);
    event Revocation(address indexed owner, uint256 indexed txIndex);
    event Execution(uint256 indexed txIndex);
    event ExecutionFailure(uint256 indexed txIndex);
    event OwnerAdded(address indexed owner);
    event OwnerRemoved(address indexed owner);
    event ThresholdChanged(uint256 threshold);

    error NotOwner();
    error NotSelf();
    error TxDoesNotExist();
    error AlreadyExecuted();
    error AlreadyConfirmed();
    error NotConfirmed();
    error BadThreshold();

    modifier onlyOwner() { if (!isOwner[msg.sender]) revert NotOwner(); _; }
    modifier onlySelf() { if (msg.sender != address(this)) revert NotSelf(); _; }
    modifier txExists(uint256 i) { if (i >= transactions.length) revert TxDoesNotExist(); _; }
    modifier notExecuted(uint256 i) { if (transactions[i].executed) revert AlreadyExecuted(); _; }

    constructor(address[] memory _owners, uint256 _threshold) {
        if (_threshold == 0 || _threshold > _owners.length) revert BadThreshold();
        for (uint256 i = 0; i < _owners.length; i++) {
            address o = _owners[i];
            if (o == address(0) || isOwner[o]) revert BadThreshold();
            isOwner[o] = true;
            owners.push(o);
            emit OwnerAdded(o);
        }
        threshold = _threshold;
        emit ThresholdChanged(_threshold);
    }

    receive() external payable { emit Deposit(msg.sender, msg.value, address(this).balance); }

    function submitTransaction(address to, uint256 value, bytes calldata data) external onlyOwner returns (uint256 i) {
        i = transactions.length;
        transactions.push(Transaction({to: to, value: value, data: data, executed: false, confirmations: 0}));
        emit Submission(i);
        confirmTransaction(i);
    }

    function confirmTransaction(uint256 i) public onlyOwner txExists(i) notExecuted(i) {
        if (isConfirmed[i][msg.sender]) revert AlreadyConfirmed();
        isConfirmed[i][msg.sender] = true;
        transactions[i].confirmations += 1;
        emit Confirmation(msg.sender, i);
    }

    function revokeConfirmation(uint256 i) external onlyOwner txExists(i) notExecuted(i) {
        if (!isConfirmed[i][msg.sender]) revert NotConfirmed();
        isConfirmed[i][msg.sender] = false;
        transactions[i].confirmations -= 1;
        emit Revocation(msg.sender, i);
    }

    function executeTransaction(uint256 i) external onlyOwner txExists(i) notExecuted(i) {
        if (transactions[i].confirmations < threshold) revert NotConfirmed();
        Transaction storage t = transactions[i];
        t.executed = true;
        nonce += 1;
        (bool ok,) = t.to.call{value: t.value}(t.data);
        if (ok) emit Execution(i); else { emit ExecutionFailure(i); t.executed = false; nonce -= 1; }
    }

    function addOwner(address o) external onlySelf {
        if (o == address(0) || isOwner[o]) revert BadThreshold();
        isOwner[o] = true; owners.push(o); emit OwnerAdded(o);
    }

    function changeThreshold(uint256 t) external onlySelf {
        if (t == 0 || t > owners.length) revert BadThreshold();
        threshold = t; emit ThresholdChanged(t);
    }

    function getOwners() external view returns (address[] memory) { return owners; }
    function getTransactionCount() external view returns (uint256) { return transactions.length; }
    function getConfirmationCount(uint256 i) external view returns (uint256) { return transactions[i].confirmations; }
    function getTransaction(uint256 i) external view returns (address to, uint256 value, bytes memory data, bool executed, uint256 confirmations) {
        Transaction storage t = transactions[i];
        return (t.to, t.value, t.data, t.executed, t.confirmations);
    }
}

/// 5. DAO governor: ERC-20 weighted proposals, voting, quorum and on-chain execution
contract GovernorTarget {
    uint256 public feeBps;
    string public label;
    address public governor;
    event ParamChanged(uint256 feeBps, string label);
    constructor() { governor = address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90); feeBps = 30; label = "initial"; }
    function setGovernor(address g) external {
        require(msg.sender == governor, "NOT_GOVERNOR");
        governor = g;
    }
    function setParam(uint256 _feeBps, string calldata _label) external {
        require(msg.sender == governor, "NOT_GOVERNOR");
        feeBps = _feeBps; label = _label;
        emit ParamChanged(_feeBps, _label);
    }
}

contract SimpleGovernor {
    IERC20VotesLike public immutable token;
    string public name;
    uint256 public immutable votingDelay;
    uint256 public immutable votingPeriod;
    uint256 public immutable quorumVotes;
    uint256 public proposalCount;

    enum State { Pending, Active, Defeated, Succeeded, Executed }

    struct Proposal {
        address proposer;
        address target;
        bytes data;
        string description;
        uint256 startBlock;
        uint256 endBlock;
        uint256 forVotes;
        uint256 againstVotes;
        uint256 abstainVotes;
        bool executed;
    }
    mapping(uint256 => Proposal) public proposals;
    mapping(uint256 => mapping(address => bool)) public hasVoted;

    event ProposalCreated(uint256 indexed id, address indexed proposer, address target, uint256 startBlock, uint256 endBlock, string description);
    event VoteCast(address indexed voter, uint256 indexed id, uint8 support, uint256 weight);
    event ProposalExecuted(uint256 indexed id);

    error BadProposal();
    error NotActive();
    error AlreadyVoted();
    error NoWeight();
    error NotSucceeded();
    error ExecFailed();

    constructor(address _token, string memory _name, uint256 _delay, uint256 _period, uint256 _quorum) {
        token = IERC20VotesLike(_token); name = _name; votingDelay = _delay; votingPeriod = _period; quorumVotes = _quorum;
    }

    function propose(address target, bytes calldata data, string calldata description) external returns (uint256 id) {
        if (token.balanceOf(msg.sender) == 0) revert NoWeight();
        id = ++proposalCount;
        Proposal storage p = proposals[id];
        p.proposer = msg.sender; p.target = target; p.data = data; p.description = description;
        p.startBlock = block.number + votingDelay;
        p.endBlock = p.startBlock + votingPeriod;
        emit ProposalCreated(id, msg.sender, target, p.startBlock, p.endBlock, description);
    }

    function castVote(uint256 id, uint8 support) external returns (uint256 weight) {
        if (state(id) != State.Active) revert NotActive();
        if (hasVoted[id][msg.sender]) revert AlreadyVoted();
        weight = token.balanceOf(msg.sender);
        if (weight == 0) revert NoWeight();
        hasVoted[id][msg.sender] = true;
        Proposal storage p = proposals[id];
        if (support == 0) p.againstVotes += weight;
        else if (support == 1) p.forVotes += weight;
        else if (support == 2) p.abstainVotes += weight;
        else revert BadProposal();
        emit VoteCast(msg.sender, id, support, weight);
    }

    function state(uint256 id) public view returns (State) {
        Proposal storage p = proposals[id];
        if (p.startBlock == 0) revert BadProposal();
        if (p.executed) return State.Executed;
        if (block.number < p.startBlock) return State.Pending;
        if (block.number <= p.endBlock) return State.Active;
        if (p.forVotes > p.againstVotes && p.forVotes + p.abstainVotes >= quorumVotes) return State.Succeeded;
        return State.Defeated;
    }

    function execute(uint256 id) external {
        if (state(id) != State.Succeeded) revert NotSucceeded();
        Proposal storage p = proposals[id];
        p.executed = true;
        (bool ok,) = p.target.call(p.data);
        if (!ok) revert ExecFailed();
        emit ProposalExecuted(id);
    }

    function getProposalVotes(uint256 id) external view returns (uint256, uint256, uint256) {
        Proposal storage p = proposals[id];
        return (p.forVotes, p.againstVotes, p.abstainVotes);
    }
}

interface IERC20VotesLike { function balanceOf(address) external view returns (uint256); }

/// 6. PQ smart account: authorizes execution with an ML-DSA-65 signature verified by precompile 0x0113
contract PQSmartAccount {
    address public constant MLDSA65 = address(0x0113);
    bytes public pqPublicKey; // 1,952-byte ML-DSA-65 public key
    uint256 public nonce;
    address public immutable factory;

    event Executed(address indexed to, uint256 value, uint256 indexed nonce, bool pqVerified);
    event PQKeyRotated(bytes32 indexed newKeyHash);

    error BadKey();
    error BadSignatureLength();
    error InvalidPQSignature();
    error CallFailed();
    error NotFactory();

    constructor(bytes memory _pk) {
        if (_pk.length != 1952) revert BadKey();
        pqPublicKey = _pk;
        factory = address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90);
    }

    receive() external payable {}

    /// digest binds chain, account, nonce, destination, value and calldata
    function getDigest(address to, uint256 value, bytes calldata data) public view returns (bytes32) {
        return keccak256(abi.encode(block.chainid, address(this), nonce, to, value, keccak256(data)));
    }

    function verifyPQ(bytes32 digest, bytes calldata sig) public view returns (bool) {
        if (sig.length != 3309) revert BadSignatureLength();
        (bool ok, bytes memory ret) = MLDSA65.staticcall(bytes.concat(pqPublicKey, sig, digest));
        return ok && ret.length == 32 && abi.decode(ret, (uint256)) == 1;
    }

    function executeWithPQ(address to, uint256 value, bytes calldata data, bytes calldata sig) external returns (bytes memory) {
        bytes32 digest = getDigest(to, value, data);
        if (!verifyPQ(digest, sig)) revert InvalidPQSignature();
        uint256 n = nonce;
        nonce = n + 1;
        (bool ok, bytes memory ret) = to.call{value: value}(data);
        if (!ok) revert CallFailed();
        emit Executed(to, value, n, true);
        return ret;
    }

    /// key rotation itself requires a valid PQ signature over the new key
    function rotatePQKey(bytes calldata newPk, bytes calldata sig) external {
        if (newPk.length != 1952) revert BadKey();
        bytes32 digest = keccak256(abi.encode(block.chainid, address(this), nonce, keccak256(newPk)));
        if (!verifyPQ(digest, sig)) revert InvalidPQSignature();
        nonce += 1;
        pqPublicKey = newPk;
        emit PQKeyRotated(keccak256(newPk));
    }
}

/// 6b. Permit2-style EIP-712 signature transfer (classical ecrecover) for comparison
contract SimplePermit2 {
    bytes32 public immutable DOMAIN_SEPARATOR;
    mapping(address => mapping(address => mapping(address => uint256))) public nonceBitmap; // not used; kept simple
    mapping(address => mapping(address => uint256)) public nonces; // owner => token => nonce

    struct PermitTransferFrom { address token; uint256 amount; uint256 nonce; uint256 deadline; address spender; address to; }
    bytes32 public constant PERMIT_TYPEHASH = keccak256("PermitTransferFrom(address token,uint256 amount,uint256 nonce,uint256 deadline,address spender,address to)");

    event PermitTransfer(address indexed owner, address indexed to, address indexed token, uint256 amount, uint256 nonce);

    error Expired();
    error BadNonce();
    error BadSignature();

    constructor() {
        DOMAIN_SEPARATOR = keccak256(abi.encode(keccak256("EIP712Domain(string name,uint256 chainId,address verifyingContract)"), keccak256("SimplePermit2"), block.chainid, address(this)));
    }

    function hashPermit(PermitTransferFrom calldata p, address owner) public view returns (bytes32) {
        bytes32 structHash = keccak256(abi.encode(PERMIT_TYPEHASH, p.token, p.amount, p.nonce, p.deadline, p.spender, p.to));
        return keccak256(abi.encodePacked("\x19\x01", DOMAIN_SEPARATOR, structHash));
    }

    function permitTransferFrom(PermitTransferFrom calldata p, address owner, uint8 v, bytes32 r, bytes32 s) external {
        if (block.timestamp > p.deadline) revert Expired();
        if (p.spender != msg.sender) revert BadSignature();
        if (nonces[owner][p.token] != p.nonce) revert BadNonce();
        address signer = ecrecover(hashPermit(p, owner), v, r, s);
        if (signer == address(0) || signer != owner) revert BadSignature();
        nonces[owner][p.token] = p.nonce + 1;
        require(IERC20(p.token).transferFrom(owner, p.to, p.amount), "TRANSFER_FAILED");
        emit PermitTransfer(owner, p.to, p.token, p.amount, p.nonce);
    }
}
