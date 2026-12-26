// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

/// @title W34USD — Minimal 6-decimal ERC-20 test token for Wave 34 on xOne 5051
contract W34USD {
    string public constant name = "Wave34 USD";
    string public constant symbol = "W34USD";
    uint8 public constant decimals = 6;

    uint256 public totalSupply;
    address public immutable owner;
    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    error OnlyOwner();
    error InsufficientBalance();
    error InsufficientAllowance();

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);

    constructor() {
        owner = address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90);
    }

    function mint(address to, uint256 amount) external {
        if (msg.sender != owner) revert OnlyOwner();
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

/// @title PQMultiTierVerifier — wraps all five xOne 5051 PQ precompiles with their exact live byte layouts
/// @notice Direct precompiles use three incompatible concatenations; 0x0101 uses one ABI layout for every scheme.
///   0x0114 MLDSA44VERIFY          : pk(1312) || msg(32) || sig(2420)
///   0x0113 VERIFY_MLDSA65         : pk(1952) || sig(3309) || msg(32)
///   0x0026 VERIFY_MLDSA87         : msg(32)  || sig(4627) || pk(2592)
///   0x0115 VERIFY_SLHDSA_SHA2_128S: pk(32)   || sig(7856) || msg(32)
///   0x0101 PQ_VERIFY              : abi.encode(uint256 schemeId, bytes pk, bytes msg, bytes sig)
contract PQMultiTierVerifier {
    address public constant MLDSA44_PRECOMPILE = address(0x0114);
    address public constant MLDSA65_PRECOMPILE = address(0x0113);
    address public constant MLDSA87_PRECOMPILE = address(0x0026);
    address public constant SLHDSA128S_PRECOMPILE = address(0x0115);
    address public constant PQ_VERIFY_PRECOMPILE = address(0x0101);

    uint256 public constant ALG_MLDSA44 = 8;
    uint256 public constant ALG_MLDSA65 = 2;
    uint256 public constant ALG_MLDSA87 = 3;
    uint256 public constant ALG_SLHDSA128S = 4;

    event PQVerifyGas(bytes32 indexed tag, uint256 gasUsed);

    function _ok(bool ok, bytes memory ret) private pure returns (bool) {
        return ok && ret.length == 32 && abi.decode(ret, (uint256)) == 1;
    }

    /// @dev 0x0114 layout: pk || msg || sig
    function verifyMldsa44Direct(bytes calldata pk, bytes32 digest, bytes calldata sig) public view returns (bool) {
        if (pk.length != 1312 || sig.length != 2420) return false;
        (bool ok, bytes memory ret) = MLDSA44_PRECOMPILE.staticcall(abi.encodePacked(pk, digest, sig));
        return _ok(ok, ret);
    }

    /// @dev 0x0113 layout: pk || sig || msg
    function verifyMldsa65Direct(bytes calldata pk, bytes32 digest, bytes calldata sig) public view returns (bool) {
        if (pk.length != 1952 || sig.length != 3309) return false;
        (bool ok, bytes memory ret) = MLDSA65_PRECOMPILE.staticcall(abi.encodePacked(pk, sig, digest));
        return _ok(ok, ret);
    }

    /// @dev 0x0026 layout: msg || sig || pk
    function verifyMldsa87Direct(bytes calldata pk, bytes32 digest, bytes calldata sig) public view returns (bool) {
        if (pk.length != 2592 || sig.length != 4627) return false;
        (bool ok, bytes memory ret) = MLDSA87_PRECOMPILE.staticcall(abi.encodePacked(digest, sig, pk));
        return _ok(ok, ret);
    }

    /// @dev 0x0115 layout: pk || sig || msg
    function verifySlhDsa128sDirect(bytes calldata pk, bytes32 digest, bytes calldata sig) public view returns (bool) {
        if (pk.length != 32 || sig.length != 7856) return false;
        (bool ok, bytes memory ret) = SLHDSA128S_PRECOMPILE.staticcall(abi.encodePacked(pk, sig, digest));
        return _ok(ok, ret);
    }

    /// @dev 0x0101 universal dispatcher: abi.encode(schemeId, pk, msg, sig)
    function verifyUniversal(uint256 schemeId, bytes calldata pk, bytes32 digest, bytes calldata sig)
        public
        view
        returns (bool)
    {
        (uint256 pkLen, uint256 sigLen) = schemeSizes(schemeId);
        if (pkLen == 0 || pk.length != pkLen || sig.length != sigLen) return false;
        bytes memory payload = abi.encode(schemeId, pk, abi.encodePacked(digest), sig);
        (bool ok, bytes memory ret) = PQ_VERIFY_PRECOMPILE.staticcall(payload);
        return _ok(ok, ret);
    }

    function schemeSizes(uint256 schemeId) public pure returns (uint256 pkLen, uint256 sigLen) {
        if (schemeId == ALG_MLDSA44) return (1312, 2420);
        if (schemeId == ALG_MLDSA65) return (1952, 3309);
        if (schemeId == ALG_MLDSA87) return (2592, 4627);
        if (schemeId == ALG_SLHDSA128S) return (32, 7856);
        return (0, 0);
    }

    /// @notice Route a tier (1..3 ML-DSA, 4 SLH-DSA) to the direct precompile or the 0x0101 dispatcher.
    function verifyTier(uint8 tier, bool viaUniversal, bytes calldata pk, bytes32 digest, bytes calldata sig)
        external
        returns (bool)
    {
        uint256 g0 = gasleft();
        bool valid;
        bytes32 tag;
        if (tier == 1) {
            valid = viaUniversal ? verifyUniversal(ALG_MLDSA44, pk, digest, sig) : verifyMldsa44Direct(pk, digest, sig);
            tag = viaUniversal ? bytes32("T1-0101-MLDSA44") : bytes32("T1-0114-MLDSA44");
        } else if (tier == 2) {
            valid = viaUniversal ? verifyUniversal(ALG_MLDSA65, pk, digest, sig) : verifyMldsa65Direct(pk, digest, sig);
            tag = viaUniversal ? bytes32("T2-0101-MLDSA65") : bytes32("T2-0113-MLDSA65");
        } else if (tier == 3) {
            valid = viaUniversal ? verifyUniversal(ALG_MLDSA87, pk, digest, sig) : verifyMldsa87Direct(pk, digest, sig);
            tag = viaUniversal ? bytes32("T3-0101-MLDSA87") : bytes32("T3-0026-MLDSA87");
        } else if (tier == 4) {
            valid = viaUniversal
                ? verifyUniversal(ALG_SLHDSA128S, pk, digest, sig)
                : verifySlhDsa128sDirect(pk, digest, sig);
            tag = viaUniversal ? bytes32("T4-0101-SLH128S") : bytes32("T4-0115-SLH128S");
        }
        emit PQVerifyGas(tag, g0 - gasleft());
        return valid;
    }
}

interface IERC20Minimal {
    function transfer(address to, uint256 amount) external returns (bool);
}

interface IPQMultiTierVerifier {
    function verifyTier(uint8 tier, bool viaUniversal, bytes calldata pk, bytes32 digest, bytes calldata sig)
        external
        returns (bool);
}

/// @title PQTieredTreasuryVault — value-based NIST security tiers for a post-quantum treasury
/// @notice Stores ONLY keccak256(pubkey) per tier. Tier 1 (<= 1,000 W34USD) ML-DSA-44, Tier 2 (<= 50,000 W34USD)
///         ML-DSA-65, Tier 3 (> 50,000 W34USD) ML-DSA-87, Tier 4 break-glass SLH-DSA-SHA2-128s.
contract PQTieredTreasuryVault {
    IERC20Minimal public immutable token;
    IPQMultiTierVerifier public immutable verifier;

    uint256 public constant TIER1_CAP = 1_000e6;
    uint256 public constant TIER2_CAP = 50_000e6;

    bytes32 public constant TIER1_SPEND_DOMAIN = keccak256("XONE_W34_TIER1_MLDSA44_SPEND_V1");
    bytes32 public constant TIER2_SPEND_DOMAIN = keccak256("XONE_W34_TIER2_MLDSA65_SPEND_V1");
    bytes32 public constant TIER3_SPEND_DOMAIN = keccak256("XONE_W34_TIER3_MLDSA87_SPEND_V1");
    bytes32 public constant GUARDIAN_FREEZE_DOMAIN = keccak256("XONE_W34_GUARDIAN_SLH128S_FREEZE_V1");
    bytes32 public constant GUARDIAN_ROTATE_DOMAIN = keccak256("XONE_W34_GUARDIAN_SLH128S_ROTATE_UNFREEZE_V1");

    bytes32 public tier1PkHash;
    bytes32 public tier2PkHash;
    bytes32 public tier3PkHash;
    bytes32 public guardianSlhPkHash;

    uint256 public tier1Nonce;
    uint256 public tier2Nonce;
    uint256 public tier3Nonce;
    uint256 public guardianNonce;
    uint256 public keyEpoch = 1;
    bool public frozen;

    error AmountExceedsTierLimit();
    error InvalidPQSignature();
    error InvalidSlhSignature();
    error InvalidNonce();
    error DeadlineExpired();
    error VaultFrozen();
    error VaultNotFrozen();
    error InvalidTier();
    error InvalidPubkeyHash();
    error ZeroAmount();
    error InvalidRecipient();
    error TransferFailed();

    event TieredSpend(
        uint8 indexed tier, bool indexed viaUniversal, address indexed to, uint256 amount, uint256 nonce, uint256 keyEpoch
    );
    event VaultFreezeSet(bool frozen, uint256 guardianNonce);
    event KeysRotated(uint256 indexed newKeyEpoch, bytes32 tier1PkHash, bytes32 tier2PkHash, bytes32 tier3PkHash);

    constructor(
        address token_,
        address verifier_,
        bytes32 tier1PkHash_,
        bytes32 tier2PkHash_,
        bytes32 tier3PkHash_,
        bytes32 guardianSlhPkHash_
    ) {
        token = IERC20Minimal(token_);
        verifier = IPQMultiTierVerifier(verifier_);
        tier1PkHash = tier1PkHash_;
        tier2PkHash = tier2PkHash_;
        tier3PkHash = tier3PkHash_;
        guardianSlhPkHash = guardianSlhPkHash_;
    }

    function domainSeparator() public view returns (bytes32) {
        return keccak256(abi.encode(block.chainid, address(this), keccak256("XONE_W34_TIERED_TREASURY_V1")));
    }

    function tierNonce(uint8 tier) external view returns (uint256) {
        if (tier == 1) return tier1Nonce;
        if (tier == 2) return tier2Nonce;
        if (tier == 3) return tier3Nonce;
        if (tier == 4) return guardianNonce;
        revert InvalidTier();
    }

    function spendDigest(uint8 tier, bool viaUniversal, address to, uint256 amount, uint256 nonce, uint256 deadline)
        public
        view
        returns (bytes32)
    {
        bytes32 dom = tier == 1 ? TIER1_SPEND_DOMAIN : tier == 2 ? TIER2_SPEND_DOMAIN : TIER3_SPEND_DOMAIN;
        return keccak256(
            abi.encode(dom, domainSeparator(), tier, viaUniversal, to, amount, nonce, deadline, keyEpoch)
        );
    }

    function freezeDigest(uint256 nonce, uint256 deadline) public view returns (bytes32) {
        return keccak256(abi.encode(GUARDIAN_FREEZE_DOMAIN, domainSeparator(), nonce, deadline, keyEpoch));
    }

    function rotateDigest(
        bytes32 newTier1PkHash,
        bytes32 newTier2PkHash,
        bytes32 newTier3PkHash,
        uint256 nonce,
        uint256 deadline
    ) public view returns (bytes32) {
        return keccak256(
            abi.encode(
                GUARDIAN_ROTATE_DOMAIN,
                domainSeparator(),
                newTier1PkHash,
                newTier2PkHash,
                newTier3PkHash,
                nonce,
                deadline,
                keyEpoch
            )
        );
    }

    /// @notice Spend W34USD under the NIST tier selected by the caller.
    /// @param tier 1 = ML-DSA-44 (<= 1,000), 2 = ML-DSA-65 (<= 50,000), 3 = ML-DSA-87 (any amount)
    /// @param viaUniversal false = direct precompile (0x0114/0x0113/0x0026), true = 0x0101 dispatcher
    function spend(
        uint8 tier,
        bool viaUniversal,
        address to,
        uint256 amount,
        uint256 nonce,
        uint256 deadline,
        bytes calldata pubkey,
        bytes calldata signature
    ) external {
        if (frozen) revert VaultFrozen();
        if (tier < 1 || tier > 3) revert InvalidTier();
        if (block.timestamp > deadline) revert DeadlineExpired();
        if (amount == 0) revert ZeroAmount();
        if (to == address(0)) revert InvalidRecipient();
        if (tier == 1 && amount > TIER1_CAP) revert AmountExceedsTierLimit();
        if (tier == 2 && amount > TIER2_CAP) revert AmountExceedsTierLimit();

        uint256 expected = tier == 1 ? tier1Nonce : tier == 2 ? tier2Nonce : tier3Nonce;
        if (nonce != expected) revert InvalidNonce();

        bytes32 expectedHash = tier == 1 ? tier1PkHash : tier == 2 ? tier2PkHash : tier3PkHash;
        if (keccak256(pubkey) != expectedHash) revert InvalidPubkeyHash();

        bytes32 digest = spendDigest(tier, viaUniversal, to, amount, nonce, deadline);
        if (!verifier.verifyTier(tier, viaUniversal, pubkey, digest, signature)) revert InvalidPQSignature();

        if (tier == 1) tier1Nonce = expected + 1;
        else if (tier == 2) tier2Nonce = expected + 1;
        else tier3Nonce = expected + 1;

        if (!token.transfer(to, amount)) revert TransferFailed();
        emit TieredSpend(tier, viaUniversal, to, amount, nonce, keyEpoch);
    }

    /// @notice Tier 4 break-glass emergency freeze, authorized by SLH-DSA-SHA2-128s (0x0115 or 0x0101 algId 4).
    function emergencyFreeze(
        bool viaUniversal,
        uint256 nonce,
        uint256 deadline,
        bytes calldata slhPubkey,
        bytes calldata slhSignature
    ) external {
        if (frozen) revert VaultFrozen();
        if (block.timestamp > deadline) revert DeadlineExpired();
        if (nonce != guardianNonce) revert InvalidNonce();
        if (keccak256(slhPubkey) != guardianSlhPkHash) revert InvalidPubkeyHash();
        bytes32 digest = freezeDigest(nonce, deadline);
        if (!verifier.verifyTier(4, viaUniversal, slhPubkey, digest, slhSignature)) revert InvalidSlhSignature();
        guardianNonce = nonce + 1;
        frozen = true;
        emit VaultFreezeSet(true, nonce);
    }

    /// @notice Tier 4 atomic rotation of all three ML-DSA tier keys plus unfreeze, authorized by SLH-DSA-SHA2-128s.
    function rotateKeysAndUnfreeze(
        bool viaUniversal,
        bytes32 newTier1PkHash,
        bytes32 newTier2PkHash,
        bytes32 newTier3PkHash,
        uint256 nonce,
        uint256 deadline,
        bytes calldata slhPubkey,
        bytes calldata slhSignature
    ) external {
        if (!frozen) revert VaultNotFrozen();
        if (block.timestamp > deadline) revert DeadlineExpired();
        if (nonce != guardianNonce) revert InvalidNonce();
        if (keccak256(slhPubkey) != guardianSlhPkHash) revert InvalidPubkeyHash();
        bytes32 digest = rotateDigest(newTier1PkHash, newTier2PkHash, newTier3PkHash, nonce, deadline);
        if (!verifier.verifyTier(4, viaUniversal, slhPubkey, digest, slhSignature)) revert InvalidSlhSignature();
        guardianNonce = nonce + 1;
        tier1PkHash = newTier1PkHash;
        tier2PkHash = newTier2PkHash;
        tier3PkHash = newTier3PkHash;
        keyEpoch += 1;
        frozen = false;
        emit KeysRotated(keyEpoch, newTier1PkHash, newTier2PkHash, newTier3PkHash);
        emit VaultFreezeSet(false, nonce);
    }
}
