// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

/// @title W42ERC20 — Minimal ERC-20 base for W42Base and W42Quote
contract W42ERC20 {
    string public name;
    string public symbol;
    uint8 public immutable decimals;
    address public immutable minter;
    uint256 public totalSupply;

    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    error OnlyMinter();
    error InsufficientBalance();
    error InsufficientAllowance();
    error ZeroAddress();

    event Transfer(address indexed from, address indexed to, uint256 amount);
    event Approval(address indexed owner, address indexed spender, uint256 amount);

    constructor(string memory _name, string memory _symbol, uint8 _decimals) {
        name = _name;
        symbol = _symbol;
        decimals = _decimals;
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

contract W42Base is W42ERC20 {
    constructor() W42ERC20("Wave42 Base Asset", "W42B", 18) {}
}

contract W42Quote is W42ERC20 {
    constructor() W42ERC20("Wave42 Quote USD", "W42Q", 6) {}
}

/// @title PQPrecompileLib42 — Layout-strict wrappers for xOne 5051 PQ precompiles
library PQPrecompileLib42 {
    address internal constant DEFAULT_MLDSA44 = address(0x0114);
    address internal constant DEFAULT_MLDSA65 = address(0x0113);
    address internal constant DEFAULT_MLDSA87 = address(0x0026);
    address internal constant DEFAULT_SLH128S = address(0x0115);

    function orDefault(address pc, address def) internal pure returns (address) {
        return pc == address(0) ? def : pc;
    }

    // 0x0114 ML-DSA-44: pk(1312) || msg(32) || sig(2420) = 3764 B
    function verifyMLDSA44(
        address pc,
        bytes calldata pk,
        bytes calldata sig,
        bytes32 digest
    ) internal view returns (bool) {
        if (pk.length != 1312 || sig.length != 2420) return false;
        bytes memory payload = abi.encodePacked(pk, digest, sig);
        (bool ok, bytes memory ret) = pc.staticcall(payload);
        return ok && ret.length >= 32 && abi.decode(ret, (uint256)) == 1;
    }

    // 0x0113 ML-DSA-65: pk(1952) || sig(3309) || msg(32) = 5293 B
    function verifyMLDSA65(
        address pc,
        bytes calldata pk,
        bytes calldata sig,
        bytes32 digest
    ) internal view returns (bool) {
        if (pk.length != 1952 || sig.length != 3309) return false;
        bytes memory payload = abi.encodePacked(pk, sig, digest);
        (bool ok, bytes memory ret) = pc.staticcall(payload);
        return ok && ret.length >= 32 && abi.decode(ret, (uint256)) == 1;
    }

    // 0x0115 SLH-DSA-SHA2-128s: pk(32) || sig(7856) || msg(32) = 7920 B
    function verifySLHDSA128S(
        address pc,
        bytes calldata pk,
        bytes calldata sig,
        bytes32 digest
    ) internal view returns (bool) {
        if (pk.length != 32 || sig.length != 7856) return false;
        bytes memory payload = abi.encodePacked(pk, sig, digest);
        (bool ok, bytes memory ret) = pc.staticcall(payload);
        return ok && ret.length >= 32 && abi.decode(ret, (uint256)) == 1;
    }
}

/// @title PQBatchOrderbook — Agile Multi-Scheme Batch Settlement & Merkle-Root PQ Order Amortization
/// @notice Stores ONLY keccak256(pubkey) commitments in contract storage; never stores raw PQ pubkeys.
contract PQBatchOrderbook {
    uint8 public constant SCHEME_MLDSA44 = 44;
    uint8 public constant SCHEME_MLDSA65 = 65;
    uint8 public constant SCHEME_SLH128S = 128;

    bytes32 public constant DOMAIN_AGILE_ORDER = keccak256("XONE_W42_AGILE_ORDER_V1");
    bytes32 public constant DOMAIN_ORDER_ROOT  = keccak256("XONE_W42_ORDER_ROOT_V1");
    bytes32 public constant DOMAIN_MERKLE_LEAF = keccak256("XONE_W42_MERKLE_LEAF_V1");

    W42Base public immutable baseToken;
    W42Quote public immutable quoteToken;
    address public immutable mlDsa44Pc;
    address public immutable mlDsa65Pc;
    address public immutable slhPc;

    struct MakerKeys {
        bytes32 pk44Hash;
        bytes32 pk65Hash;
        bytes32 pkSlhHash;
    }

    struct AgileOrder {
        address maker;
        uint256 baseAmount;
        uint256 quoteAmount;
        uint64 nonce;
        uint64 deadline;
        uint8 scheme;
        bytes pk;
        bytes sig;
    }

    struct OrderRoot {
        address maker;
        bytes32 merkleRoot;
        uint64 batchNonce;
        uint64 expiry;
        uint256 maxBaseVolume;
        uint256 filledBaseVolume;
        uint8 scheme;
        bool cancelled;
    }

    mapping(address => MakerKeys) public makerKeys;
    mapping(bytes32 => bool) public filledDirectOrder;
    mapping(address => uint64) public makerRootNonce;
    mapping(bytes32 => OrderRoot) public orderRoots;
    mapping(bytes32 => bool) public filledRootOrder;

    uint256 public totalDirectFills;
    uint256 public totalMerkleFills;

    error ZeroAddress();
    error EmptyBatch();
    error UnsupportedScheme();
    error PubkeyHashMismatch();
    error InvalidBatchSignature();
    error DeadlineExpired();
    error OrderAlreadyFilled();
    error InvalidNonce();
    error InvalidVolumeCap();
    error RootNotFound();
    error RootExpired();
    error RootCancelled();
    error BatchVolumeExceeded();
    error InvalidMerkleProof();
    error OnlyRootMaker();
    error WrongPrecompileLayout();

    event MakerKeysRegistered(address indexed maker, bytes32 pk44Hash, bytes32 pk65Hash, bytes32 pkSlhHash);
    event AgileOrderSettled(
        bytes32 indexed orderHash,
        address indexed maker,
        address indexed taker,
        uint8 scheme,
        uint256 baseAmount,
        uint256 quoteAmount
    );
    event AgileBatchSettled(address indexed taker, uint256 orderCount, uint256 totalBase, uint256 totalQuote);
    event OrderRootRegistered(
        bytes32 indexed rootId,
        address indexed maker,
        bytes32 merkleRoot,
        uint64 batchNonce,
        uint64 expiry,
        uint256 maxBaseVolume,
        uint8 scheme
    );
    event RootOrderFilled(
        bytes32 indexed rootId,
        bytes32 indexed leaf,
        address indexed taker,
        uint256 orderIndex,
        uint256 baseAmount,
        uint256 quoteAmount,
        uint256 newFilledBaseVolume
    );
    event OrderRootCancelled(bytes32 indexed rootId, address indexed maker);

    constructor(
        address _base,
        address _quote,
        address _mlDsa44Pc,
        address _mlDsa65Pc,
        address _slhPc
    ) {
        if (_base == address(0) || _quote == address(0)) revert ZeroAddress();
        baseToken = W42Base(_base);
        quoteToken = W42Quote(_quote);
        mlDsa44Pc = PQPrecompileLib42.orDefault(_mlDsa44Pc, PQPrecompileLib42.DEFAULT_MLDSA44);
        mlDsa65Pc = PQPrecompileLib42.orDefault(_mlDsa65Pc, PQPrecompileLib42.DEFAULT_MLDSA65);
        slhPc = PQPrecompileLib42.orDefault(_slhPc, PQPrecompileLib42.DEFAULT_SLH128S);
    }

    /// @notice Registers keccak256 commitments of a maker's ML-DSA-44, ML-DSA-65, and SLH-DSA-128s public keys.
    function registerMakerKeys(bytes32 pk44Hash, bytes32 pk65Hash, bytes32 pkSlhHash) external {
        makerKeys[msg.sender] = MakerKeys(pk44Hash, pk65Hash, pkSlhHash);
        emit MakerKeysRegistered(msg.sender, pk44Hash, pk65Hash, pkSlhHash);
    }

    function agileOrderDigest(
        address maker,
        uint256 baseAmount,
        uint256 quoteAmount,
        uint64 nonce,
        uint64 deadline,
        uint8 scheme
    ) public view returns (bytes32) {
        return keccak256(
            abi.encode(
                DOMAIN_AGILE_ORDER,
                block.chainid,
                address(this),
                maker,
                baseAmount,
                quoteAmount,
                nonce,
                deadline,
                scheme
            )
        );
    }

    function orderRootDigest(
        address maker,
        bytes32 merkleRoot,
        uint64 batchNonce,
        uint64 expiry,
        uint256 maxBaseVolume,
        uint8 scheme
    ) public view returns (bytes32) {
        return keccak256(
            abi.encode(
                DOMAIN_ORDER_ROOT,
                block.chainid,
                address(this),
                maker,
                merkleRoot,
                batchNonce,
                expiry,
                maxBaseVolume,
                scheme
            )
        );
    }

    function merkleOrderLeaf(
        address maker,
        uint64 batchNonce,
        uint256 orderIndex,
        uint256 baseAmount,
        uint256 quoteAmount,
        uint64 orderSalt
    ) public view returns (bytes32) {
        return keccak256(
            abi.encode(
                DOMAIN_MERKLE_LEAF,
                block.chainid,
                address(this),
                maker,
                batchNonce,
                orderIndex,
                baseAmount,
                quoteAmount,
                orderSalt
            )
        );
    }

    /// @notice Atomically settles a batch of orders mixing ML-DSA-44, ML-DSA-65, and SLH-DSA-128s signatures.
    function settleAgileBatch(AgileOrder[] calldata orders) external {
        uint256 n = orders.length;
        if (n == 0) revert EmptyBatch();
        uint256 sumBase;
        uint256 sumQuote;
        for (uint256 i = 0; i < n; ) {
            AgileOrder calldata o = orders[i];
            if (block.timestamp > o.deadline) revert DeadlineExpired();
            bytes32 digest = agileOrderDigest(
                o.maker,
                o.baseAmount,
                o.quoteAmount,
                o.nonce,
                o.deadline,
                o.scheme
            );
            if (filledDirectOrder[digest]) revert OrderAlreadyFilled();
            _verifyMakerSig(o.maker, o.scheme, o.pk, o.sig, digest);
            filledDirectOrder[digest] = true;
            baseToken.transferFrom(o.maker, msg.sender, o.baseAmount);
            quoteToken.transferFrom(msg.sender, o.maker, o.quoteAmount);
            sumBase += o.baseAmount;
            sumQuote += o.quoteAmount;
            totalDirectFills += 1;
            emit AgileOrderSettled(digest, o.maker, msg.sender, o.scheme, o.baseAmount, o.quoteAmount);
            unchecked {
                ++i;
            }
        }
        emit AgileBatchSettled(msg.sender, n, sumBase, sumQuote);
    }

    /// @notice Registers a Merkle root covering N limit orders with ONE PQ signature (in scheme 44, 65, or 128).
    function registerOrderRoot(
        address maker,
        bytes32 merkleRoot,
        uint64 batchNonce,
        uint64 expiry,
        uint256 maxBaseVolume,
        uint8 scheme,
        bytes calldata pk,
        bytes calldata sig
    ) external returns (bytes32 rootId) {
        if (block.timestamp > expiry) revert RootExpired();
        if (maxBaseVolume == 0) revert InvalidVolumeCap();
        if (batchNonce != makerRootNonce[maker]) revert InvalidNonce();
        bytes32 digest = orderRootDigest(maker, merkleRoot, batchNonce, expiry, maxBaseVolume, scheme);
        _verifyMakerSig(maker, scheme, pk, sig, digest);
        makerRootNonce[maker] = batchNonce + 1;
        rootId = keccak256(abi.encode(maker, merkleRoot, batchNonce));
        orderRoots[rootId] = OrderRoot({
            maker: maker,
            merkleRoot: merkleRoot,
            batchNonce: batchNonce,
            expiry: expiry,
            maxBaseVolume: maxBaseVolume,
            filledBaseVolume: 0,
            scheme: scheme,
            cancelled: false
        });
        emit OrderRootRegistered(rootId, maker, merkleRoot, batchNonce, expiry, maxBaseVolume, scheme);
    }

    /// @notice Taker fills a single limit order from a registered Merkle root using a bytes32[] proof (no PQ sig needed).
    function fillFromRoot(
        bytes32 rootId,
        uint256 orderIndex,
        uint256 baseAmount,
        uint256 quoteAmount,
        uint64 orderSalt,
        bytes32[] calldata proof
    ) external {
        OrderRoot storage r = orderRoots[rootId];
        if (r.maker == address(0)) revert RootNotFound();
        if (r.cancelled) revert RootCancelled();
        if (block.timestamp > r.expiry) revert RootExpired();
        bytes32 leaf = merkleOrderLeaf(r.maker, r.batchNonce, orderIndex, baseAmount, quoteAmount, orderSalt);
        if (filledRootOrder[leaf]) revert OrderAlreadyFilled();
        if (!_verifyMerkleProof(proof, r.merkleRoot, leaf)) revert InvalidMerkleProof();
        if (r.filledBaseVolume + baseAmount > r.maxBaseVolume) revert BatchVolumeExceeded();

        filledRootOrder[leaf] = true;
        r.filledBaseVolume += baseAmount;
        totalMerkleFills += 1;

        baseToken.transferFrom(r.maker, msg.sender, baseAmount);
        quoteToken.transferFrom(msg.sender, r.maker, quoteAmount);
        emit RootOrderFilled(rootId, leaf, msg.sender, orderIndex, baseAmount, quoteAmount, r.filledBaseVolume);
    }

    /// @notice Maker instantly cancels an active Merkle order root, invalidating all unfilled leaves.
    function cancelOrderRoot(bytes32 rootId) external {
        OrderRoot storage r = orderRoots[rootId];
        if (r.maker == address(0)) revert RootNotFound();
        if (msg.sender != r.maker) revert OnlyRootMaker();
        r.cancelled = true;
        emit OrderRootCancelled(rootId, msg.sender);
    }

    /// @notice Direct precompile byte-layout guard: reverts WrongPrecompileLayout if rawPayload fails the precompile.
    function probePrecompileLayout(uint8 scheme, bytes calldata rawPayload) external view returns (bool) {
        address pc;
        if (scheme == SCHEME_MLDSA44) pc = mlDsa44Pc;
        else if (scheme == SCHEME_MLDSA65) pc = mlDsa65Pc;
        else if (scheme == SCHEME_SLH128S) pc = slhPc;
        else revert UnsupportedScheme();
        (bool ok, bytes memory ret) = pc.staticcall(rawPayload);
        if (!ok || ret.length < 32 || abi.decode(ret, (uint256)) != 1) {
            revert WrongPrecompileLayout();
        }
        return true;
    }

    function _verifyMakerSig(
        address maker,
        uint8 scheme,
        bytes calldata pk,
        bytes calldata sig,
        bytes32 digest
    ) internal view {
        MakerKeys storage mk = makerKeys[maker];
        if (scheme == SCHEME_MLDSA44) {
            if (keccak256(pk) != mk.pk44Hash || mk.pk44Hash == bytes32(0)) revert PubkeyHashMismatch();
            if (!PQPrecompileLib42.verifyMLDSA44(mlDsa44Pc, pk, sig, digest)) revert InvalidBatchSignature();
        } else if (scheme == SCHEME_MLDSA65) {
            if (keccak256(pk) != mk.pk65Hash || mk.pk65Hash == bytes32(0)) revert PubkeyHashMismatch();
            if (!PQPrecompileLib42.verifyMLDSA65(mlDsa65Pc, pk, sig, digest)) revert InvalidBatchSignature();
        } else if (scheme == SCHEME_SLH128S) {
            if (keccak256(pk) != mk.pkSlhHash || mk.pkSlhHash == bytes32(0)) revert PubkeyHashMismatch();
            if (!PQPrecompileLib42.verifySLHDSA128S(slhPc, pk, sig, digest)) revert InvalidBatchSignature();
        } else {
            revert UnsupportedScheme();
        }
    }

    function _verifyMerkleProof(
        bytes32[] calldata proof,
        bytes32 root,
        bytes32 leaf
    ) internal pure returns (bool) {
        bytes32 computed = leaf;
        uint256 len = proof.length;
        for (uint256 i = 0; i < len; ) {
            bytes32 sibling = proof[i];
            if (computed <= sibling) {
                computed = keccak256(abi.encodePacked(computed, sibling));
            } else {
                computed = keccak256(abi.encodePacked(sibling, computed));
            }
            unchecked {
                ++i;
            }
        }
        return computed == root;
    }
}

/// @title PQHybridDualSettlementGate — Dual-Family PQ (ML-DSA-65 + SLH-DSA-128s) High-Value Settlement Gate
/// @notice Requires BOTH lattice ML-DSA-65 (0x0113) AND hash-based SLH-DSA-128s (0x0115) for fills >= dualPqThreshold.
contract PQHybridDualSettlementGate {
    bytes32 public constant DOMAIN_DUAL_SETTLE = keccak256("XONE_W42_DUAL_PQ_SETTLE_V1");

    W42Base public immutable baseToken;
    W42Quote public immutable quoteToken;
    uint256 public immutable dualPqThreshold;
    address public immutable mlDsa65Pc;
    address public immutable slhPc;

    struct DualKeys {
        bytes32 pk65Hash;
        bytes32 pkSlhHash;
    }

    mapping(address => DualKeys) public dualKeys;
    mapping(address => uint64) public makerDualNonce;
    uint256 public totalSingleSettled;
    uint256 public totalDualSettled;

    error ZeroAddress();
    error UnauthorizedTaker();
    error DeadlineExpired();
    error InvalidNonce();
    error ExceedsSinglePqThreshold();
    error BelowDualPqThreshold();
    error PubkeyHashMismatch();
    error InvalidMlDsa65Signature();
    error InvalidSlhSignature();

    event DualKeysRegistered(address indexed maker, bytes32 pk65Hash, bytes32 pkSlhHash);
    event SinglePQSettled(
        address indexed maker,
        address indexed taker,
        uint64 nonce,
        uint256 baseAmount,
        uint256 quoteAmount,
        bytes32 settlementHash
    );
    event DualPQSettled(
        address indexed maker,
        address indexed taker,
        uint64 nonce,
        uint256 baseAmount,
        uint256 quoteAmount,
        bytes32 settlementHash
    );

    constructor(
        address _base,
        address _quote,
        uint256 _dualPqThreshold,
        address _mlDsa65Pc,
        address _slhPc
    ) {
        if (_base == address(0) || _quote == address(0)) revert ZeroAddress();
        baseToken = W42Base(_base);
        quoteToken = W42Quote(_quote);
        dualPqThreshold = _dualPqThreshold;
        mlDsa65Pc = PQPrecompileLib42.orDefault(_mlDsa65Pc, PQPrecompileLib42.DEFAULT_MLDSA65);
        slhPc = PQPrecompileLib42.orDefault(_slhPc, PQPrecompileLib42.DEFAULT_SLH128S);
    }

    function registerDualKeys(bytes32 pk65Hash, bytes32 pkSlhHash) external {
        dualKeys[msg.sender] = DualKeys(pk65Hash, pkSlhHash);
        emit DualKeysRegistered(msg.sender, pk65Hash, pkSlhHash);
    }

    function settlementDigest(
        address maker,
        address taker,
        uint256 baseAmount,
        uint256 quoteAmount,
        uint64 nonce,
        uint64 deadline,
        bytes32 settlementHash
    ) public view returns (bytes32) {
        return keccak256(
            abi.encode(
                DOMAIN_DUAL_SETTLE,
                block.chainid,
                address(this),
                maker,
                taker,
                baseAmount,
                quoteAmount,
                nonce,
                deadline,
                settlementHash
            )
        );
    }

    /// @notice Standard single-PQ settlement (ML-DSA-65 only) strictly for fills below dualPqThreshold.
    function settleBelowThreshold(
        address maker,
        address taker,
        uint256 baseAmount,
        uint256 quoteAmount,
        uint64 nonce,
        uint64 deadline,
        bytes32 settlementHash,
        bytes calldata pk65,
        bytes calldata sig65
    ) external {
        if (msg.sender != taker) revert UnauthorizedTaker();
        if (baseAmount >= dualPqThreshold) revert ExceedsSinglePqThreshold();
        if (block.timestamp > deadline) revert DeadlineExpired();
        if (nonce != makerDualNonce[maker]) revert InvalidNonce();

        DualKeys storage dk = dualKeys[maker];
        if (keccak256(pk65) != dk.pk65Hash || dk.pk65Hash == bytes32(0)) revert PubkeyHashMismatch();

        bytes32 digest = settlementDigest(maker, taker, baseAmount, quoteAmount, nonce, deadline, settlementHash);
        if (!PQPrecompileLib42.verifyMLDSA65(mlDsa65Pc, pk65, sig65, digest)) revert InvalidMlDsa65Signature();

        makerDualNonce[maker] = nonce + 1;
        totalSingleSettled += 1;
        baseToken.transferFrom(maker, taker, baseAmount);
        quoteToken.transferFrom(taker, maker, quoteAmount);
        emit SinglePQSettled(maker, taker, nonce, baseAmount, quoteAmount, settlementHash);
    }

    /// @notice Defense-in-depth dual-family PQ settlement for high-value fills (>= dualPqThreshold).
    /// @dev Requires BOTH lattice ML-DSA-65 (0x0113) AND hash-based SLH-DSA-128s (0x0115) over the same digest.
    function settleDualPQ(
        address maker,
        address taker,
        uint256 baseAmount,
        uint256 quoteAmount,
        uint64 nonce,
        uint64 deadline,
        bytes32 settlementHash,
        bytes calldata pk65,
        bytes calldata sig65,
        bytes calldata pkSlh,
        bytes calldata sigSlh
    ) external {
        if (msg.sender != taker) revert UnauthorizedTaker();
        if (baseAmount < dualPqThreshold) revert BelowDualPqThreshold();
        if (block.timestamp > deadline) revert DeadlineExpired();
        if (nonce != makerDualNonce[maker]) revert InvalidNonce();

        DualKeys storage dk = dualKeys[maker];
        if (keccak256(pk65) != dk.pk65Hash || dk.pk65Hash == bytes32(0)) revert PubkeyHashMismatch();
        if (keccak256(pkSlh) != dk.pkSlhHash || dk.pkSlhHash == bytes32(0)) revert PubkeyHashMismatch();

        bytes32 digest = settlementDigest(maker, taker, baseAmount, quoteAmount, nonce, deadline, settlementHash);
        if (!PQPrecompileLib42.verifyMLDSA65(mlDsa65Pc, pk65, sig65, digest)) revert InvalidMlDsa65Signature();
        if (!PQPrecompileLib42.verifySLHDSA128S(slhPc, pkSlh, sigSlh, digest)) revert InvalidSlhSignature();

        makerDualNonce[maker] = nonce + 1;
        totalDualSettled += 1;
        baseToken.transferFrom(maker, taker, baseAmount);
        quoteToken.transferFrom(taker, maker, quoteAmount);
        emit DualPQSettled(maker, taker, nonce, baseAmount, quoteAmount, settlementHash);
    }
}

/// @title MockPQ42 — Layout-aware precompile mock for local Anvil dry-run (when GAP-13 blocks live txs)
/// @notice Verifies exact xOne 5051 precompile byte lengths & layouts and binds validity to BOTH pubkey and 32-byte msg.
contract MockPQ42 {
    fallback(bytes calldata input) external returns (bytes memory) {
        uint256 len = input.length;
        // 0x0114 ML-DSA-44: pk(1312) || msg(32) || sig(2420) = 3764 B
        if (len == 3764) {
            bytes32 expected = keccak256(abi.encodePacked("MOCK42_MLDSA44", input[0:1312], input[1312:1344]));
            return abi.encode(uint256(bytes32(input[1344:1376]) == expected ? 1 : 0));
        }
        // 0x0113 ML-DSA-65: pk(1952) || sig(3309) || msg(32) = 5293 B
        if (len == 5293) {
            bytes32 expected = keccak256(abi.encodePacked("MOCK42_MLDSA65", input[0:1952], input[5261:5293]));
            return abi.encode(uint256(bytes32(input[1952:1984]) == expected ? 1 : 0));
        }
        // 0x0026 ML-DSA-87: msg(32) || sig(4627) || pk(2592) = 7251 B
        if (len == 7251) {
            bytes32 expected = keccak256(abi.encodePacked("MOCK42_MLDSA87", input[4659:7251], input[0:32]));
            return abi.encode(uint256(bytes32(input[32:64]) == expected ? 1 : 0));
        }
        // 0x0115 SLH-DSA-128s: pk(32) || sig(7856) || msg(32) = 7920 B
        if (len == 7920) {
            bytes32 expected = keccak256(abi.encodePacked("MOCK42_SLHDSA128S", input[0:32], input[7888:7920]));
            return abi.encode(uint256(bytes32(input[32:64]) == expected ? 1 : 0));
        }
        return abi.encode(uint256(0));
    }
}
