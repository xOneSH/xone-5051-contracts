// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

/// @title Stage4Suite - contracts deployed and exercised on xOne 5051 (WP v0.5 Stage 4) for Article 6.
/// @dev PQ precompile input layout: publicKey || signature || message (32-byte digest).

library PQVerify {
    function mldsa65(bytes memory pk, bytes calldata sig, bytes32 digest) internal view returns (bool ok, uint256 used) {
        if (pk.length != 1952 || sig.length != 3309) return (false, 0);
        bytes memory payload = bytes.concat(pk, sig, digest);
        uint256 g0 = gasleft();
        (bool s, bytes memory ret) = address(0x0113).staticcall(payload);
        used = g0 - gasleft();
        ok = s && ret.length == 32 && abi.decode(ret, (uint256)) == 1;
    }

    function slh128s(bytes calldata pk, bytes calldata sig, bytes32 digest) internal view returns (bool ok, uint256 used) {
        if (pk.length != 32 || sig.length != 7856) return (false, 0);
        bytes memory payload = bytes.concat(pk, sig, digest);
        uint256 g0 = gasleft();
        (bool s, bytes memory ret) = address(0x0115).staticcall(payload);
        used = g0 - gasleft();
        ok = s && ret.length == 32 && abi.decode(ret, (uint256)) == 1;
    }
}

/// @dev SSTORE2: store bytes as the runtime code of a new contract (STOP prefix), read with EXTCODECOPY.
///      The creation code is 0x600b5981380380925939f3 followed by STOP || data, so the deployed runtime is STOP || data.
library SSTORE2 {
    function write(bytes memory data) internal returns (address pointer) {
        // creation code returns (STOP || data) as the runtime code: CODECOPY the payload that follows it, then RETURN
        bytes memory code = abi.encodePacked(hex"600b5981380380925939f3", hex"00", data);
        assembly { pointer := create(0, add(code, 32), mload(code)) }
        require(pointer != address(0), "sstore2 deploy");
    }

    function read(address pointer) internal view returns (bytes memory data) {
        uint256 size = pointer.code.length - 1;
        data = new bytes(size);
        assembly { extcodecopy(pointer, add(data, 32), 1, size) }
    }
}

contract Stage4Token {
    string public constant name = "Stage4 Token";
    string public constant symbol = "S4T";
    uint8 public constant decimals = 18;
    address public immutable minter;
    uint256 public totalSupply;
    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);

    error InsufficientBalance(uint256 have, uint256 want);
    error InsufficientAllowance(uint256 have, uint256 want);
    error NotMinter();

    constructor(uint256 supply) {
        minter = msg.sender;
        totalSupply = supply;
        balanceOf[msg.sender] = supply;
        emit Transfer(address(0), msg.sender, supply);
    }

    function mint(address to, uint256 value) external {
        if (msg.sender != minter) revert NotMinter();
        totalSupply += value;
        balanceOf[to] += value;
        emit Transfer(address(0), to, value);
    }

    function transfer(address to, uint256 value) external returns (bool) {
        _move(msg.sender, to, value);
        return true;
    }

    function approve(address spender, uint256 value) external returns (bool) {
        allowance[msg.sender][spender] = value;
        emit Approval(msg.sender, spender, value);
        return true;
    }

    function transferFrom(address from, address to, uint256 value) external returns (bool) {
        uint256 a = allowance[from][msg.sender];
        if (a < value) revert InsufficientAllowance(a, value);
        if (a != type(uint256).max) allowance[from][msg.sender] = a - value;
        _move(from, to, value);
        return true;
    }

    function _move(address from, address to, uint256 value) internal {
        uint256 b = balanceOf[from];
        if (b < value) revert InsufficientBalance(b, value);
        balanceOf[from] = b - value;
        balanceOf[to] += value;
        emit Transfer(from, to, value);
    }
}

contract Stage4NFT {
    string public constant name = "Stage4 NFT";
    string public constant symbol = "S4N";
    address public immutable minter;
    mapping(uint256 => address) private _owner;
    mapping(address => uint256) public balanceOf;
    mapping(uint256 => address) public getApproved;
    mapping(address => mapping(address => bool)) public isApprovedForAll;
    mapping(uint256 => string) private _uri;

    event Transfer(address indexed from, address indexed to, uint256 indexed tokenId);
    event Approval(address indexed owner, address indexed approved, uint256 indexed tokenId);

    error NotMinter();
    error NotAuthorized();
    error WrongFrom();
    error AlreadyMinted();
    error NotMinted();

    constructor() { minter = msg.sender; }

    function ownerOf(uint256 id) public view returns (address o) {
        o = _owner[id];
        if (o == address(0)) revert NotMinted();
    }

    function tokenURI(uint256 id) external view returns (string memory) { ownerOf(id); return _uri[id]; }

    function mint(address to, uint256 id, string calldata uri) external {
        if (msg.sender != minter) revert NotMinter();
        if (_owner[id] != address(0)) revert AlreadyMinted();
        _owner[id] = to;
        balanceOf[to] += 1;
        _uri[id] = uri;
        emit Transfer(address(0), to, id);
    }

    function approve(address to, uint256 id) external {
        address o = ownerOf(id);
        if (msg.sender != o && !isApprovedForAll[o][msg.sender]) revert NotAuthorized();
        getApproved[id] = to;
        emit Approval(o, to, id);
    }

    function setApprovalForAll(address op, bool ok) external { isApprovedForAll[msg.sender][op] = ok; }

    function transferFrom(address from, address to, uint256 id) public {
        address o = ownerOf(id);
        if (o != from) revert WrongFrom();
        if (msg.sender != o && msg.sender != getApproved[id] && !isApprovedForAll[o][msg.sender]) revert NotAuthorized();
        delete getApproved[id];
        balanceOf[from] -= 1;
        balanceOf[to] += 1;
        _owner[id] = to;
        emit Transfer(from, to, id);
    }

    function safeTransferFrom(address from, address to, uint256 id) external {
        transferFrom(from, to, id);
        if (to.code.length > 0) {
            (bool s, bytes memory r) = to.staticcall(abi.encodeWithSelector(0x150b7a02, msg.sender, from, id, ""));
            require(s && r.length >= 32 && bytes4(r) == 0x150b7a02, "unsafe recipient");
        }
    }
}

contract Stage4NFTReceiver {
    function onERC721Received(address, address, uint256, bytes calldata) external pure returns (bytes4) {
        return 0x150b7a02;
    }
}

/// @dev Minimal UUPS-style logic behind an EIP-1967 proxy.
abstract contract Stage4UUPSBase {
    bytes32 internal constant IMPL_SLOT = 0x360894a13ba1a3210667c828492db98dca3e2076cc3735a920a3ca505d382bbc;
    address public owner;
    uint256 public value;

    error NotOwner();
    error NotProxy();

    modifier onlyOwner() { if (msg.sender != owner) revert NotOwner(); _; }

    function initialize(address o) external { require(owner == address(0), "initialized"); owner = o; }
    function setValue(uint256 v) external onlyOwner { value = v; }
    function version() external view virtual returns (uint256);

    function upgradeTo(address newImpl) external onlyOwner {
        bytes32 slot = IMPL_SLOT;
        address self;
        assembly { self := sload(slot) }
        if (self == address(this)) revert NotProxy(); // direct call on the logic contract leaves the slot empty
        assembly { sstore(slot, newImpl) }
    }
}

contract Stage4LogicV1 is Stage4UUPSBase {
    function version() external pure override returns (uint256) { return 1; }
}

contract Stage4LogicV2 is Stage4UUPSBase {
    function version() external pure override returns (uint256) { return 2; }
    function doubled() external view returns (uint256) { return value * 2; }
}

contract Stage4Proxy {
    bytes32 internal constant IMPL_SLOT = 0x360894a13ba1a3210667c828492db98dca3e2076cc3735a920a3ca505d382bbc;

    constructor(address impl, bytes memory initData) payable {
        assembly { sstore(IMPL_SLOT, impl) }
        if (initData.length > 0) {
            (bool s, ) = impl.delegatecall(initData);
            require(s, "init");
        }
    }

    function implementation() external view returns (address impl) {
        bytes32 slot = IMPL_SLOT;
        assembly { impl := sload(slot) }
    }

    fallback() external payable {
        bytes32 slot = IMPL_SLOT;
        assembly {
            let impl := sload(slot)
            calldatacopy(0, 0, calldatasize())
            let r := delegatecall(gas(), impl, 0, calldatasize(), 0, 0)
            returndatacopy(0, 0, returndatasize())
            switch r
            case 0 { revert(0, returndatasize()) }
            default { return(0, returndatasize()) }
        }
    }

    receive() external payable {}
}

/// @dev Two-party escrow: buyer deposits, arbiter releases to seller or refunds buyer.
contract Stage4Escrow {
    enum State { Empty, Funded, Released, Refunded }
    address public immutable buyer;
    address public immutable seller;
    address public immutable arbiter;
    State public state;
    uint256 public amount;

    event Deposited(address indexed buyer, uint256 amount);
    event Released(address indexed seller, uint256 amount);
    event Refunded(address indexed buyer, uint256 amount);

    error NotBuyer();
    error NotArbiter();
    error BadState(State have);

    constructor(address _seller, address _arbiter) { buyer = msg.sender; seller = _seller; arbiter = _arbiter; }

    function deposit() external payable {
        if (msg.sender != buyer) revert NotBuyer();
        if (state != State.Empty) revert BadState(state);
        require(msg.value > 0, "zero");
        state = State.Funded;
        amount = msg.value;
        emit Deposited(msg.sender, msg.value);
    }

    function release() external {
        if (msg.sender != arbiter) revert NotArbiter();
        if (state != State.Funded) revert BadState(state);
        state = State.Released;
        (bool s, ) = payable(seller).call{value: amount}("");
        require(s, "send");
        emit Released(seller, amount);
    }

    function refund() external {
        if (msg.sender != arbiter) revert NotArbiter();
        if (state != State.Funded) revert BadState(state);
        state = State.Refunded;
        (bool s, ) = payable(buyer).call{value: amount}("");
        require(s, "send");
        emit Refunded(buyer, amount);
    }
}

/// @dev PQ smart account: ML-DSA-65 owner key kept in SSTORE2; anyone may relay an owner-signed call.
contract Stage4PQAccount {
    address public immutable bootstrap;
    address public keyPointer;
    bytes32 public keyHash;
    uint256 public nonce;

    event KeyRegistered(bytes32 indexed keyHash, address pointer, uint256 keyBytes);
    event Executed(uint256 indexed nonce, address indexed target, uint256 value, bytes4 selector, uint256 precompileGas);

    error AlreadyRegistered();
    error NotRegistered();
    error NotBootstrap();
    error InvalidPQSignature();
    error CallFailed();

    constructor() { bootstrap = msg.sender; }
    receive() external payable {}

    function registerKey(bytes calldata pk) external {
        if (msg.sender != bootstrap) revert NotBootstrap();
        if (keyPointer != address(0)) revert AlreadyRegistered();
        require(pk.length == 1952, "pk length");
        keyPointer = SSTORE2.write(pk);
        keyHash = keccak256(pk);
        emit KeyRegistered(keyHash, keyPointer, pk.length);
    }

    function execDigest(address target, uint256 value, bytes calldata data, uint256 _nonce) public view returns (bytes32) {
        return keccak256(abi.encode(block.chainid, address(this), target, value, keccak256(data), _nonce));
    }

    function execute(address target, uint256 value, bytes calldata data, bytes calldata sig) external returns (bytes memory) {
        if (keyPointer == address(0)) revert NotRegistered();
        bytes32 d = execDigest(target, value, data, nonce);
        (bool ok, uint256 used) = PQVerify.mldsa65(SSTORE2.read(keyPointer), sig, d);
        if (!ok) revert InvalidPQSignature();
        uint256 n = nonce;
        nonce = n + 1;
        (bool s, bytes memory ret) = target.call{value: value}(data);
        if (!s) revert CallFailed();
        emit Executed(n, target, value, data.length >= 4 ? bytes4(data[:4]) : bytes4(0), used);
        return ret;
    }
}

/// @dev 2-of-3 PQ multisig: two ML-DSA-65 owners plus one SLH-DSA-SHA2-128s recovery signer.
contract Stage4PQMultisig {
    uint256 public constant THRESHOLD = 2;
    bytes32[3] public signerKeyHash; // 0,1 = ML-DSA-65 ; 2 = SLH-DSA-SHA2-128s
    uint256 public nonce;

    event Executed(uint256 indexed nonce, address indexed to, uint256 value, uint8 signerA, uint8 signerB, uint256 precompileGas);

    error UnderThreshold();
    error BadOrder();
    error BadSigner();
    error KeyHashMismatch(uint8 id);
    error InvalidPQSignature(uint8 id);
    error TransferFailed();

    constructor(bytes32[3] memory hashes) { signerKeyHash = hashes; }
    receive() external payable {}

    function execDigest(address to, uint256 value, uint256 _nonce) public view returns (bytes32) {
        return keccak256(abi.encode(block.chainid, address(this), to, value, _nonce));
    }

    function execute(address payable to, uint256 value, uint8[2] calldata ids, bytes[] calldata pks, bytes[] calldata sigs) external {
        if (pks.length != 2 || sigs.length != 2) revert UnderThreshold();
        if (ids[0] >= ids[1]) revert BadOrder();
        bytes32 d = execDigest(to, value, nonce);
        uint256 total;
        for (uint256 i = 0; i < 2; i++) {
            uint8 id = ids[i];
            if (id > 2) revert BadSigner();
            if (keccak256(pks[i]) != signerKeyHash[id]) revert KeyHashMismatch(id);
            bool ok; uint256 used;
            if (id == 2) (ok, used) = PQVerify.slh128s(pks[i], sigs[i], d);
            else (ok, used) = PQVerify.mldsa65(pks[i], sigs[i], d);
            total += used;
            if (!ok) revert InvalidPQSignature(id);
        }
        uint256 n = nonce;
        nonce = n + 1;
        (bool s, ) = to.call{value: value}("");
        if (!s) revert TransferFailed();
        emit Executed(n, to, value, ids[0], ids[1], total);
    }
}
