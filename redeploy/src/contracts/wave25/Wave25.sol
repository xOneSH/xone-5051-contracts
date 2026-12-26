// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

/// @dev Post-Quantum precompile verification helpers on xOne 5051.
///      Input layout: publicKey || signature || message (32-byte digest).
///      0x0113 = VERIFY_MLDSA65 (FIPS 204, pk 1,952 B, sig 3,309 B)
///      0x0115 = VERIFY_SLHDSA_SHA2_128S (FIPS 205, pk 32 B, sig 7,856 B)
library PQVerify {
    address internal constant MLDSA65 = address(0x0113);
    address internal constant SLHDSA128S = address(0x0115);

    function verifyMLDSA65(bytes memory pk, bytes calldata sig, bytes32 digest)
        internal
        view
        returns (bool valid, uint256 precompileGas)
    {
        if (pk.length != 1952 || sig.length != 3309) return (false, 0);
        bytes memory payload = bytes.concat(pk, sig, digest);
        uint256 g0 = gasleft();
        (bool ok, bytes memory ret) = MLDSA65.staticcall(payload);
        precompileGas = g0 - gasleft();
        valid = ok && ret.length == 32 && abi.decode(ret, (uint256)) == 1;
    }

    function verifySLHDSA128S(bytes calldata pk, bytes calldata sig, bytes32 digest)
        internal
        view
        returns (bool valid, uint256 precompileGas)
    {
        if (pk.length != 32 || sig.length != 7856) return (false, 0);
        bytes memory payload = bytes.concat(pk, sig, digest);
        uint256 g0 = gasleft();
        (bool ok, bytes memory ret) = SLHDSA128S.staticcall(payload);
        precompileGas = g0 - gasleft();
        valid = ok && ret.length == 32 && abi.decode(ret, (uint256)) == 1;
    }
}

interface IERC20 {
    function balanceOf(address account) external view returns (uint256);
    function allowance(address owner, address spender) external view returns (uint256);
    function approve(address spender, uint256 amount) external returns (bool);
    function transfer(address to, uint256 amount) external returns (bool);
    function transferFrom(address from, address to, uint256 amount) external returns (bool);
}

/// @title Wave25Asset — 6-decimal ERC-20 mock asset (W25USD) for Wave 25 yield vault
contract Wave25Asset {
    string public constant name = "Wave 25 Yield USD";
    string public constant symbol = "W25USD";
    uint8 public constant decimals = 6;

    address public immutable owner;
    uint256 public totalSupply;
    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);

    error NotOwner();
    error InsufficientBalance();
    error InsufficientAllowance();

    constructor() {
        owner = address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90);
    }

    function mint(address to, uint256 amount) external {
        if (msg.sender != owner) revert NotOwner();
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
        if (balanceOf[msg.sender] < amount) revert InsufficientBalance();
        unchecked {
            balanceOf[msg.sender] -= amount;
            balanceOf[to] += amount;
        }
        emit Transfer(msg.sender, to, amount);
        return true;
    }

    function transferFrom(address from, address to, uint256 amount) external returns (bool) {
        uint256 allowed = allowance[from][msg.sender];
        if (allowed < amount) revert InsufficientAllowance();
        if (balanceOf[from] < amount) revert InsufficientBalance();
        unchecked {
            if (allowed != type(uint256).max) {
                allowance[from][msg.sender] = allowed - amount;
            }
            balanceOf[from] -= amount;
            balanceOf[to] += amount;
        }
        emit Transfer(from, to, amount);
        return true;
    }
}

/// @title SSTORE2PQKeyRegistry — Stores a user's 1,952-byte ML-DSA-65 public key once as contract runtime bytecode
/// @notice Prefixing with 0x00 (STOP) yields a 1,953-byte (0x07a1) data contract readable via EXTCODECOPY.
contract SSTORE2PQKeyRegistry {
    struct KeyRecord {
        address pointer;
        bytes32 pkHash;
    }

    mapping(address => KeyRecord) public records;

    event PubkeyRegistered(address indexed account, address indexed pointer, bytes32 pubkeyHash, uint256 runtimeBytes);

    error InvalidPubkeyLength();
    error KeyAlreadyRegistered();
    error SSTORE2DeployFailed();
    error KeyNotRegistered();
    error KeyHashMismatch();

    function registerPubkey(bytes calldata pubkey) external returns (address ptr) {
        if (pubkey.length != 1952) revert InvalidPubkeyLength();
        if (records[msg.sender].pointer != address(0)) revert KeyAlreadyRegistered();

        // Runtime bytecode: 0x00 (STOP) || pubkey (1,952 B) => 1,953 B (0x07a1).
        bytes memory creationCode = abi.encodePacked(hex"6107a180600a3d393df300", pubkey);
        assembly {
            ptr := create(0, add(creationCode, 0x20), mload(creationCode))
        }
        if (ptr == address(0)) revert SSTORE2DeployFailed();

        bytes32 h = keccak256(pubkey);
        records[msg.sender] = KeyRecord({pointer: ptr, pkHash: h});
        emit PubkeyRegistered(msg.sender, ptr, h, 1953);
    }

    function pointerOf(address account) external view returns (address) {
        return records[account].pointer;
    }

    function pubkeyHash(address account) external view returns (bytes32) {
        return records[account].pkHash;
    }

    function readPubkey(address account) external view returns (bytes memory pk) {
        KeyRecord memory rec = records[account];
        if (rec.pointer == address(0)) revert KeyNotRegistered();

        address ptr = rec.pointer;
        pk = new bytes(1952);
        assembly {
            extcodecopy(ptr, add(pk, 0x20), 1, 1952)
        }
        if (keccak256(pk) != rec.pkHash) revert KeyHashMismatch();
    }
}

/// @title QuantumCircuitBreaker — Protocol-wide SLH-DSA-SHA2-128s (0x0115) emergency mode controller
contract QuantumCircuitBreaker {
    enum Mode {
        NORMAL,
        PQ_ONLY_EMERGENCY
    }

    Mode public mode;
    bytes32 public immutable guardianPubkeyHash;
    uint256 public guardianNonce;

    event EmergencyTriggered(bytes32 indexed reasonHash, uint256 indexed nonce, address indexed relayer, uint256 verifyGas);
    event NormalRestored(bytes32 indexed resolutionHash, uint256 indexed nonce, address indexed relayer, uint256 verifyGas);

    error InvalidInput();
    error AlreadyInEmergency();
    error NotInEmergency();
    error InvalidGuardianNonce();
    error DeadlineExpired();
    error InvalidGuardianPubkey();
    error InvalidSLHDSASignature();

    constructor(bytes32 _guardianPubkeyHash) {
        if (_guardianPubkeyHash == bytes32(0)) revert InvalidInput();
        guardianPubkeyHash = _guardianPubkeyHash;
        mode = Mode.NORMAL;
    }

    function isEmergency() external view returns (bool) {
        return mode == Mode.PQ_ONLY_EMERGENCY;
    }

    function triggerDigest(bytes32 reasonHash, uint256 nonce, uint256 deadline) public view returns (bytes32) {
        return keccak256(
            abi.encode(block.chainid, address(this), "TRIGGER_EMERGENCY", reasonHash, nonce, deadline)
        );
    }

    function restoreDigest(bytes32 resolutionHash, uint256 nonce, uint256 deadline) public view returns (bytes32) {
        return keccak256(
            abi.encode(block.chainid, address(this), "RESTORE_NORMAL", resolutionHash, nonce, deadline)
        );
    }

    function triggerEmergency(
        bytes32 reasonHash,
        uint256 nonce,
        uint256 deadline,
        bytes calldata slhPubkey,
        bytes calldata slhSig
    ) external {
        if (nonce != guardianNonce) revert InvalidGuardianNonce();
        if (mode == Mode.PQ_ONLY_EMERGENCY) revert AlreadyInEmergency();
        if (block.timestamp > deadline) revert DeadlineExpired();
        if (slhPubkey.length != 32 || keccak256(slhPubkey) != guardianPubkeyHash) revert InvalidGuardianPubkey();

        bytes32 digest = triggerDigest(reasonHash, nonce, deadline);
        (bool valid, uint256 verifyGas) = PQVerify.verifySLHDSA128S(slhPubkey, slhSig, digest);
        if (!valid) revert InvalidSLHDSASignature();

        guardianNonce = nonce + 1;
        mode = Mode.PQ_ONLY_EMERGENCY;
        emit EmergencyTriggered(reasonHash, nonce, msg.sender, verifyGas);
    }

    function restoreNormal(
        bytes32 resolutionHash,
        uint256 nonce,
        uint256 deadline,
        bytes calldata slhPubkey,
        bytes calldata slhSig
    ) external {
        if (nonce != guardianNonce) revert InvalidGuardianNonce();
        if (mode != Mode.PQ_ONLY_EMERGENCY) revert NotInEmergency();
        if (block.timestamp > deadline) revert DeadlineExpired();
        if (slhPubkey.length != 32 || keccak256(slhPubkey) != guardianPubkeyHash) revert InvalidGuardianPubkey();

        bytes32 digest = restoreDigest(resolutionHash, nonce, deadline);
        (bool valid, uint256 verifyGas) = PQVerify.verifySLHDSA128S(slhPubkey, slhSig, digest);
        if (!valid) revert InvalidSLHDSASignature();

        guardianNonce = nonce + 1;
        mode = Mode.NORMAL;
        emit NormalRestored(resolutionHash, nonce, msg.sender, verifyGas);
    }
}

interface IQuantumCircuitBreaker {
    function isEmergency() external view returns (bool);
}

interface ISSTORE2PQKeyRegistry {
    function pubkeyHash(address account) external view returns (bytes32);
    function readPubkey(address account) external view returns (bytes memory);
}

/// @title PQCircuitBreakerERC4626 — ERC-4626 Yield Vault with Quantum Circuit Breaker & PQ-Only Escape Hatch
contract PQCircuitBreakerERC4626 {
    string public constant name = "PQ Protected W25USD Vault";
    string public constant symbol = "pqW25USD";
    uint8 public constant decimals = 6;

    uint256 public constant VIRTUAL_OFFSET = 1000;

    IERC20 public immutable asset;
    IQuantumCircuitBreaker public immutable breaker;
    ISSTORE2PQKeyRegistry public immutable registry;

    uint256 public totalSupply;
    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;
    mapping(address => uint256) public pqNonce;

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);
    event Deposit(address indexed sender, address indexed owner, uint256 assets, uint256 shares);
    event Withdraw(address indexed sender, address indexed receiver, address indexed owner, uint256 assets, uint256 shares);
    event YieldDonated(address indexed donor, uint256 assets, uint256 newTotalAssets);
    event PQVerifyGas(bytes32 indexed op, uint256 verifyGas);

    error ClassicalDisabledInEmergency();
    error DepositsDisabledInEmergency();
    error ZeroAmount();
    error ZeroAddress();
    error InsufficientShares();
    error InsufficientAllowance();
    error TransferFailed();
    error InvalidNonce();
    error DeadlineExpired();
    error KeyNotRegistered();
    error PubkeyHashMismatch();
    error InvalidMLDSASignature();

    constructor(address _asset, address _breaker, address _registry) {
        if (_asset == address(0) || _breaker == address(0) || _registry == address(0)) revert ZeroAddress();
        asset = IERC20(_asset);
        breaker = IQuantumCircuitBreaker(_breaker);
        registry = ISSTORE2PQKeyRegistry(_registry);
    }

    // ---- ERC-4626 accounting with virtual shares/assets offset (+1000) ----

    function totalAssets() public view returns (uint256) {
        return asset.balanceOf(address(this));
    }

    function convertToShares(uint256 assets) public view returns (uint256) {
        return (assets * (totalSupply + VIRTUAL_OFFSET)) / (totalAssets() + VIRTUAL_OFFSET);
    }

    function convertToAssets(uint256 shares) public view returns (uint256) {
        return (shares * (totalAssets() + VIRTUAL_OFFSET)) / (totalSupply + VIRTUAL_OFFSET);
    }

    function donateYield(uint256 assets) external {
        if (assets == 0) revert ZeroAmount();
        if (!asset.transferFrom(msg.sender, address(this), assets)) revert TransferFailed();
        emit YieldDonated(msg.sender, assets, totalAssets());
    }

    // ---- Classical ERC-20 / ERC-4626 paths (hard-blocked during PQ_ONLY_EMERGENCY) ----

    function approve(address spender, uint256 shares) external returns (bool) {
        allowance[msg.sender][spender] = shares;
        emit Approval(msg.sender, spender, shares);
        return true;
    }

    function transfer(address to, uint256 shares) external returns (bool) {
        if (breaker.isEmergency()) revert ClassicalDisabledInEmergency();
        if (to == address(0)) revert ZeroAddress();
        if (balanceOf[msg.sender] < shares) revert InsufficientShares();
        unchecked {
            balanceOf[msg.sender] -= shares;
            balanceOf[to] += shares;
        }
        emit Transfer(msg.sender, to, shares);
        return true;
    }

    function transferFrom(address from, address to, uint256 shares) external returns (bool) {
        if (breaker.isEmergency()) revert ClassicalDisabledInEmergency();
        if (to == address(0)) revert ZeroAddress();
        uint256 allowed = allowance[from][msg.sender];
        if (allowed < shares) revert InsufficientAllowance();
        if (balanceOf[from] < shares) revert InsufficientShares();
        unchecked {
            if (allowed != type(uint256).max) {
                allowance[from][msg.sender] = allowed - shares;
            }
            balanceOf[from] -= shares;
            balanceOf[to] += shares;
        }
        emit Transfer(from, to, shares);
        return true;
    }

    function deposit(uint256 assets, address receiver) external returns (uint256 shares) {
        if (breaker.isEmergency()) revert ClassicalDisabledInEmergency();
        if (receiver == address(0)) revert ZeroAddress();
        if (assets == 0) revert ZeroAmount();
        shares = _deposit(msg.sender, assets, receiver);
    }

    function redeem(uint256 shares, address receiver, address owner) external returns (uint256 assets) {
        if (breaker.isEmergency()) revert ClassicalDisabledInEmergency();
        if (receiver == address(0)) revert ZeroAddress();
        if (shares == 0) revert ZeroAmount();
        if (msg.sender != owner) {
            uint256 allowed = allowance[owner][msg.sender];
            if (allowed < shares) revert InsufficientAllowance();
            unchecked {
                if (allowed != type(uint256).max) {
                    allowance[owner][msg.sender] = allowed - shares;
                }
            }
        }
        assets = _redeem(owner, shares, receiver);
    }

    // ---- PQ-authenticated gasless vault operations (ML-DSA-65 precompile 0x0113) ----

    function pqDepositDigest(
        address owner,
        uint256 assets,
        address receiver,
        uint256 nonce,
        uint256 deadline
    ) public view returns (bytes32) {
        return keccak256(
            abi.encode(block.chainid, address(this), "PQ_DEPOSIT", owner, assets, receiver, nonce, deadline)
        );
    }

    function pqRedeemDigest(
        address owner,
        uint256 shares,
        address receiver,
        uint256 nonce,
        uint256 deadline
    ) public view returns (bytes32) {
        return keccak256(
            abi.encode(block.chainid, address(this), "PQ_REDEEM", owner, shares, receiver, nonce, deadline)
        );
    }

    function depositWithPQRaw(
        address owner,
        uint256 assets,
        address receiver,
        uint256 nonce,
        uint256 deadline,
        bytes calldata pubkey,
        bytes calldata sig
    ) external returns (uint256 shares) {
        if (breaker.isEmergency()) revert DepositsDisabledInEmergency();
        if (receiver == address(0)) revert ZeroAddress();
        if (assets == 0) revert ZeroAmount();
        if (nonce != pqNonce[owner]) revert InvalidNonce();
        if (block.timestamp > deadline) revert DeadlineExpired();

        bytes32 expectedHash = registry.pubkeyHash(owner);
        if (expectedHash == bytes32(0)) revert KeyNotRegistered();
        if (pubkey.length != 1952 || keccak256(pubkey) != expectedHash) revert PubkeyHashMismatch();

        bytes32 digest = pqDepositDigest(owner, assets, receiver, nonce, deadline);
        (bool valid, uint256 verifyGas) = PQVerify.verifyMLDSA65(pubkey, sig, digest);
        if (!valid) revert InvalidMLDSASignature();

        pqNonce[owner] = nonce + 1;
        emit PQVerifyGas("DEPOSIT_RAW", verifyGas);
        shares = _deposit(owner, assets, receiver);
    }

    function depositWithPQSSTORE2(
        address owner,
        uint256 assets,
        address receiver,
        uint256 nonce,
        uint256 deadline,
        bytes calldata sig
    ) external returns (uint256 shares) {
        if (breaker.isEmergency()) revert DepositsDisabledInEmergency();
        if (receiver == address(0)) revert ZeroAddress();
        if (assets == 0) revert ZeroAmount();
        if (nonce != pqNonce[owner]) revert InvalidNonce();
        if (block.timestamp > deadline) revert DeadlineExpired();

        bytes memory pubkey = registry.readPubkey(owner);
        bytes32 digest = pqDepositDigest(owner, assets, receiver, nonce, deadline);
        (bool valid, uint256 verifyGas) = PQVerify.verifyMLDSA65(pubkey, sig, digest);
        if (!valid) revert InvalidMLDSASignature();

        pqNonce[owner] = nonce + 1;
        emit PQVerifyGas("DEPOSIT_SSTORE2", verifyGas);
        shares = _deposit(owner, assets, receiver);
    }

    /// @notice PQ-Only Escape Hatch: allowed in BOTH Mode.NORMAL and Mode.PQ_ONLY_EMERGENCY.
    ///         During a quantum emergency when classical deposit/redeem/transfer are frozen,
    ///         registered PQ users exit via any relayer to any fresh destination address.
    function redeemWithPQSSTORE2(
        address owner,
        uint256 shares,
        address receiver,
        uint256 nonce,
        uint256 deadline,
        bytes calldata sig
    ) external returns (uint256 assets) {
        if (receiver == address(0)) revert ZeroAddress();
        if (shares == 0) revert ZeroAmount();
        if (nonce != pqNonce[owner]) revert InvalidNonce();
        if (block.timestamp > deadline) revert DeadlineExpired();
        if (balanceOf[owner] < shares) revert InsufficientShares();

        bytes memory pubkey = registry.readPubkey(owner);
        bytes32 digest = pqRedeemDigest(owner, shares, receiver, nonce, deadline);
        (bool valid, uint256 verifyGas) = PQVerify.verifyMLDSA65(pubkey, sig, digest);
        if (!valid) revert InvalidMLDSASignature();

        pqNonce[owner] = nonce + 1;
        emit PQVerifyGas("REDEEM_SSTORE2", verifyGas);
        assets = _redeem(owner, shares, receiver);
    }

    // ---- internal accounting ----

    function _deposit(address from, uint256 assets, address receiver) internal returns (uint256 shares) {
        shares = convertToShares(assets);
        if (shares == 0) revert ZeroAmount();
        if (!asset.transferFrom(from, address(this), assets)) revert TransferFailed();
        totalSupply += shares;
        balanceOf[receiver] += shares;
        emit Transfer(address(0), receiver, shares);
        emit Deposit(msg.sender, receiver, assets, shares);
    }

    function _redeem(address owner, uint256 shares, address receiver) internal returns (uint256 assets) {
        if (balanceOf[owner] < shares) revert InsufficientShares();
        assets = convertToAssets(shares);
        if (assets == 0) revert ZeroAmount();
        unchecked {
            balanceOf[owner] -= shares;
            totalSupply -= shares;
        }
        emit Transfer(owner, address(0), shares);
        if (!asset.transfer(receiver, assets)) revert TransferFailed();
        emit Withdraw(msg.sender, receiver, owner, assets, shares);
    }
}
