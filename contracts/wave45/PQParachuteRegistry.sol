// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

/// @title PQParachuteRegistry — Blinded dormant PQ parachute commitment & guardian hash registry on xOne 5051
/// @notice Stores ONLY 32-byte keccak256 commitments; zero PQ public key bytes live on-chain while dormant.
contract PQParachuteRegistry {
    address public constant PC_MLDSA87 = address(0x0026);
    address public constant PC_PQ_VERIFY = address(0x0101);
    address public constant PC_MLDSA65 = address(0x0113);
    address public constant PC_SLHDSA128S = address(0x0115);

    uint8 public constant ALG_MLDSA65 = 2;
    uint8 public constant ALG_MLDSA87 = 3;
    uint8 public constant ALG_SLHDSA128S = 4;

    uint256 public constant MLDSA65_PK_LEN = 1952;
    uint256 public constant MLDSA65_SIG_LEN = 3309;
    uint256 public constant MLDSA87_PK_LEN = 2592;
    uint256 public constant MLDSA87_SIG_LEN = 4627;
    uint256 public constant SLHDSA128S_PK_LEN = 32;
    uint256 public constant SLHDSA128S_SIG_LEN = 7856;

    bytes32 public constant ROTATE_CLASSICAL_TYPEHASH =
        keccak256("Wave45RotateClassical(address account,bytes32 newCommitment,uint256 nonce,uint64 deadline)");
    bytes32 public constant ROTATE_PQ_TYPEHASH =
        keccak256("Wave45RotatePQ(address account,bytes32 newCommitment,uint256 nonce,uint64 deadline)");

    mapping(address => bytes32) public parachuteCommitment;
    mapping(address => bytes32) public guardianKeyHash;
    mapping(address => address) public classicalOwnerOf;
    mapping(address => uint256) public rotationNonce;

    error ZeroAddress();
    error ZeroCommitment();
    error AlreadyRegistered();
    error NotRegistered();
    error UnauthorizedAccount();
    error InvalidAlgId();
    error CommitmentMismatch();
    error GuardianHashMismatch();
    error InvalidPubKeyLength();
    error InvalidSignatureLength();
    error InvalidPQSignature();
    error InvalidClassicalSignature();
    error InvalidNonce();
    error DeadlineExpired();

    event ParachuteRegistered(
        address indexed account,
        address indexed classicalOwner,
        bytes32 indexed commitment,
        bytes32 guardianKeyHash
    );
    event ParachuteCommitmentRotated(
        address indexed account,
        bytes32 indexed oldCommitment,
        bytes32 indexed newCommitment,
        uint256 nonce,
        bool usedPQAuth
    );

    function computeCommitment(
        address account,
        uint8 pqAlg,
        bytes calldata pqPubKey,
        bytes32 salt
    ) public pure returns (bytes32) {
        return keccak256(abi.encode(account, pqAlg, pqPubKey, salt));
    }

    function registerParachute(
        address account,
        address classicalOwner,
        bytes32 commitment,
        bytes32 guardianPkHash
    ) external {
        if (account == address(0) || classicalOwner == address(0)) revert ZeroAddress();
        if (commitment == bytes32(0) || guardianPkHash == bytes32(0)) revert ZeroCommitment();
        if (parachuteCommitment[account] != bytes32(0)) revert AlreadyRegistered();
        if (msg.sender != account && msg.sender != classicalOwner) revert UnauthorizedAccount();

        parachuteCommitment[account] = commitment;
        guardianKeyHash[account] = guardianPkHash;
        classicalOwnerOf[account] = classicalOwner;

        emit ParachuteRegistered(account, classicalOwner, commitment, guardianPkHash);
    }

    function rotateClassicalDigest(
        address account,
        bytes32 newCommitment,
        uint256 nonce,
        uint64 deadline
    ) public view returns (bytes32) {
        return keccak256(
            abi.encode(ROTATE_CLASSICAL_TYPEHASH, block.chainid, address(this), account, newCommitment, nonce, deadline)
        );
    }

    function rotatePQDigest(
        address account,
        bytes32 newCommitment,
        uint256 nonce,
        uint64 deadline
    ) public view returns (bytes32) {
        return keccak256(
            abi.encode(ROTATE_PQ_TYPEHASH, block.chainid, address(this), account, newCommitment, nonce, deadline)
        );
    }

    function rotateParachuteClassical(
        address account,
        bytes32 newCommitment,
        uint256 nonce,
        uint64 deadline,
        uint8 v,
        bytes32 r,
        bytes32 s
    ) external {
        bytes32 oldCommitment = parachuteCommitment[account];
        if (oldCommitment == bytes32(0)) revert NotRegistered();
        if (newCommitment == bytes32(0)) revert ZeroCommitment();
        if (block.timestamp > deadline) revert DeadlineExpired();
        if (nonce != rotationNonce[account]) revert InvalidNonce();

        bytes32 digest = rotateClassicalDigest(account, newCommitment, nonce, deadline);
        address recovered = ecrecover(digest, v, r, s);
        if (recovered == address(0) || recovered != classicalOwnerOf[account]) {
            revert InvalidClassicalSignature();
        }

        rotationNonce[account] = nonce + 1;
        parachuteCommitment[account] = newCommitment;
        emit ParachuteCommitmentRotated(account, oldCommitment, newCommitment, nonce, false);
    }

    function rotateParachutePQ(
        address account,
        bytes32 newCommitment,
        uint256 nonce,
        uint64 deadline,
        uint8 curAlg,
        bool useUniversal0101,
        bytes calldata curPubKey,
        bytes32 curSalt,
        bytes calldata curSig
    ) external {
        bytes32 oldCommitment = parachuteCommitment[account];
        if (oldCommitment == bytes32(0)) revert NotRegistered();
        if (newCommitment == bytes32(0)) revert ZeroCommitment();
        if (block.timestamp > deadline) revert DeadlineExpired();
        if (nonce != rotationNonce[account]) revert InvalidNonce();

        bytes32 digest = rotatePQDigest(account, newCommitment, nonce, deadline);
        verifyParachuteProof(account, curAlg, useUniversal0101, curPubKey, curSalt, digest, curSig);

        rotationNonce[account] = nonce + 1;
        parachuteCommitment[account] = newCommitment;
        emit ParachuteCommitmentRotated(account, oldCommitment, newCommitment, nonce, true);
    }

    function rotateParachuteFromVault(bytes32 newCommitment) external {
        bytes32 oldCommitment = parachuteCommitment[msg.sender];
        if (oldCommitment == bytes32(0)) revert NotRegistered();
        if (newCommitment == bytes32(0)) revert ZeroCommitment();

        uint256 nonce = rotationNonce[msg.sender];
        rotationNonce[msg.sender] = nonce + 1;
        parachuteCommitment[msg.sender] = newCommitment;
        emit ParachuteCommitmentRotated(msg.sender, oldCommitment, newCommitment, nonce, true);
    }

    function verifyParachuteProof(
        address account,
        uint8 pqAlg,
        bool useUniversal0101,
        bytes calldata pqPubKey,
        bytes32 commitmentSalt,
        bytes32 digest,
        bytes calldata pqSig
    ) public view {
        bytes32 expected = parachuteCommitment[account];
        if (expected == bytes32(0)) revert NotRegistered();

        if (pqAlg == ALG_MLDSA65) {
            if (pqPubKey.length != MLDSA65_PK_LEN) revert InvalidPubKeyLength();
            if (pqSig.length != MLDSA65_SIG_LEN) revert InvalidSignatureLength();
        } else if (pqAlg == ALG_SLHDSA128S) {
            if (pqPubKey.length != SLHDSA128S_PK_LEN) revert InvalidPubKeyLength();
            if (pqSig.length != SLHDSA128S_SIG_LEN) revert InvalidSignatureLength();
        } else {
            revert InvalidAlgId();
        }

        if (computeCommitment(account, pqAlg, pqPubKey, commitmentSalt) != expected) {
            revert CommitmentMismatch();
        }

        bool ok;
        if (useUniversal0101) {
            ok = _verifyUniversal(uint256(pqAlg), pqPubKey, digest, pqSig);
        } else if (pqAlg == ALG_MLDSA65) {
            // 0x0113: pk || sig || msg
            ok = _staticVerify(PC_MLDSA65, abi.encodePacked(pqPubKey, pqSig, digest));
        } else {
            // 0x0115: pk || sig || msg
            ok = _staticVerify(PC_SLHDSA128S, abi.encodePacked(pqPubKey, pqSig, digest));
        }

        if (!ok) revert InvalidPQSignature();
    }

    function verifyGuardianProof(
        address account,
        bytes32 digest,
        bytes calldata guardianPk,
        bytes calldata guardianSig
    ) public view {
        bytes32 expectedHash = guardianKeyHash[account];
        if (expectedHash == bytes32(0)) revert NotRegistered();
        if (guardianPk.length != MLDSA87_PK_LEN) revert InvalidPubKeyLength();
        if (guardianSig.length != MLDSA87_SIG_LEN) revert InvalidSignatureLength();
        if (keccak256(guardianPk) != expectedHash) revert GuardianHashMismatch();

        // 0x0026: msg(32) || sig(4627) || pk(2592)
        bool ok = _staticVerify(PC_MLDSA87, abi.encodePacked(digest, guardianSig, guardianPk));
        if (!ok) revert InvalidPQSignature();
    }

    function _verifyUniversal(
        uint256 schemeId,
        bytes calldata pk,
        bytes32 digest,
        bytes calldata sig
    ) internal view returns (bool) {
        bytes memory payload = abi.encode(schemeId, pk, abi.encodePacked(digest), sig);
        return _staticVerify(PC_PQ_VERIFY, payload);
    }

    function _staticVerify(address precompile, bytes memory payload) internal view returns (bool) {
        (bool ok, bytes memory ret) = precompile.staticcall(payload);
        if (!ok || ret.length < 32) return false;
        return abi.decode(ret, (uint256)) == 1;
    }
}
