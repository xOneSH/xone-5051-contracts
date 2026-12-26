// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @title W44USD — Lean ERC-20 settlement token for Wave 44 on xOne 5051
contract W44USD {
    string public constant name = "Wave44 Settlement USD";
    string public constant symbol = "W44USD";
    uint8 public constant decimals = 6;

    uint256 public totalSupply;
    address public immutable minter;

    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    error OnlyMinter();
    error ZeroAddress();
    error InsufficientBalance();
    error InsufficientAllowance();

    event Transfer(address indexed from, address indexed to, uint256 amount);
    event Approval(address indexed owner, address indexed spender, uint256 amount);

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

    function approve(address spender, uint256 amount) external returns (bool) {
        allowance[msg.sender][spender] = amount;
        emit Approval(msg.sender, spender, amount);
        return true;
    }

    function transfer(address to, uint256 amount) external returns (bool) {
        if (to == address(0)) revert ZeroAddress();
        if (balanceOf[msg.sender] < amount) revert InsufficientBalance();
        unchecked {
            balanceOf[msg.sender] -= amount;
            balanceOf[to] += amount;
        }
        emit Transfer(msg.sender, to, amount);
        return true;
    }

    function transferFrom(address from, address to, uint256 amount) external returns (bool) {
        if (to == address(0)) revert ZeroAddress();
        uint256 allowed = allowance[from][msg.sender];
        if (allowed < amount) revert InsufficientAllowance();
        if (balanceOf[from] < amount) revert InsufficientBalance();
        unchecked {
            if (allowed != type(uint256).max) allowance[from][msg.sender] = allowed - amount;
            balanceOf[from] -= amount;
            balanceOf[to] += amount;
        }
        emit Transfer(from, to, amount);
        return true;
    }
}

/// @title W44TargetVault — Whitelisted target exposing payout() and rebalance()
contract W44TargetVault {
    W44USD public immutable token;
    uint256 public totalPayouts;
    uint256 public totalRebalanced;
    mapping(address => uint256) public rebalancedByAccount;

    error ZeroAddress();
    error ZeroAmount();
    error TransferFailed();

    event PayoutExecuted(address indexed account, address indexed to, uint256 amount);
    event RebalanceExecuted(address indexed account, uint256 amount);

    constructor(address _token) {
        if (_token == address(0)) revert ZeroAddress();
        token = W44USD(_token);
    }

    function payout(address to, uint256 amount) external {
        if (to == address(0)) revert ZeroAddress();
        if (amount == 0) revert ZeroAmount();
        if (!token.transferFrom(msg.sender, to, amount)) revert TransferFailed();
        totalPayouts += amount;
        emit PayoutExecuted(msg.sender, to, amount);
    }

    function rebalance(uint256 amount) external {
        if (amount == 0) revert ZeroAmount();
        if (!token.transferFrom(msg.sender, address(this), amount)) revert TransferFailed();
        totalRebalanced += amount;
        rebalancedByAccount[msg.sender] += amount;
        emit RebalanceExecuted(msg.sender, amount);
    }
}

/// @title W44UnlistedTarget — Non-whitelisted target used to prove call-target enforcement
contract W44UnlistedTarget {
    W44USD public immutable token;
    uint256 public drainCount;

    event DrainAttempted(address indexed caller, address indexed to, uint256 amount);

    constructor(address _token) {
        token = W44USD(_token);
    }

    function drain(address to, uint256 amount) external {
        token.transferFrom(msg.sender, to, amount);
        drainCount += 1;
        emit DrainAttempted(msg.sender, to, amount);
    }
}

/// @title PQVerifyLib44 — Direct xOne 5051 NIST PQ precompile wrappers
library PQVerifyLib44 {
    address internal constant PC_MLDSA44 = address(0x0114);
    address internal constant PC_MLDSA65 = address(0x0113);
    address internal constant PC_MLDSA87 = address(0x0026);
    address internal constant PC_SLHDSA128S = address(0x0115);

    /// @dev 0x0114 ML-DSA-44 layout: pk(1312) || msg(32) || sig(2420) = 3764 B
    function verifyMlDsa44(bytes calldata pk, bytes32 msg32, bytes calldata sig) internal view returns (bool) {
        bytes memory input = abi.encodePacked(pk, msg32, sig);
        (bool ok, bytes memory ret) = PC_MLDSA44.staticcall(input);
        return ok && ret.length >= 32 && abi.decode(ret, (uint256)) == 1;
    }

    /// @dev 0x0113 ML-DSA-65 layout: pk(1952) || sig(3309) || msg(32) = 5293 B
    function verifyMlDsa65(bytes calldata pk, bytes32 msg32, bytes calldata sig) internal view returns (bool) {
        bytes memory input = abi.encodePacked(pk, sig, msg32);
        (bool ok, bytes memory ret) = PC_MLDSA65.staticcall(input);
        return ok && ret.length >= 32 && abi.decode(ret, (uint256)) == 1;
    }

    /// @dev 0x0026 ML-DSA-87 layout: msg(32) || sig(4627) || pk(2592) = 7251 B
    function verifyMlDsa87(bytes calldata pk, bytes32 msg32, bytes calldata sig) internal view returns (bool) {
        bytes memory input = abi.encodePacked(msg32, sig, pk);
        (bool ok, bytes memory ret) = PC_MLDSA87.staticcall(input);
        return ok && ret.length >= 32 && abi.decode(ret, (uint256)) == 1;
    }

    /// @dev 0x0115 SLH-DSA-SHA2-128s layout: pk(32) || sig(7856) || msg(32) = 7920 B
    function verifySlhDsa128s(bytes calldata pk, bytes32 msg32, bytes calldata sig) internal view returns (bool) {
        bytes memory input = abi.encodePacked(pk, sig, msg32);
        (bool ok, bytes memory ret) = PC_SLHDSA128S.staticcall(input);
        return ok && ret.length >= 32 && abi.decode(ret, (uint256)) == 1;
    }
}

/// @title PQSessionPolicyRegistry — Stores ONLY keccak256(pubkey) hashes & on-chain quota guardrails
contract PQSessionPolicyRegistry {
    uint8 public constant SCHEME_MLDSA44 = 1;
    uint8 public constant SCHEME_MLDSA65 = 2;

    bytes32 public constant DOMAIN = keccak256("XONE_W44_SESSION_POLICY_REGISTRY");

    struct SessionPolicy {
        bytes32 keyHash;
        uint8 scheme;
        uint64 validAfter;
        uint64 validUntil;
        address allowedTarget;
        bytes4 allowedSelector;
        uint256 perTxCap;
        uint256 epochCap;
        uint64 epochDuration;
        uint32 maxUses;
        uint32 uses;
        uint64 epochStart;
        uint256 epochUsed;
        bool revoked;
        bool exists;
    }

    address public immutable deployer;
    bytes32 public immutable rootKeyHash;      // keccak256(ML-DSA-87 pk)
    bytes32 public immutable coldGuardianHash; // keccak256(SLH-DSA-SHA2-128s pk)

    address public boundAccount;
    bool public globalFreeze;
    uint256 public adminNonce;
    uint256 public totalSessionsRegistered;

    mapping(bytes32 => SessionPolicy) public sessions;

    error OnlyDeployer();
    error AccountAlreadyBound();
    error OnlyBoundAccount();
    error ZeroAddress();
    error ZeroKeyHash();
    error ZeroSelector();
    error ZeroAmount();
    error GlobalFreezeActive();
    error InvalidAdminNonce();
    error SessionAlreadyExists();
    error SessionNotFound();
    error SessionAlreadyRevoked();
    error SessionRevokedError();
    error UnsupportedSessionScheme();
    error InvalidValidityWindow();
    error InvalidCapConfig();
    error InvalidEpochDuration();
    error InvalidMaxUses();
    error SessionNotYetValid();
    error SessionExpired();
    error TargetNotAllowed();
    error SelectorNotAllowed();
    error PerTxCapExceeded();
    error EpochCapExceeded();
    error MaxUsesExceeded();
    error RootKeyHashMismatch();
    error ColdKeyHashMismatch();
    error SessionKeyHashMismatch();
    error InvalidPubkeyLength();
    error InvalidSignatureLength();
    error InvalidRootSignature();
    error InvalidColdSignature();
    error InvalidSessionSignature();

    event AccountBound(address indexed account);
    event SessionRegistered(
        bytes32 indexed sessionId,
        bytes32 indexed keyHash,
        uint8 scheme,
        address allowedTarget,
        bytes4 allowedSelector,
        uint256 perTxCap,
        uint256 epochCap,
        uint64 epochDuration,
        uint32 maxUses
    );
    event SessionQuotaConsumed(
        bytes32 indexed sessionId,
        uint256 amount,
        uint256 epochUsed,
        uint64 epochStart,
        uint32 uses
    );
    event SessionRevoked(bytes32 indexed sessionId, uint256 adminNonceUsed);
    event GlobalFreezeTriggered(uint256 adminNonceUsed, uint64 timestamp);

    constructor(bytes32 _rootKeyHash, bytes32 _coldGuardianHash) {
        if (_rootKeyHash == bytes32(0) || _coldGuardianHash == bytes32(0)) revert ZeroKeyHash();
        deployer = address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90);
        rootKeyHash = _rootKeyHash;
        coldGuardianHash = _coldGuardianHash;
    }

    function bindAccount(address _account) external {
        if (msg.sender != deployer) revert OnlyDeployer();
        if (boundAccount != address(0)) revert AccountAlreadyBound();
        if (_account == address(0)) revert ZeroAddress();
        boundAccount = _account;
        emit AccountBound(_account);
    }

    function registerDigest(
        bytes32 sessionId,
        bytes32 keyHash,
        uint8 scheme,
        uint64 validAfter,
        uint64 validUntil,
        address allowedTarget,
        bytes4 allowedSelector,
        uint256 perTxCap,
        uint256 epochCap,
        uint64 epochDuration,
        uint32 maxUses,
        uint256 nonce
    ) public view returns (bytes32) {
        return keccak256(
            abi.encode(
                DOMAIN,
                block.chainid,
                address(this),
                keccak256("REGISTER_SESSION"),
                sessionId,
                keyHash,
                scheme,
                validAfter,
                validUntil,
                allowedTarget,
                allowedSelector,
                perTxCap,
                epochCap,
                epochDuration,
                maxUses,
                nonce
            )
        );
    }

    function revokeDigest(bytes32 sessionId, uint256 nonce) public view returns (bytes32) {
        return keccak256(
            abi.encode(DOMAIN, block.chainid, address(this), keccak256("REVOKE_SESSION"), sessionId, nonce)
        );
    }

    function freezeDigest(uint256 nonce) public view returns (bytes32) {
        return keccak256(
            abi.encode(DOMAIN, block.chainid, address(this), keccak256("EMERGENCY_FREEZE_ALL"), nonce)
        );
    }

    function registerSession(
        bytes32 sessionId,
        bytes32 keyHash,
        uint8 scheme,
        uint64 validAfter,
        uint64 validUntil,
        address allowedTarget,
        bytes4 allowedSelector,
        uint256 perTxCap,
        uint256 epochCap,
        uint64 epochDuration,
        uint32 maxUses,
        uint256 nonce,
        bytes calldata rootPk,
        bytes calldata rootSig
    ) external {
        if (globalFreeze) revert GlobalFreezeActive();
        if (nonce != adminNonce) revert InvalidAdminNonce();
        if (sessions[sessionId].exists) revert SessionAlreadyExists();
        if (keyHash == bytes32(0)) revert ZeroKeyHash();
        if (scheme != SCHEME_MLDSA44 && scheme != SCHEME_MLDSA65) revert UnsupportedSessionScheme();
        if (validUntil <= validAfter) revert InvalidValidityWindow();
        if (allowedTarget == address(0)) revert ZeroAddress();
        if (allowedSelector == bytes4(0)) revert ZeroSelector();
        if (perTxCap == 0 || epochCap < perTxCap) revert InvalidCapConfig();
        if (epochDuration == 0) revert InvalidEpochDuration();
        if (maxUses == 0) revert InvalidMaxUses();

        bytes32 digest = registerDigest(
            sessionId,
            keyHash,
            scheme,
            validAfter,
            validUntil,
            allowedTarget,
            allowedSelector,
            perTxCap,
            epochCap,
            epochDuration,
            maxUses,
            nonce
        );
        _verifyRoot(digest, rootPk, rootSig);

        adminNonce = nonce + 1;
        totalSessionsRegistered += 1;
        sessions[sessionId] = SessionPolicy({
            keyHash: keyHash,
            scheme: scheme,
            validAfter: validAfter,
            validUntil: validUntil,
            allowedTarget: allowedTarget,
            allowedSelector: allowedSelector,
            perTxCap: perTxCap,
            epochCap: epochCap,
            epochDuration: epochDuration,
            maxUses: maxUses,
            uses: 0,
            epochStart: 0,
            epochUsed: 0,
            revoked: false,
            exists: true
        });

        emit SessionRegistered(
            sessionId,
            keyHash,
            scheme,
            allowedTarget,
            allowedSelector,
            perTxCap,
            epochCap,
            epochDuration,
            maxUses
        );
    }

    function revokeSession(
        bytes32 sessionId,
        uint256 nonce,
        bytes calldata rootPk,
        bytes calldata rootSig
    ) external {
        SessionPolicy storage p = sessions[sessionId];
        if (!p.exists) revert SessionNotFound();
        if (p.revoked) revert SessionAlreadyRevoked();
        if (nonce != adminNonce) revert InvalidAdminNonce();

        bytes32 digest = revokeDigest(sessionId, nonce);
        _verifyRoot(digest, rootPk, rootSig);

        adminNonce = nonce + 1;
        p.revoked = true;
        emit SessionRevoked(sessionId, nonce);
    }

    function emergencyFreezeAll(
        uint256 nonce,
        bytes calldata coldPk,
        bytes calldata coldSig
    ) external {
        if (globalFreeze) revert GlobalFreezeActive();
        if (nonce != adminNonce) revert InvalidAdminNonce();

        bytes32 digest = freezeDigest(nonce);
        verifyColdSignature(digest, coldPk, coldSig);

        adminNonce = nonce + 1;
        globalFreeze = true;
        emit GlobalFreezeTriggered(nonce, uint64(block.timestamp));
    }

    function validateAndConsumeSession(
        bytes32 sessionId,
        address target,
        bytes4 selector,
        uint256 valueAmount,
        bytes32 digest,
        bytes calldata sessionPk,
        bytes calldata sessionSig
    ) external {
        if (msg.sender != boundAccount) revert OnlyBoundAccount();
        if (globalFreeze) revert GlobalFreezeActive();

        SessionPolicy storage p = sessions[sessionId];
        if (!p.exists) revert SessionNotFound();
        if (p.revoked) revert SessionRevokedError();
        if (block.timestamp < p.validAfter) revert SessionNotYetValid();
        if (block.timestamp > p.validUntil) revert SessionExpired();
        if (target != p.allowedTarget) revert TargetNotAllowed();
        if (selector != p.allowedSelector) revert SelectorNotAllowed();
        if (valueAmount == 0) revert ZeroAmount();
        if (valueAmount > p.perTxCap) revert PerTxCapExceeded();
        if (p.uses >= p.maxUses) revert MaxUsesExceeded();

        // Automatic rolling epoch rollover
        if (p.epochStart == 0 || block.timestamp >= uint256(p.epochStart) + uint256(p.epochDuration)) {
            p.epochStart = uint64(block.timestamp);
            p.epochUsed = 0;
        }
        if (p.epochUsed + valueAmount > p.epochCap) revert EpochCapExceeded();

        if (keccak256(sessionPk) != p.keyHash) revert SessionKeyHashMismatch();
        if (p.scheme == SCHEME_MLDSA44) {
            if (sessionPk.length != 1312) revert InvalidPubkeyLength();
            if (sessionSig.length != 2420) revert InvalidSignatureLength();
            if (!PQVerifyLib44.verifyMlDsa44(sessionPk, digest, sessionSig)) revert InvalidSessionSignature();
        } else {
            if (sessionPk.length != 1952) revert InvalidPubkeyLength();
            if (sessionSig.length != 3309) revert InvalidSignatureLength();
            if (!PQVerifyLib44.verifyMlDsa65(sessionPk, digest, sessionSig)) revert InvalidSessionSignature();
        }

        p.epochUsed += valueAmount;
        p.uses += 1;
        emit SessionQuotaConsumed(sessionId, valueAmount, p.epochUsed, p.epochStart, p.uses);
    }

    function verifyColdSignature(bytes32 digest, bytes calldata coldPk, bytes calldata coldSig) public view {
        if (coldPk.length != 32) revert InvalidPubkeyLength();
        if (keccak256(coldPk) != coldGuardianHash) revert ColdKeyHashMismatch();
        if (coldSig.length != 7856) revert InvalidSignatureLength();
        if (!PQVerifyLib44.verifySlhDsa128s(coldPk, digest, coldSig)) revert InvalidColdSignature();
    }

    function _verifyRoot(bytes32 digest, bytes calldata rootPk, bytes calldata rootSig) internal view {
        if (rootPk.length != 2592) revert InvalidPubkeyLength();
        if (keccak256(rootPk) != rootKeyHash) revert RootKeyHashMismatch();
        if (rootSig.length != 4627) revert InvalidSignatureLength();
        if (!PQVerifyLib44.verifyMlDsa87(rootPk, digest, rootSig)) revert InvalidRootSignature();
    }
}

/// @title PQScopedSessionAccount — Executes bounded session calls & cold-guardian recovery sweep
contract PQScopedSessionAccount {
    bytes32 public constant DOMAIN = keccak256("XONE_W44_SCOPED_SESSION_ACCOUNT");

    PQSessionPolicyRegistry public immutable registry;
    W44USD public immutable settlementToken;

    mapping(bytes32 => uint256) public sessionNonce;
    uint256 public sweepNonce;
    uint256 public totalSessionExecutions;

    error ZeroAddress();
    error InvalidCallData();
    error ExecutionExpired();
    error InvalidSessionNonce();
    error InvalidSweepNonce();
    error TargetCallFailed();
    error FreezeRequiredForSweep();
    error NothingToSweep();
    error TransferFailed();

    event SessionCallExecuted(
        bytes32 indexed sessionId,
        address indexed target,
        bytes4 indexed selector,
        uint256 amount,
        uint256 nonce
    );
    event EmergencySweepExecuted(address indexed token, address indexed coldVault, uint256 amount, uint256 nonce);

    constructor(address _registry, address _settlementToken) {
        if (_registry == address(0) || _settlementToken == address(0)) revert ZeroAddress();
        registry = PQSessionPolicyRegistry(_registry);
        settlementToken = W44USD(_settlementToken);
    }

    function execDigest(
        bytes32 sessionId,
        address target,
        bytes calldata callData,
        uint256 nonce,
        uint64 deadline
    ) public view returns (bytes32) {
        return keccak256(
            abi.encode(
                DOMAIN,
                block.chainid,
                address(this),
                keccak256("EXECUTE_WITH_SESSION"),
                sessionId,
                target,
                keccak256(callData),
                nonce,
                deadline
            )
        );
    }

    function sweepDigest(
        address token,
        address coldVault,
        uint256 nonce,
        uint64 deadline
    ) public view returns (bytes32) {
        return keccak256(
            abi.encode(
                DOMAIN,
                block.chainid,
                address(this),
                keccak256("ROOT_EMERGENCY_SWEEP"),
                token,
                coldVault,
                nonce,
                deadline
            )
        );
    }

    function executeWithSession(
        bytes32 sessionId,
        address target,
        bytes calldata callData,
        uint256 nonce,
        uint64 deadline,
        bytes calldata sessionPk,
        bytes calldata sessionSig
    ) external returns (bytes memory result) {
        if (callData.length < 4) revert InvalidCallData();
        if (block.timestamp > deadline) revert ExecutionExpired();
        if (nonce != sessionNonce[sessionId]) revert InvalidSessionNonce();

        bytes4 selector = bytes4(callData[0:4]);
        uint256 amount = _extractBoundAmount(selector, callData);
        bytes32 digest = execDigest(sessionId, target, callData, nonce, deadline);

        registry.validateAndConsumeSession(sessionId, target, selector, amount, digest, sessionPk, sessionSig);

        sessionNonce[sessionId] = nonce + 1;
        totalSessionExecutions += 1;

        settlementToken.approve(target, amount);
        (bool ok, bytes memory ret) = target.call(callData);
        settlementToken.approve(target, 0);
        if (!ok) {
            if (ret.length >= 4) {
                assembly {
                    revert(add(ret, 32), mload(ret))
                }
            }
            revert TargetCallFailed();
        }

        emit SessionCallExecuted(sessionId, target, selector, amount, nonce);
        return ret;
    }

    function rootEmergencySweep(
        address token,
        address coldVault,
        uint256 nonce,
        uint64 deadline,
        bytes calldata coldPk,
        bytes calldata coldSig
    ) external returns (uint256 swept) {
        if (!registry.globalFreeze()) revert FreezeRequiredForSweep();
        if (token == address(0) || coldVault == address(0)) revert ZeroAddress();
        if (block.timestamp > deadline) revert ExecutionExpired();
        if (nonce != sweepNonce) revert InvalidSweepNonce();

        bytes32 digest = sweepDigest(token, coldVault, nonce, deadline);
        registry.verifyColdSignature(digest, coldPk, coldSig);

        swept = W44USD(token).balanceOf(address(this));
        if (swept == 0) revert NothingToSweep();

        sweepNonce = nonce + 1;
        if (!W44USD(token).transfer(coldVault, swept)) revert TransferFailed();
        emit EmergencySweepExecuted(token, coldVault, swept, nonce);
    }

    function _extractBoundAmount(bytes4 selector, bytes calldata callData) internal pure returns (uint256) {
        if (selector == W44TargetVault.payout.selector) {
            if (callData.length != 68) revert InvalidCallData();
            (, uint256 amt) = abi.decode(callData[4:], (address, uint256));
            return amt;
        }
        if (selector == W44TargetVault.rebalance.selector) {
            if (callData.length != 36) revert InvalidCallData();
            return abi.decode(callData[4:], (uint256));
        }
        // Non-whitelisted selector: pass sentinel 1 so registry emits TargetNotAllowed / SelectorNotAllowed.
        return 1;
    }
}

/// @title MockPQ44 — Layout-strict precompile mock for local Anvil dry-run (when GAP-13 blocks live txs)
contract MockPQ44 {
    fallback(bytes calldata input) external returns (bytes memory) {
        uint256 len = input.length;
        // 0x0114 ML-DSA-44: pk(1312) || msg(32) || sig(2420) = 3764 B
        if (len == 3764) {
            bytes32 expected = keccak256(abi.encodePacked("MOCK44_MLDSA44", input[0:1312], input[1312:1344]));
            return abi.encode(uint256(bytes32(input[1344:1376]) == expected ? 1 : 0));
        }
        // 0x0113 ML-DSA-65: pk(1952) || sig(3309) || msg(32) = 5293 B
        if (len == 5293) {
            bytes32 expected = keccak256(abi.encodePacked("MOCK44_MLDSA65", input[0:1952], input[5261:5293]));
            return abi.encode(uint256(bytes32(input[1952:1984]) == expected ? 1 : 0));
        }
        // 0x0026 ML-DSA-87: msg(32) || sig(4627) || pk(2592) = 7251 B
        if (len == 7251) {
            bytes32 expected = keccak256(abi.encodePacked("MOCK44_MLDSA87", input[4659:7251], input[0:32]));
            return abi.encode(uint256(bytes32(input[32:64]) == expected ? 1 : 0));
        }
        // 0x0115 SLH-DSA-128s: pk(32) || sig(7856) || msg(32) = 7920 B
        if (len == 7920) {
            bytes32 expected = keccak256(abi.encodePacked("MOCK44_SLHDSA128S", input[0:32], input[7888:7920]));
            return abi.encode(uint256(bytes32(input[32:64]) == expected ? 1 : 0));
        }
        return abi.encode(uint256(0));
    }
}
