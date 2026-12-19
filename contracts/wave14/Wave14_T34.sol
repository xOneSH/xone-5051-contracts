// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

/// @notice ERC-8801 Crypto-Agile PQ Smart Account (scheme 1: 0x0113 ML-DSA-65, scheme 2: 0x0115 SLH-DSA-128s, 3+: extensible)
contract ERC8801PQAccount {
    bytes32 internal immutable mlPkHash;
    bytes32 internal immutable slhPkHash;
    uint256 public nonce;
    // Packed extra scheme config: [0..159]=precompile, [160..191]=pkLen, [192..223]=sigLen, [224]=enabled
    mapping(uint256 => uint256) public schemeConfig;

    constructor(bytes32 _ml, bytes32 _slh) {
        mlPkHash = _ml;
        slhPkHash = _slh;
    }

    function registerScheme(uint256 id, uint256 packedCfg) external {
        require(id >= 3);
        schemeConfig[id] = packedCfg;
    }

    function executeWithScheme(uint256 id, address target, bytes calldata pkSig) external {
        uint256 pre; uint256 pkLen; uint256 sigLen; bytes32 kh;
        if (id == 1) { pre = 0x0113; pkLen = 1952; sigLen = 3309; kh = mlPkHash; }
        else if (id == 2) { pre = 0x0115; pkLen = 32; sigLen = 7856; kh = slhPkHash; }
        else { revert(); }

        uint256 n = nonce;
        uint256 totalLen = pkLen + sigLen;
        assembly {
            if iszero(eq(pkSig.length, totalLen)) { revert(0, 0) }
            let ptr := mload(0x40)
            calldatacopy(ptr, pkSig.offset, totalLen)
            if iszero(eq(keccak256(ptr, pkLen), kh)) { revert(0, 0) }
            let hptr := add(ptr, add(totalLen, 32))
            mstore(hptr, chainid())
            mstore(add(hptr, 0x20), address())
            mstore(add(hptr, 0x40), n)
            mstore(add(hptr, 0x60), id)
            mstore(add(hptr, 0x80), target)
            mstore(add(ptr, totalLen), keccak256(hptr, 0xa0))
            if iszero(and(staticcall(gas(), pre, ptr, add(totalLen, 32), 0x00, 0x20), eq(mload(0x00), 1))) { revert(0, 0) }
            sstore(nonce.slot, add(n, 1))
            if iszero(call(gas(), target, 0, 0, 0, 0, 0)) { revert(0, 0) }
        }
    }
}

/// @notice ERC-8547 Post-Quantum Action-Log Merkle Attestation Anchor (ML-DSA-65 via 0x0113)
contract ERC8547MerkleAnchor {
    bytes32 internal immutable operatorPkHash;
    mapping(uint256 => bytes32) public dailyRoot;

    constructor(bytes32 _op) { operatorPkHash = _op; }

    function anchorDailyRoot(uint256 dayEpoch, bytes32 root, uint256 count, bytes calldata pkSig) external {
        require(dailyRoot[dayEpoch] == bytes32(0) && root != bytes32(0) && count > 0);
        bytes32 kh = operatorPkHash;
        assembly {
            if iszero(eq(pkSig.length, 5261)) { revert(0, 0) }
            let ptr := mload(0x40)
            calldatacopy(ptr, pkSig.offset, 5261)
            if iszero(eq(keccak256(ptr, 1952), kh)) { revert(0, 0) }
            let hptr := add(ptr, 5293)
            mstore(hptr, chainid())
            mstore(add(hptr, 0x20), address())
            mstore(add(hptr, 0x40), dayEpoch)
            mstore(add(hptr, 0x60), root)
            mstore(add(hptr, 0x80), count)
            mstore(add(ptr, 5261), keccak256(hptr, 0xa0))
            if iszero(and(staticcall(gas(), 0x0113, ptr, 5293, 0x00, 0x20), eq(mload(0x00), 1))) { revert(0, 0) }
        }
        dailyRoot[dayEpoch] = root;
    }

    function verifyActionInclusion(uint256 dayEpoch, bytes32 leaf, bytes32[] calldata proof) external view returns (bool ok) {
        bytes32 root = dailyRoot[dayEpoch];
        assembly {
            if iszero(root) { stop() }
            let h := leaf
            for { let i := 0 } lt(i, proof.length) { i := add(i, 1) } {
                let p := calldataload(add(proof.offset, shl(5, i)))
                switch iszero(gt(h, p))
                case 1 { mstore(0x00, h) mstore(0x20, p) }
                default { mstore(0x00, p) mstore(0x20, h) }
                h := keccak256(0x00, 0x40)
            }
            ok := eq(h, root)
        }
    }
}
