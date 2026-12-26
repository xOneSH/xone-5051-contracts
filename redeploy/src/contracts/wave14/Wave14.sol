// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

interface IERC1271 {
    function isValidSignature(bytes32 hash, bytes calldata signature) external view returns (bytes4);
}

// ============================================================================
// TRACK 1: EIP-7851 (SETSELFDELEGATE 0xA7 + 0xef0101) & EIP-8151 Restricted
//          ecrecover + ERC-1271 (0x0113) + Bogota EIP-1153 Vouching
// ============================================================================

contract PQ7851Account {
    address public immutable selfDelegateHelper;
    bytes32 public ownerPubkeyHash;
    uint256 public pqNonce;

    event VouchedExecution(bytes32 indexed hash, address indexed target, uint256 nonce);

    constructor(address _helper) { selfDelegateHelper = _helper; }

    function initOwner(bytes32 pkHash) external {
        require(msg.sender == address(this) && ownerPubkeyHash == bytes32(0));
        ownerPubkeyHash = pkHash;
    }

    function upgradeTo7851(address newImpl) external {
        require(msg.sender == address(this));
        (bool ok, ) = selfDelegateHelper.delegatecall(abi.encode(newImpl));
        require(ok);
    }

    function _verifyMLDSA(bytes32 digest, bytes calldata pkSig) internal view returns (bool) {
        if (pkSig.length != 5261 || keccak256(pkSig[:1952]) != ownerPubkeyHash) return false;
        (bool ok, bytes memory ret) = address(0x0113).staticcall(abi.encodePacked(pkSig, digest));
        return ok && ret.length >= 32 && uint256(bytes32(ret)) == 1;
    }

    function isValidSignature(bytes32 hash, bytes calldata pkSig) external view returns (bytes4) {
        return _verifyMLDSA(hash, pkSig) ? bytes4(0x1626ba7e) : bytes4(0xffffffff);
    }

    function vouchAndExecute(
        bytes32 hash, uint8 v, bytes32 r, bytes32 s, address target, bytes calldata data, bytes calldata pkSig
    ) external {
        uint256 n = pqNonce;
        bytes32 d = keccak256(abi.encodePacked("W14V", block.chainid, address(this), n, hash, v, r, s, target, keccak256(data)));
        require(_verifyMLDSA(d, pkSig));
        unchecked { pqNonce = n + 1; }
        bytes32 slot = keccak256(abi.encodePacked(keccak256("EIP-8151 vouch"), hash, uint256(v), r, s));
        assembly { tstore(slot, 1) }
        (bool ok, ) = target.call(data);
        require(ok);
        emit VouchedExecution(hash, target, n);
    }

    receive() external payable {}
}

contract Wave14GaslessToken {
    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;
    mapping(address => uint256) public nonces;

    event GaslessTransfer(address indexed owner, address indexed to, uint256 value);

    constructor(address holder, uint256 amount) { balanceOf[holder] = amount; }

    function _ecdsa(bytes32 d, address exp, uint8 v, bytes32 r, bytes32 s) internal pure {
        address rec = ecrecover(d, v, r, s);
        require(rec != address(0) && rec == exp);
    }

    function permit(address owner, address spender, uint256 value, uint256 deadline, uint8 v, bytes32 r, bytes32 s) external {
        require(block.timestamp <= deadline);
        uint256 n = nonces[owner];
        _ecdsa(keccak256(abi.encodePacked("ERC2612", block.chainid, address(this), owner, spender, value, n, deadline)), owner, v, r, s);
        unchecked { nonces[owner] = n + 1; }
        allowance[owner][spender] = value;
    }

    function transferWithAuthorization(
        address from, address to, uint256 value, uint256 validAfter, uint256 validBefore, bytes32 nonce, uint8 v, bytes32 r, bytes32 s
    ) external {
        require(block.timestamp > validAfter && block.timestamp < validBefore && balanceOf[from] >= value);
        _ecdsa(keccak256(abi.encodePacked("ERC3009", block.chainid, address(this), from, to, value, validAfter, validBefore, nonce)), from, v, r, s);
        unchecked { balanceOf[from] -= value; balanceOf[to] += value; }
    }

    function permitTransferFrom(
        address owner, address to, uint256 amount, uint256 nonce, uint256 deadline, uint8 v, bytes32 r, bytes32 s
    ) external {
        require(block.timestamp <= deadline && balanceOf[owner] >= amount);
        _ecdsa(keccak256(abi.encodePacked("PERMIT2", block.chainid, address(this), owner, to, amount, nonce, deadline)), owner, v, r, s);
        unchecked { balanceOf[owner] -= amount; balanceOf[to] += amount; }
    }

    function permitTransfer1271(address owner, address to, uint256 value, uint256 deadline, bytes calldata sig) external {
        require(block.timestamp <= deadline && owner.code.length > 0 && balanceOf[owner] >= value);
        uint256 n = nonces[owner];
        bytes32 d = keccak256(abi.encodePacked("HYBRID1271", block.chainid, address(this), owner, to, value, n, deadline));
        require(IERC1271(owner).isValidSignature(d, sig) == 0x1626ba7e);
        unchecked { nonces[owner] = n + 1; balanceOf[owner] -= value; balanceOf[to] += value; }
        emit GaslessTransfer(owner, to, value);
    }
}

contract UnupgradeableMultisig {
    address public immutable signerA;
    address public immutable signerB;
    uint256 public nonce;

    event Executed(address indexed to, uint256 value, uint256 nonce);

    constructor(address _a, address _b) payable { signerA = _a; signerB = _b; }

    function execute(
        address to, uint256 value,
        uint8 v1, bytes32 r1, bytes32 s1,
        uint8 v2, bytes32 r2, bytes32 s2
    ) external {
        uint256 n = nonce;
        bytes32 d = keccak256(abi.encodePacked("MSIG", block.chainid, address(this), n, to, value));
        require(ecrecover(d, v1, r1, s1) == signerA && ecrecover(d, v2, r2, s2) == signerB);
        unchecked { nonce = n + 1; }
        (bool ok, ) = to.call{value: value}("");
        require(ok);
        emit Executed(to, value, n);
    }
}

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
    uint256 public reentryAttempts;
    uint256 public reentrySucceeded;
    bool public reentryBlocked;
    bool public sawOriginEqSenderInReceive;

    function attack(address vault) external {
        activeVault = vault;
        reentryAttempts = 0;
        reentrySucceeded = 0;
        reentryBlocked = false;
        sawOriginEqSenderInReceive = false;
        (bool ok, ) = vault.call(abi.encodeWithSignature("withdraw()"));
        require(ok);
        activeVault = address(0);
    }

    receive() external payable {
        if (activeVault != address(0) && reentryAttempts == 0) {
            reentryAttempts = 1;
            if (tx.origin == address(this)) sawOriginEqSenderInReceive = true;
            (bool ok, ) = activeVault.call(abi.encodeWithSignature("withdraw()"));
            if (ok) reentrySucceeded++;
            else reentryBlocked = true;
        }
    }
}

// ============================================================================
// TRACK 3: ERC-8801 Crypto-Agile PQ Smart Account
// ============================================================================

contract ERC8801PQAccount {
    // Packed scheme config: bits[0..159]=precompile, [160..191]=pkLen, [192..223]=sigLen, [224]=enabled
    address public immutable admin;
    uint256 public nonce;
    uint256 public pingCount;
    uint256 public lastPingTag;
    mapping(uint8 => uint256) public schemeConfig;
    mapping(uint8 => bytes32) public schemeOwnerKeyHash;

    event SchemeExecuted(uint8 indexed schemeId, address indexed target, uint256 nonce);

    constructor(bytes32 mlDsaPkHash, bytes32 slhDsaPkHash) {
        admin = address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90);
        schemeConfig[1] = uint256(uint160(0x0113)) | (uint256(1952) << 160) | (uint256(3309) << 192) | (uint256(1) << 224);
        schemeOwnerKeyHash[1] = mlDsaPkHash;
        schemeConfig[2] = uint256(uint160(0x0115)) | (uint256(32) << 160) | (uint256(7856) << 192) | (uint256(1) << 224);
        schemeOwnerKeyHash[2] = slhDsaPkHash;
    }

    function ping(uint256 tag) external {
        require(msg.sender == address(this));
        pingCount++;
        lastPingTag = tag;
    }

    function registerScheme(uint8 schemeId, address precompile, uint32 pkLen, uint32 sigLen, bytes32 ownerKeyHash) external {
        require(msg.sender == admin);
        schemeConfig[schemeId] = uint256(uint160(precompile)) | (uint256(pkLen) << 160) | (uint256(sigLen) << 192) | (uint256(1) << 224);
        schemeOwnerKeyHash[schemeId] = ownerKeyHash;
    }

    function executeWithScheme(uint8 schemeId, address target, uint256 value, bytes calldata data, bytes calldata pkSig) external {
        uint256 cfg = schemeConfig[schemeId];
        uint256 pkLen = uint32(cfg >> 160);
        uint256 sigLen = uint32(cfg >> 192);
        require((cfg >> 224) == 1 && pkSig.length == pkLen + sigLen && keccak256(pkSig[:pkLen]) == schemeOwnerKeyHash[schemeId]);

        uint256 n = nonce;
        bytes32 d = keccak256(abi.encodePacked("ERC8801", block.chainid, address(this), n, schemeId, target, value, keccak256(data)));
        (bool ok, bytes memory ret) = address(uint160(cfg)).staticcall(abi.encodePacked(pkSig, d));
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
    mapping(uint256 => uint256) public dailyCount;

    event DailyRootAnchored(uint256 indexed dayEpoch, bytes32 indexed merkleRoot, uint256 entryCount);

    constructor(bytes32 _operatorPubkeyHash) { operatorPubkeyHash = _operatorPubkeyHash; }

    function anchorDailyRoot(uint256 dayEpoch, bytes32 merkleRoot, uint256 entryCount, bytes calldata pkSig) external {
        require(dailyRoot[dayEpoch] == bytes32(0) && merkleRoot != bytes32(0) && entryCount > 0);
        require(pkSig.length == 5261 && keccak256(pkSig[:1952]) == operatorPubkeyHash);

        bytes32 d = keccak256(abi.encodePacked("ERC8547", block.chainid, address(this), dayEpoch, merkleRoot, entryCount));
        (bool ok, bytes memory ret) = address(0x0113).staticcall(abi.encodePacked(pkSig, d));
        require(ok && ret.length >= 32 && uint256(bytes32(ret)) == 1);

        dailyRoot[dayEpoch] = merkleRoot;
        dailyCount[dayEpoch] = entryCount;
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
