// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

contract ERC8801And8547Account {
    bytes32 internal immutable mlPkHash;
    bytes32 internal immutable slhPkHash;
    uint256 public nonce;
    mapping(uint256 => uint256) public schemeConfig;
    mapping(uint256 => bytes32) public dailyRoot;

    constructor(bytes32 _ml, bytes32 _slh) { mlPkHash = _ml; slhPkHash = _slh; }

    function _verify(uint256 pre, uint256 pkLen, uint256 sigLen, bytes32 kh, bytes32 d, bytes calldata pkSig) internal view {
        uint256 tot = pkLen + sigLen;
        assembly {
            if iszero(eq(pkSig.length, tot)) { revert(0, 0) }
            let ptr := mload(0x40)
            calldatacopy(ptr, pkSig.offset, tot)
            if iszero(eq(keccak256(ptr, pkLen), kh)) { revert(0, 0) }
            mstore(add(ptr, tot), d)
            mstore(0x00, 0)
            let ok := staticcall(gas(), pre, ptr, add(tot, 32), 0x00, 0x20)
            if iszero(and(ok, eq(mload(0x00), 1))) { revert(0, 0) }
        }
    }

    function registerScheme(uint256 id, uint256 packedCfg) external {
        require(id >= 3);
        schemeConfig[id] = packedCfg;
    }

    function executeWithScheme(uint256 id, address target, bytes calldata pkSig) external {
        uint256 n = nonce;
        bytes32 d = keccak256(abi.encode(block.chainid, address(this), n, id, target));
        if (id == 1) _verify(0x0113, 1952, 3309, mlPkHash, d, pkSig);
        else if (id == 2) _verify(0x0115, 32, 7856, slhPkHash, d, pkSig);
        else revert();
        unchecked { nonce = n + 1; }
        (bool ok, ) = target.call("");
        require(ok);
    }

    function anchorDailyRoot(uint256 dayEpoch, bytes32 root, uint256 count, bytes calldata pkSig) external {
        require(dailyRoot[dayEpoch] == bytes32(0) && root != bytes32(0) && count > 0);
        bytes32 d = keccak256(abi.encode(block.chainid, address(this), dayEpoch, root, count));
        _verify(0x0113, 1952, 3309, mlPkHash, d, pkSig);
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
