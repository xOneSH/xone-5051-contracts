// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

interface IPQModuleGuard {
    function registerGuardian(bytes32 slhKeyHash) external;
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
    ) external;
    function checkBeforeExecution(
        address module,
        address target,
        uint256 value,
        bytes calldata data
    ) external returns (bytes memory context);
    function checkAfterExecution(bytes calldata context) external;
}

interface IERC20Transfer {
    function transfer(address to, uint256 amount) external returns (bool);
}

/// @title PQModularSmartAccount — Modular Post-Quantum Smart Account with Relayer-Sponsored Execution
/// @notice Cold root authority (SLH-DSA-128s via 0x0115 or universal 0x0101) manages modules,
///         guard configuration, and operational signer rotation.
///         Operational signer (ML-DSA-65 via 0x0113 or 0x0101; rotatable to ML-DSA-44 via 0x0114)
///         authorizes domain-separated relayer-sponsored intents and ERC-1271 signatures.
///         Stores ONLY keccak256(pubkey) on-chain (zero raw PQ pubkey bytes in storage).
contract PQModularSmartAccount {
    address public constant PC_MLDSA44 = address(0x0114);
    address public constant PC_MLDSA65 = address(0x0113);
    address public constant PC_SLHDSA128S = address(0x0115);
    address public constant PC_UNIVERSAL = address(0x0101);

    uint8 public constant SCHEME_MLDSA44 = 1;
    uint8 public constant SCHEME_MLDSA65 = 2;
    uint8 public constant SCHEME_SLHDSA128S = 4;

    uint256 public constant ALG_ID_MLDSA65 = 2;
    uint256 public constant ALG_ID_SLHDSA128S = 4;
    uint256 public constant ALG_ID_MLDSA44 = 8;

    bytes4 public constant ERC1271_MAGIC = 0x1626ba7e;
    bytes4 public constant ERC1271_INVALID = 0xffffffff;

    struct SponsoredIntent {
        address target;
        uint256 value;
        bytes data;
        uint64 nonce;
        uint64 deadline;
        address feeToken;
        uint256 maxRelayerFee;
    }

    bytes32 public coldRootKeyHash;
    bytes32 public opKeyHash;
    uint8 public opScheme;
    uint64 public coldNonce;
    uint64 public opNonce;
    address public guard;

    mapping(address => bool) public installedModules;

    uint256 public sponsoredExecCount;
    uint256 public moduleExecCount;
    uint256 public rotationCount;
    uint256 public totalNativeFeesPaid;
    uint256 public totalTokenFeesPaid;

    bool private _locked;

    error ZeroAddress();
    error ZeroKeyHash();
    error UnsupportedScheme(uint8 scheme);
    error ReentrancyBlocked();
    error IntentExpired(uint64 deadline, uint256 currentTime);
    error InvalidNonce(uint64 provided, uint64 expected);
    error RelayerFeeExceedsMax(uint256 actualFee, uint256 maxFee);
    error WrongOperationalScheme(uint8 claimed, uint8 active);
    error UnknownSignerKey(bytes32 providedHash);
    error InvalidPubKeyLength(uint8 scheme, uint256 length);
    error InvalidSigLength(uint8 scheme, uint256 length);
    error InvalidPQSignature();
    error ModuleNotInstalled(address module);
    error ModuleAlreadyInstalled(address module);
    error GuardNotSet();
    error ExecutionFailed();
    error FeeReimbursementFailed();

    event ModuleInstalled(address indexed module, uint64 coldNonce);
    event ModuleUninstalled(address indexed module, uint64 coldNonce);
    event GuardUpdated(address indexed oldGuard, address indexed newGuard, uint64 coldNonce);
    event OperationalSignerRotated(uint8 oldScheme, uint8 newScheme, bytes32 indexed newOpKeyHash, uint64 coldNonce);
    event SponsoredExecuted(
        address indexed relayer,
        address indexed target,
        uint256 value,
        uint64 nonce,
        address feeToken,
        uint256 feePaid,
        uint8 scheme,
        bool useUniversal
    );
    event ModuleExecuted(address indexed module, address indexed target, uint256 value, bytes4 selector);

    modifier nonReentrant() {
        if (_locked) revert ReentrancyBlocked();
        _locked = true;
        _;
        _locked = false;
    }

    constructor(bytes32 _coldRootKeyHash, uint8 _opScheme, bytes32 _opKeyHash, address _guard) {
        if (_coldRootKeyHash == bytes32(0) || _opKeyHash == bytes32(0)) revert ZeroKeyHash();
        if (_opScheme != SCHEME_MLDSA44 && _opScheme != SCHEME_MLDSA65) revert UnsupportedScheme(_opScheme);
        coldRootKeyHash = _coldRootKeyHash;
        opScheme = _opScheme;
        opKeyHash = _opKeyHash;
        guard = _guard;
        if (_guard != address(0)) {
            IPQModuleGuard(_guard).registerGuardian(_coldRootKeyHash);
        }
    }

    receive() external payable {}

    // -------------------------------------------------------------------------
    // Cold Root Governance (SLH-DSA-128s via 0x0115 or universal 0x0101)
    // -------------------------------------------------------------------------

    function installModule(
        address module,
        uint64 nonce,
        uint64 deadline,
        bool useUniversal,
        bytes calldata pk,
        bytes calldata sig
    ) external nonReentrant {
        if (module == address(0)) revert ZeroAddress();
        if (installedModules[module]) revert ModuleAlreadyInstalled(module);
        bytes32 digest = keccak256(
            abi.encode("XONE5051_W49_INSTALL_MODULE_V1", block.chainid, address(this), module, nonce, deadline)
        );
        _verifyColdRoot(digest, nonce, deadline, useUniversal, pk, sig);
        installedModules[module] = true;
        emit ModuleInstalled(module, nonce);
    }

    function uninstallModule(
        address module,
        uint64 nonce,
        uint64 deadline,
        bool useUniversal,
        bytes calldata pk,
        bytes calldata sig
    ) external nonReentrant {
        if (!installedModules[module]) revert ModuleNotInstalled(module);
        bytes32 digest = keccak256(
            abi.encode("XONE5051_W49_UNINSTALL_MODULE_V1", block.chainid, address(this), module, nonce, deadline)
        );
        _verifyColdRoot(digest, nonce, deadline, useUniversal, pk, sig);
        installedModules[module] = false;
        emit ModuleUninstalled(module, nonce);
    }

    function setGuard(
        address newGuard,
        uint64 nonce,
        uint64 deadline,
        bool useUniversal,
        bytes calldata pk,
        bytes calldata sig
    ) external nonReentrant {
        bytes32 digest = keccak256(
            abi.encode("XONE5051_W49_SET_GUARD_V1", block.chainid, address(this), newGuard, nonce, deadline)
        );
        _verifyColdRoot(digest, nonce, deadline, useUniversal, pk, sig);
        address oldGuard = guard;
        guard = newGuard;
        if (newGuard != address(0)) {
            IPQModuleGuard(newGuard).registerGuardian(coldRootKeyHash);
        }
        emit GuardUpdated(oldGuard, newGuard, nonce);
    }

    function configureGuardPolicy(
        address module,
        bool enabled,
        uint256 maxPerTxValue,
        uint256 dailyLimit,
        uint256 maxNativeDrop,
        uint256 maxTokenDrop,
        address trackedToken,
        address[] calldata targets,
        bytes4[] calldata selectors,
        uint64 nonce,
        uint64 deadline,
        bool useUniversal,
        bytes calldata pk,
        bytes calldata sig
    ) external nonReentrant {
        if (guard == address(0)) revert GuardNotSet();
        bytes32 digest = keccak256(
            abi.encode(
                "XONE5051_W49_CONFIG_GUARD_V1",
                block.chainid,
                address(this),
                module,
                enabled,
                maxPerTxValue,
                dailyLimit,
                maxNativeDrop,
                maxTokenDrop,
                trackedToken,
                keccak256(abi.encode(targets)),
                keccak256(abi.encode(selectors)),
                nonce,
                deadline
            )
        );
        _verifyColdRoot(digest, nonce, deadline, useUniversal, pk, sig);
        IPQModuleGuard(guard).setModulePolicy(
            module,
            enabled,
            maxPerTxValue,
            dailyLimit,
            maxNativeDrop,
            maxTokenDrop,
            trackedToken,
            targets,
            selectors
        );
    }

    function rotateOperationalSigner(
        uint8 newScheme,
        bytes32 newOpKeyHash,
        uint64 nonce,
        uint64 deadline,
        bool useUniversal,
        bytes calldata pk,
        bytes calldata sig
    ) external nonReentrant {
        if (newScheme != SCHEME_MLDSA44 && newScheme != SCHEME_MLDSA65) revert UnsupportedScheme(newScheme);
        if (newOpKeyHash == bytes32(0)) revert ZeroKeyHash();
        bytes32 digest = keccak256(
            abi.encode("XONE5051_W49_ROTATE_OP_V1", block.chainid, address(this), newScheme, newOpKeyHash, nonce, deadline)
        );
        _verifyColdRoot(digest, nonce, deadline, useUniversal, pk, sig);
        uint8 oldScheme = opScheme;
        opScheme = newScheme;
        opKeyHash = newOpKeyHash;
        rotationCount += 1;
        emit OperationalSignerRotated(oldScheme, newScheme, newOpKeyHash, nonce);
    }

    // -------------------------------------------------------------------------
    // Relayer-Sponsored Execution (Operational ML-DSA-65 / ML-DSA-44)
    // -------------------------------------------------------------------------

    function sponsoredDigest(SponsoredIntent calldata intent) public view returns (bytes32) {
        return keccak256(
            abi.encode(
                "XONE5051_W49_SPONSORED_V1",
                block.chainid,
                address(this),
                intent.nonce,
                intent.deadline,
                intent.target,
                intent.value,
                keccak256(intent.data),
                intent.maxRelayerFee,
                intent.feeToken
            )
        );
    }

    function executeSponsored(
        SponsoredIntent calldata intent,
        uint256 actualRelayerFee,
        uint8 claimedScheme,
        bool useUniversal,
        bytes calldata pk,
        bytes calldata sig
    ) external nonReentrant returns (bytes memory result) {
        if (block.timestamp > intent.deadline) revert IntentExpired(intent.deadline, block.timestamp);
        if (intent.nonce != opNonce) revert InvalidNonce(intent.nonce, opNonce);
        if (actualRelayerFee > intent.maxRelayerFee) {
            revert RelayerFeeExceedsMax(actualRelayerFee, intent.maxRelayerFee);
        }
        if (claimedScheme != opScheme) revert WrongOperationalScheme(claimedScheme, opScheme);
        bytes32 pkHash = keccak256(pk);
        if (pkHash != opKeyHash) revert UnknownSignerKey(pkHash);

        bytes32 digest = sponsoredDigest(intent);
        if (!_verifyPQ(claimedScheme, useUniversal, pk, digest, sig)) {
            revert InvalidPQSignature();
        }

        // Consume nonce before any external interaction.
        opNonce = intent.nonce + 1;

        bytes memory guardCtx;
        address g = guard;
        if (g != address(0)) {
            guardCtx = IPQModuleGuard(g).checkBeforeExecution(address(this), intent.target, intent.value, intent.data);
        }

        (bool ok, bytes memory ret) = intent.target.call{value: intent.value}(intent.data);
        if (!ok) revert ExecutionFailed();

        if (g != address(0)) {
            IPQModuleGuard(g).checkAfterExecution(guardCtx);
        }

        // Deterministic relayer reimbursement after verification and guard checks pass.
        if (actualRelayerFee > 0) {
            if (intent.feeToken == address(0)) {
                (bool feeOk, ) = msg.sender.call{value: actualRelayerFee}("");
                if (!feeOk) revert FeeReimbursementFailed();
                totalNativeFeesPaid += actualRelayerFee;
            } else {
                bool feeOk = IERC20Transfer(intent.feeToken).transfer(msg.sender, actualRelayerFee);
                if (!feeOk) revert FeeReimbursementFailed();
                totalTokenFeesPaid += actualRelayerFee;
            }
        }

        sponsoredExecCount += 1;
        emit SponsoredExecuted(
            msg.sender,
            intent.target,
            intent.value,
            intent.nonce,
            intent.feeToken,
            actualRelayerFee,
            claimedScheme,
            useUniversal
        );
        return ret;
    }

    // -------------------------------------------------------------------------
    // Modular Execution (Guarded by PQModuleGuard)
    // -------------------------------------------------------------------------

    function executeFromModule(
        address target,
        uint256 value,
        bytes calldata data
    ) external nonReentrant returns (bytes memory result) {
        if (!installedModules[msg.sender]) revert ModuleNotInstalled(msg.sender);

        bytes memory guardCtx;
        address g = guard;
        if (g != address(0)) {
            guardCtx = IPQModuleGuard(g).checkBeforeExecution(msg.sender, target, value, data);
        }

        (bool ok, bytes memory ret) = target.call{value: value}(data);
        if (!ok) revert ExecutionFailed();

        if (g != address(0)) {
            IPQModuleGuard(g).checkAfterExecution(guardCtx);
        }

        moduleExecCount += 1;
        bytes4 sel = data.length >= 4 ? bytes4(data[:4]) : bytes4(0);
        emit ModuleExecuted(msg.sender, target, value, sel);
        return ret;
    }

    // -------------------------------------------------------------------------
    // ERC-1271 Signature Verification (Operational ML-DSA-65 / ML-DSA-44)
    // -------------------------------------------------------------------------

    function isValidSignature(bytes32 hash, bytes calldata signature) external view returns (bytes4) {
        if (signature.length < 128) return ERC1271_INVALID;
        (uint8 scheme, bool useUniversal, bytes memory pk, bytes memory sig) =
            abi.decode(signature, (uint8, bool, bytes, bytes));
        if (scheme != opScheme) return ERC1271_INVALID;
        if (keccak256(pk) != opKeyHash) return ERC1271_INVALID;
        if (!_verifyPQMem(scheme, useUniversal, pk, hash, sig)) return ERC1271_INVALID;
        return ERC1271_MAGIC;
    }

    // -------------------------------------------------------------------------
    // Internal PQ Precompile Verification
    // -------------------------------------------------------------------------

    function _verifyColdRoot(
        bytes32 digest,
        uint64 nonce,
        uint64 deadline,
        bool useUniversal,
        bytes calldata pk,
        bytes calldata sig
    ) internal {
        if (block.timestamp > deadline) revert IntentExpired(deadline, block.timestamp);
        if (nonce != coldNonce) revert InvalidNonce(nonce, coldNonce);
        bytes32 pkHash = keccak256(pk);
        if (pkHash != coldRootKeyHash) revert UnknownSignerKey(pkHash);
        if (!_verifyPQ(SCHEME_SLHDSA128S, useUniversal, pk, digest, sig)) {
            revert InvalidPQSignature();
        }
        coldNonce = nonce + 1;
    }

    function _verifyPQ(
        uint8 scheme,
        bool useUniversal,
        bytes calldata pk,
        bytes32 digest,
        bytes calldata sig
    ) internal view returns (bool) {
        uint256 algId;
        if (scheme == SCHEME_MLDSA44) {
            if (pk.length != 1312) revert InvalidPubKeyLength(scheme, pk.length);
            if (sig.length != 2420) revert InvalidSigLength(scheme, sig.length);
            algId = ALG_ID_MLDSA44;
        } else if (scheme == SCHEME_MLDSA65) {
            if (pk.length != 1952) revert InvalidPubKeyLength(scheme, pk.length);
            if (sig.length != 3309) revert InvalidSigLength(scheme, sig.length);
            algId = ALG_ID_MLDSA65;
        } else if (scheme == SCHEME_SLHDSA128S) {
            if (pk.length != 32) revert InvalidPubKeyLength(scheme, pk.length);
            if (sig.length != 7856) revert InvalidSigLength(scheme, sig.length);
            algId = ALG_ID_SLHDSA128S;
        } else {
            revert UnsupportedScheme(scheme);
        }

        bool ok;
        bytes memory ret;
        if (useUniversal) {
            (ok, ret) = PC_UNIVERSAL.staticcall(
                abi.encode(algId, pk, abi.encodePacked(digest), sig)
            );
        } else if (scheme == SCHEME_MLDSA44) {
            // 0x0114: pk(1312) || msg(32) || sig(2420)
            (ok, ret) = PC_MLDSA44.staticcall(abi.encodePacked(pk, digest, sig));
        } else if (scheme == SCHEME_MLDSA65) {
            // 0x0113: pk(1952) || sig(3309) || msg(32)
            (ok, ret) = PC_MLDSA65.staticcall(abi.encodePacked(pk, sig, digest));
        } else {
            // 0x0115: pk(32) || sig(7856) || msg(32)
            (ok, ret) = PC_SLHDSA128S.staticcall(abi.encodePacked(pk, sig, digest));
        }
        return ok && ret.length == 32 && abi.decode(ret, (uint256)) == 1;
    }

    function _verifyPQMem(
        uint8 scheme,
        bool useUniversal,
        bytes memory pk,
        bytes32 digest,
        bytes memory sig
    ) internal view returns (bool) {
        uint256 algId;
        if (scheme == SCHEME_MLDSA44) {
            if (pk.length != 1312 || sig.length != 2420) return false;
            algId = ALG_ID_MLDSA44;
        } else if (scheme == SCHEME_MLDSA65) {
            if (pk.length != 1952 || sig.length != 3309) return false;
            algId = ALG_ID_MLDSA65;
        } else {
            return false;
        }

        bool ok;
        bytes memory ret;
        if (useUniversal) {
            (ok, ret) = PC_UNIVERSAL.staticcall(
                abi.encode(algId, pk, abi.encodePacked(digest), sig)
            );
        } else if (scheme == SCHEME_MLDSA44) {
            (ok, ret) = PC_MLDSA44.staticcall(abi.encodePacked(pk, digest, sig));
        } else {
            (ok, ret) = PC_MLDSA65.staticcall(abi.encodePacked(pk, sig, digest));
        }
        return ok && ret.length == 32 && abi.decode(ret, (uint256)) == 1;
    }
}
