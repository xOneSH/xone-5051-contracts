// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

interface IERC20 {
    function transfer(address to, uint256 amount) external returns (bool);
    function transferFrom(address from, address to, uint256 amount) external returns (bool);
}

/// @title Wave27Token — Minimal 6-decimal ERC-20 (deployed as W27BASE and W27USD)
contract Wave27Token {
    uint8 public constant decimals = 6;
    address internal immutable owner;
    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;
    event Transfer(address indexed from, address indexed to, uint256 value);

    constructor() { owner = address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90); }

    function mint(address to, uint256 amt) external {
        require(msg.sender == owner);
        balanceOf[to] += amt;
        emit Transfer(address(0), to, amt);
    }

    function approve(address spender, uint256 amt) external returns (bool) {
        allowance[msg.sender][spender] = amt;
        return true;
    }

    function transfer(address to, uint256 amt) external returns (bool) {
        balanceOf[msg.sender] -= amt;
        unchecked { balanceOf[to] += amt; }
        emit Transfer(msg.sender, to, amt);
        return true;
    }

    function transferFrom(address from, address to, uint256 amt) external returns (bool) {
        allowance[from][msg.sender] -= amt;
        balanceOf[from] -= amt;
        unchecked { balanceOf[to] += amt; }
        emit Transfer(from, to, amt);
        return true;
    }
}

/// @title SSTORE2PQKeyRegistry — Stores 1,952-byte ML-DSA-65 public keys once as SSTORE2 runtime bytecode
contract SSTORE2PQKeyRegistry {
    mapping(bytes32 => address) public pointerOf;
    event PubkeyRegistered(bytes32 indexed keyId, address indexed pointer);

    error InvalidPubkeyLength();
    error KeyAlreadyRegistered();
    error SSTORE2DeployFailed();

    function registerPubkey(bytes calldata pubkey) external returns (bytes32 keyId, address ptr) {
        if (pubkey.length != 1952) revert InvalidPubkeyLength();
        keyId = keccak256(pubkey);
        if (pointerOf[keyId] != address(0)) revert KeyAlreadyRegistered();
        bytes memory code = abi.encodePacked(hex"6107a180600a3d393df300", pubkey);
        assembly { ptr := create(0, add(code, 0x20), mload(code)) }
        if (ptr == address(0)) revert SSTORE2DeployFailed();
        pointerOf[keyId] = ptr;
        emit PubkeyRegistered(keyId, ptr);
    }
}

/// @title PQRfqSwapDesk — Two-Sided Post-Quantum Gasless RFQ / OTC Atomic Swap Desk
contract PQRfqSwapDesk {
    struct MakerOrder {
        bytes32 makerKeyId;
        uint256 totalBaseAmount;
        uint256 totalQuoteAmount;
        uint256 maxRelayerFee;
        uint256 orderNonce;
        uint256 deadline;
    }

    struct TakerQuote {
        bytes32 takerKeyId;
        bytes32 orderHash;
        uint256 fillBaseAmount;
        uint256 maxQuoteAmount;
        uint256 takerNonce;
        uint256 deadline;
    }

    IERC20 internal immutable baseToken;
    IERC20 internal immutable quoteToken;
    SSTORE2PQKeyRegistry internal immutable registry;
    bytes32 public immutable guardianPubkeyHash;

    mapping(bytes32 => uint256) public baseBalance;
    mapping(bytes32 => uint256) public quoteBalance;
    mapping(bytes32 => uint256) public filledBase;
    mapping(bytes32 => bool) public cancelledOrders;
    mapping(bytes32 => mapping(uint256 => bool)) internal usedTakerNonces;
    mapping(bytes32 => uint256) internal withdrawNonces;
    mapping(bytes32 => bool) public revokedKeys;

    bool public deskFrozen;
    uint256 public guardianNonce;
    uint256 public totalSettlements;

    event RfqSettled(bytes32 indexed orderHash, uint256 fillBase, uint256 quoteAmt, uint256 relayerFee, bool sstore2);
    event OrderCancelledEvent(bytes32 indexed orderHash);
    event DeskFrozenEvent(uint256 indexed nonce);
    event DeskUnfrozenAndKeyRevoked(bytes32 indexed revokedKeyId, uint256 indexed nonce);
    event PQVerifyGas(bytes32 indexed tag, uint256 precompileGas);

    error ZeroAmount();
    error TransferFailed();
    error DeskFrozen();
    error DeskStateError();
    error KeyRevoked();
    error KeyNotRegistered();
    error OrderExpired();
    error OrderHashMismatch();
    error OrderCancelled();
    error ExceedsOrderRemaining();
    error TakerNonceAlreadyUsed();
    error RelayerFeeExceedsCap();
    error SlippageExceeded();
    error InsufficientBalance();
    error InvalidPubkey();
    error InvalidMakerSignature();
    error InvalidTakerSignature();
    error InvalidNonce();
    error InvalidSLHDSAPubkey();
    error InvalidSLHDSASignature();

    constructor(address _base, address _quote, address _registry, bytes32 _guardianHash) {
        baseToken = IERC20(_base);
        quoteToken = IERC20(_quote);
        registry = SSTORE2PQKeyRegistry(_registry);
        guardianPubkeyHash = _guardianHash;
    }

    function _hashMakerOrder(MakerOrder calldata o) internal view returns (bytes32 h) {
        bytes32 tag = "XONE_W27_MAKER_ORDER_V1";
        assembly {
            let p := mload(0x40)
            mstore(p, tag)
            mstore(add(p, 0x20), chainid())
            mstore(add(p, 0x40), address())
            calldatacopy(add(p, 0x60), o, 0xc0)
            h := keccak256(p, 0x120)
        }
    }

    function _hashTakerQuote(TakerQuote calldata q) internal view returns (bytes32 h) {
        bytes32 tag = "XONE_W27_TAKER_QUOTE_V1";
        assembly {
            let p := mload(0x40)
            mstore(p, tag)
            mstore(add(p, 0x20), chainid())
            mstore(add(p, 0x40), address())
            calldatacopy(add(p, 0x60), q, 0xc0)
            h := keccak256(p, 0x120)
        }
    }

    function _ptr(bytes32 keyId) internal view returns (address ptr) {
        ptr = registry.pointerOf(keyId);
        if (ptr == address(0)) revert KeyNotRegistered();
    }

    function _mldsaPtr(address ptr, bytes calldata sig, bytes32 digest) internal view returns (bool ok, uint256 vg) {
        if (sig.length != 3309) return (false, 0);
        assembly {
            let buf := mload(0x40)
            extcodecopy(ptr, buf, 1, 1952)
            calldatacopy(add(buf, 1952), sig.offset, 3309)
            mstore(add(buf, 5261), digest)
            let g0 := gas()
            let s := staticcall(gas(), 0x0113, buf, 5293, 0x00, 0x20)
            vg := sub(g0, gas())
            ok := and(and(s, eq(returndatasize(), 0x20)), eq(mload(0x00), 1))
        }
    }

    function _mldsaRaw(bytes calldata pk, bytes calldata sig, bytes32 digest) internal view returns (bool ok, uint256 vg) {
        if (pk.length != 1952 || sig.length != 3309) return (false, 0);
        assembly {
            let buf := mload(0x40)
            calldatacopy(buf, pk.offset, 1952)
            calldatacopy(add(buf, 1952), sig.offset, 3309)
            mstore(add(buf, 5261), digest)
            let g0 := gas()
            let s := staticcall(gas(), 0x0113, buf, 5293, 0x00, 0x20)
            vg := sub(g0, gas())
            ok := and(and(s, eq(returndatasize(), 0x20)), eq(mload(0x00), 1))
        }
    }

    function depositBase(bytes32 keyId, uint256 amount) external {
        if (keyId == bytes32(0) || amount == 0) revert ZeroAmount();
        if (!baseToken.transferFrom(msg.sender, address(this), amount)) revert TransferFailed();
        baseBalance[keyId] += amount;
    }

    function depositQuote(bytes32 keyId, uint256 amount) external {
        if (keyId == bytes32(0) || amount == 0) revert ZeroAmount();
        if (!quoteToken.transferFrom(msg.sender, address(this), amount)) revert TransferFailed();
        quoteBalance[keyId] += amount;
    }

    function withdraw(
        bytes32 keyId, bool isBase, address to, uint256 amount, uint256 nonce, uint256 deadline, bytes calldata sig
    ) external {
        if (deskFrozen) revert DeskFrozen();
        if (revokedKeys[keyId]) revert KeyRevoked();
        if (block.timestamp > deadline) revert OrderExpired();
        if (nonce != withdrawNonces[keyId]) revert InvalidNonce();
        mapping(bytes32 => uint256) storage m = isBase ? baseBalance : quoteBalance;
        if (m[keyId] < amount) revert InsufficientBalance();
        bytes32 d = keccak256(abi.encode(bytes32("XONE_W27_WITHDRAW_V1"), block.chainid, address(this), keyId, isBase, to, amount, nonce, deadline));
        (bool ok, uint256 vg) = _mldsaPtr(_ptr(keyId), sig, d);
        if (!ok) revert InvalidMakerSignature();
        withdrawNonces[keyId] = nonce + 1;
        unchecked { m[keyId] -= amount; }
        if (!(isBase ? baseToken : quoteToken).transfer(to, amount)) revert TransferFailed();
        emit PQVerifyGas("WITHDRAW_MLDSA65", vg);
    }

    function settleRfqRaw(
        MakerOrder calldata order,
        TakerQuote calldata quote,
        uint256 relayerFee,
        bytes calldata makerPubkey,
        bytes calldata makerSig,
        bytes calldata takerPubkey,
        bytes calldata takerSig
    ) external {
        (bytes32 orderHash, uint256 quoteAmount) = _precheck(order, quote, relayerFee);
        if (makerPubkey.length != 1952 || keccak256(makerPubkey) != order.makerKeyId) revert InvalidPubkey();
        if (takerPubkey.length != 1952 || keccak256(takerPubkey) != quote.takerKeyId) revert InvalidPubkey();
        (bool okM, uint256 vgM) = _mldsaRaw(makerPubkey, makerSig, orderHash);
        if (!okM) revert InvalidMakerSignature();
        (bool okT, uint256 vgT) = _mldsaRaw(takerPubkey, takerSig, _hashTakerQuote(quote));
        if (!okT) revert InvalidTakerSignature();
        _commit(order, quote, orderHash, quoteAmount, relayerFee, vgM, vgT, false);
    }

    function settleRfqSSTORE2(
        MakerOrder calldata order,
        TakerQuote calldata quote,
        uint256 relayerFee,
        bytes calldata makerSig,
        bytes calldata takerSig
    ) external {
        (bytes32 orderHash, uint256 quoteAmount) = _precheck(order, quote, relayerFee);
        (bool okM, uint256 vgM) = _mldsaPtr(_ptr(order.makerKeyId), makerSig, orderHash);
        if (!okM) revert InvalidMakerSignature();
        (bool okT, uint256 vgT) = _mldsaPtr(_ptr(quote.takerKeyId), takerSig, _hashTakerQuote(quote));
        if (!okT) revert InvalidTakerSignature();
        _commit(order, quote, orderHash, quoteAmount, relayerFee, vgM, vgT, true);
    }

    function _precheck(MakerOrder calldata order, TakerQuote calldata quote, uint256 relayerFee)
        internal view returns (bytes32 orderHash, uint256 quoteAmount)
    {
        if (deskFrozen) revert DeskFrozen();
        if (revokedKeys[order.makerKeyId] || revokedKeys[quote.takerKeyId]) revert KeyRevoked();
        if (block.timestamp > order.deadline || block.timestamp > quote.deadline) revert OrderExpired();
        if (order.totalBaseAmount == 0 || order.totalQuoteAmount == 0 || quote.fillBaseAmount == 0) revert ZeroAmount();

        orderHash = _hashMakerOrder(order);
        if (quote.orderHash != orderHash) revert OrderHashMismatch();
        if (cancelledOrders[orderHash]) revert OrderCancelled();
        if (filledBase[orderHash] + quote.fillBaseAmount > order.totalBaseAmount) revert ExceedsOrderRemaining();
        if (usedTakerNonces[quote.takerKeyId][quote.takerNonce]) revert TakerNonceAlreadyUsed();
        if (relayerFee > order.maxRelayerFee) revert RelayerFeeExceedsCap();

        quoteAmount = (quote.fillBaseAmount * order.totalQuoteAmount) / order.totalBaseAmount;
        if (quoteAmount == 0 || quoteAmount > quote.maxQuoteAmount || relayerFee > quoteAmount) revert SlippageExceeded();
        if (baseBalance[order.makerKeyId] < quote.fillBaseAmount || quoteBalance[quote.takerKeyId] < quoteAmount) revert InsufficientBalance();
    }

    function _commit(
        MakerOrder calldata order,
        TakerQuote calldata quote,
        bytes32 orderHash,
        uint256 quoteAmount,
        uint256 relayerFee,
        uint256 vgM,
        uint256 vgT,
        bool usedSstore2
    ) internal {
        filledBase[orderHash] += quote.fillBaseAmount;
        usedTakerNonces[quote.takerKeyId][quote.takerNonce] = true;
        unchecked {
            baseBalance[order.makerKeyId] -= quote.fillBaseAmount;
            baseBalance[quote.takerKeyId] += quote.fillBaseAmount;
            quoteBalance[quote.takerKeyId] -= quoteAmount;
            quoteBalance[order.makerKeyId] += (quoteAmount - relayerFee);
        }
        if (relayerFee > 0 && !quoteToken.transfer(msg.sender, relayerFee)) revert TransferFailed();
        totalSettlements += 1;

        emit PQVerifyGas("MAKER_MLDSA65", vgM);
        emit PQVerifyGas("TAKER_MLDSA65", vgT);
        emit RfqSettled(orderHash, quote.fillBaseAmount, quoteAmount, relayerFee, usedSstore2);
    }

    function cancelOrderWithSSTORE2(MakerOrder calldata order, bytes calldata makerSig) external {
        if (deskFrozen) revert DeskFrozen();
        if (revokedKeys[order.makerKeyId]) revert KeyRevoked();
        bytes32 orderHash = _hashMakerOrder(order);
        if (cancelledOrders[orderHash]) revert OrderCancelled();
        bytes32 d = keccak256(abi.encode(bytes32("XONE_W27_CANCEL_V1"), block.chainid, address(this), orderHash, order.makerKeyId));
        (bool ok, uint256 vg) = _mldsaPtr(_ptr(order.makerKeyId), makerSig, d);
        if (!ok) revert InvalidMakerSignature();
        cancelledOrders[orderHash] = true;
        emit PQVerifyGas("CANCEL_MLDSA65", vg);
        emit OrderCancelledEvent(orderHash);
    }

    function emergencyFreezeDesk(uint256 nonce, uint256 deadline, bytes calldata slhPubkey, bytes calldata slhSig) external {
        if (deskFrozen) revert DeskStateError();
        uint256 vg = _verifyGuardian("XONE_W27_FREEZE_V1", bytes32(0), nonce, deadline, slhPubkey, slhSig);
        deskFrozen = true;
        emit PQVerifyGas("FREEZE_SLHDSA", vg);
        emit DeskFrozenEvent(nonce);
    }

    function unfreezeAndRevokeKey(bytes32 compromisedKeyId, uint256 nonce, uint256 deadline, bytes calldata slhPubkey, bytes calldata slhSig) external {
        if (!deskFrozen) revert DeskStateError();
        uint256 vg = _verifyGuardian("XONE_W27_UNFREEZE_REVOKE_V1", compromisedKeyId, nonce, deadline, slhPubkey, slhSig);
        deskFrozen = false;
        if (compromisedKeyId != bytes32(0)) revokedKeys[compromisedKeyId] = true;
        emit PQVerifyGas("UNFREEZE_REVOKE_SLHDSA", vg);
        emit DeskUnfrozenAndKeyRevoked(compromisedKeyId, nonce);
    }

    function _verifyGuardian(
        bytes32 tag, bytes32 keyId, uint256 nonce, uint256 deadline, bytes calldata pk, bytes calldata sig
    ) internal returns (uint256 vg) {
        if (nonce != guardianNonce) revert InvalidNonce();
        if (block.timestamp > deadline) revert OrderExpired();
        if (pk.length != 32 || keccak256(pk) != guardianPubkeyHash) revert InvalidSLHDSAPubkey();
        if (sig.length != 7856) revert InvalidSLHDSASignature();
        bytes32 d = keccak256(abi.encode(tag, block.chainid, address(this), keyId, nonce, deadline));
        bool ok;
        assembly {
            let buf := mload(0x40)
            calldatacopy(buf, pk.offset, 32)
            calldatacopy(add(buf, 32), sig.offset, 7856)
            mstore(add(buf, 7888), d)
            let g0 := gas()
            let s := staticcall(gas(), 0x0115, buf, 7920, 0x00, 0x20)
            vg := sub(g0, gas())
            ok := and(and(s, eq(returndatasize(), 0x20)), eq(mload(0x00), 1))
        }
        if (!ok) revert InvalidSLHDSASignature();
        guardianNonce = nonce + 1;
    }
}
