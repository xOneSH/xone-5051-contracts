// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

interface IERC20Balance {
    function balanceOf(address account) external view returns (uint256);
}

/// @title PQModuleGuard — Pre/Post Execution Guard for Modular Post-Quantum Smart Accounts on xOne 5051
/// @notice Enforces per-module target allowlists, 4-byte selector allowlists, per-tx spend caps,
///         rolling 24-hour budgets, and post-execution native/ERC-20 balance-drop invariants.
///         Emergency module freeze/unfreeze is authorized by a cold SLH-DSA-128s (0x0115) guardian key.
///         Only keccak256(pubkey) is stored on-chain (zero raw PQ pubkey bytes in storage).
contract PQModuleGuard {
    address public constant PC_SLHDSA128S = address(0x0115);
    uint256 public constant WINDOW_SECONDS = 1 days;
    bytes4 public constant ERC20_TRANSFER_SELECTOR = 0xa9059cbb;

    struct ModulePolicy {
        bool enabled;
        uint256 maxPerTxValue;
        uint256 dailyLimit;
        uint256 maxNativeDrop;
        uint256 maxTokenDrop;
        address trackedToken;
        uint256 windowStart;
        uint256 windowSpent;
    }

    // account => module => policy
    mapping(address => mapping(address => ModulePolicy)) public policies;
    // account => module => target => allowed
    mapping(address => mapping(address => mapping(address => bool))) public targetAllowed;
    // account => module => selector => allowed
    mapping(address => mapping(address => mapping(bytes4 => bool))) public selectorAllowed;

    // account => cold SLH-DSA-128s guardian keccak256(pubkey)
    mapping(address => bytes32) public guardianKeyHash;
    mapping(address => uint64) public guardianNonce;
    mapping(address => bool) public globalModuleFreeze;
    mapping(address => mapping(address => bool)) public moduleFrozen;

    error ZeroAddress();
    error ZeroKeyHash();
    error AccountModulesFrozen(address account);
    error ModuleFrozen(address module);
    error ModuleNotEnabled(address module);
    error TargetNotAllowed(address module, address target);
    error SelectorNotAllowed(address module, bytes4 selector);
    error PerTxCapExceeded(uint256 attempted, uint256 maxPerTx);
    error DailyLimitExceeded(uint256 projected, uint256 dailyLimit);
    error NativeBalanceDropExceeded(uint256 drop, uint256 maxDrop);
    error TokenBalanceDropExceeded(uint256 drop, uint256 maxDrop);
    error GuardianNotConfigured(address account);
    error InvalidGuardianNonce(uint64 provided, uint64 expected);
    error GuardianIntentExpired(uint64 deadline, uint256 currentTime);
    error InvalidGuardianKey(bytes32 providedHash);
    error InvalidSLHDSAPubKeyLength(uint256 length);
    error InvalidSLHDSASigLength(uint256 length);
    error InvalidSLHDSASignature();

    event GuardianRegistered(address indexed account, bytes32 indexed slhKeyHash);
    event ModulePolicyUpdated(
        address indexed account,
        address indexed module,
        bool enabled,
        uint256 maxPerTxValue,
        uint256 dailyLimit,
        uint256 maxNativeDrop,
        uint256 maxTokenDrop,
        address trackedToken
    );
    event TargetAllowlistUpdated(address indexed account, address indexed module, address indexed target, bool allowed);
    event SelectorAllowlistUpdated(address indexed account, address indexed module, bytes4 indexed selector, bool allowed);
    event EmergencyFreezeUpdated(address indexed account, address indexed module, bool frozen, uint64 nonce);
    event GuardExecutionChecked(
        address indexed account,
        address indexed module,
        uint256 spendAmount,
        uint256 nativeDrop,
        uint256 tokenDrop
    );

    /// @notice Called by the smart account to register or rotate its cold SLH-DSA-128s guardian key hash.
    function registerGuardian(bytes32 slhKeyHash) external {
        if (slhKeyHash == bytes32(0)) revert ZeroKeyHash();
        guardianKeyHash[msg.sender] = slhKeyHash;
        emit GuardianRegistered(msg.sender, slhKeyHash);
    }

    /// @notice Called by the smart account to configure a module's policy and allowlists atomically.
    function setModulePolicy(
        address module,
        bool enabled,
        uint256 maxPerTxValue,
        uint256 dailyLimit,
        uint256 maxNativeDrop,
        uint256 maxTokenDrop,
        address trackedToken,
        address[] calldata targets,
        bytes4[] calldata selectors
    ) external {
        if (module == address(0)) revert ZeroAddress();
        ModulePolicy storage p = policies[msg.sender][module];
        p.enabled = enabled;
        p.maxPerTxValue = maxPerTxValue;
        p.dailyLimit = dailyLimit;
        p.maxNativeDrop = maxNativeDrop;
        p.maxTokenDrop = maxTokenDrop;
        p.trackedToken = trackedToken;
        if (p.windowStart == 0) {
            p.windowStart = block.timestamp;
        }
        for (uint256 i = 0; i < targets.length; i++) {
            targetAllowed[msg.sender][module][targets[i]] = true;
            emit TargetAllowlistUpdated(msg.sender, module, targets[i], true);
        }
        for (uint256 i = 0; i < selectors.length; i++) {
            selectorAllowed[msg.sender][module][selectors[i]] = true;
            emit SelectorAllowlistUpdated(msg.sender, module, selectors[i], true);
        }
        emit ModulePolicyUpdated(
            msg.sender,
            module,
            enabled,
            maxPerTxValue,
            dailyLimit,
            maxNativeDrop,
            maxTokenDrop,
            trackedToken
        );
    }

    function setTargetAllowed(address module, address target, bool allowed) external {
        targetAllowed[msg.sender][module][target] = allowed;
        emit TargetAllowlistUpdated(msg.sender, module, target, allowed);
    }

    function setSelectorAllowed(address module, bytes4 selector, bool allowed) external {
        selectorAllowed[msg.sender][module][selector] = allowed;
        emit SelectorAllowlistUpdated(msg.sender, module, selector, allowed);
    }

    /// @notice Pre-execution hook invoked by the smart account before an external call.
    function checkBeforeExecution(
        address module,
        address target,
        uint256 value,
        bytes calldata data
    ) external returns (bytes memory context) {
        address account = msg.sender;
        if (globalModuleFreeze[account]) revert AccountModulesFrozen(account);
        if (moduleFrozen[account][module]) revert ModuleFrozen(module);

        ModulePolicy storage p = policies[account][module];
        if (!p.enabled) revert ModuleNotEnabled(module);
        if (!targetAllowed[account][module][target]) revert TargetNotAllowed(module, target);

        bytes4 selector = data.length >= 4 ? bytes4(data[:4]) : bytes4(0);
        if (!selectorAllowed[account][module][selector]) revert SelectorNotAllowed(module, selector);

        uint256 spendAmount = value;
        if (spendAmount == 0 && selector == ERC20_TRANSFER_SELECTOR && data.length >= 68) {
            (, spendAmount) = abi.decode(data[4:68], (address, uint256));
        }

        if (spendAmount > p.maxPerTxValue) {
            revert PerTxCapExceeded(spendAmount, p.maxPerTxValue);
        }

        if (block.timestamp >= p.windowStart + WINDOW_SECONDS) {
            p.windowStart = block.timestamp;
            p.windowSpent = 0;
        }
        uint256 projected = p.windowSpent + spendAmount;
        if (projected > p.dailyLimit) {
            revert DailyLimitExceeded(projected, p.dailyLimit);
        }
        p.windowSpent = projected;

        uint256 nativeBefore = account.balance;
        uint256 tokenBefore = p.trackedToken != address(0) ? IERC20Balance(p.trackedToken).balanceOf(account) : 0;
        return abi.encode(module, nativeBefore, tokenBefore, spendAmount);
    }

    /// @notice Post-execution hook invoked by the smart account after an external call.
    ///         Catches hidden native or ERC-20 balance drains that bypassed static pre-checks.
    function checkAfterExecution(bytes calldata context) external {
        address account = msg.sender;
        (address module, uint256 nativeBefore, uint256 tokenBefore, uint256 spendAmount) =
            abi.decode(context, (address, uint256, uint256, uint256));

        ModulePolicy storage p = policies[account][module];
        uint256 nativeAfter = account.balance;
        uint256 nativeDrop = nativeBefore > nativeAfter ? nativeBefore - nativeAfter : 0;
        if (nativeDrop > p.maxNativeDrop) {
            revert NativeBalanceDropExceeded(nativeDrop, p.maxNativeDrop);
        }

        uint256 tokenAfter = p.trackedToken != address(0) ? IERC20Balance(p.trackedToken).balanceOf(account) : 0;
        uint256 tokenDrop = tokenBefore > tokenAfter ? tokenBefore - tokenAfter : 0;
        if (tokenDrop > p.maxTokenDrop) {
            revert TokenBalanceDropExceeded(tokenDrop, p.maxTokenDrop);
        }

        emit GuardExecutionChecked(account, module, spendAmount, nativeDrop, tokenDrop);
    }

    /// @notice Cold SLH-DSA-128s (0x0115) guardian emergency freeze/unfreeze.
    ///         Pass module == address(0) to freeze/unfreeze ALL modules for the account.
    function emergencySetFreeze(
        address account,
        address module,
        bool frozen,
        uint64 nonce,
        uint64 deadline,
        bytes calldata pk,
        bytes calldata sig
    ) external {
        bytes32 expectedHash = guardianKeyHash[account];
        if (expectedHash == bytes32(0)) revert GuardianNotConfigured(account);
        if (block.timestamp > deadline) revert GuardianIntentExpired(deadline, block.timestamp);
        uint64 expectedNonce = guardianNonce[account];
        if (nonce != expectedNonce) revert InvalidGuardianNonce(nonce, expectedNonce);
        if (pk.length != 32) revert InvalidSLHDSAPubKeyLength(pk.length);
        if (sig.length != 7856) revert InvalidSLHDSASigLength(sig.length);
        bytes32 pkHash = keccak256(pk);
        if (pkHash != expectedHash) revert InvalidGuardianKey(pkHash);

        bytes32 digest = keccak256(
            abi.encode("XONE5051_W49_GUARD_FREEZE_V1", block.chainid, address(this), account, module, frozen, nonce, deadline)
        );
        // 0x0115 SLH-DSA-128s layout: pk(32) || sig(7856) || msg(32) = 7920 B
        (bool ok, bytes memory ret) = PC_SLHDSA128S.staticcall(abi.encodePacked(pk, sig, digest));
        if (!ok || ret.length != 32 || abi.decode(ret, (uint256)) != 1) {
            revert InvalidSLHDSASignature();
        }

        guardianNonce[account] = expectedNonce + 1;
        if (module == address(0)) {
            globalModuleFreeze[account] = frozen;
        } else {
            moduleFrozen[account][module] = frozen;
        }
        emit EmergencyFreezeUpdated(account, module, frozen, nonce);
    }

    function getPolicy(address account, address module) external view returns (ModulePolicy memory) {
        return policies[account][module];
    }
}
