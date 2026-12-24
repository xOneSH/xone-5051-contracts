// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @title W35USD - Minimal ERC-20 treasury asset for Wave 35 (500,000 supply, 18 decimals)
contract W35USD {
    string public constant name = "Wave 35 PQ Dollar";
    string public constant symbol = "W35USD";
    uint8 public constant decimals = 18;
    uint256 public immutable totalSupply;

    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);

    error InsufficientBalance();
    error InsufficientAllowance();
    error InvalidRecipient();

    constructor(address initialHolder) {
        if (initialHolder == address(0)) revert InvalidRecipient();
        uint256 supply = 500_000 * 1e18;
        totalSupply = supply;
        balanceOf[initialHolder] = supply;
        emit Transfer(address(0), initialHolder, supply);
    }

    function approve(address spender, uint256 amount) external returns (bool) {
        allowance[msg.sender][spender] = amount;
        emit Approval(msg.sender, spender, amount);
        return true;
    }

    function transfer(address to, uint256 amount) external returns (bool) {
        if (to == address(0)) revert InvalidRecipient();
        uint256 bal = balanceOf[msg.sender];
        if (bal < amount) revert InsufficientBalance();
        unchecked {
            balanceOf[msg.sender] = bal - amount;
            balanceOf[to] += amount;
        }
        emit Transfer(msg.sender, to, amount);
        return true;
    }

    function transferFrom(address from, address to, uint256 amount) external returns (bool) {
        if (to == address(0)) revert InvalidRecipient();
        uint256 allowed = allowance[from][msg.sender];
        if (allowed < amount) revert InsufficientAllowance();
        uint256 bal = balanceOf[from];
        if (bal < amount) revert InsufficientBalance();
        unchecked {
            allowance[from][msg.sender] = allowed - amount;
            balanceOf[from] = bal - amount;
            balanceOf[to] += amount;
        }
        emit Transfer(from, to, amount);
        return true;
    }
}

/// @title PQStatefulWotsVerifier - Pure-EVM compact stateful WOTS+ / Merkle verifier (zero precompiles)
/// @notice 16-byte truncated keccak256 hash chains, base-16 (w=16) over 128-bit digest prefix (32 msg nibbles +
///         3 checksum nibbles = 35 chains = 560 B) + 4-level (16-leaf) keccak256 Merkle path (128 B) = 688 B total.
contract PQStatefulWotsVerifier {
    uint256 public constant WOTS_CHAINS = 35;
    uint256 public constant CHAIN_BYTES = 16;
    uint256 public constant WOTS_BYTES = 560; // 35 * 16
    uint256 public constant TREE_DEPTH = 4;   // 2^4 = 16 leaves
    uint256 public constant SIG_BYTES = 688;  // 560 + 4 * 32

    function verifyWotsMerkle(
        bytes32 expectedRoot,
        bytes16 pubSeed,
        uint32 leafIndex,
        bytes32 digest,
        bytes calldata signature
    ) external pure returns (bool) {
        if (signature.length != SIG_BYTES || leafIndex >= (1 << TREE_DEPTH)) {
            return false;
        }

        // Extract 32 message nibbles from the first 16 bytes of digest and compute WOTS+ checksum.
        uint8[35] memory digits;
        uint256 csum = 0;
        unchecked {
            for (uint256 i = 0; i < 16; ++i) {
                uint8 b = uint8(digest[i]);
                uint8 hi = b >> 4;
                uint8 lo = b & 0x0f;
                digits[2 * i] = hi;
                digits[2 * i + 1] = lo;
                csum += (15 - hi) + (15 - lo);
            }
            digits[32] = uint8((csum >> 8) & 0x0f);
            digits[33] = uint8((csum >> 4) & 0x0f);
            digits[34] = uint8(csum & 0x0f);
        }

        // Complete each hash chain from digits[i] up to 15 and pack the 35 endpoints into memory.
        bytes memory leafPreimage = new bytes(1 + 16 + 4 + WOTS_BYTES);
        leafPreimage[0] = 0x00;
        assembly {
            // Copy pubSeed (16 B) at offset 1, leafIndex (4 B) at offset 17
            let ptr := add(leafPreimage, 32)
            mstore(add(ptr, 1), pubSeed)
            mstore(add(ptr, 17), shl(224, leafIndex))
        }

        unchecked {
            for (uint256 c = 0; c < WOTS_CHAINS; ++c) {
                uint256 off = c * CHAIN_BYTES;
                bytes16 cur;
                assembly {
                    cur := calldataload(add(signature.offset, off))
                }
                uint8 d = digits[c];
                for (uint8 step = d; step < 15; ++step) {
                    cur = bytes16(keccak256(abi.encodePacked(pubSeed, leafIndex, uint8(c), step, cur)));
                }
                // Write 16-byte endpoint into leafPreimage at 21 + c*16
                assembly {
                    let dst := add(add(leafPreimage, 53), off)
                    // Preserve upper 16 bytes of dst? We write sequentially left-to-right, so mstore is safe
                    // as long as leafPreimage has extra tail space or we write cleanly; allocate 32-byte aligned buffer.
                    mstore(dst, cur)
                }
            }
        }

        bytes32 node = keccak256(leafPreimage);

        // Walk the 4-level Merkle authentication path (bytes 560..688).
        uint256 idx = leafIndex;
        unchecked {
            for (uint256 level = 0; level < TREE_DEPTH; ++level) {
                bytes32 sibling;
                uint256 sibOff = WOTS_BYTES + level * 32;
                assembly {
                    sibling := calldataload(add(signature.offset, sibOff))
                }
                if ((idx & 1) == 0) {
                    node = keccak256(abi.encodePacked(uint8(0x01), node, sibling));
                } else {
                    node = keccak256(abi.encodePacked(uint8(0x01), sibling, node));
                }
                idx >>= 1;
            }
        }

        return node == expectedRoot;
    }
}

/// @title PQHybridByteAccount - Hybrid PQ smart account pairing compact stateful WOTS+ hot path
///        with stateless ML-DSA-65 (0x0113) cold path and SLH-DSA-128s (0x0115) rolling-root guardian.
contract PQHybridByteAccount {
    address public constant PRECOMPILE_MLDSA65 = address(0x0113);
    address public constant PRECOMPILE_SLHDSA128S = address(0x0115);
    uint32 public constant TREE_CAPACITY = 16;

    W35USD public immutable token;
    PQStatefulWotsVerifier public immutable wotsVerifier;
    uint256 public immutable dailyCap;

    bytes32 public merkleRoot;
    uint64 public rootEpoch;
    uint32 public nextLeafIndex;
    bytes32 public mlDsaPubKeyHash;
    bytes32 public slhPubKeyHash;
    uint64 public coldNonce;
    uint64 public guardianNonce;
    bool public frozen;

    event HotSpend(uint64 indexed rootEpoch, uint32 indexed leafIndex, address indexed to, uint256 amount);
    event ColdSpend(uint64 indexed rootEpoch, uint64 indexed nonce, address indexed to, uint256 amount);
    event AccountFreezeUpdated(bool frozen, uint64 indexed rootEpoch, uint64 indexed guardianNonce);
    event MerkleRootRotated(uint64 indexed newRootEpoch, bytes32 newMerkleRoot, bool frozen, uint64 indexed guardianNonce);

    error LeafIndexAlreadyUsed();
    error TreeExhausted();
    error InvalidWotsMerkleProof();
    error AmountExceedsHotCap();
    error InvalidMldsaSignature();
    error InvalidSlhSignature();
    error InvalidNonce();
    error DeadlineExpired();
    error AccountFrozen();
    error InvalidPubkeyHash();
    error ZeroAmount();
    error InvalidRecipient();
    error TransferFailed();
    error InvalidMerkleRoot();

    constructor(
        address _token,
        address _wotsVerifier,
        uint256 _dailyCap,
        bytes32 _initialMerkleRoot,
        bytes32 _mlDsaPubKeyHash,
        bytes32 _slhPubKeyHash
    ) {
        if (_token == address(0) || _wotsVerifier == address(0)) revert InvalidRecipient();
        if (_initialMerkleRoot == bytes32(0)) revert InvalidMerkleRoot();
        if (_mlDsaPubKeyHash == bytes32(0) || _slhPubKeyHash == bytes32(0)) revert InvalidPubkeyHash();
        token = W35USD(_token);
        wotsVerifier = PQStatefulWotsVerifier(_wotsVerifier);
        dailyCap = _dailyCap;
        merkleRoot = _initialMerkleRoot;
        rootEpoch = 1;
        nextLeafIndex = 0;
        mlDsaPubKeyHash = _mlDsaPubKeyHash;
        slhPubKeyHash = _slhPubKeyHash;
    }

    function currentPubSeed() public view returns (bytes16) {
        return bytes16(keccak256(abi.encodePacked("XONE_W35_SEED", block.chainid, address(this), rootEpoch)));
    }

    function hotSpendDigest(
        uint32 leafIndex,
        address to,
        uint256 amount,
        uint256 deadline
    ) public view returns (bytes32) {
        return keccak256(
            abi.encodePacked("XONE_W35_HOT", block.chainid, address(this), rootEpoch, leafIndex, to, amount, deadline)
        );
    }

    function coldSpendDigest(
        uint64 nonce,
        address to,
        uint256 amount,
        uint256 deadline
    ) public view returns (bytes32) {
        return keccak256(
            abi.encodePacked("XONE_W35_COLD", block.chainid, address(this), rootEpoch, nonce, to, amount, deadline)
        );
    }

    function freezeDigest(uint64 nonce, uint256 deadline) public view returns (bytes32) {
        return keccak256(abi.encodePacked("XONE_W35_FREEZE", block.chainid, address(this), rootEpoch, nonce, deadline));
    }

    function rotateRootDigest(
        bytes32 newRoot,
        bool unfreeze,
        uint64 nonce,
        uint256 deadline
    ) public view returns (bytes32) {
        return keccak256(
            abi.encodePacked("XONE_W35_ROTATE", block.chainid, address(this), rootEpoch, nonce, newRoot, unfreeze, deadline)
        );
    }

    /// @notice Hot path: compact 688 B pure-EVM stateful WOTS+ / Merkle spend (<= dailyCap)
    function spendHot(
        address to,
        uint256 amount,
        uint32 leafIndex,
        uint256 deadline,
        bytes calldata wotsMerkleSig
    ) external {
        if (frozen) revert AccountFrozen();
        if (block.timestamp > deadline) revert DeadlineExpired();
        if (to == address(0)) revert InvalidRecipient();
        if (amount == 0) revert ZeroAmount();
        if (amount > dailyCap) revert AmountExceedsHotCap();
        if (leafIndex >= TREE_CAPACITY) revert TreeExhausted();
        if (leafIndex < nextLeafIndex) revert LeafIndexAlreadyUsed();

        bytes16 pubSeed = currentPubSeed();
        bytes32 digest = hotSpendDigest(leafIndex, to, amount, deadline);
        if (!wotsVerifier.verifyWotsMerkle(merkleRoot, pubSeed, leafIndex, digest, wotsMerkleSig)) {
            revert InvalidWotsMerkleProof();
        }

        nextLeafIndex = leafIndex + 1;
        if (!token.transfer(to, amount)) revert TransferFailed();
        emit HotSpend(rootEpoch, leafIndex, to, amount);
    }

    /// @notice Cold / high-value path: stateless ML-DSA-65 via 0x0113 (pk || sig || msg)
    function spendCold(
        address to,
        uint256 amount,
        uint64 nonce,
        uint256 deadline,
        bytes calldata mlDsaPubKey,
        bytes calldata mlDsaSig
    ) external {
        if (frozen) revert AccountFrozen();
        if (block.timestamp > deadline) revert DeadlineExpired();
        if (nonce != coldNonce) revert InvalidNonce();
        if (to == address(0)) revert InvalidRecipient();
        if (amount == 0) revert ZeroAmount();
        if (keccak256(mlDsaPubKey) != mlDsaPubKeyHash) revert InvalidPubkeyHash();

        bytes32 digest = coldSpendDigest(nonce, to, amount, deadline);
        bytes memory input = abi.encodePacked(mlDsaPubKey, mlDsaSig, digest);
        (bool ok, bytes memory ret) = PRECOMPILE_MLDSA65.staticcall(input);
        if (!ok || ret.length != 32 || abi.decode(ret, (uint256)) != 1) {
            revert InvalidMldsaSignature();
        }

        coldNonce = nonce + 1;
        if (!token.transfer(to, amount)) revert TransferFailed();
        emit ColdSpend(rootEpoch, nonce, to, amount);
    }

    /// @notice Break-glass freeze via stateless SLH-DSA-SHA2-128s guardian (0x0115: pk || sig || msg)
    function emergencyFreeze(
        uint64 nonce,
        uint256 deadline,
        bytes calldata slhPubKey,
        bytes calldata slhSig
    ) external {
        if (block.timestamp > deadline) revert DeadlineExpired();
        if (nonce != guardianNonce) revert InvalidNonce();
        if (keccak256(slhPubKey) != slhPubKeyHash) revert InvalidPubkeyHash();

        bytes32 digest = freezeDigest(nonce, deadline);
        bytes memory input = abi.encodePacked(slhPubKey, slhSig, digest);
        (bool ok, bytes memory ret) = PRECOMPILE_SLHDSA128S.staticcall(input);
        if (!ok || ret.length != 32 || abi.decode(ret, (uint256)) != 1) {
            revert InvalidSlhSignature();
        }

        guardianNonce = nonce + 1;
        frozen = true;
        emit AccountFreezeUpdated(true, rootEpoch, nonce);
    }

    /// @notice Rolling-root rotation & optional unfreeze via stateless SLH-DSA-SHA2-128s guardian (0x0115)
    function rotateMerkleRoot(
        bytes32 newRoot,
        bool unfreeze,
        uint64 nonce,
        uint256 deadline,
        bytes calldata slhPubKey,
        bytes calldata slhSig
    ) external {
        if (block.timestamp > deadline) revert DeadlineExpired();
        if (nonce != guardianNonce) revert InvalidNonce();
        if (newRoot == bytes32(0)) revert InvalidMerkleRoot();
        if (keccak256(slhPubKey) != slhPubKeyHash) revert InvalidPubkeyHash();

        bytes32 digest = rotateRootDigest(newRoot, unfreeze, nonce, deadline);
        bytes memory input = abi.encodePacked(slhPubKey, slhSig, digest);
        (bool ok, bytes memory ret) = PRECOMPILE_SLHDSA128S.staticcall(input);
        if (!ok || ret.length != 32 || abi.decode(ret, (uint256)) != 1) {
            revert InvalidSlhSignature();
        }

        guardianNonce = nonce + 1;
        merkleRoot = newRoot;
        rootEpoch += 1;
        nextLeafIndex = 0;
        if (unfreeze) {
            frozen = false;
        }
        emit MerkleRootRotated(rootEpoch, newRoot, frozen, nonce);
    }
}
