// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

/// @title W43Token — Minimal ERC-20 for Dutch intent input/output tokens (W43In, W43Out)
contract W43Token {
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

contract W43In is W43Token {
    constructor() W43Token("Wave43 Intent Input", "W43IN", 18) {}
}

contract W43Out is W43Token {
    constructor() W43Token("Wave43 Intent Output", "W43OUT", 6) {}
}

interface IERC721Receiver {
    function onERC721Received(address operator, address from, uint256 tokenId, bytes calldata data)
        external
        returns (bytes4);
}

interface IERC1155Receiver {
    function onERC1155Received(address operator, address from, uint256 id, uint256 value, bytes calldata data)
        external
        returns (bytes4);
    function onERC1155BatchReceived(
        address operator,
        address from,
        uint256[] calldata ids,
        uint256[] calldata values,
        bytes calldata data
    ) external returns (bytes4);
}

/// @title W43NFT721 — Minimal ERC-721 with safeMint / safeTransferFrom receiver checks (0x150b7a02)
contract W43NFT721 {
    string public constant name = "Wave43 Safe NFT";
    string public constant symbol = "W43NFT";
    address public immutable minter;

    mapping(uint256 => address) public ownerOf;
    mapping(address => uint256) public balanceOf;

    error OnlyMinter();
    error NotOwnerOrApproved();
    error NonexistentToken();
    error UnsafeERC721Recipient(address recipient);

    event Transfer(address indexed from, address indexed to, uint256 indexed tokenId);

    constructor() {
        minter = address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90);
    }

    function safeMint(address to, uint256 tokenId) external {
        if (msg.sender != minter) revert OnlyMinter();
        require(ownerOf[tokenId] == address(0) && to != address(0), "mint");
        ownerOf[tokenId] = to;
        balanceOf[to] += 1;
        emit Transfer(address(0), to, tokenId);
        _checkReceiver(msg.sender, address(0), to, tokenId);
    }

    function safeTransferFrom(address from, address to, uint256 tokenId) external {
        if (ownerOf[tokenId] == address(0)) revert NonexistentToken();
        if (ownerOf[tokenId] != from || msg.sender != from) revert NotOwnerOrApproved();
        require(to != address(0), "zero");
        ownerOf[tokenId] = to;
        unchecked {
            balanceOf[from] -= 1;
            balanceOf[to] += 1;
        }
        emit Transfer(from, to, tokenId);
        _checkReceiver(msg.sender, from, to, tokenId);
    }

    function _checkReceiver(address operator, address from, address to, uint256 tokenId) internal {
        if (to.code.length == 0) return;
        (bool ok, bytes memory ret) =
            to.call(abi.encodeCall(IERC721Receiver.onERC721Received, (operator, from, tokenId, "")));
        if (!ok || ret.length < 32 || bytes4(ret) != IERC721Receiver.onERC721Received.selector) {
            revert UnsafeERC721Recipient(to);
        }
    }
}

/// @title W43NFT1155 — Minimal ERC-1155 with safeTransferFrom / safeBatchTransferFrom receiver checks
contract W43NFT1155 {
    address public immutable minter;
    mapping(uint256 => mapping(address => uint256)) public balanceOf;

    error OnlyMinter();
    error InsufficientNFTBalance();
    error LengthMismatch();
    error UnsafeERC1155Recipient(address recipient);
    error UnsafeERC1155BatchRecipient(address recipient);

    event TransferSingle(address indexed operator, address indexed from, address indexed to, uint256 id, uint256 value);
    event TransferBatch(
        address indexed operator, address indexed from, address indexed to, uint256[] ids, uint256[] values
    );

    constructor() {
        minter = address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90);
    }

    function mint(address to, uint256 id, uint256 amount) external {
        if (msg.sender != minter) revert OnlyMinter();
        balanceOf[id][to] += amount;
        emit TransferSingle(msg.sender, address(0), to, id, amount);
    }

    function safeTransferFrom(address from, address to, uint256 id, uint256 amount, bytes calldata data) external {
        require(from == msg.sender && to != address(0), "auth");
        if (balanceOf[id][from] < amount) revert InsufficientNFTBalance();
        unchecked {
            balanceOf[id][from] -= amount;
            balanceOf[id][to] += amount;
        }
        emit TransferSingle(msg.sender, from, to, id, amount);
        if (to.code.length == 0) return;
        (bool ok, bytes memory ret) =
            to.call(abi.encodeCall(IERC1155Receiver.onERC1155Received, (msg.sender, from, id, amount, data)));
        if (!ok || ret.length < 32 || bytes4(ret) != IERC1155Receiver.onERC1155Received.selector) {
            revert UnsafeERC1155Recipient(to);
        }
    }

    function safeBatchTransferFrom(
        address from,
        address to,
        uint256[] calldata ids,
        uint256[] calldata amounts,
        bytes calldata data
    ) external {
        require(from == msg.sender && to != address(0), "auth");
        if (ids.length != amounts.length) revert LengthMismatch();
        for (uint256 i = 0; i < ids.length; ++i) {
            if (balanceOf[ids[i]][from] < amounts[i]) revert InsufficientNFTBalance();
            unchecked {
                balanceOf[ids[i]][from] -= amounts[i];
                balanceOf[ids[i]][to] += amounts[i];
            }
        }
        emit TransferBatch(msg.sender, from, to, ids, amounts);
        if (to.code.length == 0) return;
        (bool ok, bytes memory ret) =
            to.call(abi.encodeCall(IERC1155Receiver.onERC1155BatchReceived, (msg.sender, from, ids, amounts, data)));
        if (!ok || ret.length < 32 || bytes4(ret) != IERC1155Receiver.onERC1155BatchReceived.selector) {
            revert UnsafeERC1155BatchRecipient(to);
        }
    }
}

/// @title LegacyBareAccount — migrated-style account with NO ERC-1271 and NO receiver hooks (negative control)
contract LegacyBareAccount {
    bytes32 public immutable keyHash;

    constructor(bytes32 _keyHash) {
        keyHash = _keyHash;
    }
}

/// @title PQPrecompileLib43 — Layout-strict wrappers for xOne 5051 PQ precompiles + classical 0x01 ecrecover
library PQPrecompileLib43 {
    address internal constant MLDSA65 = address(0x0113);
    address internal constant SLH128S = address(0x0115);
    address internal constant ECRECOVER = address(0x01);
    uint256 internal constant SECP256K1_HALF_N = 0x7FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFF5D576E7357A4501DDFE92F46681B20A0;

    // 0x0113 ML-DSA-65: pk(1952) || sig(3309) || msg(32) = 5293 B
    function verifyMLDSA65(bytes calldata pk, bytes calldata sig, bytes32 digest) internal view returns (bool) {
        if (pk.length != 1952 || sig.length != 3309) return false;
        (bool ok, bytes memory ret) = MLDSA65.staticcall(abi.encodePacked(pk, sig, digest));
        return ok && ret.length >= 32 && abi.decode(ret, (uint256)) == 1;
    }

    // 0x0115 SLH-DSA-SHA2-128s: pk(32) || sig(7856) || msg(32) = 7920 B
    function verifySLHDSA128S(bytes calldata pk, bytes calldata sig, bytes32 digest) internal view returns (bool) {
        if (pk.length != 32 || sig.length != 7856) return false;
        (bool ok, bytes memory ret) = SLH128S.staticcall(abi.encodePacked(pk, sig, digest));
        return ok && ret.length >= 32 && abi.decode(ret, (uint256)) == 1;
    }

    /// @notice Classical ecrecover (0x01). Rejects high-s (EIP-2) and v not in {27, 28}.
    function recover(bytes32 digest, uint8 v, bytes32 r, bytes32 s) internal view returns (address) {
        if (v != 27 && v != 28) return address(0);
        if (uint256(s) > SECP256K1_HALF_N || uint256(s) == 0 || uint256(r) == 0) return address(0);
        (bool ok, bytes memory ret) = ECRECOVER.staticcall(abi.encodePacked(digest, bytes32(uint256(v)), r, s));
        if (!ok || ret.length != 32) return address(0);
        return address(uint160(uint256(bytes32(ret))));
    }
}

/// @title PQHybridMultisigKeystore — shared policy keystore for EIP-8141 default accounts
/// @notice Stores ONLY bytes32 keccak256(pubkey) commitments (zero raw pubkey storage slots).
///         One atomic rotatePolicy on a keySlot rotates authorization for every account bound to it.
contract PQHybridMultisigKeystore {
    uint8 public constant MODE_SINGLE_MLDSA65 = 1;
    uint8 public constant MODE_HYBRID_ECDSA_MLDSA65 = 2;
    uint8 public constant MODE_HYBRID_DUAL_PQ = 3;
    uint8 public constant MODE_MULTISIG_PQ = 4;

    uint256 internal constant PK65 = 1952;
    uint256 internal constant SIG65 = 3309;
    uint256 internal constant PKSLH = 32;
    uint256 internal constant SIGSLH = 7856;
    uint256 internal constant ECDSA = 65;
    uint256 internal constant ENTRY65 = 1 + PK65 + SIG65; // index(1) || pk || sig

    bytes32 public constant ROTATE_DOMAIN = keccak256("XONE_W43_ROTATE_POLICY");

    struct Policy {
        uint8 mode;
        uint8 threshold;
        uint8 keyCount;
        address ecdsaSigner;
        uint64 policyNonce;
        bool exists;
    }

    mapping(bytes32 => Policy) internal _policies;
    /// @dev keySlot => index => keccak256(pubkey). Index 0 = ML-DSA-65 (modes 1/2), 0 = ML-DSA-65 & 1 = SLH-DSA-128s (mode 3), 0..N-1 (mode 4).
    mapping(bytes32 => mapping(uint256 => bytes32)) public pqKeyHash;

    error SlotAlreadyRegistered();
    error SlotNotRegistered();
    error InvalidMode();
    error InvalidKeyCount();
    error InvalidThreshold();
    error InvalidEcdsaSigner();
    error ZeroKeyHash();
    error InvalidSignatureLength();
    error InvalidEcdsaSignature();
    error InvalidMlDsa65Signature();
    error InvalidSlhSignature();
    error PubkeyHashMismatch();
    error SignerCountMismatch();
    error BelowThreshold();
    error DuplicateSignerIndex();
    error UnsortedSignerIndices();
    error SignerIndexOutOfRange();
    error InvalidRotationAuth();

    event SlotRegistered(bytes32 indexed keySlot, uint8 mode, uint8 threshold, address ecdsaSigner, uint8 keyCount);
    event PolicyRotated(
        bytes32 indexed keySlot, uint8 oldMode, uint8 newMode, uint8 newThreshold, uint64 policyNonce
    );

    function getPolicy(bytes32 keySlot)
        external
        view
        returns (uint8 mode, uint8 threshold, uint8 keyCount, address ecdsaSigner, uint64 policyNonce, bool exists)
    {
        Policy storage p = _policies[keySlot];
        return (p.mode, p.threshold, p.keyCount, p.ecdsaSigner, p.policyNonce, p.exists);
    }

    function registerSlot(
        bytes32 keySlot,
        uint8 mode,
        uint8 threshold,
        address ecdsaSigner,
        bytes32[] calldata pqKeyHashes
    ) external {
        if (_policies[keySlot].exists) revert SlotAlreadyRegistered();
        _validatePolicy(mode, threshold, ecdsaSigner, pqKeyHashes);
        _writePolicy(keySlot, mode, threshold, ecdsaSigner, pqKeyHashes);
        _policies[keySlot].exists = true;
        emit SlotRegistered(keySlot, mode, threshold, ecdsaSigner, uint8(pqKeyHashes.length));
    }

    function _validatePolicy(uint8 mode, uint8 threshold, address ecdsaSigner, bytes32[] calldata hashes)
        internal
        pure
    {
        uint256 n = hashes.length;
        if (mode == MODE_SINGLE_MLDSA65) {
            if (n != 1) revert InvalidKeyCount();
        } else if (mode == MODE_HYBRID_ECDSA_MLDSA65) {
            if (n != 1) revert InvalidKeyCount();
            if (ecdsaSigner == address(0)) revert InvalidEcdsaSigner();
        } else if (mode == MODE_HYBRID_DUAL_PQ) {
            if (n != 2) revert InvalidKeyCount();
        } else if (mode == MODE_MULTISIG_PQ) {
            if (n < 1 || n > 16) revert InvalidKeyCount();
            if (threshold < 1 || threshold > n) revert InvalidThreshold();
        } else {
            revert InvalidMode();
        }
        for (uint256 i = 0; i < n; ++i) {
            if (hashes[i] == bytes32(0)) revert ZeroKeyHash();
        }
    }

    function _writePolicy(
        bytes32 keySlot,
        uint8 mode,
        uint8 threshold,
        address ecdsaSigner,
        bytes32[] calldata hashes
    ) internal {
        Policy storage p = _policies[keySlot];
        uint8 oldCount = p.keyCount;
        for (uint256 i = hashes.length; i < oldCount; ++i) {
            delete pqKeyHash[keySlot][i];
        }
        for (uint256 i = 0; i < hashes.length; ++i) {
            pqKeyHash[keySlot][i] = hashes[i];
        }
        p.mode = mode;
        p.threshold = mode == MODE_MULTISIG_PQ ? threshold : 1;
        p.keyCount = uint8(hashes.length);
        p.ecdsaSigner = mode == MODE_HYBRID_ECDSA_MLDSA65 ? ecdsaSigner : address(0);
    }

    /// @notice Domain-separated rotation digest authorized by the CURRENT policy.
    function rotationDigest(
        bytes32 keySlot,
        uint8 newMode,
        uint8 newThreshold,
        address newEcdsaSigner,
        bytes32[] calldata newPqKeyHashes
    ) public view returns (bytes32) {
        return keccak256(
            abi.encode(
                ROTATE_DOMAIN,
                block.chainid,
                address(this),
                keySlot,
                _policies[keySlot].policyNonce,
                newMode,
                newThreshold,
                newEcdsaSigner,
                keccak256(abi.encode(newPqKeyHashes))
            )
        );
    }

    function rotatePolicy(
        bytes32 keySlot,
        uint8 newMode,
        uint8 newThreshold,
        address newEcdsaSigner,
        bytes32[] calldata newPqKeyHashes,
        bytes calldata currentPolicyAuthSig
    ) external {
        Policy storage p = _policies[keySlot];
        if (!p.exists) revert SlotNotRegistered();
        _validatePolicy(newMode, newThreshold, newEcdsaSigner, newPqKeyHashes);
        bytes32 digest = rotationDigest(keySlot, newMode, newThreshold, newEcdsaSigner, newPqKeyHashes);
        if (!_verify(keySlot, digest, currentPolicyAuthSig)) revert InvalidRotationAuth();
        uint8 oldMode = p.mode;
        _writePolicy(keySlot, newMode, newThreshold, newEcdsaSigner, newPqKeyHashes);
        uint64 n = p.policyNonce + 1;
        p.policyNonce = n;
        emit PolicyRotated(keySlot, oldMode, newMode, newThreshold, n);
    }

    /// @notice Returns true iff signature satisfies the CURRENT policy of keySlot over digest.
    ///         Reverts with exact custom errors for policy violations (length, ordering, threshold...).
    function verify(bytes32 keySlot, bytes32 digest, bytes calldata signature) external view returns (bool) {
        return _verify(keySlot, digest, signature);
    }

    function _check65(bytes32 keySlot, uint256 idx, bytes calldata pk, bytes calldata sig, bytes32 digest)
        internal
        view
    {
        if (keccak256(pk) != pqKeyHash[keySlot][idx]) revert PubkeyHashMismatch();
        if (!PQPrecompileLib43.verifyMLDSA65(pk, sig, digest)) revert InvalidMlDsa65Signature();
    }

    function _verify(bytes32 keySlot, bytes32 digest, bytes calldata s) internal view returns (bool) {
        Policy storage p = _policies[keySlot];
        if (!p.exists) revert SlotNotRegistered();
        uint8 mode = p.mode;

        if (mode == MODE_SINGLE_MLDSA65) {
            if (s.length != PK65 + SIG65) revert InvalidSignatureLength();
            _check65(keySlot, 0, s[0:PK65], s[PK65:PK65 + SIG65], digest);
            return true;
        }

        if (mode == MODE_HYBRID_ECDSA_MLDSA65) {
            if (s.length != ECDSA + PK65 + SIG65) revert InvalidSignatureLength();
            bytes32 r = bytes32(s[0:32]);
            bytes32 sv = bytes32(s[32:64]);
            uint8 v = uint8(s[64]);
            address rec = PQPrecompileLib43.recover(digest, v, r, sv);
            if (rec == address(0) || rec != p.ecdsaSigner) revert InvalidEcdsaSignature();
            _check65(keySlot, 0, s[ECDSA:ECDSA + PK65], s[ECDSA + PK65:], digest);
            return true;
        }

        if (mode == MODE_HYBRID_DUAL_PQ) {
            uint256 off = PK65 + SIG65;
            if (s.length != off + PKSLH + SIGSLH) revert InvalidSignatureLength();
            _check65(keySlot, 0, s[0:PK65], s[PK65:off], digest);
            bytes calldata pkSlh = s[off:off + PKSLH];
            if (keccak256(pkSlh) != pqKeyHash[keySlot][1]) revert PubkeyHashMismatch();
            if (!PQPrecompileLib43.verifySLHDSA128S(pkSlh, s[off + PKSLH:], digest)) revert InvalidSlhSignature();
            return true;
        }

        // MODE_MULTISIG_PQ: k(1) || [ idx(1) || pk65(1952) || sig65(3309) ] * k
        if (s.length < 1) revert InvalidSignatureLength();
        uint256 k = uint8(s[0]);
        if (s.length != 1 + k * ENTRY65) revert InvalidSignatureLength();
        if (k > p.keyCount) revert SignerCountMismatch();
        if (k < p.threshold) revert BelowThreshold();
        uint256 prev = 0;
        bool hasPrev = false;
        for (uint256 i = 0; i < k; ++i) {
            uint256 base = 1 + i * ENTRY65;
            uint256 idx = uint8(s[base]);
            if (idx >= p.keyCount) revert SignerIndexOutOfRange();
            if (hasPrev) {
                if (idx == prev) revert DuplicateSignerIndex();
                if (idx < prev) revert UnsortedSignerIndices();
            }
            prev = idx;
            hasPrev = true;
            _check65(keySlot, idx, s[base + 1:base + 1 + PK65], s[base + 1 + PK65:base + ENTRY65], digest);
        }
        return true;
    }
}

/// @title EIP8141DefaultAccount — default account code for migrated accounts
/// @notice ERC-1271 + ERC-721/1155 receiver hooks; authorization delegated to a shared keystore keySlot.
contract EIP8141DefaultAccount {
    PQHybridMultisigKeystore public immutable keystore;
    bytes32 public immutable keySlot;
    uint256 public execNonce;

    bytes32 public constant EXEC_DOMAIN = keccak256("XONE_W43_EXECUTE");

    error ExecutionExpired();
    error ExecutionFailed();

    event Executed(address indexed target, uint256 value, uint256 indexed nonce, bytes32 digest);

    constructor(PQHybridMultisigKeystore _keystore, bytes32 _keySlot) {
        keystore = _keystore;
        keySlot = _keySlot;
    }

    receive() external payable {}

    /// @notice ERC-1271 digest bound to chain, this account and the requested hash.
    function erc1271Digest(bytes32 hash) public view returns (bytes32) {
        return keccak256(abi.encodePacked("XONE_W43_1271", block.chainid, address(this), hash));
    }

    function isValidSignature(bytes32 hash, bytes calldata signature) external view returns (bytes4) {
        (bool ok, bytes memory ret) = address(keystore).staticcall(
            abi.encodeCall(PQHybridMultisigKeystore.verify, (keySlot, erc1271Digest(hash), signature))
        );
        if (!ok) {
            assembly {
                revert(add(ret, 32), mload(ret))
            }
        }
        if (ret.length >= 32 && abi.decode(ret, (bool))) return 0x1626ba7e;
        return 0xffffffff;
    }

    function executeDigest(address target, uint256 value, bytes calldata data, uint256 deadline)
        public
        view
        returns (bytes32)
    {
        return keccak256(
            abi.encode(EXEC_DOMAIN, block.chainid, address(this), keySlot, execNonce, target, value, keccak256(data), deadline)
        );
    }

    function execute(address target, uint256 value, bytes calldata data, uint256 deadline, bytes calldata signature)
        external
        returns (bytes memory)
    {
        if (block.timestamp > deadline) revert ExecutionExpired();
        bytes32 digest = executeDigest(target, value, data, deadline);
        keystore.verify(keySlot, digest, signature); // reverts with exact keystore errors
        execNonce += 1;
        (bool ok, bytes memory ret) = target.call{value: value}(data);
        if (!ok) revert ExecutionFailed();
        emit Executed(target, value, execNonce - 1, digest);
        return ret;
    }

    function onERC721Received(address, address, uint256, bytes calldata) external pure returns (bytes4) {
        return 0x150b7a02;
    }

    function onERC1155Received(address, address, uint256, uint256, bytes calldata) external pure returns (bytes4) {
        return 0xf23a6e61;
    }

    function onERC1155BatchReceived(address, address, uint256[] calldata, uint256[] calldata, bytes calldata)
        external
        pure
        returns (bytes4)
    {
        return 0xbc197c81;
    }

    function supportsInterface(bytes4 interfaceId) external pure returns (bool) {
        return interfaceId == 0x01ffc9a7 // ERC-165
            || interfaceId == 0x150b7a02 // ERC-721 receiver
            || interfaceId == 0x4e2312e0; // ERC-1155 receiver
    }
}

interface IERC1271 {
    function isValidSignature(bytes32 hash, bytes calldata signature) external view returns (bytes4);
}

/// @title ERC1271DutchIntentReactor — Dutch-decay intent settlement authorized by ERC-1271 maker accounts
contract ERC1271DutchIntentReactor {
    struct DutchOrder {
        address maker;
        address inputToken;
        address outputToken;
        uint256 inputAmount;
        uint256 startOutputAmount;
        uint256 endOutputAmount;
        uint64 decayStartTime;
        uint64 decayEndTime;
        uint256 nonce;
        uint64 deadline;
    }

    bytes32 public constant ORDER_TYPEHASH = keccak256(
        "DutchOrder(address maker,address inputToken,address outputToken,uint256 inputAmount,uint256 startOutputAmount,uint256 endOutputAmount,uint64 decayStartTime,uint64 decayEndTime,uint256 nonce,uint64 deadline)"
    );
    bytes32 public constant DOMAIN = keccak256("XONE_W43_DUTCH_INTENT");

    mapping(address => mapping(uint256 => bool)) public nonceUsed;
    uint256 public totalFills;

    error OrderExpired();
    error DecayNotStarted();
    error InvalidDecayWindow();
    error NonceAlreadyUsed();
    error InvalidMakerSignature();
    error MakerCallReverted();
    error TransferFailed();

    event IntentFilled(
        address indexed maker, address indexed filler, bytes32 digest, uint256 nonce, uint256 inputAmount, uint256 outputAmount
    );

    function orderDigest(DutchOrder calldata o) public view returns (bytes32) {
        return keccak256(
            abi.encode(
                DOMAIN,
                block.chainid,
                address(this),
                ORDER_TYPEHASH,
                o.maker,
                o.inputToken,
                o.outputToken,
                o.inputAmount,
                o.startOutputAmount,
                o.endOutputAmount,
                o.decayStartTime,
                o.decayEndTime,
                o.nonce,
                o.deadline
            )
        );
    }

    /// @notice Linear Dutch decay from startOutputAmount (at decayStartTime) to endOutputAmount (at decayEndTime).
    function currentOutputAmount(DutchOrder calldata o) public view returns (uint256) {
        if (o.decayEndTime <= o.decayStartTime) revert InvalidDecayWindow();
        if (block.timestamp <= o.decayStartTime) return o.startOutputAmount;
        if (block.timestamp >= o.decayEndTime) return o.endOutputAmount;
        uint256 elapsed = block.timestamp - o.decayStartTime;
        uint256 duration = uint256(o.decayEndTime) - uint256(o.decayStartTime);
        if (o.startOutputAmount >= o.endOutputAmount) {
            return o.startOutputAmount - ((o.startOutputAmount - o.endOutputAmount) * elapsed) / duration;
        }
        return o.startOutputAmount + ((o.endOutputAmount - o.startOutputAmount) * elapsed) / duration;
    }

    function fill(DutchOrder calldata o, bytes calldata makerSig) external {
        if (block.timestamp > o.deadline) revert OrderExpired();
        if (block.timestamp < o.decayStartTime) revert DecayNotStarted();
        if (nonceUsed[o.maker][o.nonce]) revert NonceAlreadyUsed();

        bytes32 digest = orderDigest(o);
        (bool ok, bytes memory ret) =
            o.maker.staticcall(abi.encodeCall(IERC1271.isValidSignature, (digest, makerSig)));
        if (!ok) {
            if (ret.length >= 4) {
                assembly {
                    revert(add(ret, 32), mload(ret))
                }
            }
            revert MakerCallReverted();
        }
        if (ret.length < 32 || bytes4(ret) != 0x1626ba7e) revert InvalidMakerSignature();

        nonceUsed[o.maker][o.nonce] = true;
        uint256 outAmt = currentOutputAmount(o);
        totalFills += 1;

        _pull(o.inputToken, o.maker, msg.sender, o.inputAmount);
        _pull(o.outputToken, msg.sender, o.maker, outAmt);
        emit IntentFilled(o.maker, msg.sender, digest, o.nonce, o.inputAmount, outAmt);
    }

    function _pull(address token, address from, address to, uint256 amount) internal {
        (bool ok, bytes memory ret) =
            token.call(abi.encodeWithSelector(W43Token.transferFrom.selector, from, to, amount));
        if (!ok || (ret.length != 0 && !abi.decode(ret, (bool)))) revert TransferFailed();
    }
}

/// @title MockPQ43 — Layout-aware precompile mock for local Anvil dry-run (when GAP-13 blocks live txs)
/// @notice Verifies exact xOne 5051 precompile byte lengths & layouts and binds validity to BOTH pubkey and 32-byte msg.
contract MockPQ43 {
    fallback(bytes calldata input) external returns (bytes memory) {
        uint256 len = input.length;
        // 0x0114 ML-DSA-44: pk(1312) || msg(32) || sig(2420) = 3764 B
        if (len == 3764) {
            bytes32 expected = keccak256(abi.encodePacked("MOCK43_MLDSA44", input[0:1312], input[1312:1344]));
            return abi.encode(uint256(bytes32(input[1344:1376]) == expected ? 1 : 0));
        }
        // 0x0113 ML-DSA-65: pk(1952) || sig(3309) || msg(32) = 5293 B
        if (len == 5293) {
            bytes32 expected = keccak256(abi.encodePacked("MOCK43_MLDSA65", input[0:1952], input[5261:5293]));
            return abi.encode(uint256(bytes32(input[1952:1984]) == expected ? 1 : 0));
        }
        // 0x0026 ML-DSA-87: msg(32) || sig(4627) || pk(2592) = 7251 B
        if (len == 7251) {
            bytes32 expected = keccak256(abi.encodePacked("MOCK43_MLDSA87", input[4659:7251], input[0:32]));
            return abi.encode(uint256(bytes32(input[32:64]) == expected ? 1 : 0));
        }
        // 0x0115 SLH-DSA-128s: pk(32) || sig(7856) || msg(32) = 7920 B
        if (len == 7920) {
            bytes32 expected = keccak256(abi.encodePacked("MOCK43_SLHDSA128S", input[0:32], input[7888:7920]));
            return abi.encode(uint256(bytes32(input[32:64]) == expected ? 1 : 0));
        }
        return abi.encode(uint256(0));
    }
}
