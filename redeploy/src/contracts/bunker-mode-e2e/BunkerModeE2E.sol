// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

/// @dev Post-Quantum precompile verification library for xOne 5051.
///      0x0113 = VERIFY_MLDSA65          (FIPS 204, pk 1,952 B, sig 3,309 B, raw pk||sig||digest)
///      0x0115 = VERIFY_SLHDSA_SHA2_128S (FIPS 205 Cat 1, pk 32 B, sig 7,856 B, raw pk||sig||digest)
///      0x0101 = PQ_VERIFY extended      (scheme 0x000c = SLH-DSA-SHA2-192s, FIPS 205 Cat 3,
///                                        pk 48 B, sig 16,224 B, ABI-encoded (schemeId, pk, msg, sig))
library BunkerPQVerify {
    address internal constant MLDSA65 = address(0x0113);
    address internal constant SLHDSA128S = address(0x0115);
    address internal constant PQ_VERIFY = address(0x0101);
    uint256 internal constant SCHEME_SLHDSA_SHA2_192S = 0x000c;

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

    function verifySLHDSA192S(bytes calldata pk, bytes calldata sig, bytes32 digest)
        internal
        view
        returns (bool valid, uint256 precompileGas)
    {
        if (pk.length != 48 || sig.length != 16224) return (false, 0);
        bytes memory payload = abi.encode(SCHEME_SLHDSA_SHA2_192S, pk, abi.encodePacked(digest), sig);
        uint256 g0 = gasleft();
        (bool ok, bytes memory ret) = PQ_VERIFY.staticcall(payload);
        precompileGas = g0 - gasleft();
        valid = ok && ret.length == 32 && abi.decode(ret, (uint256)) == 1;
    }
}

interface IERC20Minimal {
    function transfer(address to, uint256 amount) external returns (bool);
    function balanceOf(address account) external view returns (uint256);
}

/// @title BunkerUSD — 6-decimal ERC-20 token (BUSD) for the end-user Bunker Mode E2E run on xOne 5051
contract BunkerUSD {
    string public constant name = "Bunker Mode USD";
    string public constant symbol = "BUSD";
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

/// @title BunkerSmartAccount — End-user smart wallet with 1-block hash-based Bunker Mode on xOne 5051
/// @notice Normal day: classical EOA or SSTORE2-backed ML-DSA-65 (0x0113).
///         Bunker Mode: both ECDSA and ML-DSA-65 are hard-locked; the user continues paying via
///         relayed SLH-DSA-SHA2-128s (0x0115) and performs escape sweeps / key rotation + bunker exit
///         via SLH-DSA-SHA2-192s (0x0101 extended scheme 0x000c) — zero lattice assumptions.
contract BunkerSmartAccount {
    enum Mode {
        NORMAL,
        BUNKER
    }

    address public immutable owner;
    bytes32 public immutable bunker128Hash;
    bytes32 public immutable bunker192Hash;

    Mode public mode;
    uint256 public modeChangedBlock;
    uint256 public mldsaNonce;
    uint256 public bunkerNonce;
    uint256 public keyEpoch;

    address public mldsaPointer;
    bytes32 public mldsaPubkeyHash;

    event PrimaryMLDSARegistered(uint256 indexed keyEpoch, address indexed pointer, bytes32 pubkeyHash, uint256 runtimeBytes);
    event ClassicalTransfer(address indexed token, address indexed to, uint256 amount);
    event MLDSATransfer(address indexed token, address indexed to, uint256 amount, uint256 nonce, uint256 precompileGas);
    event BunkerModeEntered(uint256 indexed blockNumber, uint256 nonce, uint256 precompileGas);
    event BunkerSLH128Transfer(address indexed token, address indexed to, uint256 amount, uint256 nonce, uint256 precompileGas);
    event BunkerSLH192Transfer(address indexed token, address indexed to, uint256 amount, uint256 nonce, uint256 precompileGas);
    event BunkerExitedAndKeyRotated(
        uint256 indexed blockNumber,
        uint256 indexed newKeyEpoch,
        address indexed newPointer,
        bytes32 newPubkeyHash,
        uint256 nonce,
        uint256 precompileGas
    );

    error NotOwner();
    error ZeroAddress();
    error ZeroAmount();
    error InvalidPubkeyLength();
    error SSTORE2DeployFailed();
    error PrimaryKeyNotSet();
    error PrimaryKeyAlreadySet();
    error DisabledInBunkerMode();
    error AlreadyInBunkerMode();
    error NotInBunkerMode();
    error DeadlineExpired();
    error BunkerKeyHashMismatch();
    error InvalidMLDSASignature();
    error InvalidSLHDSA128Signature();
    error InvalidSLHDSA192Signature();
    error TokenTransferFailed();

    constructor(address _owner, bytes32 _bunker128Hash, bytes32 _bunker192Hash) {
        if (_owner == address(0) || _bunker128Hash == bytes32(0) || _bunker192Hash == bytes32(0)) {
            revert ZeroAddress();
        }
        owner = _owner;
        bunker128Hash = _bunker128Hash;
        bunker192Hash = _bunker192Hash;
        mode = Mode.NORMAL;
        modeChangedBlock = block.number;
    }

    function _deploySSTORE2MLDSA(bytes calldata pubkey) internal returns (address ptr, bytes32 h) {
        if (pubkey.length != 1952) revert InvalidPubkeyLength();
        bytes memory creationCode = abi.encodePacked(hex"6107a180600a3d393df300", pubkey);
        assembly {
            ptr := create(0, add(creationCode, 0x20), mload(creationCode))
        }
        if (ptr == address(0)) revert SSTORE2DeployFailed();
        h = keccak256(pubkey);
    }

    function _readSSTORE2MLDSA(address ptr) internal view returns (bytes memory pk) {
        pk = new bytes(1952);
        assembly {
            extcodecopy(ptr, add(pk, 0x20), 1, 1952)
        }
    }

    /// @notice One-time setup: store the user's 1,952-byte ML-DSA-65 public key in an SSTORE2 pointer.
    function registerPrimaryMLDSA(bytes calldata pubkey) external returns (address ptr) {
        if (msg.sender != owner) revert NotOwner();
        if (mode != Mode.NORMAL) revert DisabledInBunkerMode();
        if (mldsaPointer != address(0)) revert PrimaryKeyAlreadySet();

        bytes32 h;
        (ptr, h) = _deploySSTORE2MLDSA(pubkey);
        mldsaPointer = ptr;
        mldsaPubkeyHash = h;
        keyEpoch = 1;
        emit PrimaryMLDSARegistered(1, ptr, h, 1953);
    }

    /// @notice Classical EOA baseline transfer — works in NORMAL mode, hard-reverts in BUNKER mode.
    function transferClassical(address token, address to, uint256 amount) external {
        if (msg.sender != owner) revert NotOwner();
        if (mode != Mode.NORMAL) revert DisabledInBunkerMode();
        if (to == address(0)) revert ZeroAddress();
        if (amount == 0) revert ZeroAmount();
        if (!IERC20Minimal(token).transfer(to, amount)) revert TokenTransferFailed();
        emit ClassicalTransfer(token, to, amount);
    }

    function digestMLDSATransfer(address token, address to, uint256 amount, uint256 nonce, uint256 deadline)
        public
        view
        returns (bytes32)
    {
        return keccak256(
            abi.encode(block.chainid, address(this), "BUNKER_MLDSA_TRANSFER", keyEpoch, token, to, amount, nonce, deadline)
        );
    }

    /// @notice Everyday relayed payment using ML-DSA-65 (0x0113) + SSTORE2 — hard-reverts in BUNKER mode.
    function transferWithMLDSA(
        address token,
        address to,
        uint256 amount,
        uint256 deadline,
        bytes calldata sig
    ) external {
        if (mode != Mode.NORMAL) revert DisabledInBunkerMode();
        if (mldsaPointer == address(0)) revert PrimaryKeyNotSet();
        if (to == address(0)) revert ZeroAddress();
        if (amount == 0) revert ZeroAmount();
        if (block.timestamp > deadline) revert DeadlineExpired();

        uint256 nonce = mldsaNonce;
        bytes32 digest = digestMLDSATransfer(token, to, amount, nonce, deadline);
        bytes memory pk = _readSSTORE2MLDSA(mldsaPointer);
        (bool ok, uint256 pg) = BunkerPQVerify.verifyMLDSA65(pk, sig, digest);
        if (!ok) revert InvalidMLDSASignature();

        mldsaNonce = nonce + 1;
        if (!IERC20Minimal(token).transfer(to, amount)) revert TokenTransferFailed();
        emit MLDSATransfer(token, to, amount, nonce, pg);
    }

    function digestEnterBunker(uint256 nonce, uint256 deadline) public view returns (bytes32) {
        return keccak256(abi.encode(block.chainid, address(this), "BUNKER_ENTER", nonce, deadline));
    }

    /// @notice 1-block Bunker Mode activation signed by pre-committed SLH-DSA-SHA2-128s (0x0115).
    ///         Immediately freezes both ECDSA and ML-DSA-65 entrypoints.
    function enterBunkerMode(bytes calldata pk128, uint256 deadline, bytes calldata sig128) external {
        if (mode == Mode.BUNKER) revert AlreadyInBunkerMode();
        if (block.timestamp > deadline) revert DeadlineExpired();
        if (pk128.length != 32 || keccak256(pk128) != bunker128Hash) revert BunkerKeyHashMismatch();

        uint256 nonce = bunkerNonce;
        bytes32 digest = digestEnterBunker(nonce, deadline);
        (bool ok, uint256 pg) = BunkerPQVerify.verifySLHDSA128S(pk128, sig128, digest);
        if (!ok) revert InvalidSLHDSA128Signature();

        bunkerNonce = nonce + 1;
        mode = Mode.BUNKER;
        modeChangedBlock = block.number;
        emit BunkerModeEntered(block.number, nonce, pg);
    }

    function digestBunkerTransfer128(address token, address to, uint256 amount, uint256 nonce, uint256 deadline)
        public
        view
        returns (bytes32)
    {
        return keccak256(
            abi.encode(block.chainid, address(this), "BUNKER_SLH128_TRANSFER", token, to, amount, nonce, deadline)
        );
    }

    /// @notice Relayed everyday payment while inside Bunker Mode using SLH-DSA-SHA2-128s (0x0115).
    function transferInBunker128(
        address token,
        address to,
        uint256 amount,
        uint256 deadline,
        bytes calldata pk128,
        bytes calldata sig128
    ) external {
        if (mode != Mode.BUNKER) revert NotInBunkerMode();
        if (to == address(0)) revert ZeroAddress();
        if (amount == 0) revert ZeroAmount();
        if (block.timestamp > deadline) revert DeadlineExpired();
        if (pk128.length != 32 || keccak256(pk128) != bunker128Hash) revert BunkerKeyHashMismatch();

        uint256 nonce = bunkerNonce;
        bytes32 digest = digestBunkerTransfer128(token, to, amount, nonce, deadline);
        (bool ok, uint256 pg) = BunkerPQVerify.verifySLHDSA128S(pk128, sig128, digest);
        if (!ok) revert InvalidSLHDSA128Signature();

        bunkerNonce = nonce + 1;
        if (!IERC20Minimal(token).transfer(to, amount)) revert TokenTransferFailed();
        emit BunkerSLH128Transfer(token, to, amount, nonce, pg);
    }

    function digestBunkerTransfer192(address token, address to, uint256 amount, uint256 nonce, uint256 deadline)
        public
        view
        returns (bytes32)
    {
        return keccak256(
            abi.encode(block.chainid, address(this), "BUNKER_SLH192_TRANSFER", token, to, amount, nonce, deadline)
        );
    }

    /// @notice High-security escape transfer inside Bunker Mode using SLH-DSA-SHA2-192s (0x0101 scheme 0x000c).
    function transferInBunker192(
        address token,
        address to,
        uint256 amount,
        uint256 deadline,
        bytes calldata pk192,
        bytes calldata sig192
    ) external {
        if (mode != Mode.BUNKER) revert NotInBunkerMode();
        if (to == address(0)) revert ZeroAddress();
        if (amount == 0) revert ZeroAmount();
        if (block.timestamp > deadline) revert DeadlineExpired();
        if (pk192.length != 48 || keccak256(pk192) != bunker192Hash) revert BunkerKeyHashMismatch();

        uint256 nonce = bunkerNonce;
        bytes32 digest = digestBunkerTransfer192(token, to, amount, nonce, deadline);
        (bool ok, uint256 pg) = BunkerPQVerify.verifySLHDSA192S(pk192, sig192, digest);
        if (!ok) revert InvalidSLHDSA192Signature();

        bunkerNonce = nonce + 1;
        if (!IERC20Minimal(token).transfer(to, amount)) revert TokenTransferFailed();
        emit BunkerSLH192Transfer(token, to, amount, nonce, pg);
    }

    function digestExitBunkerAndRotate(bytes32 newPkHash, uint256 nonce, uint256 deadline)
        public
        view
        returns (bytes32)
    {
        return keccak256(
            abi.encode(block.chainid, address(this), "BUNKER_EXIT_ROTATE", newPkHash, nonce, deadline)
        );
    }

    /// @notice Atomic Bunker Exit + Primary ML-DSA-65 Key Rotation authorized by SLH-DSA-SHA2-192s (0x0101 scheme 0x000c).
    function exitBunkerAndRotateKey(
        bytes calldata newMlDsaPk,
        uint256 deadline,
        bytes calldata pk192,
        bytes calldata sig192
    ) external returns (address newPtr) {
        if (mode != Mode.BUNKER) revert NotInBunkerMode();
        if (block.timestamp > deadline) revert DeadlineExpired();
        if (newMlDsaPk.length != 1952) revert InvalidPubkeyLength();
        if (pk192.length != 48 || keccak256(pk192) != bunker192Hash) revert BunkerKeyHashMismatch();

        uint256 nonce = bunkerNonce;
        bytes32 newPkHash = keccak256(newMlDsaPk);
        bytes32 digest = digestExitBunkerAndRotate(newPkHash, nonce, deadline);
        (bool ok, uint256 pg) = BunkerPQVerify.verifySLHDSA192S(pk192, sig192, digest);
        if (!ok) revert InvalidSLHDSA192Signature();

        bytes32 h;
        (newPtr, h) = _deploySSTORE2MLDSA(newMlDsaPk);
        bunkerNonce = nonce + 1;
        keyEpoch += 1;
        mldsaPointer = newPtr;
        mldsaPubkeyHash = h;
        mode = Mode.NORMAL;
        modeChangedBlock = block.number;
        emit BunkerExitedAndKeyRotated(block.number, keyEpoch, newPtr, h, nonce, pg);
    }
}
