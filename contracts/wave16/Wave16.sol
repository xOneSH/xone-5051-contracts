// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

// ============================================================================
// TRACK 1b: EIP-8565 motivation — DELEGATECALL library TSTORE vouch spoofing
//           under Bogota EIP-1153 vouching (live on 5051)
// ============================================================================

/// @notice Benign-looking transient-storage helper library. It knows nothing about vouching.
contract TStoreDelegateLib {
    function writeSlot(bytes32 slot, bytes32 val) external {
        assembly { tstore(slot, val) }
    }
    function readSlot(bytes32 slot) external view returns (bytes32 v) {
        assembly { v := tload(slot) }
    }
}

/// @notice EIP-7702/EIP-7851 delegation target for a migrated (0xef0101) EOA.
///         Vouching is NEVER done by this account's own code; it only DELEGATECALLs TStoreDelegateLib.
contract MigratedSpoofAccount {
    address public immutable selfDelegateHelper;

    constructor(address _helper) { selfDelegateHelper = _helper; }

    function upgradeTo7851(address newImpl) external {
        require(msg.sender == address(this));
        (bool ok, ) = selfDelegateHelper.delegatecall(abi.encode(newImpl));
        require(ok);
    }

    /// @notice Spoof path: compute the Bogota vouch slot, let the library TSTORE it, then call the verifier.
    function spoofViaLibrary(
        address lib, address verifier, bytes32 hash, uint8 v, bytes32 r, bytes32 s, bytes calldata data
    ) external returns (bytes32 slot) {
        slot = keccak256(abi.encodePacked(keccak256("EIP-8151 vouch"), hash, uint256(v), r, s));
        (bool okLib, ) = lib.delegatecall(abi.encodeWithSelector(TStoreDelegateLib.writeSlot.selector, slot, bytes32(uint256(1))));
        require(okLib);
        (bool ok, ) = verifier.call(data);
        require(ok);
    }

    /// @notice Benign path: DELEGATECALL the same library on an unrelated "user chosen" scratch slot,
    ///         which happens to equal the Bogota vouch slot for (hash, v, r, s). No verifier call here.
    function benignLibraryWrite(address lib, bytes32 userScratchSlot) external {
        (bool okLib, ) = lib.delegatecall(abi.encodeWithSelector(TStoreDelegateLib.writeSlot.selector, userScratchSlot, bytes32(uint256(1))));
        require(okLib);
    }

    receive() external payable {}
}

/// @notice Unupgradeable contract that authenticates a fixed owner list ONLY via ecrecover.
contract UnupgradeableEcRecoverVerifier {
    address public immutable owner;
    address public immutable recipient;
    uint256 public nonce;
    uint256 public totalReleased;

    event Released(address indexed signer, address indexed to, uint256 value, uint256 nonce);

    constructor(address _owner, address _recipient) payable { owner = _owner; recipient = _recipient; }

    function release(address to, uint256 value, uint8 v, bytes32 r, bytes32 s) external {
        uint256 n = nonce;
        bytes32 d = keccak256(abi.encodePacked("W15VER", block.chainid, address(this), n, to, value));
        require(ecrecover(d, v, r, s) == owner);
        unchecked { nonce = n + 1; totalReleased += value; }
        (bool ok, ) = to.call{value: value}("");
        require(ok);
        emit Released(owner, to, value, n);
    }
}

// ============================================================================
// TRACK 2: Hybrid secp256k1 AND ML-DSA-65 (0x0113) account with one-way dropClassicalKey()
// ============================================================================

contract HybridK1AndMLDSAAccount {
    bytes32 public immutable mlDsaPkHash;
    address public immutable classicalSigner;
    bool public classicalDropped;
    uint256 public nonce;

    event Executed(address indexed to, uint256 amount, uint256 nonce, bool classicalUsed);
    event ClassicalKeyDropped(uint256 nonce);

    receive() external payable {}

    constructor(bytes32 _mlHash, address _k1) payable { mlDsaPkHash = _mlHash; classicalSigner = _k1; }

    function _checkK1(bytes32 d, bytes calldata k1sig) internal view {
        require(k1sig.length == 65);
        bytes32 r; bytes32 s; uint8 v;
        assembly {
            r := calldataload(k1sig.offset)
            s := calldataload(add(k1sig.offset, 32))
            v := byte(0, calldataload(add(k1sig.offset, 64)))
        }
        require(s <= 0x7FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFF5D576E7357A4501DDFE92F46681B20A0);
        address rec = ecrecover(d, v, r, s);
        require(rec != address(0) && rec == classicalSigner);
    }

    function _checkPQ(bytes32 d, bytes calldata pkSig) internal view {
        bytes32 kh = mlDsaPkHash;
        assembly {
            if iszero(eq(pkSig.length, 5261)) { revert(0, 0) }
            let ptr := mload(0x40)
            calldatacopy(ptr, pkSig.offset, 5261)
            if iszero(eq(keccak256(ptr, 1952), kh)) { revert(0, 0) }
            mstore(add(ptr, 5261), d)
            mstore(0x00, 0)
            let ok := staticcall(gas(), 0x0113, ptr, 5293, 0x00, 0x20)
            // Read the result from returndata (not mload(0x00)): via-ir 0.8.28 treats the earlier
            // mstore(0x00, 0) as still valid after staticcall and would fold the check to a constant revert.
            returndatacopy(0x20, 0x00, 0x20)
            if iszero(and(and(ok, eq(returndatasize(), 0x20)), eq(mload(0x20), 1))) { revert(0, 0) }
        }
    }

    /// @dev Hybrid mode: BOTH k1 AND ML-DSA-65 required. Post-drop: ML-DSA-65 only, k1sig must be empty.
    function execute(address to, uint256 amount, bytes calldata k1sig, bytes calldata pkSig) external {
        uint256 n = nonce;
        bytes32 d = keccak256(abi.encodePacked("W15HYB_EXEC", block.chainid, address(this), n, to, amount));
        bool dropped = classicalDropped;
        if (dropped) { require(k1sig.length == 0); }
        else { _checkK1(d, k1sig); }
        _checkPQ(d, pkSig);
        unchecked { nonce = n + 1; }
        (bool ok, ) = to.call{value: amount}("");
        require(ok);
        emit Executed(to, amount, n, !dropped);
    }

    /// @dev Irreversible: requires BOTH valid k1 AND valid ML-DSA-65 while in hybrid mode.
    function dropClassicalKey(bytes calldata k1sig, bytes calldata pkSig) external {
        require(!classicalDropped);
        uint256 n = nonce;
        bytes32 d = keccak256(abi.encodePacked("W15HYB_DROP", block.chainid, address(this), n));
        _checkK1(d, k1sig);
        _checkPQ(d, pkSig);
        classicalDropped = true;
        unchecked { nonce = n + 1; }
        emit ClassicalKeyDropped(n);
    }
}

// ============================================================================
// TRACK 4: ERC-7683 Cross-Chain Intent Settlement Escrow (ML-DSA-65 filler quotes via 0x0113)
// ============================================================================

contract ERC7683PQSettler {
    bytes32 public immutable fillerPkHash;
    uint256 public orderCount;

    struct Order {
        address opener;
        address recipient;
        uint128 amount;
        uint64 deadline;
        uint8 status; // 0 none, 1 open, 2 filled, 3 refunded
    }
    mapping(bytes32 => Order) public orders;

    event OrderOpened(bytes32 indexed orderId, address indexed opener, address indexed recipient, uint256 amount, uint256 deadline);
    event OrderFilled(bytes32 indexed orderId, address indexed recipient, uint256 amount, bytes32 fillerPkHash);
    event OrderRefunded(bytes32 indexed orderId, address indexed opener, uint256 amount);

    constructor(bytes32 _fillerPkHash) { fillerPkHash = _fillerPkHash; }

    function openOrder(bytes32 orderId, address recipient, uint256 deadline) external payable {
        require(orders[orderId].status == 0 && msg.value > 0 && msg.value <= type(uint128).max);
        require(deadline > block.timestamp && recipient != address(0));
        orders[orderId] = Order(msg.sender, recipient, uint128(msg.value), uint64(deadline), 1);
        unchecked { orderCount++; }
        emit OrderOpened(orderId, msg.sender, recipient, msg.value, deadline);
    }

    /// @notice Filler presents its registered ML-DSA-65 public key + signature over the fill digest.
    function fillOrderWithPQQuote(bytes32 orderId, bytes calldata fillerPubkey, bytes calldata mlDsaSig) external {
        Order storage o = orders[orderId];
        require(o.status == 1 && block.timestamp <= o.deadline);
        require(fillerPubkey.length == 1952 && mlDsaSig.length == 3309 && keccak256(fillerPubkey) == fillerPkHash);
        bytes32 d = keccak256(abi.encodePacked("W15_7683_FILL", block.chainid, address(this), orderId, o.recipient, uint256(o.amount)));
        (bool ok, bytes memory ret) = address(0x0113).staticcall(abi.encodePacked(fillerPubkey, mlDsaSig, d));
        require(ok && ret.length >= 32 && uint256(bytes32(ret)) == 1);
        o.status = 2;
        uint256 amt = o.amount;
        (bool sent, ) = o.recipient.call{value: amt}("");
        require(sent);
        emit OrderFilled(orderId, o.recipient, amt, fillerPkHash);
    }

    function refundExpired(bytes32 orderId) external {
        Order storage o = orders[orderId];
        require(o.status == 1 && block.timestamp > o.deadline);
        o.status = 3;
        uint256 amt = o.amount;
        (bool sent, ) = o.opener.call{value: amt}("");
        require(sent);
        emit OrderRefunded(orderId, o.opener, amt);
    }

    function getOrder(bytes32 orderId) external view returns (address opener, address recipient, uint256 amount, uint256 deadline, uint8 status) {
        Order storage o = orders[orderId];
        return (o.opener, o.recipient, o.amount, o.deadline, o.status);
    }
}
