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
    function balanceOf(address) external view returns (uint256);
    function transfer(address to, uint256 amount) external returns (bool);
}

/// @title W23USD — Minimal 6-decimal institutional settlement ERC-20 for Wave 23
contract W23USD {
    string public constant name = "Wave 23 Settlement USD";
    string public constant symbol = "W23USD";
    uint8 public constant decimals = 6;

    address public immutable owner;
    uint256 public totalSupply;
    mapping(address => uint256) public balanceOf;

    event Transfer(address indexed from, address indexed to, uint256 value);

    error NotOwner();
    error InsufficientBalance();

    constructor() {
        owner = address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90);
    }

    function mint(address to, uint256 amount) external {
        if (msg.sender != owner) revert NotOwner();
        totalSupply += amount;
        balanceOf[to] += amount;
        emit Transfer(address(0), to, amount);
    }

    function transfer(address to, uint256 value) external returns (bool) {
        if (balanceOf[msg.sender] < value) revert InsufficientBalance();
        unchecked {
            balanceOf[msg.sender] -= value;
            balanceOf[to] += value;
        }
        emit Transfer(msg.sender, to, value);
        return true;
    }
}

/// @title PQPubkeyCodeRegistry — SSTORE2 ML-DSA-65 Public Key Registry + SLH-DSA-SHA2-128s Emergency Revocation
contract PQPubkeyCodeRegistry {
    struct KeyRecord {
        address pointer;
        bool revoked;
        bytes32 pubkeyHash;
    }

    address public immutable admin;
    bytes32 public immutable guardianKeyHash;
    uint64 public guardianNonce;

    mapping(bytes32 => KeyRecord) public records;

    event PubkeyRegistered(bytes32 indexed keyId, address indexed pointer, bytes32 pubkeyHash, uint256 codeBytes);
    event KeyRevokedEmergency(bytes32 indexed keyId, address indexed relayer, uint64 nonce, uint256 precompileGas);

    error NotAdmin();
    error InvalidInput();
    error KeyAlreadyRegistered();
    error SSTORE2DeployFailed();
    error KeyNotRegistered();
    error KeyRevoked();
    error KeyHashMismatch();
    error InvalidGuardianNonce();
    error DeadlineExpired();
    error GuardianKeyMismatch();
    error InvalidSLHDSASignature();

    constructor(bytes32 _guardianKeyHash) {
        if (_guardianKeyHash == bytes32(0)) revert InvalidInput();
        admin = address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90);
        guardianKeyHash = _guardianKeyHash;
    }

    /// @notice Registers a 1,952 B ML-DSA-65 pubkey as an SSTORE2 data contract (0x00 || pubkey).
    function registerPubkey(bytes32 keyId, bytes calldata pubkey) external returns (address pointer) {
        if (msg.sender != admin) revert NotAdmin();
        if (keyId == bytes32(0) || pubkey.length != 1952) revert InvalidInput();
        if (records[keyId].pointer != address(0)) revert KeyAlreadyRegistered();

        // Runtime bytecode: 0x00 (STOP) || pubkey (1,952 B) => 1,953 B (0x07a1).
        bytes memory creationCode = abi.encodePacked(hex"6107a180600a3d393df300", pubkey);
        assembly {
            pointer := create(0, add(creationCode, 0x20), mload(creationCode))
        }
        if (pointer == address(0)) revert SSTORE2DeployFailed();

        bytes32 pkHash = keccak256(pubkey);
        records[keyId] = KeyRecord({pointer: pointer, revoked: false, pubkeyHash: pkHash});
        emit PubkeyRegistered(keyId, pointer, pkHash, 1953);
    }

    /// @notice Reads an active 1,952 B ML-DSA-65 pubkey via EXTCODECOPY and verifies its stored hash.
    function readPubkey(bytes32 keyId) external view returns (bytes memory pk) {
        KeyRecord memory rec = records[keyId];
        if (rec.pointer == address(0)) revert KeyNotRegistered();
        if (rec.revoked) revert KeyRevoked();

        address ptr = rec.pointer;
        pk = new bytes(1952);
        assembly {
            extcodecopy(ptr, add(pk, 0x20), 1, 1952)
        }
        if (keccak256(pk) != rec.pubkeyHash) revert KeyHashMismatch();
    }

    function revokeDigest(bytes32 keyId, uint64 nonce, uint64 deadline) public view returns (bytes32) {
        return keccak256(
            abi.encode("XONE_W23_PQ_REGISTRY_REVOKE_V1", block.chainid, address(this), keyId, nonce, deadline)
        );
    }

    /// @notice Permissionless relayer submission of an SLH-DSA-SHA2-128s (0x0115) signed emergency revocation.
    function revokeKeyEmergency(
        bytes32 keyId,
        uint64 nonce,
        uint64 deadline,
        bytes calldata guardianPubkey,
        bytes calldata guardianSig
    ) external {
        KeyRecord storage rec = records[keyId];
        if (rec.pointer == address(0)) revert KeyNotRegistered();
        if (rec.revoked) revert KeyRevoked();
        if (nonce != guardianNonce) revert InvalidGuardianNonce();
        if (block.timestamp > deadline) revert DeadlineExpired();
        if (keccak256(guardianPubkey) != guardianKeyHash) revert GuardianKeyMismatch();

        bytes32 digest = revokeDigest(keyId, nonce, deadline);
        (bool ok, uint256 pcGas) = PQVerify.verifySLHDSA128S(guardianPubkey, guardianSig, digest);
        if (!ok) revert InvalidSLHDSASignature();

        guardianNonce = nonce + 1;
        rec.revoked = true;
        emit KeyRevokedEmergency(keyId, msg.sender, nonce, pcGas);
    }
}

/// @title PQBatchSettlement — Institutional Treasury & Payroll Disbursement Engine
contract PQBatchSettlement {
    IERC20 public immutable token;
    PQPubkeyCodeRegistry public immutable registry;
    address public immutable admin;
    bytes32 public immutable rawAuthorizedKeyHash;

    mapping(uint256 => bool) public usedNonce;

    event ClassicalPayout(address indexed to, uint256 amount);
    event ClassicalBatchPayout(uint256 count, uint256 totalAmount);
    event PQPayoutExecuted(
        bytes32 indexed keyId,
        address indexed to,
        uint256 amount,
        uint256 indexed nonce,
        bool usedRegistry,
        uint256 precompileGas
    );
    event PQBatchExecuted(
        bytes32 indexed keyId,
        uint256 count,
        uint256 totalAmount,
        uint256 indexed nonce,
        bool usedRegistry,
        uint256 precompileGas
    );

    error NotAdmin();
    error InvalidInput();
    error LengthMismatch();
    error DeadlineExpired();
    error NonceAlreadyUsed();
    error RawKeyMismatch();
    error InvalidMLDSASignature();
    error TransferFailed();

    constructor(IERC20 _token, PQPubkeyCodeRegistry _registry, bytes32 _rawAuthorizedKeyHash) {
        if (_rawAuthorizedKeyHash == bytes32(0)) revert InvalidInput();
        token = _token;
        registry = _registry;
        admin = address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90);
        rawAuthorizedKeyHash = _rawAuthorizedKeyHash;
    }

    function singleDigest(bytes32 keyId, address to, uint256 amount, uint256 nonce, uint256 deadline)
        public
        view
        returns (bytes32)
    {
        return keccak256(
            abi.encode("XONE_W23_SINGLE_V1", block.chainid, address(this), keyId, to, amount, nonce, deadline)
        );
    }

    function batchDigest(
        bytes32 keyId,
        address[] calldata recipients,
        uint256[] calldata amounts,
        uint256 nonce,
        uint256 deadline
    ) public view returns (bytes32) {
        return keccak256(
            abi.encode(
                "XONE_W23_BATCH_V1",
                block.chainid,
                address(this),
                keyId,
                keccak256(abi.encode(recipients, amounts)),
                nonce,
                deadline
            )
        );
    }

    function payoutClassical(address to, uint256 amount) external {
        if (msg.sender != admin) revert NotAdmin();
        _transfer(to, amount);
        emit ClassicalPayout(to, amount);
    }

    function payoutBatchClassical(address[] calldata recipients, uint256[] calldata amounts) external {
        if (msg.sender != admin) revert NotAdmin();
        uint256 total = _disburseBatch(recipients, amounts);
        emit ClassicalBatchPayout(recipients.length, total);
    }

    function payoutRawPubkeyMLDSA(
        address to,
        uint256 amount,
        uint256 nonce,
        uint256 deadline,
        bytes calldata pubkey,
        bytes calldata sig
    ) external {
        _checkFresh(nonce, deadline);
        if (keccak256(pubkey) != rawAuthorizedKeyHash) revert RawKeyMismatch();
        uint256 pcGas = _verifyOrRevert(pubkey, sig, singleDigest(bytes32(0), to, amount, nonce, deadline));
        usedNonce[nonce] = true;
        _transfer(to, amount);
        emit PQPayoutExecuted(bytes32(0), to, amount, nonce, false, pcGas);
    }

    function payoutRegisteredKeyMLDSA(
        bytes32 keyId,
        address to,
        uint256 amount,
        uint256 nonce,
        uint256 deadline,
        bytes calldata sig
    ) external {
        _checkFresh(nonce, deadline);
        bytes memory pk = registry.readPubkey(keyId);
        uint256 pcGas = _verifyOrRevert(pk, sig, singleDigest(keyId, to, amount, nonce, deadline));
        usedNonce[nonce] = true;
        _transfer(to, amount);
        emit PQPayoutExecuted(keyId, to, amount, nonce, true, pcGas);
    }

    function executeBatchMLDSA(
        bytes32 keyId,
        address[] calldata recipients,
        uint256[] calldata amounts,
        uint256 nonce,
        uint256 deadline,
        bytes calldata sig
    ) external {
        _checkBatchShape(recipients.length, amounts.length);
        _checkFresh(nonce, deadline);
        bytes memory pk = registry.readPubkey(keyId);
        uint256 pcGas = _verifyOrRevert(pk, sig, batchDigest(keyId, recipients, amounts, nonce, deadline));
        usedNonce[nonce] = true;
        uint256 total = _disburseBatch(recipients, amounts);
        emit PQBatchExecuted(keyId, recipients.length, total, nonce, true, pcGas);
    }

    function executeBatchRawMLDSA(
        address[] calldata recipients,
        uint256[] calldata amounts,
        uint256 nonce,
        uint256 deadline,
        bytes calldata pubkey,
        bytes calldata sig
    ) external {
        _checkBatchShape(recipients.length, amounts.length);
        _checkFresh(nonce, deadline);
        if (keccak256(pubkey) != rawAuthorizedKeyHash) revert RawKeyMismatch();
        uint256 pcGas = _verifyOrRevert(pubkey, sig, batchDigest(bytes32(0), recipients, amounts, nonce, deadline));
        usedNonce[nonce] = true;
        uint256 total = _disburseBatch(recipients, amounts);
        emit PQBatchExecuted(bytes32(0), recipients.length, total, nonce, false, pcGas);
    }

    function _checkBatchShape(uint256 rLen, uint256 aLen) internal pure {
        if (rLen == 0 || rLen != aLen) revert LengthMismatch();
    }

    function _checkFresh(uint256 nonce, uint256 deadline) internal view {
        if (block.timestamp > deadline) revert DeadlineExpired();
        if (usedNonce[nonce]) revert NonceAlreadyUsed();
    }

    function _verifyOrRevert(bytes memory pk, bytes calldata sig, bytes32 digest) internal view returns (uint256 pcGas) {
        bool ok;
        (ok, pcGas) = PQVerify.verifyMLDSA65(pk, sig, digest);
        if (!ok) revert InvalidMLDSASignature();
    }

    function _transfer(address to, uint256 amount) internal {
        if (!token.transfer(to, amount)) revert TransferFailed();
    }

    function _disburseBatch(address[] calldata recipients, uint256[] calldata amounts) internal returns (uint256 total) {
        uint256 n = recipients.length;
        _checkBatchShape(n, amounts.length);
        for (uint256 i = 0; i < n; ) {
            uint256 amt = amounts[i];
            total += amt;
            _transfer(recipients[i], amt);
            unchecked { ++i; }
        }
    }
}
