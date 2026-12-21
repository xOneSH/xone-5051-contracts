// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

/// @title SSTORE2PQKeyRegistry — Stores 1,952-byte ML-DSA-65 public keys once as SSTORE2 runtime bytecode with revocation
contract SSTORE2PQKeyRegistry {
    mapping(bytes32 => address) public pointerOf;
    mapping(bytes32 => address) public ownerOf;
    mapping(bytes32 => bool) public keyRevoked;

    event PubkeyRegistered(bytes32 indexed keyId, address indexed pointer, address indexed owner);
    event PubkeyRevoked(bytes32 indexed keyId, address indexed owner);

    error InvalidPubkeyLength();
    error KeyAlreadyRegistered();
    error SSTORE2DeployFailed();
    error KeyNotRegistered();
    error KeyRevoked();
    error NotKeyOwner();

    function registerPubkey(bytes calldata pubkey) external returns (bytes32 keyId, address ptr) {
        if (pubkey.length != 1952) revert InvalidPubkeyLength();
        keyId = keccak256(pubkey);
        if (pointerOf[keyId] != address(0)) revert KeyAlreadyRegistered();
        // Initcode: PUSH2 0x07a1 (1953) DUP1 PUSH1 0x0a RETURNDATASIZE CODECOPY RETURNDATASIZE RETURN | 0x00 (STOP) || pubkey
        bytes memory code = abi.encodePacked(hex"6107a180600a3d393df300", pubkey);
        assembly {
            ptr := create(0, add(code, 0x20), mload(code))
        }
        if (ptr == address(0)) revert SSTORE2DeployFailed();
        pointerOf[keyId] = ptr;
        ownerOf[keyId] = msg.sender;
        emit PubkeyRegistered(keyId, ptr, msg.sender);
    }

    function revokePubkey(bytes32 keyId) external {
        if (pointerOf[keyId] == address(0)) revert KeyNotRegistered();
        if (ownerOf[keyId] != msg.sender) revert NotKeyOwner();
        keyRevoked[keyId] = true;
        emit PubkeyRevoked(keyId, msg.sender);
    }

    function resolvePointer(bytes32 keyId) external view returns (address ptr) {
        ptr = pointerOf[keyId];
        if (ptr == address(0)) revert KeyNotRegistered();
        if (keyRevoked[keyId]) revert KeyRevoked();
    }
}

/// @title PQFiatToken — Post-Quantum Regulated Fiat-Backed Stablecoin (W29USD)
/// @notice Drop-in EIP-3009-style gasless PQ authorizations (Raw vs SSTORE2 ML-DSA-65 0x0113),
///         role-scoped ML-DSA-65 minter quotas, compliance freeze/pause, and SLH-DSA-SHA2-128s (0x0115) break-glass master controller.
contract PQFiatToken {
    string public constant name = "Wave 29 PQ Regulated USD";
    string public constant symbol = "W29USD";
    uint8 public constant decimals = 6;

    bytes32 public constant DOMAIN_TYPEHASH =
        keccak256("PQFiatTokenDomain(string name,string version,uint256 chainId,address verifyingContract)");
    bytes32 public constant TRANSFER_WITH_PQ_AUTH_TYPEHASH =
        keccak256("TransferWithPQAuth(address from,address to,uint256 value,uint256 validAfter,uint256 validBefore,bytes32 nonce)");
    bytes32 public constant RECEIVE_WITH_PQ_AUTH_TYPEHASH =
        keccak256("ReceiveWithPQAuth(address from,address to,uint256 value,uint256 validAfter,uint256 validBefore,bytes32 nonce)");
    bytes32 public constant CANCEL_PQ_AUTH_TYPEHASH =
        keccak256("CancelPQAuth(address authorizer,bytes32 nonce)");
    bytes32 public constant MINT_WITH_PQ_AUTH_TYPEHASH =
        keccak256("MintWithPQAuth(bytes32 minterKeyHash,address to,uint256 amount,bytes32 nonce,uint256 deadline)");
    bytes32 public constant BURN_WITH_PQ_AUTH_TYPEHASH =
        keccak256("BurnWithPQAuth(bytes32 minterKeyHash,address from,uint256 amount,bytes32 nonce,uint256 deadline)");
    bytes32 public constant CONFIGURE_MINTER_SLH_TYPEHASH =
        keccak256("ConfigureMinterSLH(bytes32 minterKeyHash,uint256 allowance,uint256 masterNonce,uint256 deadline)");
    bytes32 public constant REVOKE_MINTER_SLH_TYPEHASH =
        keccak256("RevokeMinterSLH(bytes32 minterKeyHash,uint256 masterNonce,uint256 deadline)");
    bytes32 public constant SET_FROZEN_SLH_TYPEHASH =
        keccak256("SetFrozenSLH(address account,bool frozen,uint256 masterNonce,uint256 deadline)");
    bytes32 public constant SET_PAUSED_SLH_TYPEHASH =
        keccak256("SetPausedSLH(bool paused,uint256 masterNonce,uint256 deadline)");

    uint8 internal constant AUTH_UNUSED = 0;
    uint8 internal constant AUTH_USED = 1;
    uint8 internal constant AUTH_CANCELLED = 2;

    SSTORE2PQKeyRegistry public immutable registry;
    bytes32 public immutable masterSlhPubkeyHash;
    bytes32 public immutable DOMAIN_SEPARATOR;

    uint256 public totalSupply;
    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    mapping(address => bytes32) public pqKeyOf;
    mapping(address => mapping(bytes32 => uint8)) public authorizationState;

    mapping(bytes32 => bool) public isMinter;
    mapping(bytes32 => uint256) public minterAllowance;
    mapping(bytes32 => mapping(bytes32 => bool)) public minterNonceUsed;

    mapping(address => bool) public frozen;
    bool public paused;
    uint256 public masterNonce;

    uint256 public totalPQAuthTransfers;
    uint256 public totalPQAuthCancellations;
    uint256 public totalMints;
    uint256 public totalBurns;

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);
    event PQKeyBound(address indexed account, bytes32 indexed keyId);
    event AuthorizationUsed(address indexed authorizer, bytes32 indexed nonce);
    event AuthorizationCanceled(address indexed authorizer, bytes32 indexed nonce);
    event MintedWithPQAuth(bytes32 indexed minterKeyHash, address indexed to, uint256 amount, bytes32 indexed nonce);
    event BurnedWithPQAuth(bytes32 indexed minterKeyHash, address indexed from, uint256 amount, bytes32 indexed nonce);
    event MinterConfigured(bytes32 indexed minterKeyHash, uint256 allowance, uint256 masterNonce);
    event MinterRevoked(bytes32 indexed minterKeyHash, uint256 masterNonce);
    event AccountFreezeChanged(address indexed account, bool frozen, uint256 masterNonce);
    event PauseChanged(bool paused, uint256 masterNonce);
    event PQVerifyGas(bytes32 indexed tag, uint256 precompileGas);

    error Paused();
    error AccountFrozen(address account);
    error InsufficientBalance();
    error InsufficientAllowance();
    error PQKeyNotBound();
    error PQKeyMismatch();
    error InvalidPQSignature();
    error AuthorizationAlreadyUsed();
    error AuthorizationAlreadyCancelled();
    error AuthorizationNotYetValid();
    error AuthorizationExpired();
    error CallerNotPayee();
    error NotMinter();
    error MinterQuotaExceeded();
    error MinterNonceUsed();
    error DeadlineExpired();
    error InvalidMasterPubkey();
    error InvalidMasterSignature();
    error InvalidMasterNonce();

    constructor(address _registry, bytes32 _masterSlhPubkeyHash) {
        registry = SSTORE2PQKeyRegistry(_registry);
        masterSlhPubkeyHash = _masterSlhPubkeyHash;
        DOMAIN_SEPARATOR = keccak256(
            abi.encode(
                DOMAIN_TYPEHASH,
                keccak256(bytes(name)),
                keccak256(bytes("1")),
                block.chainid,
                address(this)
            )
        );
    }

    // ==================== INTERNAL CRYPTO HELPERS ====================

    function _mldsaRaw(bytes calldata pk, bytes calldata sig, bytes32 digest)
        internal
        view
        returns (bool ok, uint256 vg)
    {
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

    function _mldsaPtr(address ptr, bytes calldata sig, bytes32 digest)
        internal
        view
        returns (bool ok, uint256 vg)
    {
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

    function _verifyMasterSLH(
        bytes32 digest,
        uint256 nonce,
        uint256 deadline,
        bytes calldata masterPk,
        bytes calldata slhSig
    ) internal returns (uint256 vg) {
        if (block.timestamp > deadline) revert DeadlineExpired();
        if (nonce != masterNonce) revert InvalidMasterNonce();
        if (masterPk.length != 32 || keccak256(masterPk) != masterSlhPubkeyHash) revert InvalidMasterPubkey();
        if (slhSig.length != 7856) revert InvalidMasterSignature();
        bool ok;
        assembly {
            let buf := mload(0x40)
            calldatacopy(buf, masterPk.offset, 32)
            calldatacopy(add(buf, 32), slhSig.offset, 7856)
            mstore(add(buf, 7888), digest)
            let g0 := gas()
            let s := staticcall(gas(), 0x0115, buf, 7920, 0x00, 0x20)
            vg := sub(g0, gas())
            ok := and(and(s, eq(returndatasize(), 0x20)), eq(mload(0x00), 1))
        }
        if (!ok) revert InvalidMasterSignature();
        masterNonce = nonce + 1;
    }

    function _checkTransferAllowed(address from, address to) internal view {
        if (paused) revert Paused();
        if (frozen[from]) revert AccountFrozen(from);
        if (frozen[to]) revert AccountFrozen(to);
    }

    function _checkAuthWindowAndNonce(address authorizer, uint256 validAfter, uint256 validBefore, bytes32 nonce)
        internal
        view
    {
        if (block.timestamp <= validAfter) revert AuthorizationNotYetValid();
        if (block.timestamp >= validBefore) revert AuthorizationExpired();
        uint8 st = authorizationState[authorizer][nonce];
        if (st == AUTH_USED) revert AuthorizationAlreadyUsed();
        if (st == AUTH_CANCELLED) revert AuthorizationAlreadyCancelled();
    }

    function _transfer(address from, address to, uint256 amount) internal {
        uint256 bal = balanceOf[from];
        if (bal < amount) revert InsufficientBalance();
        unchecked {
            balanceOf[from] = bal - amount;
            balanceOf[to] += amount;
        }
        emit Transfer(from, to, amount);
    }

    // ==================== PQ KEY BINDING & CLASSICAL ERC-20 ====================

    function bindPQKey(bytes32 keyId) external {
        registry.resolvePointer(keyId);
        pqKeyOf[msg.sender] = keyId;
        emit PQKeyBound(msg.sender, keyId);
    }

    function transfer(address to, uint256 amount) external returns (bool) {
        _checkTransferAllowed(msg.sender, to);
        _transfer(msg.sender, to, amount);
        return true;
    }

    function approve(address spender, uint256 amount) external returns (bool) {
        if (paused) revert Paused();
        if (frozen[msg.sender]) revert AccountFrozen(msg.sender);
        allowance[msg.sender][spender] = amount;
        emit Approval(msg.sender, spender, amount);
        return true;
    }

    function transferFrom(address from, address to, uint256 amount) external returns (bool) {
        _checkTransferAllowed(from, to);
        uint256 allowed = allowance[from][msg.sender];
        if (allowed < amount) revert InsufficientAllowance();
        if (allowed != type(uint256).max) {
            unchecked {
                allowance[from][msg.sender] = allowed - amount;
            }
        }
        _transfer(from, to, amount);
        return true;
    }

    // ==================== GASLESS EIP-3009-STYLE PQ AUTHORIZATIONS ====================

    function transferWithPQAuthRaw(
        address from,
        address to,
        uint256 value,
        uint256 validAfter,
        uint256 validBefore,
        bytes32 nonce,
        bytes calldata pubkey,
        bytes calldata sig
    ) external {
        _checkTransferAllowed(from, to);
        _checkAuthWindowAndNonce(from, validAfter, validBefore, nonce);
        bytes32 boundKey = pqKeyOf[from];
        if (boundKey == bytes32(0)) revert PQKeyNotBound();
        if (pubkey.length != 1952 || keccak256(pubkey) != boundKey) revert PQKeyMismatch();

        bytes32 digest = keccak256(
            abi.encode(TRANSFER_WITH_PQ_AUTH_TYPEHASH, DOMAIN_SEPARATOR, from, to, value, validAfter, validBefore, nonce)
        );
        (bool ok, uint256 vg) = _mldsaRaw(pubkey, sig, digest);
        if (!ok) revert InvalidPQSignature();

        authorizationState[from][nonce] = AUTH_USED;
        totalPQAuthTransfers += 1;
        _transfer(from, to, value);
        emit PQVerifyGas("TRANSFER_AUTH_RAW", vg);
        emit AuthorizationUsed(from, nonce);
    }

    function transferWithPQAuthSSTORE2(
        address from,
        address to,
        uint256 value,
        uint256 validAfter,
        uint256 validBefore,
        bytes32 nonce,
        bytes calldata sig
    ) external {
        _checkTransferAllowed(from, to);
        _checkAuthWindowAndNonce(from, validAfter, validBefore, nonce);
        bytes32 boundKey = pqKeyOf[from];
        if (boundKey == bytes32(0)) revert PQKeyNotBound();
        address ptr = registry.resolvePointer(boundKey);

        bytes32 digest = keccak256(
            abi.encode(TRANSFER_WITH_PQ_AUTH_TYPEHASH, DOMAIN_SEPARATOR, from, to, value, validAfter, validBefore, nonce)
        );
        (bool ok, uint256 vg) = _mldsaPtr(ptr, sig, digest);
        if (!ok) revert InvalidPQSignature();

        authorizationState[from][nonce] = AUTH_USED;
        totalPQAuthTransfers += 1;
        _transfer(from, to, value);
        emit PQVerifyGas("TRANSFER_AUTH_SSTORE2", vg);
        emit AuthorizationUsed(from, nonce);
    }

    function receiveWithPQAuthSSTORE2(
        address from,
        address to,
        uint256 value,
        uint256 validAfter,
        uint256 validBefore,
        bytes32 nonce,
        bytes calldata sig
    ) external {
        if (msg.sender != to) revert CallerNotPayee();
        _checkTransferAllowed(from, to);
        _checkAuthWindowAndNonce(from, validAfter, validBefore, nonce);
        bytes32 boundKey = pqKeyOf[from];
        if (boundKey == bytes32(0)) revert PQKeyNotBound();
        address ptr = registry.resolvePointer(boundKey);

        bytes32 digest = keccak256(
            abi.encode(RECEIVE_WITH_PQ_AUTH_TYPEHASH, DOMAIN_SEPARATOR, from, to, value, validAfter, validBefore, nonce)
        );
        (bool ok, uint256 vg) = _mldsaPtr(ptr, sig, digest);
        if (!ok) revert InvalidPQSignature();

        authorizationState[from][nonce] = AUTH_USED;
        totalPQAuthTransfers += 1;
        _transfer(from, to, value);
        emit PQVerifyGas("RECEIVE_AUTH_SSTORE2", vg);
        emit AuthorizationUsed(from, nonce);
    }

    function cancelPQAuthorizationSSTORE2(
        address authorizer,
        bytes32 nonce,
        bytes calldata sig
    ) external {
        if (paused) revert Paused();
        uint8 st = authorizationState[authorizer][nonce];
        if (st == AUTH_USED) revert AuthorizationAlreadyUsed();
        if (st == AUTH_CANCELLED) revert AuthorizationAlreadyCancelled();
        bytes32 boundKey = pqKeyOf[authorizer];
        if (boundKey == bytes32(0)) revert PQKeyNotBound();
        address ptr = registry.resolvePointer(boundKey);

        bytes32 digest = keccak256(abi.encode(CANCEL_PQ_AUTH_TYPEHASH, DOMAIN_SEPARATOR, authorizer, nonce));
        (bool ok, uint256 vg) = _mldsaPtr(ptr, sig, digest);
        if (!ok) revert InvalidPQSignature();

        authorizationState[authorizer][nonce] = AUTH_CANCELLED;
        totalPQAuthCancellations += 1;
        emit PQVerifyGas("CANCEL_AUTH_SSTORE2", vg);
        emit AuthorizationCanceled(authorizer, nonce);
    }

    // ==================== ROLE-SCOPED ML-DSA-65 MINTER QUOTAS ====================

    function mintWithPQAuthSSTORE2(
        bytes32 minterKeyHash,
        address to,
        uint256 amount,
        bytes32 nonce,
        uint256 deadline,
        bytes calldata sig
    ) external {
        if (paused) revert Paused();
        if (frozen[to]) revert AccountFrozen(to);
        if (block.timestamp > deadline) revert DeadlineExpired();
        if (!isMinter[minterKeyHash]) revert NotMinter();
        if (minterNonceUsed[minterKeyHash][nonce]) revert MinterNonceUsed();
        uint256 rem = minterAllowance[minterKeyHash];
        if (amount > rem) revert MinterQuotaExceeded();
        address ptr = registry.resolvePointer(minterKeyHash);

        bytes32 digest = keccak256(
            abi.encode(MINT_WITH_PQ_AUTH_TYPEHASH, DOMAIN_SEPARATOR, minterKeyHash, to, amount, nonce, deadline)
        );
        (bool ok, uint256 vg) = _mldsaPtr(ptr, sig, digest);
        if (!ok) revert InvalidPQSignature();

        minterNonceUsed[minterKeyHash][nonce] = true;
        unchecked {
            minterAllowance[minterKeyHash] = rem - amount;
        }
        totalSupply += amount;
        balanceOf[to] += amount;
        totalMints += 1;
        emit Transfer(address(0), to, amount);
        emit PQVerifyGas("MINT_AUTH_SSTORE2", vg);
        emit MintedWithPQAuth(minterKeyHash, to, amount, nonce);
    }

    function burnWithPQAuthSSTORE2(
        bytes32 minterKeyHash,
        address from,
        uint256 amount,
        bytes32 nonce,
        uint256 deadline,
        bytes calldata sig
    ) external {
        if (paused) revert Paused();
        if (frozen[from]) revert AccountFrozen(from);
        if (block.timestamp > deadline) revert DeadlineExpired();
        if (!isMinter[minterKeyHash]) revert NotMinter();
        if (minterNonceUsed[minterKeyHash][nonce]) revert MinterNonceUsed();
        uint256 bal = balanceOf[from];
        if (bal < amount) revert InsufficientBalance();
        address ptr = registry.resolvePointer(minterKeyHash);

        bytes32 digest = keccak256(
            abi.encode(BURN_WITH_PQ_AUTH_TYPEHASH, DOMAIN_SEPARATOR, minterKeyHash, from, amount, nonce, deadline)
        );
        (bool ok, uint256 vg) = _mldsaPtr(ptr, sig, digest);
        if (!ok) revert InvalidPQSignature();

        minterNonceUsed[minterKeyHash][nonce] = true;
        unchecked {
            balanceOf[from] = bal - amount;
            totalSupply -= amount;
        }
        totalBurns += 1;
        emit Transfer(from, address(0), amount);
        emit PQVerifyGas("BURN_AUTH_SSTORE2", vg);
        emit BurnedWithPQAuth(minterKeyHash, from, amount, nonce);
    }

    // ==================== SLH-DSA-SHA2-128s BREAK-GLASS MASTER CONTROLLER ====================

    function configureMinterWithSLH(
        bytes32 minterKeyHash,
        uint256 allowance_,
        uint256 nonce,
        uint256 deadline,
        bytes calldata masterPk,
        bytes calldata slhSig
    ) external {
        registry.resolvePointer(minterKeyHash);
        bytes32 digest = keccak256(
            abi.encode(CONFIGURE_MINTER_SLH_TYPEHASH, DOMAIN_SEPARATOR, minterKeyHash, allowance_, nonce, deadline)
        );
        uint256 vg = _verifyMasterSLH(digest, nonce, deadline, masterPk, slhSig);
        isMinter[minterKeyHash] = true;
        minterAllowance[minterKeyHash] = allowance_;
        emit PQVerifyGas("CONFIG_MINTER_SLH", vg);
        emit MinterConfigured(minterKeyHash, allowance_, nonce);
    }

    function revokeMinterWithSLH(
        bytes32 minterKeyHash,
        uint256 nonce,
        uint256 deadline,
        bytes calldata masterPk,
        bytes calldata slhSig
    ) external {
        bytes32 digest = keccak256(
            abi.encode(REVOKE_MINTER_SLH_TYPEHASH, DOMAIN_SEPARATOR, minterKeyHash, nonce, deadline)
        );
        uint256 vg = _verifyMasterSLH(digest, nonce, deadline, masterPk, slhSig);
        isMinter[minterKeyHash] = false;
        minterAllowance[minterKeyHash] = 0;
        emit PQVerifyGas("REVOKE_MINTER_SLH", vg);
        emit MinterRevoked(minterKeyHash, nonce);
    }

    function setFrozenWithSLH(
        address account,
        bool isFrozen,
        uint256 nonce,
        uint256 deadline,
        bytes calldata masterPk,
        bytes calldata slhSig
    ) external {
        bytes32 digest = keccak256(
            abi.encode(SET_FROZEN_SLH_TYPEHASH, DOMAIN_SEPARATOR, account, isFrozen, nonce, deadline)
        );
        uint256 vg = _verifyMasterSLH(digest, nonce, deadline, masterPk, slhSig);
        frozen[account] = isFrozen;
        emit PQVerifyGas("SET_FROZEN_SLH", vg);
        emit AccountFreezeChanged(account, isFrozen, nonce);
    }

    function setPausedWithSLH(
        bool isPaused,
        uint256 nonce,
        uint256 deadline,
        bytes calldata masterPk,
        bytes calldata slhSig
    ) external {
        bytes32 digest = keccak256(
            abi.encode(SET_PAUSED_SLH_TYPEHASH, DOMAIN_SEPARATOR, isPaused, nonce, deadline)
        );
        uint256 vg = _verifyMasterSLH(digest, nonce, deadline, masterPk, slhSig);
        paused = isPaused;
        emit PQVerifyGas("SET_PAUSED_SLH", vg);
        emit PauseChanged(isPaused, nonce);
    }
}
