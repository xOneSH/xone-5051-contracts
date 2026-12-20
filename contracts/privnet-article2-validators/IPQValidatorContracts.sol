// SPDX-License-Identifier: AGPL-3.0-or-later
pragma solidity 0.8.28;

/// Interfaces used by the Article 2 verifier for legacy XDCValidator (0x0088),
/// PQRegistry v2 (0x009b) and PQOwnerVault calls on an xOneRS private network.

interface IXDCValidator {
    function uploadKYC(string calldata kychash) external;
    function propose(address candidate) external payable;
    function vote(address candidate) external payable;
    function unvote(address candidate, uint256 cap) external;
    function resign(address candidate) external;
    function withdraw(uint256 blockNumber, uint256 index) external;
    function getCandidates() external view returns (address[] memory);
    function getCandidateCap(address candidate) external view returns (uint256);
    function getCandidateOwner(address candidate) external view returns (address);
    function getVoterCap(address candidate, address voter) external view returns (uint256);
    function getVoters(address candidate) external view returns (address[] memory);
    function isCandidate(address candidate) external view returns (bool);
    function getWithdrawBlockNumbers() external view returns (uint256[] memory);
    function getWithdrawCap(uint256 blockNumber) external view returns (uint256);
    function minCandidateCap() external view returns (uint256);
    function minVoterCap() external view returns (uint256);
    function candidateWithdrawDelay() external view returns (uint256);
    function voterWithdrawDelay() external view returns (uint256);
}

interface IPQRegistryV2 {
    struct RegisterCandidateArgs {
        address candidate;
        uint16 candSchemeId;
        bytes candPk;
        bytes candPopSig;
        uint8 candEcdsaV;
        bytes32 candEcdsaR;
        bytes32 candEcdsaS;
        uint16 ownerSchemeId;
        bytes ownerPk;
        bytes ownerPqSig;
    }
    struct RotateKeyArgs {
        address subject;
        uint16 oldSchemeId;
        bytes oldPk;
        bytes oldPqSig;
        uint16 newSchemeId;
        bytes newPk;
        bytes newPopSig;
    }
    struct RotateCandidateArgs {
        address candidate;
        uint16 newSchemeId;
        bytes newPk;
        bytes newPopSig;
        uint16 ownerSchemeId;
        bytes ownerPk;
        bytes ownerPqSig;
    }
    struct OnboardNewcomerArgs {
        address owner;
        address candidate;
        uint16 ownerSchemeId;
        bytes ownerPk;
        bytes ownerPopSig;
        uint16 candSchemeId;
        bytes candPk;
        bytes candPopSig;
    }
    function frozen() external view returns (bool);
    function targetEpoch() external view returns (uint64);
    function currentEpoch() external view returns (uint64);
    function ownerPqHash(address owner) external view returns (bytes32);
    function voterPqHash(address voter) external view returns (bytes32);
    function nonces(address subject) external view returns (uint64);
    function ownerNonces(address subject) external view returns (uint64);
    function voterNonces(address subject) external view returns (uint64);
    function vaults(address candidate) external view returns (address);
    function isVault(address account) external view returns (bool);
    function retiredKeys(bytes32 keyHash) external view returns (bool);
    function registerOwnerPQ(uint16 schemeId, bytes calldata pk, bytes calldata popSig) external;
    function registerVoterPQ(uint16 schemeId, bytes calldata pk, bytes calldata popSig) external;
    function registerCandidatePQ(RegisterCandidateArgs calldata a) external;
    function rotateOwnerPQ(RotateKeyArgs calldata a) external;
    function rotateVoterPQ(RotateKeyArgs calldata a) external;
    function rotateCandidatePQ(RotateCandidateArgs calldata a) external;
    function finalizeCandidateRotation(address candidate) external;
    function revokeCandidatePQ(address candidate, uint16 ownerSchemeId, bytes calldata ownerPk, bytes calldata ownerPqSig) external;
    function onboardPQNewcomer(OnboardNewcomerArgs calldata a) external returns (address vault);
}

interface IPQOwnerVault {
    function registry() external view returns (address);
    function owner() external view returns (address);
    function candidate() external view returns (address);
    function vaultNonce() external view returns (uint64);
    function vaultProposePQ(uint16 ownerSchemeId, bytes calldata ownerPk, address target, bytes calldata ownerPqSig) external payable;
    function vaultVotePQ(uint16 ownerSchemeId, bytes calldata ownerPk, address target, bytes calldata ownerPqSig) external payable;
    function vaultResignPQ(uint16 ownerSchemeId, bytes calldata ownerPk, address target, bytes calldata ownerPqSig) external;
    function vaultSweepPQ(uint16 ownerSchemeId, bytes calldata ownerPk, address sweepTo, bytes calldata ownerPqSig) external;
}
