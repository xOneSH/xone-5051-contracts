// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

/// @title PQPrecompileLib39 — Direct calls to calibrated NIST PQ precompiles on xOne 5051
library PQPrecompileLib39 {
    // 0x0113: ML-DSA-65 (FIPS 204), layout pk(1952) || sig(3309) || msg(32) = 5,293 B
    address internal constant PC_MLDSA65 = address(0x0113);
    // 0x0026: ML-DSA-87 (FIPS 204), layout msg(32) || sig(4627) || pk(2592) = 7,251 B
    address internal constant PC_MLDSA87 = address(0x0026);
    // 0x0115: SLH-DSA-SHA2-128s (FIPS 205), layout pk(32) || sig(7856) || msg(32) = 7,920 B
    address internal constant PC_SLHDSA128S = address(0x0115);

    function verifyMLDSA65(
        bytes calldata pk,
        bytes calldata sig,
        bytes32 digest
    ) internal view returns (bool) {
        if (pk.length != 1952 || sig.length != 3309) return false;
        bytes memory payload = abi.encodePacked(pk, sig, digest);
        (bool ok, bytes memory ret) = PC_MLDSA65.staticcall(payload);
        return ok && ret.length == 32 && abi.decode(ret, (uint256)) == 1;
    }

    function verifyMLDSA87(
        bytes calldata pk,
        bytes calldata sig,
        bytes32 digest
    ) internal view returns (bool) {
        if (pk.length != 2592 || sig.length != 4627) return false;
        bytes memory payload = abi.encodePacked(digest, sig, pk);
        (bool ok, bytes memory ret) = PC_MLDSA87.staticcall(payload);
        return ok && ret.length == 32 && abi.decode(ret, (uint256)) == 1;
    }

    function verifySLHDSA128S(
        bytes calldata pk,
        bytes calldata sig,
        bytes32 digest
    ) internal view returns (bool) {
        if (pk.length != 32 || sig.length != 7856) return false;
        bytes memory payload = abi.encodePacked(pk, sig, digest);
        (bool ok, bytes memory ret) = PC_SLHDSA128S.staticcall(payload);
        return ok && ret.length == 32 && abi.decode(ret, (uint256)) == 1;
    }
}

/// @title ZeroFeePQRegistry — EIP-8483-aligned gas-only (0 XDC protocol fee) PQ key commitment registry
/// @notice Stores only 32-byte keccak256(pubkey) commitments, never raw PQ public keys.
contract ZeroFeePQRegistry {
    uint8 public constant SCHEME_MLDSA65 = 1;
    uint8 public constant SCHEME_MLDSA87 = 2;
    uint8 public constant SCHEME_SLHDSA128S = 3;

    struct KeyRecord {
        bytes32 keyHash;
        uint8 scheme;
        uint64 registeredBlock;
        uint64 rotationNonce;
        bool active;
        bool revoked;
    }

    uint64 public immutable rotationCooldownBlocks;
    uint256 public totalRegistered;
    mapping(address => KeyRecord) public records;

    event KeyRegistered(address indexed account, bytes32 indexed keyHash, uint8 scheme, uint64 registeredBlock);
    event KeyRotated(address indexed account, bytes32 indexed oldKeyHash, bytes32 indexed newKeyHash, uint8 newScheme, uint64 rotationNonce);
    event KeyRevokedEvent(address indexed account, bytes32 indexed keyHash, uint64 revokedBlock);

    error NonZeroFeeRejected();
    error InvalidScheme();
    error InvalidKeyLength();
    error InvalidSigLength();
    error AlreadyRegistered();
    error NotRegistered();
    error KeyRevoked();
    error CooldownActive();
    error OldKeyMismatch();
    error SameKeyHash();
    error InvalidProofOfPossession();
    error InvalidOldKeySignature();
    error InvalidRevokeSignature();

    constructor(uint64 _rotationCooldownBlocks) {
        rotationCooldownBlocks = _rotationCooldownBlocks;
    }

    function popDigest(address account, bytes32 keyHash) public view returns (bytes32) {
        return keccak256(abi.encode("XONE_W39_POP_V1", block.chainid, address(this), account, keyHash));
    }

    function rotateDigest(
        address account,
        bytes32 oldKeyHash,
        bytes32 newKeyHash,
        uint8 newScheme,
        uint64 nonce
    ) public view returns (bytes32) {
        return keccak256(
            abi.encode("XONE_W39_ROTATE_V1", block.chainid, address(this), account, oldKeyHash, newKeyHash, newScheme, nonce)
        );
    }

    function revokeDigest(address account, bytes32 keyHash, uint64 nonce) public view returns (bytes32) {
        return keccak256(abi.encode("XONE_W39_REVOKE_V1", block.chainid, address(this), account, keyHash, nonce));
    }

    function _validateLengths(uint8 scheme, bytes calldata pk, bytes calldata sig) internal pure {
        if (scheme == SCHEME_MLDSA65) {
            if (pk.length != 1952) revert InvalidKeyLength();
            if (sig.length != 3309) revert InvalidSigLength();
        } else if (scheme == SCHEME_MLDSA87) {
            if (pk.length != 2592) revert InvalidKeyLength();
            if (sig.length != 4627) revert InvalidSigLength();
        } else if (scheme == SCHEME_SLHDSA128S) {
            if (pk.length != 32) revert InvalidKeyLength();
            if (sig.length != 7856) revert InvalidSigLength();
        } else {
            revert InvalidScheme();
        }
    }

    function _verify(uint8 scheme, bytes calldata pk, bytes calldata sig, bytes32 digest) internal view returns (bool) {
        if (scheme == SCHEME_MLDSA65) {
            return PQPrecompileLib39.verifyMLDSA65(pk, sig, digest);
        } else if (scheme == SCHEME_MLDSA87) {
            return PQPrecompileLib39.verifyMLDSA87(pk, sig, digest);
        } else if (scheme == SCHEME_SLHDSA128S) {
            return PQPrecompileLib39.verifySLHDSA128S(pk, sig, digest);
        }
        return false;
    }

    /// @notice Register a PQ key commitment with strictly 0 XDC protocol fee.
    function register(uint8 scheme, bytes calldata pubkey, bytes calldata sig) external payable {
        if (msg.value != 0) revert NonZeroFeeRejected();
        KeyRecord storage rec = records[msg.sender];
        if (rec.revoked) revert KeyRevoked();
        if (rec.active) revert AlreadyRegistered();

        _validateLengths(scheme, pubkey, sig);
        bytes32 kh = keccak256(pubkey);
        bytes32 digest = popDigest(msg.sender, kh);
        if (!_verify(scheme, pubkey, sig, digest)) revert InvalidProofOfPossession();

        rec.keyHash = kh;
        rec.scheme = scheme;
        rec.registeredBlock = uint64(block.number);
        rec.active = true;
        totalRegistered += 1;

        emit KeyRegistered(msg.sender, kh, scheme, uint64(block.number));
    }

    /// @notice Rotate to a new PQ key after cooldown blocks, proving control of both old and new keys.
    function rotateKey(
        uint8 newScheme,
        bytes calldata oldPubkey,
        bytes calldata oldSig,
        bytes calldata newPubkey,
        bytes calldata newSig
    ) external payable {
        if (msg.value != 0) revert NonZeroFeeRejected();
        KeyRecord storage rec = records[msg.sender];
        if (rec.revoked) revert KeyRevoked();
        if (!rec.active) revert NotRegistered();
        if (block.number < uint256(rec.registeredBlock) + uint256(rotationCooldownBlocks)) revert CooldownActive();

        if (keccak256(oldPubkey) != rec.keyHash) revert OldKeyMismatch();
        _validateLengths(rec.scheme, oldPubkey, oldSig);
        _validateLengths(newScheme, newPubkey, newSig);

        bytes32 oldKh = rec.keyHash;
        bytes32 newKh = keccak256(newPubkey);
        if (newKh == oldKh) revert SameKeyHash();

        bytes32 rDigest = rotateDigest(msg.sender, oldKh, newKh, newScheme, rec.rotationNonce);
        if (!_verify(rec.scheme, oldPubkey, oldSig, rDigest)) revert InvalidOldKeySignature();

        bytes32 pDigest = popDigest(msg.sender, newKh);
        if (!_verify(newScheme, newPubkey, newSig, pDigest)) revert InvalidProofOfPossession();

        rec.keyHash = newKh;
        rec.scheme = newScheme;
        rec.registeredBlock = uint64(block.number);
        rec.rotationNonce += 1;

        emit KeyRotated(msg.sender, oldKh, newKh, newScheme, rec.rotationNonce);
    }

    /// @notice Irreversible emergency key freeze authorized by the active PQ key.
    function revokeKey(bytes calldata pubkey, bytes calldata sig) external {
        KeyRecord storage rec = records[msg.sender];
        if (rec.revoked) revert KeyRevoked();
        if (!rec.active) revert NotRegistered();
        if (keccak256(pubkey) != rec.keyHash) revert OldKeyMismatch();
        _validateLengths(rec.scheme, pubkey, sig);

        bytes32 digest = revokeDigest(msg.sender, rec.keyHash, rec.rotationNonce);
        if (!_verify(rec.scheme, pubkey, sig, digest)) revert InvalidRevokeSignature();

        rec.active = false;
        rec.revoked = true;
        rec.rotationNonce += 1;

        emit KeyRevokedEvent(msg.sender, rec.keyHash, uint64(block.number));
    }
}

/// @title BlindedPQMultisigVault — M-of-N ML-DSA-65 multisig with blinded policyRoot at rest
/// @notice Stores only a single 32-byte policyRoot at rest; signers, threshold, and salt are revealed only on spend/rotation.
contract BlindedPQMultisigVault {
    bytes32 public policyRoot;
    bytes32 public immutable guardianKeyHash;      // SLH-DSA-SHA2-128s (0x0115) cold guardian
    bytes32 public immutable supermajorityKeyHash; // ML-DSA-87 (0x0026) supermajority override
    uint64 public nonce;

    event Deposited(address indexed sender, uint256 amount);
    event TransferExecuted(address indexed to, uint256 amount, uint64 nonce, uint256 threshold);
    event PolicyRotated(bytes32 indexed oldPolicyRoot, bytes32 indexed newPolicyRoot, uint64 nonce, uint8 authScheme);

    error ZeroAddress();
    error InvalidPolicyRoot();
    error InvalidNonce();
    error InvalidThreshold();
    error PolicyRootMismatch();
    error InvalidSignerCount();
    error InsufficientBalance();
    error DuplicateOrUnsortedSigner();
    error SignerIndexOutOfBounds();
    error SignerKeyHashMismatch();
    error InvalidSignerSignature();
    error GuardianKeyMismatch();
    error InvalidGuardianSignature();
    error SupermajorityKeyMismatch();
    error InvalidSupermajoritySignature();
    error TransferFailed();

    constructor(bytes32 _initialPolicyRoot, bytes32 _guardianKeyHash, bytes32 _supermajorityKeyHash) payable {
        if (_initialPolicyRoot == bytes32(0) || _guardianKeyHash == bytes32(0) || _supermajorityKeyHash == bytes32(0)) {
            revert InvalidPolicyRoot();
        }
        policyRoot = _initialPolicyRoot;
        guardianKeyHash = _guardianKeyHash;
        supermajorityKeyHash = _supermajorityKeyHash;
        if (msg.value > 0) {
            emit Deposited(address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90), msg.value);
        }
    }

    receive() external payable {
        emit Deposited(msg.sender, msg.value);
    }

    function computePolicyRoot(
        uint256 threshold,
        bytes32[] calldata signerKeyHashes,
        bytes32 salt
    ) public pure returns (bytes32) {
        bytes32 signerSetHash = keccak256(abi.encode(signerKeyHashes));
        return keccak256(abi.encode(threshold, signerSetHash, salt));
    }

    function transferDigest(address to, uint256 amount, uint64 txNonce) public view returns (bytes32) {
        return keccak256(abi.encode("XONE_W39_VAULT_TX_V1", block.chainid, address(this), txNonce, to, amount));
    }

    function rotatePolicyDigest(bytes32 newPolicyRoot, uint64 txNonce) public view returns (bytes32) {
        return keccak256(
            abi.encode("XONE_W39_ROTATE_POLICY_V1", block.chainid, address(this), txNonce, policyRoot, newPolicyRoot)
        );
    }

    /// @notice Reveal blinded policy preimage, verify M-of-N ML-DSA-65 (0x0113) signatures, and transfer native XDC.
    function executeTransfer(
        address payable to,
        uint256 amount,
        uint64 txNonce,
        uint256 threshold,
        bytes32[] calldata signerKeyHashes,
        bytes32 salt,
        uint256[] calldata signerIndices,
        bytes[] calldata pubkeys,
        bytes[] calldata sigs
    ) external {
        if (to == address(0)) revert ZeroAddress();
        if (txNonce != nonce) revert InvalidNonce();
        if (threshold == 0 || threshold > signerKeyHashes.length) revert InvalidThreshold();
        if (computePolicyRoot(threshold, signerKeyHashes, salt) != policyRoot) revert PolicyRootMismatch();
        if (signerIndices.length != threshold || pubkeys.length != threshold || sigs.length != threshold) {
            revert InvalidSignerCount();
        }
        if (address(this).balance < amount) revert InsufficientBalance();

        bytes32 digest = transferDigest(to, amount, txNonce);
        uint256 prevIdx = 0;
        for (uint256 i = 0; i < threshold; i++) {
            uint256 idx = signerIndices[i];
            if (i > 0 && idx <= prevIdx) revert DuplicateOrUnsortedSigner();
            if (idx >= signerKeyHashes.length) revert SignerIndexOutOfBounds();
            prevIdx = idx;

            if (keccak256(pubkeys[i]) != signerKeyHashes[idx]) revert SignerKeyHashMismatch();
            if (!PQPrecompileLib39.verifyMLDSA65(pubkeys[i], sigs[i], digest)) revert InvalidSignerSignature();
        }

        nonce = txNonce + 1;
        (bool ok, ) = to.call{value: amount}("");
        if (!ok) revert TransferFailed();

        emit TransferExecuted(to, amount, txNonce, threshold);
    }

    /// @notice Rotate policyRoot (with fresh salt) authorized by the SLH-DSA-SHA2-128s (0x0115) cold guardian.
    function rotatePolicy(
        bytes32 newPolicyRoot,
        uint64 txNonce,
        uint256 threshold,
        bytes32[] calldata signerKeyHashes,
        bytes32 salt,
        bytes calldata guardianPubkey,
        bytes calldata guardianSig
    ) external {
        if (newPolicyRoot == bytes32(0) || newPolicyRoot == policyRoot) revert InvalidPolicyRoot();
        if (txNonce != nonce) revert InvalidNonce();
        if (computePolicyRoot(threshold, signerKeyHashes, salt) != policyRoot) revert PolicyRootMismatch();
        if (keccak256(guardianPubkey) != guardianKeyHash) revert GuardianKeyMismatch();

        bytes32 digest = rotatePolicyDigest(newPolicyRoot, txNonce);
        if (!PQPrecompileLib39.verifySLHDSA128S(guardianPubkey, guardianSig, digest)) {
            revert InvalidGuardianSignature();
        }

        bytes32 oldRoot = policyRoot;
        policyRoot = newPolicyRoot;
        nonce = txNonce + 1;
        emit PolicyRotated(oldRoot, newPolicyRoot, txNonce, 3);
    }

    /// @notice Rotate policyRoot (with fresh salt) authorized by the ML-DSA-87 (0x0026) supermajority key.
    function rotatePolicySupermajority(
        bytes32 newPolicyRoot,
        uint64 txNonce,
        uint256 threshold,
        bytes32[] calldata signerKeyHashes,
        bytes32 salt,
        bytes calldata superPubkey,
        bytes calldata superSig
    ) external {
        if (newPolicyRoot == bytes32(0) || newPolicyRoot == policyRoot) revert InvalidPolicyRoot();
        if (txNonce != nonce) revert InvalidNonce();
        if (computePolicyRoot(threshold, signerKeyHashes, salt) != policyRoot) revert PolicyRootMismatch();
        if (keccak256(superPubkey) != supermajorityKeyHash) revert SupermajorityKeyMismatch();

        bytes32 digest = rotatePolicyDigest(newPolicyRoot, txNonce);
        if (!PQPrecompileLib39.verifyMLDSA87(superPubkey, superSig, digest)) {
            revert InvalidSupermajoritySignature();
        }

        bytes32 oldRoot = policyRoot;
        policyRoot = newPolicyRoot;
        nonce = txNonce + 1;
        emit PolicyRotated(oldRoot, newPolicyRoot, txNonce, 2);
    }
}

/// @title MigrationEscrowBridge — Timelocked atomic cutover from legacy threshold/single-key custodian to BlindedPQMultisigVault
contract MigrationEscrowBridge {
    uint8 public constant STATE_IDLE = 0;
    uint8 public constant STATE_PENDING = 1;
    uint8 public constant STATE_FINALIZED = 2;
    uint8 public constant STATE_ABORTED = 3;

    address public immutable custodian;
    bytes32 public immutable guardianKeyHash; // SLH-DSA-SHA2-128s (0x0115)
    address payable public targetVault;
    uint64 public unlockBlock;
    uint8 public state;
    uint64 public migrationNonce;

    event MigrationInitiated(address indexed targetVault, uint256 amount, uint64 unlockBlock);
    event MigrationFinalized(address indexed targetVault, uint256 amount, uint64 finalizedBlock);
    event MigrationAborted(address indexed recovery, uint256 amount, uint64 abortedBlock);

    error OnlyCustodian();
    error ZeroAddress();
    error InvalidDelay();
    error NoFundsToMigrate();
    error MigrationAlreadyActive();
    error MigrationNotPending();
    error TimelockActive();
    error GuardianKeyMismatch();
    error InvalidGuardianSignature();
    error TransferFailed();

    constructor(address _custodian, bytes32 _guardianKeyHash) payable {
        if (_custodian == address(0) || _guardianKeyHash == bytes32(0)) revert ZeroAddress();
        custodian = _custodian;
        guardianKeyHash = _guardianKeyHash;
    }

    receive() external payable {}

    function abortDigest(address recovery, uint64 mNonce) public view returns (bytes32) {
        return keccak256(
            abi.encode("XONE_W39_ABORT_MIGRATION_V1", block.chainid, address(this), mNonce, targetVault, recovery)
        );
    }

    function initiateMigration(address payable _targetVault, uint64 delayBlocks) external payable {
        if (msg.sender != custodian) revert OnlyCustodian();
        if (state != STATE_IDLE) revert MigrationAlreadyActive();
        if (_targetVault == address(0)) revert ZeroAddress();
        if (delayBlocks == 0) revert InvalidDelay();
        if (address(this).balance == 0) revert NoFundsToMigrate();

        targetVault = _targetVault;
        unlockBlock = uint64(block.number) + delayBlocks;
        state = STATE_PENDING;

        emit MigrationInitiated(_targetVault, address(this).balance, unlockBlock);
    }

    function finalizeMigration() external {
        if (state != STATE_PENDING) revert MigrationNotPending();
        if (block.number < unlockBlock) revert TimelockActive();

        uint256 bal = address(this).balance;
        state = STATE_FINALIZED;
        (bool ok, ) = targetVault.call{value: bal}("");
        if (!ok) revert TransferFailed();

        emit MigrationFinalized(targetVault, bal, uint64(block.number));
    }

    function abortMigration(
        address payable recovery,
        bytes calldata guardianPubkey,
        bytes calldata guardianSig
    ) external {
        if (state != STATE_PENDING) revert MigrationNotPending();
        if (recovery == address(0)) revert ZeroAddress();
        if (keccak256(guardianPubkey) != guardianKeyHash) revert GuardianKeyMismatch();

        bytes32 digest = abortDigest(recovery, migrationNonce);
        if (!PQPrecompileLib39.verifySLHDSA128S(guardianPubkey, guardianSig, digest)) {
            revert InvalidGuardianSignature();
        }

        uint256 bal = address(this).balance;
        state = STATE_ABORTED;
        migrationNonce += 1;
        (bool ok, ) = recovery.call{value: bal}("");
        if (!ok) revert TransferFailed();

        emit MigrationAborted(recovery, bal, uint64(block.number));
    }
}

/// @title MockPQ39 — Layout-aware precompile mock for local Anvil dry-run (when GAP-13 blocks live txs)
/// @notice Verifies exact xOne 5051 precompile byte lengths & layouts and binds validity to BOTH pubkey and 32-byte msg.
contract MockPQ39 {
    fallback(bytes calldata input) external returns (bytes memory) {
        uint256 len = input.length;
        // 0x0114 ML-DSA-44: pk(1312) || msg(32) || sig(2420) = 3764 B
        if (len == 3764) {
            bytes32 expected = keccak256(abi.encodePacked("MOCK39_MLDSA44", input[0:1312], input[1312:1344]));
            return abi.encode(uint256(bytes32(input[1344:1376]) == expected ? 1 : 0));
        }
        // 0x0113 ML-DSA-65: pk(1952) || sig(3309) || msg(32) = 5293 B
        if (len == 5293) {
            bytes32 expected = keccak256(abi.encodePacked("MOCK39_MLDSA65", input[0:1952], input[5261:5293]));
            return abi.encode(uint256(bytes32(input[1952:1984]) == expected ? 1 : 0));
        }
        // 0x0026 ML-DSA-87: msg(32) || sig(4627) || pk(2592) = 7251 B
        if (len == 7251) {
            bytes32 expected = keccak256(abi.encodePacked("MOCK39_MLDSA87", input[4659:7251], input[0:32]));
            return abi.encode(uint256(bytes32(input[32:64]) == expected ? 1 : 0));
        }
        // 0x0115 SLH-DSA-128s: pk(32) || sig(7856) || msg(32) = 7920 B
        if (len == 7920) {
            bytes32 expected = keccak256(abi.encodePacked("MOCK39_SLHDSA128S", input[0:32], input[7888:7920]));
            return abi.encode(uint256(bytes32(input[32:64]) == expected ? 1 : 0));
        }
        return abi.encode(uint256(0));
    }
}
