// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

/// @title W30USD — Minimal 6-decimal ERC-20 test token for Wave 30 PQ stealth transfers & relayer fee accounting
contract W30USD {
    string public constant name = "Wave 30 PQ Stealth USD";
    string public constant symbol = "W30USD";
    uint8 public constant decimals = 6;

    address public immutable owner;
    uint256 public totalSupply;
    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);

    error OnlyOwner();
    error InsufficientBalance();
    error InsufficientAllowance();

    constructor() {
        owner = address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90);
    }

    function mint(address to, uint256 amount) external {
        if (msg.sender != owner) revert OnlyOwner();
        totalSupply += amount;
        balanceOf[to] += amount;
        emit Transfer(address(0), to, amount);
    }

    function transfer(address to, uint256 amount) external returns (bool) {
        _transfer(msg.sender, to, amount);
        return true;
    }

    function approve(address spender, uint256 amount) external returns (bool) {
        allowance[msg.sender][spender] = amount;
        emit Approval(msg.sender, spender, amount);
        return true;
    }

    function transferFrom(address from, address to, uint256 amount) external returns (bool) {
        uint256 allowed = allowance[from][msg.sender];
        if (allowed < amount) revert InsufficientAllowance();
        if (allowed != type(uint256).max) {
            unchecked {
                allowance[from][msg.sender] = allowed - amount;
            }
        }
        _transfer(from, to, amount);
        return true;
    }

    function _transfer(address from, address to, uint256 amount) internal {
        uint256 bal = balanceOf[from];
        if (bal < amount) revert InsufficientBalance();
        unchecked {
            balanceOf[from] = bal - amount;
            balanceOf[to] += amount;
        }
        emit Transfer(from, to, amount);
    }
}

/// @title PQStealthMetaRegistry — ERC-6538-style Post-Quantum Stealth Meta-Address Registry
/// @notice Stores ONLY keccak256(metaAddress) + version + active in storage (never raw PQ pubkeys in storage slots),
///         emits full stealthMetaAddress bytes in events, and supports independent SLH-DSA-SHA2-128s (0x0115) break-glass revocation.
contract PQStealthMetaRegistry {
    uint256 public constant SCHEME_ML_DSA_65 = 0x0113;
    uint256 public constant SCHEME_SLH_DSA_128S = 0x0115;
    bytes32 public constant REVOKE_DOMAIN = keccak256("PQ_STEALTH_META_REVOKE_SLH_V1");

    struct MetaRecord {
        bytes32 metaHash;
        uint32 version;
        bool active;
    }

    mapping(address => mapping(uint256 => MetaRecord)) public records;
    mapping(address => bytes32) public slhGuardianHash;
    mapping(address => uint256) public slhRevokeNonce;

    event StealthMetaAddressSet(address indexed registrant, uint256 indexed schemeId, bytes stealthMetaAddress);
    event SlhGuardianSet(address indexed registrant, bytes32 indexed slhPubkeyHash);
    event StealthMetaAddressRevoked(
        address indexed registrant,
        uint256 indexed schemeId,
        uint256 nonce,
        bytes32 newMetaHash,
        bool active
    );
    event PQVerifyGas(bytes32 indexed tag, uint256 gasUsed);

    error UnsupportedScheme();
    error EmptyMetaAddress();
    error GuardianNotSet();
    error InvalidSlhNonce();
    error InvalidSlhPubkey();
    error InvalidSlhSignature();

    function registerKeys(uint256 schemeId, bytes calldata stealthMetaAddress) external {
        if (schemeId != SCHEME_ML_DSA_65 && schemeId != SCHEME_SLH_DSA_128S) revert UnsupportedScheme();
        if (stealthMetaAddress.length == 0) revert EmptyMetaAddress();
        MetaRecord storage r = records[msg.sender][schemeId];
        r.metaHash = keccak256(stealthMetaAddress);
        r.version += 1;
        r.active = true;
        emit StealthMetaAddressSet(msg.sender, schemeId, stealthMetaAddress);
    }

    function setSlhGuardian(bytes32 slhPubkeyHash) external {
        if (slhPubkeyHash == bytes32(0)) revert InvalidSlhPubkey();
        slhGuardianHash[msg.sender] = slhPubkeyHash;
        emit SlhGuardianSet(msg.sender, slhPubkeyHash);
    }

    /// @notice Break-glass emergency revocation or rotation via SLH-DSA-SHA2-128s (0x0115).
    ///         Passing empty newMetaAddress freezes/revokes the stealth meta-address; non-empty rotates it.
    function revokeMetaAddressWithSLH(
        address registrant,
        uint256 schemeId,
        uint256 nonce,
        bytes calldata newMetaAddress,
        bytes calldata slhPubkey,
        bytes calldata slhSig
    ) external {
        if (schemeId != SCHEME_ML_DSA_65 && schemeId != SCHEME_SLH_DSA_128S) revert UnsupportedScheme();
        bytes32 guardian = slhGuardianHash[registrant];
        if (guardian == bytes32(0)) revert GuardianNotSet();
        if (nonce != slhRevokeNonce[registrant]) revert InvalidSlhNonce();
        if (slhPubkey.length != 32 || keccak256(slhPubkey) != guardian) revert InvalidSlhPubkey();
        if (slhSig.length != 7856) revert InvalidSlhSignature();

        bytes32 newHash = newMetaAddress.length == 0 ? bytes32(0) : keccak256(newMetaAddress);
        bytes32 digest = keccak256(
            abi.encode(REVOKE_DOMAIN, block.chainid, address(this), registrant, schemeId, nonce, newHash)
        );

        bool ok;
        uint256 vg;
        assembly {
            let buf := mload(0x40)
            calldatacopy(buf, slhPubkey.offset, 32)
            calldatacopy(add(buf, 32), slhSig.offset, 7856)
            mstore(add(buf, 7888), digest)
            let g0 := gas()
            let s := staticcall(gas(), 0x0115, buf, 7920, 0x00, 0x20)
            vg := sub(g0, gas())
            ok := and(and(s, eq(returndatasize(), 0x20)), eq(mload(0x00), 1))
        }
        if (!ok) revert InvalidSlhSignature();

        slhRevokeNonce[registrant] = nonce + 1;
        MetaRecord storage r = records[registrant][schemeId];
        if (newMetaAddress.length == 0) {
            r.metaHash = bytes32(0);
            r.active = false;
        } else {
            r.metaHash = newHash;
            r.version += 1;
            r.active = true;
            emit StealthMetaAddressSet(registrant, schemeId, newMetaAddress);
        }
        emit PQVerifyGas("REVOKE_META_SLH", vg);
        emit StealthMetaAddressRevoked(registrant, schemeId, nonce, r.metaHash, r.active);
    }
}

interface IERC20Minimal {
    function transfer(address to, uint256 amount) external returns (bool);
    function transferFrom(address from, address to, uint256 amount) external returns (bool);
}

/// @title PQStealthAnnouncer — ERC-5564-style Post-Quantum Stealth Announcer with 1-byte view tag
contract PQStealthAnnouncer {
    uint256 public announcementCount;

    event Announcement(
        uint256 indexed schemeId,
        address indexed stealthAddress,
        address indexed caller,
        bytes ephemeralPubKey,
        bytes metadata
    );

    error ZeroStealthAddress();
    error EmptyMetadata();
    error TokenTransferFailed();
    error NativeTransferFailed();

    function announce(
        uint256 schemeId,
        address stealthAddress,
        bytes calldata ephemeralPubKey,
        bytes calldata metadata
    ) external {
        if (stealthAddress == address(0)) revert ZeroStealthAddress();
        if (metadata.length == 0) revert EmptyMetadata();
        announcementCount += 1;
        emit Announcement(schemeId, stealthAddress, msg.sender, ephemeralPubKey, metadata);
    }

    function sendERC20AndAnnounce(
        address token,
        address stealthAddress,
        uint256 amount,
        uint256 schemeId,
        bytes calldata ephemeralPubKey,
        bytes calldata metadata
    ) external {
        if (stealthAddress == address(0)) revert ZeroStealthAddress();
        if (metadata.length == 0) revert EmptyMetadata();
        bool ok = IERC20Minimal(token).transferFrom(msg.sender, stealthAddress, amount);
        if (!ok) revert TokenTransferFailed();
        announcementCount += 1;
        emit Announcement(schemeId, stealthAddress, msg.sender, ephemeralPubKey, metadata);
    }

    function sendNativeAndAnnounce(
        address payable stealthAddress,
        uint256 schemeId,
        bytes calldata ephemeralPubKey,
        bytes calldata metadata
    ) external payable {
        if (stealthAddress == address(0)) revert ZeroStealthAddress();
        if (metadata.length == 0) revert EmptyMetadata();
        (bool ok, ) = stealthAddress.call{value: msg.value}("");
        if (!ok) revert NativeTransferFailed();
        announcementCount += 1;
        emit Announcement(schemeId, stealthAddress, msg.sender, ephemeralPubKey, metadata);
    }
}

/// @title PQStealthVault — Counterfactual CREATE2 Post-Quantum Stealth Account
/// @notice Stores only immutable schemeId (0x0113 ML-DSA-65 or 0x0115 SLH-DSA-128s) and pubkeyHash = keccak256(pubkey).
contract PQStealthVault {
    uint256 public constant SCHEME_ML_DSA_65 = 0x0113;
    uint256 public constant SCHEME_SLH_DSA_128S = 0x0115;

    uint256 public immutable schemeId;
    bytes32 public immutable pubkeyHash;
    uint256 public nonce;

    event StealthSweptERC20(
        address indexed token,
        address indexed recipient,
        uint256 amount,
        address indexed relayer,
        uint256 relayerFee,
        uint256 nonce
    );
    event StealthSweptNative(
        address indexed recipient,
        uint256 amount,
        address indexed relayer,
        uint256 relayerFee,
        uint256 nonce
    );
    event PQVerifyGas(bytes32 indexed tag, uint256 gasUsed);

    error UnsupportedScheme();
    error InvalidRecipient();
    error DeadlineExpired();
    error EmptyPubkey();
    error InvalidPubkey();
    error InvalidPQSignature();
    error TokenTransferFailed();
    error NativeTransferFailed();

    constructor(uint256 schemeId_, bytes32 pubkeyHash_) {
        if (schemeId_ != SCHEME_ML_DSA_65 && schemeId_ != SCHEME_SLH_DSA_128S) revert UnsupportedScheme();
        if (pubkeyHash_ == bytes32(0)) revert InvalidPubkey();
        schemeId = schemeId_;
        pubkeyHash = pubkeyHash_;
    }

    receive() external payable {}

    function _verifyPQ(bytes32 digest, bytes calldata pubkey, bytes calldata sig) internal view returns (uint256 vg) {
        if (pubkey.length == 0) revert EmptyPubkey();
        bool ok;
        if (schemeId == SCHEME_ML_DSA_65) {
            if (pubkey.length != 1952 || keccak256(pubkey) != pubkeyHash) revert InvalidPubkey();
            if (sig.length != 3309) revert InvalidPQSignature();
            assembly {
                let buf := mload(0x40)
                calldatacopy(buf, pubkey.offset, 1952)
                calldatacopy(add(buf, 1952), sig.offset, 3309)
                mstore(add(buf, 5261), digest)
                let g0 := gas()
                let s := staticcall(gas(), 0x0113, buf, 5293, 0x00, 0x20)
                vg := sub(g0, gas())
                ok := and(and(s, eq(returndatasize(), 0x20)), eq(mload(0x00), 1))
            }
        } else {
            if (pubkey.length != 32 || keccak256(pubkey) != pubkeyHash) revert InvalidPubkey();
            if (sig.length != 7856) revert InvalidPQSignature();
            assembly {
                let buf := mload(0x40)
                calldatacopy(buf, pubkey.offset, 32)
                calldatacopy(add(buf, 32), sig.offset, 7856)
                mstore(add(buf, 7888), digest)
                let g0 := gas()
                let s := staticcall(gas(), 0x0115, buf, 7920, 0x00, 0x20)
                vg := sub(g0, gas())
                ok := and(and(s, eq(returndatasize(), 0x20)), eq(mload(0x00), 1))
            }
        }
        if (!ok) revert InvalidPQSignature();
    }

    function sweepERC20(
        address token,
        address recipient,
        uint256 amount,
        uint256 relayerFee,
        uint256 deadline,
        address feeRecipient,
        bytes calldata pubkey,
        bytes calldata sig
    ) external {
        if (block.timestamp > deadline) revert DeadlineExpired();
        if (recipient == address(0)) revert InvalidRecipient();
        uint256 curNonce = nonce;
        bytes32 digest = keccak256(
            abi.encode(
                "PQ_STEALTH_SWEEP_ERC20",
                block.chainid,
                address(this),
                token,
                recipient,
                amount,
                relayerFee,
                curNonce,
                deadline
            )
        );
        uint256 vg = _verifyPQ(digest, pubkey, sig);
        nonce = curNonce + 1;

        address relayerAddr = feeRecipient == address(0) ? msg.sender : feeRecipient;
        if (relayerFee > 0) {
            if (!IERC20Minimal(token).transfer(relayerAddr, relayerFee)) revert TokenTransferFailed();
        }
        if (amount > 0) {
            if (!IERC20Minimal(token).transfer(recipient, amount)) revert TokenTransferFailed();
        }
        emit PQVerifyGas(
            schemeId == SCHEME_ML_DSA_65 ? bytes32("STEALTH_SWEEP_MLDSA") : bytes32("STEALTH_SWEEP_SLH"),
            vg
        );
        emit StealthSweptERC20(token, recipient, amount, relayerAddr, relayerFee, curNonce);
    }

    function sweepNative(
        address payable recipient,
        uint256 amount,
        uint256 relayerFee,
        uint256 deadline,
        address payable feeRecipient,
        bytes calldata pubkey,
        bytes calldata sig
    ) external {
        if (block.timestamp > deadline) revert DeadlineExpired();
        if (recipient == address(0)) revert InvalidRecipient();
        uint256 curNonce = nonce;
        bytes32 digest = keccak256(
            abi.encode(
                "PQ_STEALTH_SWEEP_NATIVE",
                block.chainid,
                address(this),
                recipient,
                amount,
                relayerFee,
                curNonce,
                deadline
            )
        );
        uint256 vg = _verifyPQ(digest, pubkey, sig);
        nonce = curNonce + 1;

        address payable relayerAddr = feeRecipient == address(0) ? payable(msg.sender) : feeRecipient;
        if (relayerFee > 0) {
            (bool okFee, ) = relayerAddr.call{value: relayerFee}("");
            if (!okFee) revert NativeTransferFailed();
        }
        if (amount > 0) {
            (bool okRec, ) = recipient.call{value: amount}("");
            if (!okRec) revert NativeTransferFailed();
        }
        emit PQVerifyGas(
            schemeId == SCHEME_ML_DSA_65 ? bytes32("STEALTH_NATIVE_MLDSA") : bytes32("STEALTH_NATIVE_SLH"),
            vg
        );
        emit StealthSweptNative(recipient, amount, relayerAddr, relayerFee, curNonce);
    }
}

/// @title PQStealthVaultFactory — Deterministic CREATE2 Factory & Atomic Gasless Deploy-and-Sweep
contract PQStealthVaultFactory {
    event StealthVaultDeployed(
        address indexed vault,
        uint256 indexed schemeId,
        bytes32 indexed pubkeyHash,
        bytes32 salt
    );

    function computeStealthAddress(
        uint256 schemeId,
        bytes32 pubkeyHash,
        bytes32 salt
    ) public view returns (address) {
        bytes32 initCodeHash = keccak256(
            abi.encodePacked(type(PQStealthVault).creationCode, abi.encode(schemeId, pubkeyHash))
        );
        return address(
            uint160(uint256(keccak256(abi.encodePacked(bytes1(0xff), address(this), salt, initCodeHash))))
        );
    }

    function deployVault(
        uint256 schemeId,
        bytes32 pubkeyHash,
        bytes32 salt
    ) public returns (address vault) {
        vault = computeStealthAddress(schemeId, pubkeyHash, salt);
        if (vault.code.length == 0) {
            PQStealthVault v = new PQStealthVault{salt: salt}(schemeId, pubkeyHash);
            vault = address(v);
            emit StealthVaultDeployed(vault, schemeId, pubkeyHash, salt);
        }
    }

    function deployAndSweepERC20(
        uint256 schemeId,
        bytes32 pubkeyHash,
        bytes32 salt,
        address token,
        address recipient,
        uint256 amount,
        uint256 relayerFee,
        uint256 deadline,
        bytes calldata pubkey,
        bytes calldata sig
    ) external returns (address vault) {
        vault = deployVault(schemeId, pubkeyHash, salt);
        PQStealthVault(payable(vault)).sweepERC20(
            token,
            recipient,
            amount,
            relayerFee,
            deadline,
            msg.sender,
            pubkey,
            sig
        );
    }

    function deployAndSweepNative(
        uint256 schemeId,
        bytes32 pubkeyHash,
        bytes32 salt,
        address payable recipient,
        uint256 amount,
        uint256 relayerFee,
        uint256 deadline,
        bytes calldata pubkey,
        bytes calldata sig
    ) external returns (address vault) {
        vault = deployVault(schemeId, pubkeyHash, salt);
        PQStealthVault(payable(vault)).sweepNative(
            recipient,
            amount,
            relayerFee,
            deadline,
            payable(msg.sender),
            pubkey,
            sig
        );
    }
}
