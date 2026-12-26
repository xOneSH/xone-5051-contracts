// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

interface IERC20Min {
    function transfer(address to, uint256 amount) external returns (bool);
    function transferFrom(address from, address to, uint256 amount) external returns (bool);
    function balanceOf(address who) external view returns (uint256);
    function approve(address spender, uint256 amount) external returns (bool);
}

/// Minimal ERC-20 used as the input/output asset for the intent + Dutch tracks.
contract IntentToken {
    string public name = "Wave15 Intent Token";
    string public symbol = "W15IT";
    uint8 public constant decimals = 18;
    uint256 public totalSupply;
    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    event Transfer(address indexed from, address indexed to, uint256 amount);
    event Approval(address indexed owner, address indexed spender, uint256 amount);

    constructor(uint256 supply) {
        totalSupply = supply;
        balanceOf[address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90)] = supply;
        emit Transfer(address(0), address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90), supply);
    }

    function approve(address spender, uint256 amount) external returns (bool) {
        allowance[msg.sender][spender] = amount;
        emit Approval(msg.sender, spender, amount);
        return true;
    }

    function transfer(address to, uint256 amount) external returns (bool) {
        _move(msg.sender, to, amount);
        return true;
    }

    function transferFrom(address from, address to, uint256 amount) external returns (bool) {
        uint256 a = allowance[from][msg.sender];
        require(a >= amount, "allowance");
        if (a != type(uint256).max) allowance[from][msg.sender] = a - amount;
        _move(from, to, amount);
        return true;
    }

    function _move(address from, address to, uint256 amount) internal {
        require(balanceOf[from] >= amount, "balance");
        unchecked {
            balanceOf[from] -= amount;
            balanceOf[to] += amount;
        }
        emit Transfer(from, to, amount);
    }
}

abstract contract PQVerifier {
    uint256 internal constant ML_DSA_65 = 0x0113;
    uint256 internal constant PK_LEN = 1952;
    uint256 internal constant SIG_LEN = 3309;

    /// Verifies pk||sig (5261 bytes) against digest via precompile 0x0113 and binds pk to keyHash.
    function _verifyMLDSA(bytes32 keyHash, bytes32 digest, bytes calldata pkSig) internal view returns (bool) {
        if (pkSig.length != PK_LEN + SIG_LEN) return false;
        if (keccak256(pkSig[:PK_LEN]) != keyHash) return false;
        (bool success, bytes memory ret) = address(uint160(ML_DSA_65)).staticcall(abi.encodePacked(pkSig, digest));
        return success && ret.length == 32 && abi.decode(ret, (uint256)) == 1;
    }
}

/// ERC-7683-style cross-chain intent settlement with ML-DSA-65 user intents verified via 0x0113.
contract PQIntentSettlement7683 is PQVerifier {
    struct CrossChainOrder {
        address user;
        address inputToken;
        uint256 inputAmount;
        address outputToken;
        uint256 outputAmount;
        uint256 destinationChainId;
        uint256 fillDeadline;
        uint256 nonce;
    }

    enum Status { None, Open, Filled, Refunded }

    struct Stored {
        address user;
        address solver;
        address inputToken;
        address outputToken;
        uint256 inputAmount;
        uint256 outputAmount;
        uint256 fillDeadline;
        Status status;
    }

    mapping(address => bytes32) public pqKeyHash; // keccak256(pubkey)
    mapping(uint256 => Stored) public orders;
    mapping(bytes32 => bool) public usedOrderHash;
    uint256 public orderCount;

    event PQKeyRegistered(address indexed user, bytes32 keyHash);
    event IntentOpened(uint256 indexed orderId, bytes32 indexed orderHash, address indexed user, uint256 inputAmount, uint256 fillDeadline);
    event IntentFilled(uint256 indexed orderId, address indexed solver, uint256 outputAmount, uint256 inputAmount);
    event IntentRefunded(uint256 indexed orderId, address indexed user, uint256 inputAmount);

    function registerPQKey(bytes calldata pubkey) external {
        require(pubkey.length == PK_LEN, "pk len");
        bytes32 h = keccak256(pubkey);
        pqKeyHash[msg.sender] = h;
        emit PQKeyRegistered(msg.sender, h);
    }

    function orderHash(CrossChainOrder calldata o) public view returns (bytes32) {
        return keccak256(abi.encode("ERC7683-PQ-INTENT", block.chainid, address(this), o.user, o.inputToken, o.inputAmount,
            o.outputToken, o.outputAmount, o.destinationChainId, o.fillDeadline, o.nonce));
    }

    /// Gasless for the user: any solver/relayer may submit the user's ML-DSA-65 signed intent.
    function openFor(CrossChainOrder calldata o, bytes calldata pkSig) external returns (uint256 orderId) {
        bytes32 h = orderHash(o);
        require(!usedOrderHash[h], "replay");
        bytes32 kh = pqKeyHash[o.user];
        require(kh != bytes32(0), "no pq key");
        require(_verifyMLDSA(kh, h, pkSig), "bad pq sig");
        require(o.fillDeadline > block.timestamp, "deadline passed");
        usedOrderHash[h] = true;
        orderId = ++orderCount;
        orders[orderId] = Stored(o.user, address(0), o.inputToken, o.outputToken, o.inputAmount, o.outputAmount, o.fillDeadline, Status.Open);
        require(IERC20Min(o.inputToken).transferFrom(o.user, address(this), o.inputAmount), "escrow");
        emit IntentOpened(orderId, h, o.user, o.inputAmount, o.fillDeadline);
    }

    function fill(uint256 orderId) external {
        Stored storage s = orders[orderId];
        require(s.status == Status.Open, "not open");
        require(block.timestamp <= s.fillDeadline, "fill deadline passed");
        s.status = Status.Filled;
        s.solver = msg.sender;
        require(IERC20Min(s.outputToken).transferFrom(msg.sender, s.user, s.outputAmount), "output");
        require(IERC20Min(s.inputToken).transfer(msg.sender, s.inputAmount), "settle");
        emit IntentFilled(orderId, msg.sender, s.outputAmount, s.inputAmount);
    }

    function refundExpired(uint256 orderId) external {
        Stored storage s = orders[orderId];
        require(s.status == Status.Open, "not open");
        require(block.timestamp > s.fillDeadline, "not expired");
        s.status = Status.Refunded;
        require(IERC20Min(s.inputToken).transfer(s.user, s.inputAmount), "refund");
        emit IntentRefunded(orderId, s.user, s.inputAmount);
    }

    function orderStatus(uint256 orderId) external view returns (uint8) {
        return uint8(orders[orderId].status);
    }
}

/// UniswapX-style Dutch order book: off-chain ML-DSA-65 signed orders with linear output decay.
contract DutchOrderBookPQ is PQVerifier {
    struct DutchOrder {
        address swapper;
        address inputToken;
        uint256 inputAmount;
        address outputToken;
        uint256 startAmount;
        uint256 endAmount;
        uint256 decayStartTime;
        uint256 decayEndTime;
        uint256 nonce;
    }

    mapping(address => bytes32) public pqKeyHash;
    mapping(address => mapping(uint256 => uint256)) public nonceBitmap;
    uint256 public fillCount;

    event PQKeyRegistered(address indexed swapper, bytes32 keyHash);
    event DutchOrderFilled(address indexed swapper, address indexed filler, uint256 indexed nonce, uint256 outputAmount, uint256 fillTime);

    function registerPQKey(bytes calldata pubkey) external {
        require(pubkey.length == PK_LEN, "pk len");
        bytes32 h = keccak256(pubkey);
        pqKeyHash[msg.sender] = h;
        emit PQKeyRegistered(msg.sender, h);
    }

    function orderHash(DutchOrder calldata o) public view returns (bytes32) {
        return keccak256(abi.encode("DUTCH-PQ-ORDER", block.chainid, address(this), o.swapper, o.inputToken, o.inputAmount,
            o.outputToken, o.startAmount, o.endAmount, o.decayStartTime, o.decayEndTime, o.nonce));
    }

    /// Linear decay from startAmount at decayStartTime to endAmount at decayEndTime.
    function decayedAmount(DutchOrder calldata o, uint256 t) public pure returns (uint256) {
        if (t <= o.decayStartTime) return o.startAmount;
        if (t >= o.decayEndTime) return o.endAmount;
        return o.startAmount - ((o.startAmount - o.endAmount) * (t - o.decayStartTime)) / (o.decayEndTime - o.decayStartTime);
    }

    function nonceUsed(address swapper, uint256 nonce) public view returns (bool) {
        return nonceBitmap[swapper][nonce >> 8] & (1 << (nonce & 0xff)) != 0;
    }

    function fillDutchOrder(DutchOrder calldata o, bytes calldata pkSig) external returns (uint256 outAmt) {
        require(block.timestamp >= o.decayStartTime, "pre-start");
        require(block.timestamp <= o.decayEndTime, "expired");
        require(o.startAmount >= o.endAmount, "decay direction");
        require(!nonceUsed(o.swapper, o.nonce), "nonce used");
        bytes32 kh = pqKeyHash[o.swapper];
        require(kh != bytes32(0), "no pq key");
        require(_verifyMLDSA(kh, orderHash(o), pkSig), "bad pq sig");
        nonceBitmap[o.swapper][o.nonce >> 8] |= (1 << (o.nonce & 0xff));
        outAmt = decayedAmount(o, block.timestamp);
        require(IERC20Min(o.inputToken).transferFrom(o.swapper, msg.sender, o.inputAmount), "input");
        require(IERC20Min(o.outputToken).transferFrom(msg.sender, o.swapper, outAmt), "output");
        unchecked { fillCount++; }
        emit DutchOrderFilled(o.swapper, msg.sender, o.nonce, outAmt, block.timestamp);
    }
}

/// Ethereum ZK / cryptographic precompile suite: 0x05 modexp, 0x06 ecAdd, 0x07 ecMul, 0x08 ecPairing, 0x09 blake2f, 0x0a probe.
contract ZKPrecompileSuite {
    uint256 public verifiedCount;
    bytes32 public lastProofDigest;

    event ProofVerified(address indexed submitter, bytes32 indexed proofDigest, uint256 verifiedCount);

    function _staticcall(address pre, bytes memory input) internal view returns (bool ok, bytes memory out) {
        (ok, out) = pre.staticcall(input);
    }

    function modexp(bytes calldata input) external view returns (bool ok, bytes memory out) {
        return _staticcall(address(0x05), input);
    }

    function ecAdd(bytes calldata input) external view returns (bool ok, bytes memory out) {
        return _staticcall(address(0x06), input);
    }

    function ecMul(bytes calldata input) external view returns (bool ok, bytes memory out) {
        return _staticcall(address(0x07), input);
    }

    function ecPairing(bytes calldata input) external view returns (bool ok, bytes memory out) {
        return _staticcall(address(0x08), input);
    }

    function blake2f(bytes calldata input) external view returns (bool ok, bytes memory out) {
        return _staticcall(address(0x09), input);
    }

    function probe0a(bytes calldata input) external view returns (bool ok, bytes memory out) {
        return _staticcall(address(0x0a), input);
    }

    /// Groth16-style pairing check: input is k pairs (G1, G2); succeeds iff the pairing product equals 1.
    function verifyAndRecordProof(bytes calldata pairingInput) external returns (bool) {
        require(pairingInput.length > 0 && pairingInput.length % 192 == 0, "pairing len");
        (bool ok, bytes memory out) = address(0x08).staticcall(pairingInput);
        require(ok && out.length == 32, "pairing call failed");
        require(abi.decode(out, (uint256)) == 1, "invalid pairing proof");
        unchecked { verifiedCount++; }
        lastProofDigest = keccak256(pairingInput);
        emit ProofVerified(msg.sender, lastProofDigest, verifiedCount);
        return true;
    }
}
