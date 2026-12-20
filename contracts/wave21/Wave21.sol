// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

/// @dev PQ precompile verification. Input layout: publicKey || signature || message (32-byte digest).
///      0x0113 = VERIFY_MLDSA65 (FIPS 204, pk 1,952 B, sig 3,309 B)
///      0x0115 = VERIFY_SLHDSA_SHA2_128S (FIPS 205, pk 32 B, sig 7,856 B)
///      Uses the high-level staticcall return buffer (safe under solc 0.8.28 --via-ir; no mload(0x00)
///      assumption after staticcall).
library PQVerify {
    address internal constant MLDSA65 = address(0x0113);
    address internal constant SLHDSA128S = address(0x0115);

    function verifyPQ(uint8 scheme, bytes calldata pk, bytes calldata sig, bytes32 digest)
        internal
        view
        returns (bool valid, uint256 precompileGas)
    {
        address pc;
        if (scheme == 1) {
            if (pk.length != 1952 || sig.length != 3309) return (false, 0);
            pc = MLDSA65;
        } else if (scheme == 2) {
            if (pk.length != 32 || sig.length != 7856) return (false, 0);
            pc = SLHDSA128S;
        } else {
            return (false, 0);
        }
        bytes memory payload = bytes.concat(pk, sig, digest);
        uint256 g0 = gasleft();
        (bool ok, bytes memory ret) = pc.staticcall(payload);
        precompileGas = g0 - gasleft();
        valid = ok && ret.length == 32 && abi.decode(ret, (uint256)) == 1;
    }
}

interface IGuardedProxy {
    function upgradeTo(address newImpl) external;
}

interface IGuardedToken {
    function mint(address to, uint256 amount) external;
    function sweepTreasury(address to, uint256 amount) external;
}

/// @title PQProtocolGuard — post-quantum protocol admin guard
/// @notice Privileged protocol actions (UUPS upgrade, mint, treasury sweep) require TWO factors:
///         the classical admin EOA as msg.sender AND a valid ML-DSA-65 (0x0113) signature from the
///         registered admin PQ key over a domain-separated digest. A hash-based SLH-DSA-SHA2-128s
///         (0x0115) emergency guardian key can freeze the protocol and rotate the admin, relayed by anyone.
contract PQProtocolGuard {
    bytes32 public constant DOMAIN = keccak256("XONE-5051-W21-PROTOCOL-GUARD");
    bytes32 public constant ACTION_UPGRADE = keccak256("XONE-5051-W21-UPGRADE");
    bytes32 public constant ACTION_MINT = keccak256("XONE-5051-W21-MINT");
    bytes32 public constant ACTION_SWEEP = keccak256("XONE-5051-W21-TREASURY-SWEEP");
    bytes32 public constant ACTION_FREEZE = keccak256("XONE-5051-W21-EMERGENCY-FREEZE");
    bytes32 public constant ACTION_UNFREEZE_ROTATE = keccak256("XONE-5051-W21-UNFREEZE-ROTATE");

    address public adminEOA;
    bytes32 public mldsaPubkeyHash;          // keccak256 of the 1,952 B ML-DSA-65 admin public key
    bytes32 public slhdsaGuardianPubkeyHash; // keccak256 of the 32 B SLH-DSA-SHA2-128s guardian public key
    uint256 public nonce;
    bool public frozen;

    event GuardActionExecuted(
        bytes32 indexed actionTag, address indexed target, address indexed sender, uint256 nonce, bytes32 digest, uint256 precompileGas
    );
    event ProtocolFrozenSet(bool frozen, address indexed relayer, uint256 nonce, uint256 precompileGas);
    event AdminRotated(address indexed oldAdmin, address indexed newAdmin, bytes32 oldMldsaKeyHash, bytes32 newMldsaKeyHash, uint256 nonce, uint256 precompileGas);

    error NotAdmin(address sender, address admin);
    error ProtocolFrozen();
    error NotFrozen();
    error DeadlineExpired(uint256 deadline, uint256 nowTs);
    error MLDSAKeyMismatch();
    error InvalidMLDSASignature();
    error SLHDSAKeyMismatch();
    error InvalidSLHDSASignature();
    error ZeroAddress();

    constructor(address _adminEOA, bytes32 _mldsaPubkeyHash, bytes32 _slhdsaGuardianPubkeyHash) {
        if (_adminEOA == address(0)) revert ZeroAddress();
        adminEOA = _adminEOA;
        mldsaPubkeyHash = _mldsaPubkeyHash;
        slhdsaGuardianPubkeyHash = _slhdsaGuardianPubkeyHash;
    }

    /// @notice Domain-separated digest binding chain, guard, action, target, params, nonce and deadline.
    function actionDigest(bytes32 actionTag, address target, bytes32 paramsHash, uint256 _nonce, uint256 deadline)
        public
        view
        returns (bytes32)
    {
        return keccak256(abi.encode(DOMAIN, block.chainid, address(this), actionTag, target, paramsHash, _nonce, deadline));
    }

    function _dualAuth(bytes32 actionTag, address target, bytes32 paramsHash, uint256 deadline, bytes calldata pk, bytes calldata sig)
        internal
        returns (uint256 n, bytes32 digest, uint256 pg)
    {
        if (frozen) revert ProtocolFrozen();
        if (msg.sender != adminEOA) revert NotAdmin(msg.sender, adminEOA);
        if (block.timestamp > deadline) revert DeadlineExpired(deadline, block.timestamp);
        if (keccak256(pk) != mldsaPubkeyHash) revert MLDSAKeyMismatch();
        n = nonce;
        digest = actionDigest(actionTag, target, paramsHash, n, deadline);
        bool ok;
        (ok, pg) = PQVerify.verifyPQ(1, pk, sig, digest);
        if (!ok) revert InvalidMLDSASignature();
        nonce = n + 1;
    }

    function executeUpgrade(address proxy, address newImpl, uint256 deadline, bytes calldata mldsaPubkey, bytes calldata mldsaSig)
        external
    {
        (uint256 n, bytes32 d, uint256 pg) =
            _dualAuth(ACTION_UPGRADE, proxy, keccak256(abi.encode(newImpl)), deadline, mldsaPubkey, mldsaSig);
        IGuardedProxy(proxy).upgradeTo(newImpl);
        emit GuardActionExecuted(ACTION_UPGRADE, proxy, msg.sender, n, d, pg);
    }

    function executeMint(address token, address to, uint256 amount, uint256 deadline, bytes calldata mldsaPubkey, bytes calldata mldsaSig)
        external
    {
        (uint256 n, bytes32 d, uint256 pg) =
            _dualAuth(ACTION_MINT, token, keccak256(abi.encode(to, amount)), deadline, mldsaPubkey, mldsaSig);
        IGuardedToken(token).mint(to, amount);
        emit GuardActionExecuted(ACTION_MINT, token, msg.sender, n, d, pg);
    }

    function executeTreasurySweep(address token, address to, uint256 amount, uint256 deadline, bytes calldata mldsaPubkey, bytes calldata mldsaSig)
        external
    {
        (uint256 n, bytes32 d, uint256 pg) =
            _dualAuth(ACTION_SWEEP, token, keccak256(abi.encode(to, amount)), deadline, mldsaPubkey, mldsaSig);
        IGuardedToken(token).sweepTreasury(to, amount);
        emit GuardActionExecuted(ACTION_SWEEP, token, msg.sender, n, d, pg);
    }

    function _guardianAuth(bytes32 actionTag, address target, bytes32 paramsHash, uint256 deadline, bytes calldata pk, bytes calldata sig)
        internal
        returns (uint256 n, uint256 pg)
    {
        if (block.timestamp > deadline) revert DeadlineExpired(deadline, block.timestamp);
        if (keccak256(pk) != slhdsaGuardianPubkeyHash) revert SLHDSAKeyMismatch();
        n = nonce;
        bytes32 digest = actionDigest(actionTag, target, paramsHash, n, deadline);
        bool ok;
        (ok, pg) = PQVerify.verifyPQ(2, pk, sig, digest);
        if (!ok) revert InvalidSLHDSASignature();
        nonce = n + 1;
    }

    /// @notice Break-glass freeze, authorized only by the SLH-DSA-SHA2-128s guardian signature; anyone may relay.
    function emergencyFreeze(uint256 deadline, bytes calldata slhdsaPubkey, bytes calldata slhdsaSig) external {
        (uint256 n, uint256 pg) = _guardianAuth(ACTION_FREEZE, address(this), bytes32(0), deadline, slhdsaPubkey, slhdsaSig);
        frozen = true;
        emit ProtocolFrozenSet(true, msg.sender, n, pg);
    }

    /// @notice Break-glass recovery: clears the freeze and rotates admin EOA + ML-DSA-65 admin key.
    function unfreezeAndRotate(
        address newAdmin,
        bytes32 newMldsaPubkeyHash,
        uint256 deadline,
        bytes calldata slhdsaPubkey,
        bytes calldata slhdsaSig
    ) external {
        if (!frozen) revert NotFrozen();
        if (newAdmin == address(0)) revert ZeroAddress();
        (uint256 n, uint256 pg) =
            _guardianAuth(ACTION_UNFREEZE_ROTATE, newAdmin, newMldsaPubkeyHash, deadline, slhdsaPubkey, slhdsaSig);
        address oldAdmin = adminEOA;
        bytes32 oldKey = mldsaPubkeyHash;
        frozen = false;
        adminEOA = newAdmin;
        mldsaPubkeyHash = newMldsaPubkeyHash;
        emit ProtocolFrozenSet(false, msg.sender, n, pg);
        emit AdminRotated(oldAdmin, newAdmin, oldKey, newMldsaPubkeyHash, n, pg);
    }
}

/// @title PQGuardedProxy — minimal EIP-1967 proxy whose upgrades are reachable only through the guard
contract PQGuardedProxy {
    bytes32 internal constant IMPLEMENTATION_SLOT = 0x360894a13ba1a3210667c828492db98dca3e2076cc3735a920a3ca505d382bbc;

    constructor(address impl, address guard_, uint256 feeBps) {
        bytes32 slot = IMPLEMENTATION_SLOT;
        assembly {
            sstore(slot, impl)
            sstore(0, guard_) // ProtocolImpl storage slot 0 = guard
            sstore(1, feeBps) // ProtocolImpl storage slot 1 = protocolFeeBps
        }
    }

    function implementation() external view returns (address impl) {
        bytes32 slot = IMPLEMENTATION_SLOT;
        assembly {
            impl := sload(slot)
        }
    }

    fallback() external payable {
        _delegate();
    }

    receive() external payable {
        _delegate();
    }

    function _delegate() internal {
        bytes32 slot = IMPLEMENTATION_SLOT;
        assembly {
            let impl := sload(slot)
            calldatacopy(0, 0, calldatasize())
            let ok := delegatecall(gas(), impl, 0, calldatasize(), 0, 0)
            returndatacopy(0, 0, returndatasize())
            switch ok
            case 0 { revert(0, returndatasize()) }
            default { return(0, returndatasize()) }
        }
    }
}

/// @dev Shared storage layout (slots 0, 1) for both implementation versions.
abstract contract ProtocolImplBase {
    address public guard;          // slot 0
    uint256 public protocolFeeBps; // slot 1

    bytes32 internal constant IMPLEMENTATION_SLOT = 0x360894a13ba1a3210667c828492db98dca3e2076cc3735a920a3ca505d382bbc;

    event Upgraded(address indexed implementation);

    error NotGuard(address sender, address guard);
    error NotDelegatedCall();

    modifier onlyGuard() {
        if (msg.sender != guard) revert NotGuard(msg.sender, guard);
        _;
    }

    function version() external pure virtual returns (uint256);

    function upgradeTo(address newImpl) external onlyGuard {
        // Refuse to run on the implementation contract itself; only meaningful through the proxy.
        bytes32 slot = IMPLEMENTATION_SLOT;
        address current;
        assembly {
            current := sload(slot)
        }
        if (current == address(0)) revert NotDelegatedCall();
        assembly {
            sstore(slot, newImpl)
        }
        emit Upgraded(newImpl);
    }
}

contract ProtocolImplV1 is ProtocolImplBase {
    function version() external pure override returns (uint256) {
        return 1;
    }
}

contract ProtocolImplV2 is ProtocolImplBase {
    function version() external pure override returns (uint256) {
        return 2;
    }

    /// @notice New V2 feature: guard-only fee update.
    function setProtocolFeeBps(uint256 bps) external onlyGuard {
        protocolFeeBps = bps;
    }
}

/// @title PQGuardedToken — ERC-20 whose mint and treasury sweep are reachable only through the guard
contract PQGuardedToken {
    string public constant name = "Wave21 Guarded Token";
    string public constant symbol = "W21T";
    uint8 public constant decimals = 18;
    address public immutable guard;
    uint256 public totalSupply;
    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);
    event TreasurySwept(address indexed to, uint256 amount);

    error NotGuard(address sender, address guard);
    error InsufficientBalance();

    modifier onlyGuard() {
        if (msg.sender != guard) revert NotGuard(msg.sender, guard);
        _;
    }

    /// @param initialHolder receives `initialSupply` for the classical-only baseline transfer test.
    constructor(address guard_, address initialHolder, uint256 initialSupply) {
        guard = guard_;
        _mint(initialHolder, initialSupply);
    }

    function mint(address to, uint256 amount) external onlyGuard {
        _mint(to, amount);
    }

    /// @notice Moves tokens out of the guard (treasury) balance.
    function sweepTreasury(address to, uint256 amount) external onlyGuard {
        _transfer(guard, to, amount);
        emit TreasurySwept(to, amount);
    }

    /// @notice Classical-only ERC-20 transfer baseline (identical logic to transfer()).
    function directTransfer(address to, uint256 amount) external returns (bool) {
        _transfer(msg.sender, to, amount);
        return true;
    }

    function transfer(address to, uint256 amount) external returns (bool) {
        _transfer(msg.sender, to, amount);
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

    function _mint(address to, uint256 amount) internal {
        totalSupply += amount;
        balanceOf[to] += amount;
        emit Transfer(address(0), to, amount);
    }

    function _transfer(address from, address to, uint256 amount) internal {
        if (balanceOf[from] < amount) revert InsufficientBalance();
        balanceOf[from] -= amount;
        balanceOf[to] += amount;
        emit Transfer(from, to, amount);
    }
}
