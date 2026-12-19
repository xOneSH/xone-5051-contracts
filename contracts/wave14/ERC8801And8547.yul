object "ERC8801And8547Account" {
  code {
    datacopy(0, dataoffset("runtime"), datasize("runtime"))
    return(0, datasize("runtime"))
  }
  object "runtime" {
    code {
      function mapSlot(k, s) -> r {
        mstore(0x00, k)
        mstore(0x20, s)
        r := keccak256(0x00, 0x40)
      }
      function verifyPQ(pre, pkLen, sigLen, kh, digest, bytesOff) {
        let len := calldataload(bytesOff)
        let tot := add(pkLen, sigLen)
        if iszero(eq(len, tot)) { revert(0, 0) }
        calldatacopy(0x100, add(bytesOff, 0x20), tot)
        if iszero(eq(keccak256(0x100, pkLen), kh)) { revert(0, 0) }
        mstore(add(0x100, tot), digest)
        mstore(0x00, 0)
        let ok := staticcall(gas(), pre, 0x100, add(tot, 0x20), 0x00, 0x20)
        if iszero(and(ok, eq(mload(0x00), 1))) { revert(0, 0) }
      }
      function retU256(v) {
        mstore(0x00, v)
        return(0x00, 0x20)
      }

      let sel := shr(224, calldataload(0))
      switch sel
      case 0xaffed0e0 { // nonce()
        retU256(sload(0))
      }
      case 0xb67f835b { // schemeConfig(uint256)
        retU256(sload(mapSlot(calldataload(0x04), 1)))
      }
      case 0xb49286dd { // dailyRoot(uint256)
        retU256(sload(mapSlot(calldataload(0x04), 2)))
      }
      case 0xae905312 { // registerScheme(uint256 id, uint256 cfg)
        let id := calldataload(0x04)
        if lt(id, 3) { revert(0, 0) }
        sstore(mapSlot(id, 1), calldataload(0x24))
      }
      case 0x0a61caf4 { // executeWithScheme(uint256 id, address target, bytes pkSig)
        let id := calldataload(0x04)
        let target := calldataload(0x24)
        let bOff := add(0x04, calldataload(0x44))
        let n := sload(0)
        mstore(0x00, chainid())
        mstore(0x20, address())
        mstore(0x40, n)
        mstore(0x60, id)
        mstore(0x80, target)
        let d := keccak256(0x00, 0xa0)
        switch id
        case 1 { verifyPQ(0x0113, 1952, 3309, 0x8953ac23875c05bfd96506572cd943b36779d3a57781529ed934bc34433330eb, d, bOff) }
        case 2 { verifyPQ(0x0115, 32, 7856, 0x902a69418787953d46fbadb9a8fb5279d47f19f5e822dbdacff009851eee8f43, d, bOff) }
        default { revert(0, 0) }
        sstore(0, add(n, 1))
        if iszero(call(gas(), target, 0, 0, 0, 0, 0)) { revert(0, 0) }
      }
      case 0x6fa542f2 { // anchorDailyRoot(uint256 dayEpoch, bytes32 root, uint256 count, bytes pkSig)
        let ep := calldataload(0x04)
        let rt := calldataload(0x24)
        let cnt := calldataload(0x44)
        let bOff := add(0x04, calldataload(0x64))
        let sl := mapSlot(ep, 2)
        if or(or(sload(sl), iszero(rt)), iszero(cnt)) { revert(0, 0) }
        mstore(0x00, chainid())
        mstore(0x20, address())
        mstore(0x40, ep)
        mstore(0x60, rt)
        mstore(0x80, cnt)
        let d := keccak256(0x00, 0xa0)
        verifyPQ(0x0113, 1952, 3309, 0x8953ac23875c05bfd96506572cd943b36779d3a57781529ed934bc34433330eb, d, bOff)
        sstore(sl, rt)
      }
      case 0x2769a777 { // verifyActionInclusion(uint256 dayEpoch, bytes32 leaf, bytes32[] proof)
        let ep := calldataload(0x04)
        let h := calldataload(0x24)
        let pOff := add(0x04, calldataload(0x44))
        let plen := calldataload(pOff)
        let rt := sload(mapSlot(ep, 2))
        if iszero(rt) { retU256(0) }
        for { let i := 0 } lt(i, plen) { i := add(i, 1) } {
          let p := calldataload(add(add(pOff, 0x20), shl(5, i)))
          switch iszero(gt(h, p))
          case 1 { mstore(0x00, h) mstore(0x20, p) }
          default { mstore(0x00, p) mstore(0x20, h) }
          h := keccak256(0x00, 0x40)
        }
        retU256(eq(h, rt))
      }
      default { revert(0, 0) }
    }
  }
}
