// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

/// Ultra-lean ERC-20 (< 750 bytes) to test under 5051's 1.00 XDC / 1.6M gas RPC cap
contract LeanERC20 {
    uint256 public totalSupply;
    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;
    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);

    constructor(uint256 supply) {
        totalSupply = supply;
        balanceOf[address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90)] = supply;
        emit Transfer(address(0), address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90), supply);
    }
    function transfer(address to, uint256 v) external returns (bool) {
        balanceOf[msg.sender] -= v;
        unchecked { balanceOf[to] += v; }
        emit Transfer(msg.sender, to, v);
        return true;
    }
    function approve(address s, uint256 v) external returns (bool) {
        allowance[msg.sender][s] = v;
        emit Approval(msg.sender, s, v);
        return true;
    }
    function transferFrom(address f, address t, uint256 v) external returns (bool) {
        allowance[f][msg.sender] -= v;
        balanceOf[f] -= v;
        unchecked { balanceOf[t] += v; }
        emit Transfer(f, t, v);
        return true;
    }
}

/// Ultra-lean Wrapped Native (WETH9-style WXDC)
contract LeanWXDC {
    mapping(address => uint256) public balanceOf;
    event Deposit(address indexed dst, uint256 wad);
    event Withdrawal(address indexed src, uint256 wad);
    event Transfer(address indexed src, address indexed dst, uint256 wad);

    function deposit() external payable {
        balanceOf[msg.sender] += msg.value;
        emit Deposit(msg.sender, msg.value);
    }
    function transfer(address dst, uint256 wad) external returns (bool) {
        balanceOf[msg.sender] -= wad;
        unchecked { balanceOf[dst] += wad; }
        emit Transfer(msg.sender, dst, wad);
        return true;
    }
    function withdraw(uint256 wad) external {
        balanceOf[msg.sender] -= wad;
        (bool ok, ) = msg.sender.call{value: wad}("");
        require(ok);
        emit Withdrawal(msg.sender, wad);
    }
}

/// Ultra-lean ERC-721
contract LeanERC721 {
    mapping(uint256 => address) public ownerOf;
    mapping(address => uint256) public balanceOf;
    event Transfer(address indexed from, address indexed to, uint256 indexed id);

    function mint(address to, uint256 id) external {
        require(ownerOf[id] == address(0));
        ownerOf[id] = to;
        unchecked { balanceOf[to] += 1; }
        emit Transfer(address(0), to, id);
    }
    function transferFrom(address from, address to, uint256 id) external {
        require(ownerOf[id] == from && msg.sender == from);
        ownerOf[id] = to;
        unchecked { balanceOf[from] -= 1; balanceOf[to] += 1; }
        emit Transfer(from, to, id);
    }
}

/// Ultra-lean ERC-1155
contract LeanERC1155 {
    mapping(uint256 => mapping(address => uint256)) public balanceOf;
    event TransferSingle(address indexed op, address indexed from, address indexed to, uint256 id, uint256 v);

    function mint(address to, uint256 id, uint256 v) external {
        balanceOf[id][to] += v;
        emit TransferSingle(msg.sender, address(0), to, id, v);
    }
    function safeTransferFrom(address from, address to, uint256 id, uint256 v, bytes calldata) external {
        require(from == msg.sender);
        balanceOf[id][from] -= v;
        unchecked { balanceOf[id][to] += v; }
        emit TransferSingle(msg.sender, from, to, id, v);
    }
}

/// Ultra-lean Multicall3
contract LeanMulticall3 {
    struct Call3 { address target; bool allowFailure; bytes callData; }
    struct Result { bool success; bytes returnData; }

    function aggregate3(Call3[] calldata calls) external returns (Result[] memory out) {
        uint256 n = calls.length;
        out = new Result[](n);
        for (uint256 i; i < n; ) {
            (bool ok, bytes memory ret) = calls[i].target.call(calls[i].callData);
            require(ok || calls[i].allowFailure);
            out[i] = Result(ok, ret);
            unchecked { ++i; }
        }
    }
    function getBlockNumber() external view returns (uint256) { return block.number; }
}

/// Ultra-lean Constant-Product AMM Pair (x * y = k, 0.3% fee)
interface IERC20X {
    function balanceOf(address) external view returns (uint256);
    function transfer(address, uint256) external returns (bool);
}
contract LeanAMMPair {
    address public immutable t0;
    address public immutable t1;
    uint128 public r0;
    uint128 public r1;
    event Swap(address indexed sender, uint256 a0Out, uint256 a1Out, address indexed to);

    constructor(address _t0, address _t1) { t0 = _t0; t1 = _t1; }
    function sync() external {
        r0 = uint128(IERC20X(t0).balanceOf(address(this)));
        r1 = uint128(IERC20X(t1).balanceOf(address(this)));
    }
    function swap(uint256 a0Out, uint256 a1Out, address to) external {
        if (a0Out > 0) require(IERC20X(t0).transfer(to, a0Out));
        if (a1Out > 0) require(IERC20X(t1).transfer(to, a1Out));
        uint256 b0 = IERC20X(t0).balanceOf(address(this));
        uint256 b1 = IERC20X(t1).balanceOf(address(this));
        uint256 a0In = b0 > r0 - a0Out ? b0 - (r0 - a0Out) : 0;
        uint256 a1In = b1 > r1 - a1Out ? b1 - (r1 - a1Out) : 0;
        require((b0 * 1000 - a0In * 3) * (b1 * 1000 - a1In * 3) >= uint256(r0) * uint256(r1) * 1000000);
        r0 = uint128(b0);
        r1 = uint128(b1);
        emit Swap(msg.sender, a0Out, a1Out, to);
    }
}

/// Ultra-lean On-Chain PQ Precompile Verifier (0x0113 ML-DSA-65, 0x0115 SLH-DSA-SHA2-128s) + ecrecover
contract LeanPQVerifier {
    event PqVerified(address indexed precompile, bool valid, uint256 gasSpent);

    function verifyStatic(address precompile, bytes calldata payload) public view returns (bool valid, uint256 gasSpent) {
        uint256 g0 = gasleft();
        (bool ok, bytes memory ret) = precompile.staticcall(payload);
        gasSpent = g0 - gasleft();
        valid = ok && ret.length == 32 && uint256(bytes32(ret)) == 1;
    }
    function verifyAndEmit(address precompile, bytes calldata payload) external returns (bool valid, uint256 gasSpent) {
        (valid, gasSpent) = verifyStatic(precompile, payload);
        emit PqVerified(precompile, valid, gasSpent);
    }
    function checkEcrecover(bytes32 h, uint8 v, bytes32 r, bytes32 s) external pure returns (address) {
        return ecrecover(h, v, r, s);
    }
}
