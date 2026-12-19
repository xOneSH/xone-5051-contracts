// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

// ============================================================================
// TRACK 2: EIP-7702 tx.origin == msg.sender Reentrancy Pitfall & Safe Guard
// ============================================================================

contract VulnerableOriginVault {
    mapping(address => uint256) public deposits;
    uint256 public withdrawHits;
    bool public originEqualsSenderOnReentry;

    function deposit() external payable { deposits[msg.sender] += msg.value; }

    function withdraw() external {
        require(tx.origin == msg.sender);
        uint256 bal = deposits[msg.sender];
        require(bal > 0);
        withdrawHits++;
        if (withdrawHits >= 2 && tx.origin == msg.sender) originEqualsSenderOnReentry = true;
        (bool ok, ) = msg.sender.call{value: bal}("");
        require(ok);
        deposits[msg.sender] = 0;
    }
}

contract SafeReentrancyVault {
    mapping(address => uint256) public deposits;
    uint256 public withdrawHits;
    uint256 internal constant LOCK_SLOT = 0x5731345f4c4f434b;

    function deposit() external payable { deposits[msg.sender] += msg.value; }

    function withdraw() external {
        uint256 locked;
        assembly { locked := tload(LOCK_SLOT) }
        require(locked == 0);
        assembly { tstore(LOCK_SLOT, 1) }

        uint256 bal = deposits[msg.sender];
        require(bal > 0);
        withdrawHits++;
        deposits[msg.sender] = 0;
        (bool ok, ) = msg.sender.call{value: bal}("");
        require(ok);

        assembly { tstore(LOCK_SLOT, 0) }
    }
}

contract Reentering7702Attacker {
    address public activeVault;
    uint256 public reentrySucceeded;
    bool public reentryBlocked;
    bool public sawOriginEqSenderInReceive;

    function attack(address vault) external {
        activeVault = vault;
        reentrySucceeded = 0;
        reentryBlocked = false;
        sawOriginEqSenderInReceive = false;
        (bool ok, ) = vault.call(hex"3ccfd60b"); // withdraw()
        require(ok);
        activeVault = address(0);
    }

    receive() external payable {
        address v = activeVault;
        if (v != address(0)) {
            activeVault = address(0);
            if (tx.origin == address(this)) sawOriginEqSenderInReceive = true;
            (bool ok, ) = v.call(hex"3ccfd60b");
            if (ok) reentrySucceeded++;
            else reentryBlocked = true;
        }
    }
}

// ============================================================================
// TRACK 3: ERC-8801 Crypto-Agile PQ Smart Account
// ============================================================================

contract ERC8801PQAccount {
    address public immutable admin;
    bytes32 public immutable mlDsaPkHash;
    bytes32 public immutable slhDsaPkHash;
    uint256 public nonce;
    // Packed extra scheme config: bits[0..159]=precompile, [160..191]=pkLen, [192..223]=sigLen, [224]=enabled
    mapping(uint8 => uint256) public schemeConfig;
    mapping(uint8 => bytes32) public schemeOwnerKeyHash;

    event SchemeExecuted(uint8 indexed schemeId, address indexed target, uint256 nonce);

    constructor(bytes32 _mlPkHash, bytes32 _slhPkHash) {
        admin = msg.sender;
        mlDsaPkHash = _mlPkHash;
        slhDsaPkHash = _slhPkHash;
    }

    function registerScheme(uint8 schemeId, address precompile, uint32 pkLen, uint32 sigLen, bytes32 ownerKeyHash) external {
        require(msg.sender == admin && schemeId >= 3);
        schemeConfig[schemeId] = uint256(uint160(precompile)) | (uint256(pkLen) << 160) | (uint256(sigLen) << 192) | (uint256(1) << 224);
        schemeOwnerKeyHash[schemeId] = ownerKeyHash;
    }

    function executeWithScheme(uint8 schemeId, address target, uint256 value, bytes calldata data, bytes calldata pkSig) external {
        address pre;
        uint256 pkLen;
        uint256 sigLen;
        bytes32 expectedHash;
        if (schemeId == 1) {
            pre = address(0x0113); pkLen = 1952; sigLen = 3309; expectedHash = mlDsaPkHash;
        } else if (schemeId == 2) {
            pre = address(0x0115); pkLen = 32; sigLen = 7856; expectedHash = slhDsaPkHash;
        } else {
            uint256 cfg = schemeConfig[schemeId];
            require((cfg >> 224) == 1);
            pre = address(uint160(cfg));
            pkLen = uint32(cfg >> 160);
            sigLen = uint32(cfg >> 192);
            expectedHash = schemeOwnerKeyHash[schemeId];
        }
        require(pkSig.length == pkLen + sigLen && keccak256(pkSig[:pkLen]) == expectedHash);

        uint256 n = nonce;
        bytes32 d = keccak256(abi.encodePacked("ERC8801", block.chainid, address(this), n, schemeId, target, value, keccak256(data)));
        (bool ok, bytes memory ret) = pre.staticcall(abi.encodePacked(pkSig, d));
        require(ok && ret.length >= 32 && uint256(bytes32(ret)) == 1);

        unchecked { nonce = n + 1; }
        (bool callOk, ) = target.call{value: value}(data);
        require(callOk);
        emit SchemeExecuted(schemeId, target, n);
    }
}

// ============================================================================
// TRACK 4: ERC-8547 Post-Quantum Action-Log Merkle Attestation Anchor
// ============================================================================

contract ERC8547MerkleAnchor {
    bytes32 public immutable operatorPubkeyHash;
    mapping(uint256 => bytes32) public dailyRoot;

    event DailyRootAnchored(uint256 indexed dayEpoch, bytes32 indexed merkleRoot, uint256 entryCount);

    constructor(bytes32 _operatorPubkeyHash) { operatorPubkeyHash = _operatorPubkeyHash; }

    function anchorDailyRoot(uint256 dayEpoch, bytes32 merkleRoot, uint256 entryCount, bytes calldata pkSig) external {
        require(dailyRoot[dayEpoch] == bytes32(0) && merkleRoot != bytes32(0) && entryCount > 0);
        require(pkSig.length == 5261 && keccak256(pkSig[:1952]) == operatorPubkeyHash);

        bytes32 d = keccak256(abi.encodePacked("ERC8547", block.chainid, address(this), dayEpoch, merkleRoot, entryCount));
        (bool ok, bytes memory ret) = address(0x0113).staticcall(abi.encodePacked(pkSig, d));
        require(ok && ret.length >= 32 && uint256(bytes32(ret)) == 1);

        dailyRoot[dayEpoch] = merkleRoot;
        emit DailyRootAnchored(dayEpoch, merkleRoot, entryCount);
    }

    function verifyActionInclusion(uint256 dayEpoch, bytes32 leaf, bytes32[] calldata proof) external view returns (bool) {
        bytes32 root = dailyRoot[dayEpoch];
        if (root == bytes32(0)) return false;
        bytes32 computed = leaf;
        for (uint256 i = 0; i < proof.length; i++) {
            bytes32 p = proof[i];
            computed = computed <= p ? keccak256(abi.encodePacked(computed, p)) : keccak256(abi.encodePacked(p, computed));
        }
        return computed == root;
    }
}
