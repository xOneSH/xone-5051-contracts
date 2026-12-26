// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

// ============================ 1. CREATE2 factory ============================
contract DeterministicVault {
    address public immutable factory;
    address public owner;
    uint256 public value;
    bytes32 public saltUsed;
    event VaultInitialized(address indexed owner, uint256 value, bytes32 salt);
    constructor(address _owner, uint256 _value, bytes32 _salt) {
        factory = address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90);
        owner = _owner;
        value = _value;
        saltUsed = _salt;
        emit VaultInitialized(_owner, _value, _salt);
    }
    function setValue(uint256 v) external { require(msg.sender == owner, "not owner"); value = v; }
}

contract DeterministicFactory {
    event Deployed(address indexed deployed, bytes32 indexed salt, bytes32 initCodeHash);
    error Create2Failed();
    function computeAddress(bytes32 salt, bytes32 initCodeHash) public view returns (address) {
        return address(uint160(uint256(keccak256(abi.encodePacked(bytes1(0xff), address(this), salt, initCodeHash)))));
    }
    function deploy(bytes32 salt, bytes memory initCode) external returns (address deployed) {
        bytes32 h = keccak256(initCode);
        assembly { deployed := create2(0, add(initCode, 0x20), mload(initCode), salt) }
        if (deployed == address(0)) revert Create2Failed();
        emit Deployed(deployed, salt, h);
    }
}

// ============================ 2. Timelock ============================
contract TimelockTarget {
    uint256 public feeBps = 30;
    address public immutable timelock;
    event FeeChanged(uint256 oldFee, uint256 newFee);
    constructor(address _timelock) { timelock = _timelock; }
    function setFeeBps(uint256 f) external { require(msg.sender == timelock, "only timelock"); emit FeeChanged(feeBps, f); feeBps = f; }
}

contract SimpleTimelock {
    uint256 public constant DONE = 1;
    address public immutable admin;
    uint256 public minDelay;
    mapping(bytes32 => uint256) public timestamps;
    event CallScheduled(bytes32 indexed id, uint256 indexed index, address target, uint256 value, bytes data, bytes32 predecessor, uint256 delay);
    event CallExecuted(bytes32 indexed id, uint256 indexed index, address target, uint256 value, bytes data);
    event MinDelayChange(uint256 oldDuration, uint256 newDuration);
    error NotAdmin();
    error AlreadyScheduled(bytes32 id);
    error InsufficientDelay(uint256 delay, uint256 minDelay);
    error NotReady(bytes32 id);
    error CallFailed();
    constructor(uint256 _minDelay, address _admin) { minDelay = _minDelay; admin = _admin; }
    receive() external payable {}
    function hashOperation(address target, uint256 value, bytes calldata data, bytes32 predecessor, bytes32 salt) public pure returns (bytes32) {
        return keccak256(abi.encode(target, value, data, predecessor, salt));
    }
    function isOperation(bytes32 id) public view returns (bool) { return timestamps[id] > 0; }
    function isOperationPending(bytes32 id) public view returns (bool) { return timestamps[id] > DONE; }
    function isOperationReady(bytes32 id) public view returns (bool) { uint256 t = timestamps[id]; return t > DONE && t <= block.timestamp; }
    function isOperationDone(bytes32 id) public view returns (bool) { return timestamps[id] == DONE; }
    function getTimestamp(bytes32 id) external view returns (uint256) { return timestamps[id]; }
    function schedule(address target, uint256 value, bytes calldata data, bytes32 predecessor, bytes32 salt, uint256 delay) external {
        if (msg.sender != admin) revert NotAdmin();
        bytes32 id = hashOperation(target, value, data, predecessor, salt);
        if (isOperation(id)) revert AlreadyScheduled(id);
        if (delay < minDelay) revert InsufficientDelay(delay, minDelay);
        timestamps[id] = block.timestamp + delay;
        emit CallScheduled(id, 0, target, value, data, predecessor, delay);
    }
    function execute(address target, uint256 value, bytes calldata data, bytes32 predecessor, bytes32 salt) external payable {
        bytes32 id = hashOperation(target, value, data, predecessor, salt);
        if (!isOperationReady(id)) revert NotReady(id);
        timestamps[id] = DONE;
        (bool ok,) = target.call{value: value}(data);
        if (!ok) revert CallFailed();
        emit CallExecuted(id, 0, target, value, data);
    }
    function updateDelay(uint256 newDelay) external {
        require(msg.sender == address(this), "only self");
        emit MinDelayChange(minDelay, newDelay);
        minDelay = newDelay;
    }
}

// ============================ 3. WXDC (WETH9) ============================
contract FullWXDC {
    string public name = "Wrapped XDC";
    string public symbol = "WXDC";
    uint8 public decimals = 18;
    event Approval(address indexed src, address indexed guy, uint256 wad);
    event Transfer(address indexed src, address indexed dst, uint256 wad);
    event Deposit(address indexed dst, uint256 wad);
    event Withdrawal(address indexed src, uint256 wad);
    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;
    receive() external payable { deposit(); }
    function deposit() public payable { balanceOf[msg.sender] += msg.value; emit Deposit(msg.sender, msg.value); }
    function withdraw(uint256 wad) public {
        require(balanceOf[msg.sender] >= wad, "insufficient");
        balanceOf[msg.sender] -= wad;
        (bool ok,) = msg.sender.call{value: wad}("");
        require(ok, "send failed");
        emit Withdrawal(msg.sender, wad);
    }
    function totalSupply() public view returns (uint256) { return address(this).balance; }
    function approve(address guy, uint256 wad) public returns (bool) {
        allowance[msg.sender][guy] = wad;
        emit Approval(msg.sender, guy, wad);
        return true;
    }
    function transfer(address dst, uint256 wad) public returns (bool) { return transferFrom(msg.sender, dst, wad); }
    function transferFrom(address src, address dst, uint256 wad) public returns (bool) {
        require(balanceOf[src] >= wad, "insufficient");
        if (src != msg.sender && allowance[src][msg.sender] != type(uint256).max) {
            require(allowance[src][msg.sender] >= wad, "allowance");
            allowance[src][msg.sender] -= wad;
        }
        balanceOf[src] -= wad;
        balanceOf[dst] += wad;
        emit Transfer(src, dst, wad);
        return true;
    }
}

// ============================ 4. ERC-1155 ============================
interface IERC1155Receiver {
    function onERC1155Received(address operator, address from, uint256 id, uint256 value, bytes calldata data) external returns (bytes4);
    function onERC1155BatchReceived(address operator, address from, uint256[] calldata ids, uint256[] calldata values, bytes calldata data) external returns (bytes4);
}

contract FullERC1155 {
    string private _uri;
    string public name;
    mapping(uint256 => mapping(address => uint256)) private _balances;
    mapping(address => mapping(address => bool)) private _operatorApprovals;
    address public owner;
    event TransferSingle(address indexed operator, address indexed from, address indexed to, uint256 id, uint256 value);
    event TransferBatch(address indexed operator, address indexed from, address indexed to, uint256[] ids, uint256[] values);
    event ApprovalForAll(address indexed account, address indexed operator, bool approved);
    event URI(string value, uint256 indexed id);
    constructor(string memory uri_, string memory name_) { _uri = uri_; name = name_; owner = address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90); }
    function uri(uint256) public view returns (string memory) { return _uri; }
    function setURI(string memory u) external { require(msg.sender == owner, "not owner"); _uri = u; emit URI(u, 0); }
    function balanceOf(address account, uint256 id) public view returns (uint256) { require(account != address(0), "zero"); return _balances[id][account]; }
    function balanceOfBatch(address[] memory accounts, uint256[] memory ids) public view returns (uint256[] memory batchBalances) {
        require(accounts.length == ids.length, "length mismatch");
        batchBalances = new uint256[](accounts.length);
        for (uint256 i = 0; i < accounts.length; ++i) batchBalances[i] = balanceOf(accounts[i], ids[i]);
    }
    function setApprovalForAll(address operator, bool approved) public { _operatorApprovals[msg.sender][operator] = approved; emit ApprovalForAll(msg.sender, operator, approved); }
    function isApprovedForAll(address account, address operator) public view returns (bool) { return _operatorApprovals[account][operator]; }
    function supportsInterface(bytes4 id) public pure returns (bool) { return id == 0x01ffc9a7 || id == 0xd9b67a26 || id == 0x0e89341c; }
    function mintBatch(address to, uint256[] memory ids, uint256[] memory amounts, bytes memory data) public {
        require(msg.sender == owner, "not owner");
        require(to != address(0), "mint to zero");
        require(ids.length == amounts.length, "length mismatch");
        for (uint256 i = 0; i < ids.length; ++i) _balances[ids[i]][to] += amounts[i];
        emit TransferBatch(msg.sender, address(0), to, ids, amounts);
        _doBatchReceiver(msg.sender, address(0), to, ids, amounts, data);
    }
    function safeTransferFrom(address from, address to, uint256 id, uint256 amount, bytes memory data) public {
        require(from == msg.sender || isApprovedForAll(from, msg.sender), "caller not owner nor approved");
        require(to != address(0), "transfer to zero");
        uint256 fromBalance = _balances[id][from];
        require(fromBalance >= amount, "insufficient balance");
        unchecked { _balances[id][from] = fromBalance - amount; }
        _balances[id][to] += amount;
        emit TransferSingle(msg.sender, from, to, id, amount);
        if (to.code.length > 0) {
            try IERC1155Receiver(to).onERC1155Received(msg.sender, from, id, amount, data) returns (bytes4 r) {
                require(r == 0xf23a6e61, "rejected");
            } catch { revert("non receiver"); }
        }
    }
    function safeBatchTransferFrom(address from, address to, uint256[] memory ids, uint256[] memory amounts, bytes memory data) public {
        require(from == msg.sender || isApprovedForAll(from, msg.sender), "caller not owner nor approved");
        require(ids.length == amounts.length, "length mismatch");
        require(to != address(0), "transfer to zero");
        for (uint256 i = 0; i < ids.length; ++i) {
            uint256 id = ids[i]; uint256 amount = amounts[i];
            uint256 fromBalance = _balances[id][from];
            require(fromBalance >= amount, "insufficient balance");
            unchecked { _balances[id][from] = fromBalance - amount; }
            _balances[id][to] += amount;
        }
        emit TransferBatch(msg.sender, from, to, ids, amounts);
        _doBatchReceiver(msg.sender, from, to, ids, amounts, data);
    }
    function burn(address from, uint256 id, uint256 amount) public {
        require(from == msg.sender || isApprovedForAll(from, msg.sender), "caller not owner nor approved");
        require(_balances[id][from] >= amount, "burn exceeds balance");
        _balances[id][from] -= amount;
        emit TransferSingle(msg.sender, from, address(0), id, amount);
    }
    function _doBatchReceiver(address operator, address from, address to, uint256[] memory ids, uint256[] memory amounts, bytes memory data) private {
        if (to.code.length > 0) {
            try IERC1155Receiver(to).onERC1155BatchReceived(operator, from, ids, amounts, data) returns (bytes4 r) {
                require(r == 0xbc197c81, "rejected");
            } catch { revert("non receiver"); }
        }
    }
}

contract ERC1155Holder {
    uint256 public singleReceived;
    uint256 public batchReceived;
    address public lastOperator;
    event HolderReceived(bool indexed batch, address operator, address from, uint256 count);
    function onERC1155Received(address operator, address from, uint256, uint256, bytes calldata) external returns (bytes4) {
        singleReceived++; lastOperator = operator; emit HolderReceived(false, operator, from, 1);
        return 0xf23a6e61;
    }
    function onERC1155BatchReceived(address operator, address from, uint256[] calldata ids, uint256[] calldata, bytes calldata) external returns (bytes4) {
        batchReceived++; lastOperator = operator; emit HolderReceived(true, operator, from, ids.length);
        return 0xbc197c81;
    }
    function supportsInterface(bytes4 id) external pure returns (bool) { return id == 0x01ffc9a7 || id == 0x4e2312e0; }
}

// ============================ 5. Multicall3 ============================
contract FullMulticall3 {
    struct Call { address target; bytes callData; }
    struct Call3 { address target; bool allowFailure; bytes callData; }
    struct Call3Value { address target; bool allowFailure; uint256 value; bytes callData; }
    struct Result { bool success; bytes returnData; }

    function aggregate(Call[] calldata calls) public payable returns (uint256 blockNumber, bytes[] memory returnData) {
        blockNumber = block.number; returnData = new bytes[](calls.length);
        for (uint256 i = 0; i < calls.length; i++) {
            (bool success, bytes memory ret) = calls[i].target.call(calls[i].callData);
            require(success, "Multicall3: call failed"); returnData[i] = ret;
        }
    }
    function aggregate3(Call3[] calldata calls) public payable returns (Result[] memory returnData) {
        uint256 length = calls.length; returnData = new Result[](length);
        for (uint256 i = 0; i < length; i++) {
            (bool success, bytes memory ret) = calls[i].target.call(calls[i].callData);
            require(calls[i].allowFailure || success, "Multicall3: call failed");
            returnData[i] = Result(success, ret);
        }
    }
    function aggregate3Value(Call3Value[] calldata calls) public payable returns (Result[] memory returnData) {
        uint256 valAccumulator;
        uint256 length = calls.length; returnData = new Result[](length);
        for (uint256 i = 0; i < length; i++) {
            Call3Value calldata calli = calls[i];
            uint256 val = calli.value;
            (bool success, bytes memory ret) = calli.target.call{value: val}(calli.callData);
            require(calli.allowFailure || success, "Multicall3: call failed");
            returnData[i] = Result(success, ret);
            valAccumulator += val;
        }
        require(msg.value == valAccumulator, "Multicall3: value mismatch");
    }
    function tryAggregate(bool requireSuccess, Call[] calldata calls) public payable returns (Result[] memory returnData) {
        uint256 length = calls.length; returnData = new Result[](length);
        for (uint256 i = 0; i < length; i++) {
            (bool success, bytes memory ret) = calls[i].target.call(calls[i].callData);
            if (requireSuccess) require(success, "Multicall3: call failed");
            returnData[i] = Result(success, ret);
        }
    }
    function blockAndAggregate(Call[] calldata calls) public payable returns (uint256 blockNumber, bytes32 blockHash, Result[] memory returnData) {
        (blockNumber, blockHash, returnData) = (block.number, blockhash(block.number), tryAggregate(true, calls));
    }
    function getBlockHash(uint256 blockNumber) public view returns (bytes32 blockHash) { blockHash = blockhash(blockNumber); }
    function getBlockNumber() public view returns (uint256 blockNumber) { blockNumber = block.number; }
    function getCurrentBlockCoinbase() public view returns (address coinbase) { coinbase = block.coinbase; }
    function getCurrentBlockDifficulty() public view returns (uint256 difficulty) { difficulty = block.prevrandao; }
    function getCurrentBlockGasLimit() public view returns (uint256 gaslimit) { gaslimit = block.gaslimit; }
    function getCurrentBlockTimestamp() public view returns (uint256 timestamp) { timestamp = block.timestamp; }
    function getEthBalance(address addr) public view returns (uint256 balance) { balance = addr.balance; }
    function getLastBlockHash() public view returns (bytes32 blockHash) { blockHash = blockhash(block.number - 1); }
    function getBasefee() public view returns (uint256 basefee) { basefee = block.basefee; }
    function getChainId() public view returns (uint256 chainid) { chainid = block.chainid; }
}

// ============================ 6. ERC-1967 / UUPS ============================
abstract contract UUPSUpgradeable {
    bytes32 internal constant IMPLEMENTATION_SLOT = 0x360894a13ba1a3210667c828492db98dca3e2076cc3735a920a3ca505d382bbc;
    address private immutable __self = address(this);
    event Upgraded(address indexed implementation);
    error Unauthorized();
    error OnlyProxy();
    error InvalidImplementation();
    function _authorizeUpgrade(address newImplementation) internal virtual;
    function upgradeToAndCall(address newImplementation, bytes calldata data) external payable {
        if (address(this) == __self) revert OnlyProxy();
        bytes32 slot = IMPLEMENTATION_SLOT;
        address current;
        assembly { current := sload(slot) }
        if (current != __self) revert OnlyProxy();
        _authorizeUpgrade(newImplementation);
        if (newImplementation.code.length == 0) revert InvalidImplementation();
        assembly { sstore(slot, newImplementation) }
        emit Upgraded(newImplementation);
        if (data.length > 0) {
            (bool ok, bytes memory ret) = newImplementation.delegatecall(data);
            if (!ok) { assembly { revert(add(ret, 0x20), mload(ret)) } }
        }
    }
    function proxiableUUID() external view returns (bytes32) {
        if (address(this) != __self) revert OnlyProxy();
        return IMPLEMENTATION_SLOT;
    }
}

contract BoxV1 is UUPSUpgradeable {
    // storage layout shared with V2
    uint256 public value;     // slot 0
    address public owner;     // slot 1
    bool public initialized;  // slot 2
    event ValueChanged(uint256 newValue);
    event Initialized(address owner);
    function initialize(address _owner) external {
        require(!initialized, "already initialized");
        initialized = true; owner = _owner; emit Initialized(_owner);
    }
    function setValue(uint256 v) external { value = v; emit ValueChanged(v); }
    function version() external pure virtual returns (uint256) { return 1; }
    function _authorizeUpgrade(address) internal view override { if (msg.sender != owner) revert Unauthorized(); }
}

contract BoxV2 is BoxV1 {
    event Incremented(uint256 newValue);
    function increment() external { value += 1; emit Incremented(value); }
    function version() external pure override returns (uint256) { return 2; }
}

contract ERC1967Proxy {
    bytes32 internal constant IMPLEMENTATION_SLOT = 0x360894a13ba1a3210667c828492db98dca3e2076cc3735a920a3ca505d382bbc;
    event Upgraded(address indexed implementation);
    constructor(address impl, bytes memory data) payable {
        assembly { sstore(IMPLEMENTATION_SLOT, impl) }
        emit Upgraded(impl);
        if (data.length > 0) {
            (bool ok, bytes memory ret) = impl.delegatecall(data);
            if (!ok) { assembly { revert(add(ret, 0x20), mload(ret)) } }
        }
    }
    fallback() external payable { _delegate(); }
    receive() external payable { _delegate(); }
    function _delegate() internal {
        assembly {
            let impl := sload(IMPLEMENTATION_SLOT)
            calldatacopy(0, 0, calldatasize())
            let result := delegatecall(gas(), impl, 0, calldatasize(), 0, 0)
            returndatacopy(0, 0, returndatasize())
            switch result
            case 0 { revert(0, returndatasize()) }
            default { return(0, returndatasize()) }
        }
    }
}

// ============================ 7. ERC-4626 vault ============================
interface IERC20Like {
    function balanceOf(address) external view returns (uint256);
    function transfer(address, uint256) external returns (bool);
    function transferFrom(address, address, uint256) external returns (bool);
    function approve(address, uint256) external returns (bool);
    function decimals() external view returns (uint8);
}

contract FullERC4626 {
    IERC20Like public immutable assetToken;
    string public name;
    string public symbol;
    uint8 public immutable decimals;
    uint256 public totalSupply;
    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;
    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);
    event Deposit(address indexed sender, address indexed owner, uint256 assets, uint256 shares);
    event Withdraw(address indexed sender, address indexed receiver, address indexed owner, uint256 assets, uint256 shares);

    constructor(address _asset, string memory _name, string memory _symbol) {
        assetToken = IERC20Like(_asset);
        name = _name; symbol = _symbol;
        decimals = IERC20Like(_asset).decimals();
    }
    function asset() external view returns (address) { return address(assetToken); }
    function totalAssets() public view returns (uint256) { return assetToken.balanceOf(address(this)); }

    // virtual shares/assets offset of 1 (OpenZeppelin-style) to limit inflation attacks
    function convertToShares(uint256 assets) public view returns (uint256) {
        return assets * (totalSupply + 1) / (totalAssets() + 1);
    }
    function convertToAssets(uint256 shares) public view returns (uint256) {
        return shares * (totalAssets() + 1) / (totalSupply + 1);
    }
    function previewDeposit(uint256 assets) public view returns (uint256) { return convertToShares(assets); }
    function previewMint(uint256 shares) public view returns (uint256) { return _ceilDiv(shares * (totalAssets() + 1), totalSupply + 1); }
    function previewWithdraw(uint256 assets) public view returns (uint256) { return _ceilDiv(assets * (totalSupply + 1), totalAssets() + 1); }
    function previewRedeem(uint256 shares) public view returns (uint256) { return convertToAssets(shares); }
    function maxDeposit(address) external pure returns (uint256) { return type(uint256).max; }
    function maxMint(address) external pure returns (uint256) { return type(uint256).max; }
    function maxWithdraw(address o) external view returns (uint256) { return convertToAssets(balanceOf[o]); }
    function maxRedeem(address o) external view returns (uint256) { return balanceOf[o]; }

    function deposit(uint256 assets, address receiver) public returns (uint256 shares) {
        shares = previewDeposit(assets);
        require(shares > 0, "zero shares");
        _pull(msg.sender, assets);
        _mint(receiver, shares);
        emit Deposit(msg.sender, receiver, assets, shares);
    }
    function mint(uint256 shares, address receiver) public returns (uint256 assets) {
        assets = previewMint(shares);
        _pull(msg.sender, assets);
        _mint(receiver, shares);
        emit Deposit(msg.sender, receiver, assets, shares);
    }
    function withdraw(uint256 assets, address receiver, address owner) public returns (uint256 shares) {
        shares = previewWithdraw(assets);
        _spendAllowance(owner, shares);
        _burn(owner, shares);
        require(assetToken.transfer(receiver, assets), "transfer failed");
        emit Withdraw(msg.sender, receiver, owner, assets, shares);
    }
    function redeem(uint256 shares, address receiver, address owner) public returns (uint256 assets) {
        assets = previewRedeem(shares);
        require(assets > 0, "zero assets");
        _spendAllowance(owner, shares);
        _burn(owner, shares);
        require(assetToken.transfer(receiver, assets), "transfer failed");
        emit Withdraw(msg.sender, receiver, owner, assets, shares);
    }

    function approve(address spender, uint256 amount) external returns (bool) { allowance[msg.sender][spender] = amount; emit Approval(msg.sender, spender, amount); return true; }
    function transfer(address to, uint256 amount) external returns (bool) { _transfer(msg.sender, to, amount); return true; }
    function transferFrom(address from, address to, uint256 amount) external returns (bool) {
        uint256 a = allowance[from][msg.sender];
        if (a != type(uint256).max) { require(a >= amount, "allowance"); allowance[from][msg.sender] = a - amount; }
        _transfer(from, to, amount); return true;
    }
    function _transfer(address from, address to, uint256 amount) internal {
        require(balanceOf[from] >= amount, "balance"); balanceOf[from] -= amount; balanceOf[to] += amount; emit Transfer(from, to, amount);
    }
    function _pull(address from, uint256 assets) internal { require(assetToken.transferFrom(from, address(this), assets), "transferFrom failed"); }
    function _mint(address to, uint256 shares) internal { totalSupply += shares; balanceOf[to] += shares; emit Transfer(address(0), to, shares); }
    function _burn(address from, uint256 shares) internal { require(balanceOf[from] >= shares, "shares"); balanceOf[from] -= shares; totalSupply -= shares; emit Transfer(from, address(0), shares); }
    function _spendAllowance(address owner, uint256 shares) internal {
        if (msg.sender != owner) {
            uint256 a = allowance[owner][msg.sender];
            if (a != type(uint256).max) { require(a >= shares, "allowance"); allowance[owner][msg.sender] = a - shares; }
        }
    }
    function _ceilDiv(uint256 a, uint256 b) internal pure returns (uint256) { return a == 0 ? 0 : (a - 1) / b + 1; }
}

// ============================ 8. ERC-1271 PQ ============================
/// ERC-1271 account whose signature check is delegated to PQ verify precompiles.
/// signature layout: abi.encode(uint8 alg, bytes sig) where alg = 1 -> ML-DSA-65 (0x0113), alg = 2 -> SLH-DSA-SHA2-128s (0x0115).
/// The precompile message is the 32-byte EIP-1271 hash.
contract PQERC1271Account {
    address public constant MLDSA65 = address(0x0113);
    address public constant SLHDSA128S = address(0x0115);
    bytes4 public constant MAGIC = 0x1626ba7e;
    bytes4 public constant INVALID = 0xffffffff;
    bytes public mlDsaPublicKey;   // 1,952 bytes
    bytes public slhDsaPublicKey;  // 32 bytes
    address public immutable owner;
    event PQKeysStored(bytes32 mlDsaKeyHash, bytes32 slhDsaKeyHash);
    constructor(bytes memory _mlPk, bytes memory _slhPk) {
        require(_mlPk.length == 1952, "ml pk len");
        require(_slhPk.length == 32, "slh pk len");
        mlDsaPublicKey = _mlPk; slhDsaPublicKey = _slhPk; owner = address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90);
        emit PQKeysStored(keccak256(_mlPk), keccak256(_slhPk));
    }
    function isValidSignature(bytes32 hash, bytes calldata signature) external view returns (bytes4) {
        if (signature.length < 64) return INVALID;
        (uint8 alg, bytes memory sig) = abi.decode(signature, (uint8, bytes));
        bytes memory input;
        address pc;
        if (alg == 1) {
            if (sig.length != 3309) return INVALID;
            pc = MLDSA65; input = bytes.concat(mlDsaPublicKey, sig, hash);
        } else if (alg == 2) {
            if (sig.length != 7856) return INVALID;
            pc = SLHDSA128S; input = bytes.concat(slhDsaPublicKey, sig, hash);
        } else {
            return INVALID;
        }
        (bool ok, bytes memory ret) = pc.staticcall(input);
        if (ok && ret.length == 32 && abi.decode(ret, (uint256)) == 1) return MAGIC;
        return INVALID;
    }
    function verifyRaw(uint8 alg, bytes32 hash, bytes calldata sig) external view returns (bool) {
        bytes memory input; address pc;
        if (alg == 1) { pc = MLDSA65; input = bytes.concat(mlDsaPublicKey, sig, hash); }
        else { pc = SLHDSA128S; input = bytes.concat(slhDsaPublicKey, sig, hash); }
        (bool ok, bytes memory ret) = pc.staticcall(input);
        return ok && ret.length == 32 && abi.decode(ret, (uint256)) == 1;
    }
}

interface IERC1271 { function isValidSignature(bytes32 hash, bytes calldata signature) external view returns (bytes4); }

/// dApp that authorizes actions ONLY via ERC-1271 isValidSignature (never ecrecover).
contract DAppPermitConsumer {
    mapping(address => mapping(bytes32 => bool)) public used;
    mapping(address => uint256) public actionsBy;
    event ActionAuthorized(address indexed signer, bytes32 indexed hash, bytes32 indexed actionId, uint8 alg);
    error AlreadyUsed();
    error InvalidERC1271Signature(bytes4 got);
    function actionHash(address signer, bytes32 actionId, uint256 nonce) public view returns (bytes32) {
        return keccak256(abi.encode(block.chainid, address(this), signer, actionId, nonce));
    }
    function executeAction(address signer, bytes32 actionId, uint256 nonce, bytes calldata signature) external returns (bytes4) {
        require(!used[signer][actionId], "already used");
        bytes32 h = actionHash(signer, actionId, nonce);
        bytes4 r = IERC1271(signer).isValidSignature(h, signature);
        if (r != 0x1626ba7e) revert InvalidERC1271Signature(r);
        used[signer][actionId] = true;
        actionsBy[signer] += 1;
        uint8 alg = signature.length >= 64 ? uint8(signature[63]) : 0;
        emit ActionAuthorized(signer, h, actionId, alg);
        return r;
    }
}

