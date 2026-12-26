// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

/// @title PQPrecompileLib41 — Direct calls to calibrated NIST PQ precompiles on xOne 5051
/// @notice Precompile addresses are passed in by each contract (immutable, constructor-configurable for local dry-runs),
///         defaulting to the live 5051 addresses when the constructor receives address(0).
library PQPrecompileLib41 {
    // 0x0114: ML-DSA-44 (FIPS 204), layout pk(1312) || msg(32) || sig(2420) = 3,764 B
    address internal constant DEFAULT_MLDSA44 = address(0x0114);
    // 0x0113: ML-DSA-65 (FIPS 204), layout pk(1952) || sig(3309) || msg(32) = 5,293 B
    address internal constant DEFAULT_MLDSA65 = address(0x0113);
    // 0x0026: ML-DSA-87 (FIPS 204), layout msg(32) || sig(4627) || pk(2592) = 7,251 B
    address internal constant DEFAULT_MLDSA87 = address(0x0026);
    // 0x0115: SLH-DSA-SHA2-128s (FIPS 205), layout pk(32) || sig(7856) || msg(32) = 7,920 B
    address internal constant DEFAULT_SLHDSA128S = address(0x0115);

    function orDefault(address given, address fallbackAddr) internal pure returns (address) {
        return given == address(0) ? fallbackAddr : given;
    }

    function verifyMLDSA44(address pc, bytes calldata pk, bytes calldata sig, bytes32 digest) internal view returns (bool) {
        if (pk.length != 1312 || sig.length != 2420) return false;
        (bool ok, bytes memory ret) = pc.staticcall(abi.encodePacked(pk, digest, sig));
        return ok && ret.length == 32 && abi.decode(ret, (uint256)) == 1;
    }

    function verifyMLDSA65(address pc, bytes calldata pk, bytes calldata sig, bytes32 digest) internal view returns (bool) {
        if (pk.length != 1952 || sig.length != 3309) return false;
        (bool ok, bytes memory ret) = pc.staticcall(abi.encodePacked(pk, sig, digest));
        return ok && ret.length == 32 && abi.decode(ret, (uint256)) == 1;
    }

    function verifyMLDSA87(address pc, bytes calldata pk, bytes calldata sig, bytes32 digest) internal view returns (bool) {
        if (pk.length != 2592 || sig.length != 4627) return false;
        (bool ok, bytes memory ret) = pc.staticcall(abi.encodePacked(digest, sig, pk));
        return ok && ret.length == 32 && abi.decode(ret, (uint256)) == 1;
    }

    function verifySLHDSA128S(address pc, bytes calldata pk, bytes calldata sig, bytes32 digest) internal view returns (bool) {
        if (pk.length != 32 || sig.length != 7856) return false;
        (bool ok, bytes memory ret) = pc.staticcall(abi.encodePacked(pk, sig, digest));
        return ok && ret.length == 32 && abi.decode(ret, (uint256)) == 1;
    }
}

/// @title W41USD — Minimal 6-decimal stablecoin for alt-gas sponsorship and exit sweeps
contract W41USD {
    string public constant name = "Wave 41 USD";
    string public constant symbol = "W41USD";
    uint8 public constant decimals = 6;

    address public immutable minter;
    uint256 public totalSupply;
    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    error OnlyMinter();
    error ZeroAddress();
    error InsufficientBalance();
        error InsufficientAllowance();

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);

    constructor() {
        minter = address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90);
    }

    function mint(address to, uint256 amount) external {
        if (msg.sender != minter) revert OnlyMinter();
        if (to == address(0)) revert ZeroAddress();
        totalSupply += amount;
        balanceOf[to] += amount;
        emit Transfer(address(0), to, amount);
    }

    function transfer(address to, uint256 amount) external returns (bool) {
        _transfer(msg.sender, to, amount);
        return true;
    }

    function approve(address spender, uint256 amount) external returns (bool) {
        allowance[msg.sender][spender] = amount;
        emit Approval(msg.sender, spender, amount);
        return true;
    }

    function transferFrom(address from, address to, uint256 amount) external returns (bool) {
        uint256 allowed = allowance[from][msg.sender];
        if (allowed < amount) revert InsufficientAllowance();
        if (allowed != type(uint256).max) allowance[from][msg.sender] = allowed - amount;
        _transfer(from, to, amount);
        return true;
    }

    function _transfer(address from, address to, uint256 amount) internal {
        if (to == address(0)) revert ZeroAddress();
        uint256 bal = balanceOf[from];
        if (bal < amount) revert InsufficientBalance();
        unchecked {
            balanceOf[from] = bal - amount;
        }
        balanceOf[to] += amount;
        emit Transfer(from, to, amount);
    }
}

/// @title PQForcedExitRegistry — Per-account delegate module, version, health flags & forced-exit audit receipts
/// @notice Each PQExitGateAccount registers itself; only that account can update its own delegate state.
///         The active delegate module (e.g. its admin/guardian logic) may pause or brick itself for its account.
contract PQForcedExitRegistry {
    struct AccountRecord {
        bool registered;
        address delegate;
        uint64 delegateVersion;
        bool paused;
        bool bricked;
        uint32 exitCount;
    }

    struct ExitReceipt {
        address account;
        address previousDelegate;
        address exitTarget;
        uint64 oldVersion;
        uint64 newVersion;
        uint8 exitKind; // 1 = timelocked ML-DSA-87 recovery, 2 = instant SLH-DSA-128s emergency
        bool wasPaused;
        bool wasBricked;
        uint256 nativeSwept;
        uint256 stableSwept;
        uint64 blockNumber;
        uint64 timestamp;
    }

    mapping(address => AccountRecord) internal records;
    ExitReceipt[] internal receipts;
    mapping(address => uint256[]) internal receiptsByAccount;

    error AlreadyRegistered();
    error NotRegistered();
    error OnlyAccount();
    error OnlyActiveDelegate();
    error InvalidDelegate();

    event AccountRegistered(address indexed account, address indexed delegate);
    event DelegateUpdated(address indexed account, address indexed oldDelegate, address indexed newDelegate, uint64 version);
    event DelegateHealthUpdated(address indexed account, bool paused, bool bricked);
    event ForcedExitRecorded(uint256 indexed receiptId, address indexed account, address indexed exitTarget, uint8 exitKind, uint64 newVersion);

    function register(address delegate) external {
        AccountRecord storage r = records[msg.sender];
        if (r.registered) revert AlreadyRegistered();
        if (delegate == address(0)) revert InvalidDelegate();
        r.registered = true;
        r.delegate = delegate;
        r.delegateVersion = 1;
        emit AccountRegistered(msg.sender, delegate);
    }

    function setDelegate(address newDelegate) external {
        AccountRecord storage r = records[msg.sender];
        if (!r.registered) revert NotRegistered();
        if (newDelegate == address(0)) revert InvalidDelegate();
        address old = r.delegate;
        r.delegate = newDelegate;
        r.paused = false;
        r.bricked = false;
        emit DelegateUpdated(msg.sender, old, newDelegate, r.delegateVersion);
    }

    /// @notice Called by the account itself to bump the version (invalidates queued delegate intents) and clear delegation.
    function bumpVersionAndClear(address account) external returns (uint64 oldVersion, uint64 newVersion, address previousDelegate) {
        if (msg.sender != account) revert OnlyAccount();
        AccountRecord storage r = records[account];
        if (!r.registered) revert NotRegistered();
        oldVersion = r.delegateVersion;
        newVersion = oldVersion + 1;
        previousDelegate = r.delegate;
        r.delegateVersion = newVersion;
        r.delegate = address(0);
        r.paused = false;
        r.bricked = false;
    }

    function setPaused(address account, bool paused) external {
        AccountRecord storage r = records[account];
        if (!r.registered) revert NotRegistered();
        if (msg.sender != r.delegate || msg.sender == address(0)) revert OnlyActiveDelegate();
        r.paused = paused;
        emit DelegateHealthUpdated(account, r.paused, r.bricked);
    }

    function brick(address account) external {
        AccountRecord storage r = records[account];
        if (!r.registered) revert NotRegistered();
        if (msg.sender != r.delegate || msg.sender == address(0)) revert OnlyActiveDelegate();
        r.bricked = true;
        emit DelegateHealthUpdated(account, r.paused, true);
    }

    function recordExit(ExitReceipt calldata rc) external returns (uint256 receiptId) {
        AccountRecord storage r = records[msg.sender];
        if (!r.registered) revert NotRegistered();
        if (rc.account != msg.sender) revert OnlyAccount();
        receiptId = receipts.length;
        receipts.push(rc);
        receiptsByAccount[msg.sender].push(receiptId);
        r.exitCount += 1;
        emit ForcedExitRecorded(receiptId, rc.account, rc.exitTarget, rc.exitKind, rc.newVersion);
    }

    function getAccount(address account)
        external
        view
        returns (bool registered, address delegate, uint64 version, bool paused, bool bricked, uint32 exitCount)
    {
        AccountRecord storage r = records[account];
        return (r.registered, r.delegate, r.delegateVersion, r.paused, r.bricked, r.exitCount);
    }

    function activeDelegate(address account) external view returns (address) {
        return records[account].delegate;
    }

    function delegateVersion(address account) external view returns (uint64) {
        return records[account].delegateVersion;
    }

    function delegateHealthy(address account) external view returns (bool) {
        AccountRecord storage r = records[account];
        return r.delegate != address(0) && !r.paused && !r.bricked;
    }

    function receiptCount() external view returns (uint256) {
        return receipts.length;
    }

    function getReceipt(uint256 id) external view returns (ExitReceipt memory) {
        return receipts[id];
    }

    function receiptsOf(address account) external view returns (uint256[] memory) {
        return receiptsByAccount[account];
    }
}

interface IDelegateModule {
    function route(address target, uint256 value, bytes calldata data) external payable returns (bytes memory);
}

/// @title PQDelegateModule — Example daily-execution delegate module with an admin that can pause or brick it
contract PQDelegateModule {
    PQForcedExitRegistry public immutable registry;
    address public immutable admin;

    error OnlyAdmin();
    error DelegateCallFailed();

    constructor(address _registry, address _admin) {
        registry = PQForcedExitRegistry(_registry);
        admin = _admin;
    }

    function route(address target, uint256 value, bytes calldata data) external payable returns (bytes memory) {
        (bool ok, bytes memory ret) = target.call{value: value}(data);
        if (!ok) {
            assembly {
                revert(add(ret, 32), mload(ret))
            }
        }
        return ret;
    }

    function pause(address account, bool paused) external {
        if (msg.sender != admin) revert OnlyAdmin();
        registry.setPaused(account, paused);
    }

    function brick(address account) external {
        if (msg.sender != admin) revert OnlyAdmin();
        registry.brick(account);
    }
}

/// @title PQExitGateAccount — Post-quantum account with daily delegate routing and a delegate-independent exit hatch
/// @notice Keys are stored only as keccak256 commitments. Exit functions never consult delegate health.
/// @dev Architectural boundary: this on-chain exit gate defeats a paused/bricked delegate module of THIS account.
///      If a malicious root delegate (e.g. an account-level code delegation) refuses to expose any exit entrypoint,
///      protocol-level forced undelegation is still required.
contract PQExitGateAccount {
    PQForcedExitRegistry public immutable registry;
    W41USD public immutable usd;
    address public immutable paymaster;
    address public immutable mlDsa44Pc;
    address public immutable mlDsa65Pc;
    address public immutable mlDsa87Pc;
    address public immutable slhPc;
    uint64 public immutable exitDelay;

    bytes32 public hotKey44Hash;
    bytes32 public hotKey65Hash;
    bytes32 public recoveryKey87Hash;
    bytes32 public coldKeySlhHash;
    address public authorizedExitTarget;

    uint64 public dailyNonce;
    uint64 public exitNonce;
    uint64 public sponsoredNonce;

    bool public exitPending;
    address public pendingExitTarget;
    uint64 public pendingExitReadyAt;
    uint64 public pendingExitVersion;

    uint8 internal constant KIND_TIMELOCKED = 1;
    uint8 internal constant KIND_EMERGENCY = 2;

    error ZeroAddress();
    error InvalidKeyHash();
    error OnlyPaymaster();
    error UnsupportedScheme();
    error DeadlineExpired();
    error InvalidNonce();
    error StaleDelegateVersion();
    error HotKeyMismatch();
    error InvalidHotKeySignature();
    error DelegateNotHealthy();
    error DelegateNotSet();
    error DelegateCallFailed();
    error RecoveryKeyMismatch();
    error InvalidRecoverySignature();
    error ColdKeyMismatch();
    error InvalidColdKeySignature();
    error NoPendingExit();
    error ExitAlreadyPending();
    error TimelockNotElapsed();
    error InsufficientStableBalance();
    error TransferFailed();

    event DailyExecuted(address indexed delegate, address indexed target, uint256 value, uint8 scheme, uint64 nonce, uint64 delegateVersion);
    event ForcedExitInitiated(address indexed exitTarget, uint64 readyAt, uint64 delegateVersion);
    event ForcedExitCompleted(uint256 indexed receiptId, address indexed exitTarget, uint8 exitKind, uint64 newVersion, uint256 nativeSwept, uint256 stableSwept);
    event SponsoredExecuted(address indexed target, uint64 nonce, bool success);

    constructor(
        address _registry,
        address _usd,
        address _paymaster,
        address _delegate,
        bytes32 _hotKey44Hash,
        bytes32 _hotKey65Hash,
        bytes32 _recoveryKey87Hash,
        bytes32 _coldKeySlhHash,
        address _authorizedExitTarget,
        uint64 _exitDelay,
        address _mlDsa44Pc,
        address _mlDsa65Pc,
        address _mlDsa87Pc,
        address _slhPc
    ) payable {
        if (_registry == address(0) || _usd == address(0) || _authorizedExitTarget == address(0)) revert ZeroAddress();
        if (_hotKey44Hash == bytes32(0) || _hotKey65Hash == bytes32(0) || _recoveryKey87Hash == bytes32(0) || _coldKeySlhHash == bytes32(0)) {
            revert InvalidKeyHash();
        }
        registry = PQForcedExitRegistry(_registry);
        usd = W41USD(_usd);
        paymaster = _paymaster;
        mlDsa44Pc = PQPrecompileLib41.orDefault(_mlDsa44Pc, PQPrecompileLib41.DEFAULT_MLDSA44);
        mlDsa65Pc = PQPrecompileLib41.orDefault(_mlDsa65Pc, PQPrecompileLib41.DEFAULT_MLDSA65);
        mlDsa87Pc = PQPrecompileLib41.orDefault(_mlDsa87Pc, PQPrecompileLib41.DEFAULT_MLDSA87);
        slhPc = PQPrecompileLib41.orDefault(_slhPc, PQPrecompileLib41.DEFAULT_SLHDSA128S);
        hotKey44Hash = _hotKey44Hash;
        hotKey65Hash = _hotKey65Hash;
        recoveryKey87Hash = _recoveryKey87Hash;
        coldKeySlhHash = _coldKeySlhHash;
        authorizedExitTarget = _authorizedExitTarget;
        exitDelay = _exitDelay;
        registry.register(_delegate);
    }

    receive() external payable {}

    function delegateVersion() public view returns (uint64) {
        return registry.delegateVersion(address(this));
    }

    // ---------------- domain-separated digests ----------------

    function dailyDigest(uint8 scheme, address target, uint256 value, bytes calldata data, uint64 nonce, uint64 version, uint64 deadline)
        public
        view
        returns (bytes32)
    {
        return keccak256(abi.encode(
            "XONE5051_W41_DAILY_EXEC", scheme, block.chainid, address(this), nonce, version, deadline, target, value, keccak256(data)
        ));
    }

    function initiateExitDigest(address exitTarget, uint64 nonce, uint64 version, uint64 deadline) public view returns (bytes32) {
        return keccak256(abi.encode("XONE5051_W41_INITIATE_FORCED_EXIT", block.chainid, address(this), nonce, version, deadline, exitTarget));
    }

    function emergencyExitDigest(address exitTarget, uint64 nonce, uint64 version, uint64 deadline) public view returns (bytes32) {
        return keccak256(abi.encode("XONE5051_W41_EMERGENCY_EXIT_SLH", block.chainid, address(this), nonce, version, deadline, exitTarget));
    }

    function sponsoredDigest(
        uint8 scheme,
        address target,
        uint256 value,
        bytes calldata data,
        uint256 maxFeeW41USD,
        uint256 calldataBytes,
        uint64 nonce,
        uint64 version,
        uint64 deadline
    ) public view returns (bytes32) {
        return keccak256(abi.encode(
            "XONE5051_W41_SPONSORED_EXEC", scheme, block.chainid, address(this), paymaster, nonce, version, deadline,
            target, value, keccak256(data), maxFeeW41USD, calldataBytes
        ));
    }

    function _verifyHot(uint8 scheme, bytes calldata pk, bytes calldata sig, bytes32 digest) internal view {
        if (scheme == 44) {
            if (keccak256(pk) != hotKey44Hash) revert HotKeyMismatch();
            if (!PQPrecompileLib41.verifyMLDSA44(mlDsa44Pc, pk, sig, digest)) revert InvalidHotKeySignature();
        } else if (scheme == 65) {
            if (keccak256(pk) != hotKey65Hash) revert HotKeyMismatch();
            if (!PQPrecompileLib41.verifyMLDSA65(mlDsa65Pc, pk, sig, digest)) revert InvalidHotKeySignature();
        } else {
            revert UnsupportedScheme();
        }
    }

    // ---------------- daily hot-key execution (routed through the healthy delegate) ----------------

    function executeDaily(
        uint8 scheme,
        address target,
        uint256 value,
        bytes calldata data,
        uint64 nonce,
        uint64 version,
        uint64 deadline,
        bytes calldata pk,
        bytes calldata sig
    ) external payable returns (bytes memory) {
        if (block.timestamp > deadline) revert DeadlineExpired();
        if (nonce != dailyNonce) revert InvalidNonce();
        uint64 cur = delegateVersion();
        if (version != cur) revert StaleDelegateVersion();
        _verifyHot(scheme, pk, sig, dailyDigest(scheme, target, value, data, nonce, version, deadline));
        if (!registry.delegateHealthy(address(this))) revert DelegateNotHealthy();
        address delegate = registry.activeDelegate(address(this));

        dailyNonce = nonce + 1;
        (bool ok, bytes memory ret) = delegate.call{value: value}(
            abi.encodeCall(IDelegateModule.route, (target, value, data))
        );
        if (!ok) {
            assembly {
                revert(add(ret, 32), mload(ret))
            }
        }
        emit DailyExecuted(delegate, target, value, scheme, nonce, cur);
        return ret;
    }

    // ---------------- delegate-independent exit hatch ----------------

    /// @notice Timelocked recovery exit, authorized by ML-DSA-87 (0x0026). Works while the delegate is paused or bricked.
    function initiateForcedExit(
        address exitTarget,
        uint64 nonce,
        uint64 version,
        uint64 deadline,
        bytes calldata pk,
        bytes calldata sig
    ) external {
        if (block.timestamp > deadline) revert DeadlineExpired();
        if (nonce != exitNonce) revert InvalidNonce();
        if (version != delegateVersion()) revert StaleDelegateVersion();
        if (exitPending) revert ExitAlreadyPending();
        if (keccak256(pk) != recoveryKey87Hash) revert RecoveryKeyMismatch();
        if (!PQPrecompileLib41.verifyMLDSA87(mlDsa87Pc, pk, sig, initiateExitDigest(exitTarget, nonce, version, deadline))) {
            revert InvalidRecoverySignature();
        }
        exitNonce = nonce + 1;
        exitPending = true;
        pendingExitTarget = exitTarget == address(0) ? authorizedExitTarget : exitTarget;
        pendingExitReadyAt = uint64(block.timestamp) + exitDelay;
        pendingExitVersion = version;
        emit ForcedExitInitiated(pendingExitTarget, pendingExitReadyAt, version);
    }

    /// @notice Completes a timelocked exit after exitDelay. Permissionless: anyone (e.g. a rescuer) may submit it.
    function completeForcedExit() external returns (uint256 receiptId) {
        if (!exitPending) revert NoPendingExit();
        if (block.timestamp < pendingExitReadyAt) revert TimelockNotElapsed();
        address target = pendingExitTarget;
        exitPending = false;
        pendingExitTarget = address(0);
        return _exit(target, KIND_TIMELOCKED);
    }

    /// @notice Instant cold-key emergency exit via SLH-DSA-SHA2-128s (0x0115). Works while the delegate is paused or bricked.
    function emergencyExitSLH(
        address exitTarget,
        uint64 nonce,
        uint64 version,
        uint64 deadline,
        bytes calldata pk,
        bytes calldata sig
    ) external returns (uint256 receiptId) {
        if (block.timestamp > deadline) revert DeadlineExpired();
        if (nonce != exitNonce) revert InvalidNonce();
        if (version != delegateVersion()) revert StaleDelegateVersion();
        if (keccak256(pk) != coldKeySlhHash) revert ColdKeyMismatch();
        if (!PQPrecompileLib41.verifySLHDSA128S(slhPc, pk, sig, emergencyExitDigest(exitTarget, nonce, version, deadline))) {
            revert InvalidColdKeySignature();
        }
        exitNonce = nonce + 1;
        exitPending = false;
        pendingExitTarget = address(0);
        return _exit(exitTarget == address(0) ? authorizedExitTarget : exitTarget, KIND_EMERGENCY);
    }

    function _exit(address target, uint8 kind) internal returns (uint256 receiptId) {
        (bool paused, bool bricked) = _health();
        (uint64 oldV, uint64 newV, address prevDelegate) = registry.bumpVersionAndClear(address(this));
        uint256 nativeAmt = address(this).balance;
        uint256 stableAmt = usd.balanceOf(address(this));
        if (nativeAmt > 0) {
            (bool ok, ) = target.call{value: nativeAmt}("");
            if (!ok) revert TransferFailed();
        }
        if (stableAmt > 0) {
            if (!usd.transfer(target, stableAmt)) revert TransferFailed();
        }
        receiptId = registry.recordExit(PQForcedExitRegistry.ExitReceipt({
            account: address(this),
            previousDelegate: prevDelegate,
            exitTarget: target,
            oldVersion: oldV,
            newVersion: newV,
            exitKind: kind,
            wasPaused: paused,
            wasBricked: bricked,
            nativeSwept: nativeAmt,
            stableSwept: stableAmt,
            blockNumber: uint64(block.number),
            timestamp: uint64(block.timestamp)
        }));
        emit ForcedExitCompleted(receiptId, target, kind, newV, nativeAmt, stableAmt);
    }

    function _health() internal view returns (bool paused, bool bricked) {
        (, , , paused, bricked, ) = registry.getAccount(address(this));
    }

    // ---------------- paymaster-only sponsored execution ----------------

    /// @notice Called only by the configured PQAltGasPaymaster, which has already verified the user's PQ signature.
    function executeSponsored(
        address target,
        uint256 value,
        bytes calldata data,
        uint64 nonce,
        uint64 version,
        uint256 feeW41USD,
        address relayer
    )
        external
        payable
        returns (bool ok, bytes memory ret)
    {
        if (msg.sender != paymaster || paymaster == address(0)) revert OnlyPaymaster();
        if (nonce != sponsoredNonce) revert InvalidNonce();
        if (version != delegateVersion()) revert StaleDelegateVersion();
        sponsoredNonce = nonce + 1;
        (ok, ret) = target.call{value: value}(data);
        if (ok && feeW41USD > 0) {
            if (usd.balanceOf(address(this)) < feeW41USD) revert InsufficientStableBalance();
            if (!usd.transfer(relayer, feeW41USD)) revert TransferFailed();
        }
        emit SponsoredExecuted(target, nonce, ok);
    }
}

/// @title PQAltGasPaymaster — Stablecoin alt-gas sponsorship for 0-XDC PQ accounts
/// @notice The relayer pays native gas and is reimbursed in W41USD pulled from the sponsored account.
///         The fee is priced on the EIP-7623 calldata floor (64 gas per calldata byte):
///         floorGas = 15000 + 64 * calldataBytes, actualFee = floorGas * priceWeiPerGas * w41PerXdc / 1e18.
contract PQAltGasPaymaster {
    W41USD public immutable usd;
    address public immutable mlDsa44Pc;
    address public immutable mlDsa65Pc;
    uint256 public immutable priceWeiPerGas; // native gas price (wei) used to price reimbursement
    uint256 public immutable w41PerXdc;      // W41USD base units (1e-6) per 1 XDC
    uint256 public constant TX_BASE_GAS = 15000;
    uint256 public constant FLOOR_GAS_PER_BYTE = 64;

    error ZeroAddress();
    error DeadlineExpired();
    error CalldataBytesUnderstated();
    error FeeExceedsMax();
        error InsufficientFeeBalance();
    error SponsoredCallFailed();

    event Sponsored(
        address indexed account, address indexed relayer, address indexed target, uint8 scheme,
        uint256 calldataBytes, uint256 floorGas, uint256 actualFeeW41USD, uint256 maxFeeW41USD
    );

    constructor(address _usd, uint256 _priceWeiPerGas, uint256 _w41PerXdc, address _mlDsa44Pc, address _mlDsa65Pc) {
        if (_usd == address(0)) revert ZeroAddress();
        usd = W41USD(_usd);
        priceWeiPerGas = _priceWeiPerGas;
        w41PerXdc = _w41PerXdc;
        mlDsa44Pc = PQPrecompileLib41.orDefault(_mlDsa44Pc, PQPrecompileLib41.DEFAULT_MLDSA44);
        mlDsa65Pc = PQPrecompileLib41.orDefault(_mlDsa65Pc, PQPrecompileLib41.DEFAULT_MLDSA65);
    }

    function floorGas(uint256 calldataBytes) public pure returns (uint256) {
        return TX_BASE_GAS + FLOOR_GAS_PER_BYTE * calldataBytes;
    }

    function quoteFeeW41USD(uint256 calldataBytes) public view returns (uint256) {
        return (floorGas(calldataBytes) * priceWeiPerGas * w41PerXdc) / 1e18;
    }

    function executeSponsored(
        address account,
        uint8 scheme,
        address target,
        uint256 value,
        bytes calldata data,
        uint256 maxFeeW41USD,
        uint256 calldataBytes,
        uint64 nonce,
        uint64 version,
        uint64 deadline,
        bytes calldata pk,
        bytes calldata sig
    ) external returns (bytes memory) {
        if (block.timestamp > deadline) revert DeadlineExpired();
        // The outer transaction carries at least this call's calldata; a relayer cannot understate the payload.
        if (calldataBytes < msg.data.length) revert CalldataBytesUnderstated();
        uint256 fee = quoteFeeW41USD(calldataBytes);

        bytes32 digest = PQExitGateAccount(payable(account)).sponsoredDigest(
            scheme, target, value, data, maxFeeW41USD, calldataBytes, nonce, version, deadline
        );
        // Reuse the account's hot-key checks through a pre-verification: the account verifies the signature only
        // indirectly, so verify here against the account's stored commitments.
        _verifyUser(account, scheme, pk, sig, digest);
        if (fee > maxFeeW41USD) revert FeeExceedsMax();
        if (usd.balanceOf(account) < fee) revert InsufficientFeeBalance();

        (bool ok, bytes memory ret) = PQExitGateAccount(payable(account)).executeSponsored(
            target, value, data, nonce, version, fee, msg.sender
        );
        if (!ok) revert SponsoredCallFailed();
        emit Sponsored(account, msg.sender, target, scheme, calldataBytes, floorGas(calldataBytes), fee, maxFeeW41USD);
        return ret;
    }

    function _verifyUser(address account, uint8 scheme, bytes calldata pk, bytes calldata sig, bytes32 digest) internal view {
        PQExitGateAccount a = PQExitGateAccount(payable(account));
        if (scheme == 44) {
            if (keccak256(pk) != a.hotKey44Hash()) revert PQExitGateAccount.HotKeyMismatch();
            if (!PQPrecompileLib41.verifyMLDSA44(mlDsa44Pc, pk, sig, digest)) revert PQExitGateAccount.InvalidHotKeySignature();
        } else if (scheme == 65) {
            if (keccak256(pk) != a.hotKey65Hash()) revert PQExitGateAccount.HotKeyMismatch();
            if (!PQPrecompileLib41.verifyMLDSA65(mlDsa65Pc, pk, sig, digest)) revert PQExitGateAccount.InvalidHotKeySignature();
        } else {
            revert PQExitGateAccount.UnsupportedScheme();
        }
    }
}

/// @title W41Counter — Simple call target for daily delegate-routed execution
contract W41Counter {
    uint256 public count;
    uint256 public received;
    address public lastCaller;

    function ping(uint256 x) external payable {
        count += x;
        received += msg.value;
        lastCaller = msg.sender;
    }
}

/// @title MockPQ41 — Layout-aware precompile mock for local Anvil dry-run (when GAP-13 blocks live txs)
/// @notice Verifies exact xOne 5051 precompile byte lengths & layouts and binds validity to BOTH pubkey and 32-byte msg.
contract MockPQ41 {
    fallback(bytes calldata input) external returns (bytes memory) {
        uint256 len = input.length;
        // 0x0114 ML-DSA-44: pk(1312) || msg(32) || sig(2420) = 3764 B
        if (len == 3764) {
            bytes32 expected = keccak256(abi.encodePacked("MOCK41_MLDSA44", input[0:1312], input[1312:1344]));
            return abi.encode(uint256(bytes32(input[1344:1376]) == expected ? 1 : 0));
        }
        // 0x0113 ML-DSA-65: pk(1952) || sig(3309) || msg(32) = 5293 B
        if (len == 5293) {
            bytes32 expected = keccak256(abi.encodePacked("MOCK41_MLDSA65", input[0:1952], input[5261:5293]));
            return abi.encode(uint256(bytes32(input[1952:1984]) == expected ? 1 : 0));
        }
        // 0x0026 ML-DSA-87: msg(32) || sig(4627) || pk(2592) = 7251 B
        if (len == 7251) {
            bytes32 expected = keccak256(abi.encodePacked("MOCK41_MLDSA87", input[4659:7251], input[0:32]));
            return abi.encode(uint256(bytes32(input[32:64]) == expected ? 1 : 0));
        }
        // 0x0115 SLH-DSA-128s: pk(32) || sig(7856) || msg(32) = 7920 B
        if (len == 7920) {
            bytes32 expected = keccak256(abi.encodePacked("MOCK41_SLHDSA128S", input[0:32], input[7888:7920]));
            return abi.encode(uint256(bytes32(input[32:64]) == expected ? 1 : 0));
        }
        return abi.encode(uint256(0));
    }
}
