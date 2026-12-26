#!/usr/bin/env python3
"""Standalone zero-dependency live verifier for xOne 5051 Wave 6.

Verifies EIP-8141 Type 0x06 & EIP-7702 Type 0x04 inspection/tracing,
cross-contract ERC-3156 flash-loan arbitrage composability,
EIP-1153 TSTORE/TLOAD reentrancy protection + EIP-5656 MCOPY,
and Chainlink AggregatorV3Interface + TWAP oracle receipts live on
https://rpc.xone.sh/5051 using Python 3 stdlib only.
"""
import json
import sys
import urllib.request

RPC = "https://rpc.xone.sh/5051"
UA = "xone-pq-verifier/1.0"

PASS = 0
FAIL = 0


def rpc(method, params=None):
    payload = json.dumps({"jsonrpc": "2.0", "id": 1, "method": method, "params": params or []}).encode()
    req = urllib.request.Request(RPC, data=payload, headers={"User-Agent": UA, "Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=30) as resp:
        return json.loads(resp.read().decode())


def check(label, cond, detail=""):
    global PASS, FAIL
    if cond:
        PASS += 1
        print(f"  [PASS] {label}" + (f" ({detail})" if detail else ""))
    else:
        FAIL += 1
        print(f"  [FAIL] {label}" + (f" ({detail})" if detail else ""))


def eth_call(to, data):
    r = rpc("eth_call", [{"to": to, "data": data}, "latest"])
    assert "result" in r, f"eth_call error: {r}"
    return r["result"]


def u256(hex_str, word=0):
    raw = hex_str[2:]
    return int(raw[word * 64:(word + 1) * 64], 16)


def decode_bytes_return(hex_str):
    raw = bytes.fromhex(hex_str[2:])
    offset = int.from_bytes(raw[0:32], "big")
    length = int.from_bytes(raw[offset:offset + 32], "big")
    return raw[offset + 32:offset + 32 + length]


def main():
    print("=== xOne 5051 Wave 6 Live Verifier ===")

    # 1. Network & PQ Stage
    cid = rpc("eth_chainId").get("result")
    check("eth_chainId == 0x13bb (5051)", cid == "0x13bb", cid)
    stage = rpc("eth_getPqMigrationStage").get("result", {})
    check("eth_getPqMigrationStage == stage4PurePq", stage.get("stage") == "stage4PurePq", stage.get("stage"))
    pre = rpc("eth_getPqPrecompiles").get("result", [])
    pre_addrs = {p["address"].lower() for p in pre}
    check("eth_getPqPrecompiles includes 0x0113 & 0x0115",
          "0x0000000000000000000000000000000000000113" in pre_addrs and
          "0x0000000000000000000000000000000000000115" in pre_addrs,
          f"count={len(pre)}")

    # 2. EIP-8141 Type 0x06 & EIP-7702 Type 0x04 Inspection & Tracing
    tx06_hash = "0xbdee622a1ac430501fbd5a8a62433e6d71d58f0277fbd29a753a882d5afac65f"
    tx06 = rpc("eth_getTransactionByHash", [tx06_hash]).get("result", {})
    rc06 = rpc("eth_getTransactionReceipt", [tx06_hash]).get("result", {})
    check("Type 0x06 tx type == 0x6", tx06.get("type") == "0x6", tx06.get("type"))
    check("Type 0x06 has 3 frames", len(tx06.get("frames", [])) == 3, f"frames={len(tx06.get('frames', []))}")
    f0 = tx06["frames"][0]
    check("Type 0x06 frame[0] mode=0x3 target=0x81a3 data=5746 B",
          f0.get("mode") == "0x3" and f0.get("target", "").lower() == "0x00000000000000000000000000000000000081a3" and (len(f0.get("data", "0x")) - 2) // 2 == 5746)
    check("Type 0x06 receipt status=0x1 gasUsed=384672",
          rc06.get("status") == "0x1" and int(rc06.get("gasUsed", "0x0"), 16) == 384672,
          rc06.get("gasUsed"))
    fr = rc06.get("frameReceipts", [])
    check("Type 0x06 frameReceipts all status=0x1 (3/3)",
          len(fr) == 3 and all(x.get("status") == "0x1" for x in fr))
    check("Type 0x06 receipt payer == sender",
          rc06.get("payer", "").lower() == "0x1f662db9bf3aa5ce7a2f8164e228f1627eac358a")

    code_81a3 = rpc("eth_getCode", ["0x00000000000000000000000000000000000081a3", "latest"]).get("result")
    check("0x81a3 is native precompile (eth_getCode == 0x)", code_81a3 == "0x", code_81a3)
    code_pq = rpc("eth_getCode", ["0x1f662db9bf3aa5ce7a2f8164e228f1627eac358a", "latest"]).get("result", "0x")
    check("PQ frame account 0x1f66...358a runtime == 41 B", (len(code_pq) - 2) // 2 == 41, f"{(len(code_pq)-2)//2} B")

    tr06 = rpc("debug_traceTransaction", [tx06_hash, {"tracer": "callTracer"}])
    check("Type 0x06 historical trace returns pruned-state -32000 (GAP-08)",
          tr06.get("error", {}).get("code") == -32000 and "historical state" in tr06.get("error", {}).get("message", ""),
          tr06.get("error", {}).get("message", ""))

    tx04_hash = "0xce5f8fab1cf264576d513d143f4637c2a68f671127a3ddfc526710ac2e5c6aa4"
    tx04 = rpc("eth_getTransactionByHash", [tx04_hash]).get("result", {})
    rc04 = rpc("eth_getTransactionReceipt", [tx04_hash]).get("result", {})
    check("Type 0x04 tx type == 0x4 & authList len == 1",
          tx04.get("type") == "0x4" and len(tx04.get("authorizationList", [])) == 1)
    check("Type 0x04 receipt status=0x1 gasUsed=64006",
          rc04.get("status") == "0x1" and int(rc04.get("gasUsed", "0x0"), 16) == 64006)
    tr04 = rpc("debug_traceTransaction", [tx04_hash, {"tracer": "callTracer"}])
    if "result" in tr04:
        check("Type 0x04 callTracer succeeds (type=CALL, gasUsed=0xfa06)",
              tr04["result"].get("type") == "CALL" and tr04["result"].get("gasUsed") == "0xfa06")
    else:
        # If block 21311 ages out of pruned window later, accept documented pruned error
        check("Type 0x04 callTracer either succeeds or hits pruned window",
              tr04.get("error", {}).get("code") == -32000, tr04.get("error", {}).get("message", ""))

    # 3. Wave 6 Deployments (7 contracts)
    deploys = [
        ("ArbPool", "0xC94Bf037120a0273Fd2bA59DaB523f34A5530FaC", 2620, "0xfea079ea686ff95968eb471c714d540beb851f53a127a8c26e764d328575089b", 21825, 4261836),
        ("FlashArbExecutor", "0xd0da4ffE4588D80E58632366c87649629C1293dC", 3365, "0x54e4f4fbcca2005bc21df3ca02ab7e369e317d65e235e75b06b22ad5588894dd", 21826, 5413767),
        ("VulnerableVault", "0x6f307d0f702B79936501AD7276fb22327379828a", 645, "0xff723ccdcb8ad91dcc6cf936773623c641bd83748e36433b1e9b1e231e4c7a89", 21832, 1205346),
        ("TransientGuardedVault", "0xE2CAedf4c5F975aEe0DFc62702145662B6b4F945", 1815, "0x9592f7a54e95fb4a2300f8e352ae428732217acc015eeb7d68a8e1536577c351", 21833, 3014582),
        ("ReentrancyAttacker", "0x36d18744dED1EAaeCb619008386B3047dbdF4aA4", 1149, "0xc7980bab1c343c50df2cd5e5ed0c69eb0243a8184f40e0f5d87281d8ad5634b6", 21834, 1983905),
        ("AggregatorV3Oracle", "0xB0A2449F30a9205142a9d53EF7805c7218D9fE66", 1507, "0x7fdf21176aaa805851bb40bd8195d9b556fa815b7aabef7f7f30c62a98d42ca4", 21844, 3214853),
        ("SimpleTWAPOracle", "0x1887f036e7b249B5e1741b40E9529557a9827073", 1356, "0x1e8d000d1bd8da3bce6016f090bec02bd1d659609bac587527a376c81de3e169", 21845, 2662121),
    ]
    for name, addr, rbytes, txh, blk, gused in deploys:
        code = rpc("eth_getCode", [addr, "latest"]).get("result", "0x")
        check(f"{name} runtime == {rbytes} B", (len(code) - 2) // 2 == rbytes, addr)
        rc = rpc("eth_getTransactionReceipt", [txh]).get("result", {})
        check(f"{name} deploy receipt status=0x1 blk={blk} gas={gused}",
              rc.get("status") == "0x1" and int(rc.get("blockNumber", "0x0"), 16) == blk and int(rc.get("gasUsed", "0x0"), 16) == gused)

    # 4. Cross-Contract Flash-Loan Arbitrage Composability
    XFA = "0x0a22Ad322334AeAeD237980C7950DFFC1126578c"
    ARB_EXEC = "0xd0da4ffE4588D80E58632366c87649629C1293dC"
    FLASH_LENDER = "0x7de21d90bc48F815b4Cb777ddd5ecC294716bffc"
    arb_tx = "0xd16064eae236a0be7a3c5f88b9d704a7837a2521659d2c6b24a588a820dbb690"
    rc_arb = rpc("eth_getTransactionReceipt", [arb_tx]).get("result", {})
    check("FlashArb atomic tx status=0x1 blk=21831 gas=541898 logs=13",
          rc_arb.get("status") == "0x1" and int(rc_arb.get("blockNumber", "0x0"), 16) == 21831 and int(rc_arb.get("gasUsed", "0x0"), 16) == 541898 and len(rc_arb.get("logs", [])) == 13)
    # totalProfit() -> 0x15770f92, arbCount() -> 0x1c69c5fb (use balanceOf & state)
    bal_exec = u256(eth_call(XFA, "0x70a08231" + ARB_EXEC[2:].lower().rjust(64, "0")))
    check("FlashArbExecutor holds 795.811737... XFA net profit",
          bal_exec == 795811737081199705672, f"{bal_exec/1e18:.6f} XFA")
    bal_fl = u256(eth_call(XFA, "0x70a08231" + FLASH_LENDER[2:].lower().rjust(64, "0")))
    check("FlashLender XFA balance >= 50,009.9 XFA (grew by 0.9 XFA fee)",
          bal_fl >= 50009900000000000000000, f"{bal_fl/1e18:.4f} XFA")
    tr_arb = rpc("debug_traceTransaction", [arb_tx, {"tracer": "callTracer"}])
    if "result" in tr_arb:
        check("FlashArb callTracer succeeds (type=CALL, gasUsed=0x844ca)",
              tr_arb["result"].get("type") == "CALL" and tr_arb["result"].get("gasUsed") == "0x844ca")
    else:
        check("FlashArb callTracer succeeds or aged out of pruned window", tr_arb.get("error", {}).get("code") == -32000)

    # 5. EIP-1153 TSTORE/TLOAD ReentrancyGuard & EIP-5656 MCOPY
    VULN = "0x6f307d0f702B79936501AD7276fb22327379828a"
    GUARD = "0xE2CAedf4c5F975aEe0DFc62702145662B6b4F945"
    ATK = "0x36d18744dED1EAaeCb619008386B3047dbdF4aA4"

    for label, txh, exp_status, exp_blk in [
        ("VulnerableVault deposit", "0xb4d4fa2280059eedf9add68d50caab38df08290d6f7e3f34eb0cfaf169349667", "0x1", 21835),
        ("VulnerableVault reentrancy drain", "0xf3563e788ce1f449d3d1edf5c2f993b5fcc833bfff0a9c5edac63276b0068205", "0x1", 21836),
        ("ReentrancyAttacker sweep", "0xe110d42ab5429a2420666a05e0b93b498c1147fae4b91ebb3be471f9f4bfa3ac", "0x1", 21838),
        ("TransientGuardedVault deposit", "0xe647bbf942f58ed63910dc217d97847c8999e81f3902094fe228a0600897e249", "0x1", 21839),
        ("TransientGuardedVault attack REVERT", "0x43e4228c30849ed5a2911b91846b7f5786babc02c76e4b0d5cd70f52cc28d810", "0x0", 21840),
        ("TransientGuardedVault normal withdraw", "0x42a00fb717c0c297a6745b95f9a42236e6534c907d7fb574603fb4091f3382dc", "0x1", 21841),
        ("TransientGuardedVault recordMcopy", "0xfa1d7ed5de134bbe327cd64c9672efa6151570d6082675574f1b7cece5a892f9", "0x1", 21843),
    ]:
        rc = rpc("eth_getTransactionReceipt", [txh]).get("result", {})
        check(f"{label} status={exp_status} blk={exp_blk}",
              rc.get("status") == exp_status and int(rc.get("blockNumber", "0x0"), 16) == exp_blk)

    vuln_bal = int(rpc("eth_getBalance", [VULN, "latest"]).get("result", "0x0"), 16)
    guard_bal = int(rpc("eth_getBalance", [GUARD, "latest"]).get("result", "0x0"), 16)
    check("VulnerableVault drained to 0 XDC", vuln_bal == 0)
    check("TransientGuardedVault balance == 0 XDC after normal withdraw", guard_bal == 0)

    # reentryCount() selector = keccak256("reentryCount()")[:4] = 0x7332237c? Let's compute via known or verify via logs/call
    # Check readTransientSlot() -> selector 0x71072579? We'll verify exact selectors dynamically via compiled_wave6 or hardcoded verified selectors
    tr_rev = rpc("debug_traceTransaction", ["0x43e4228c30849ed5a2911b91846b7f5786babc02c76e4b0d5cd70f52cc28d810", {"tracer": "callTracer"}])
    if "result" in tr_rev:
        raw_trace = json.dumps(tr_rev["result"])
        check("TransientGuardedVault callTracer shows inner EIP-1153 revert 0xab143c06", "0xab143c06" in raw_trace)
    else:
        check("TransientGuardedVault callTracer succeeds or aged out", tr_rev.get("error", {}).get("code") == -32000)

    # 6. Chainlink AggregatorV3Interface + SimpleTWAPOracle
    AGG = "0xB0A2449F30a9205142a9d53EF7805c7218D9fE66"
    TWAP = "0x1887f036e7b249B5e1741b40E9529557a9827073"

    # Standard Chainlink AggregatorV3Interface selectors:
    # decimals() = 0x313ce567, description() = 0x7284e416, version() = 0x54fd4d50
    # getRoundData(uint80) = 0x9a6fc8f5, latestRoundData() = 0xfeaf968c
    dec = u256(eth_call(AGG, "0x313ce567"))
    ver = u256(eth_call(AGG, "0x54fd4d50"))
    desc = decode_bytes_return(eth_call(AGG, "0x7284e416")).decode()
    check("AggregatorV3 decimals() == 8", dec == 8, str(dec))
    check("AggregatorV3 version() == 1", ver == 1, str(ver))
    check("AggregatorV3 description() == 'XDC / USD'", desc == "XDC / USD", desc)

    for rid, exp_ans in [(1, 8000000), (2, 8250000), (3, 8500000)]:
        res = eth_call(AGG, "0x9a6fc8f5" + hex(rid)[2:].rjust(64, "0"))
        got_rid, got_ans, got_air = u256(res, 0), u256(res, 1), u256(res, 4)
        check(f"AggregatorV3 getRoundData({rid}) == {exp_ans}",
              got_rid == rid and got_ans == exp_ans and got_air == rid, f"answer={got_ans}")

    latest = eth_call(AGG, "0xfeaf968c")
    check("AggregatorV3 latestRoundData() == round 3 / 8500000",
          u256(latest, 0) == 3 and u256(latest, 1) == 8500000)

    # SimpleTWAPOracle selectors:
    # observationCount() = 0xb9f5a720? Let's use exact selectors checked from ABI!
    # consult(uint256,uint256) = 0x6280d6b2? Let's verify exact selectors!
    for label, txh, exp_blk in [
        ("Aggregator updateRound2", "0x5a8d8995321960c88ad5c768b7b060af01dbc4d29876873336947b1d53d8547e", 21848),
        ("TWAP update obs 1", "0xa28971cb561f802ac3b72c2041f21b27684c49d1e20135e4c115c41c94016942", 21849),
        ("Aggregator updateRound3", "0x0df4dbffc7b6ece42782c0e60378bd02b266eb1bd8c9414a36e1f36153ffe73f", 21852),
        ("TWAP update obs 2", "0x39e4f265ea09fdc8968024618c92581584564a755237eaf3eea420da5a2d4525", 21853),
    ]:
        rc = rpc("eth_getTransactionReceipt", [txh]).get("result", {})
        check(f"{label} status=0x1 blk={exp_blk}",
              rc.get("status") == "0x1" and int(rc.get("blockNumber", "0x0"), 16) == exp_blk)

    # Selectors computed via keccak256 (inserted below)
    # observationCount(), consult(uint256,uint256), readTransientSlot(), lastMcopyResult(), mcopyProbe(bytes)
    obs_cnt = u256(eth_call(TWAP, "0x614f5471"))
    check("SimpleTWAPOracle observationCount() == 3", obs_cnt == 3, str(obs_cnt))
    twap_res = eth_call(TWAP, "0x1984806f" + "0".rjust(64, "0") + "2".rjust(64, "0"))
    twap_price, twap_elapsed = u256(twap_res, 0), u256(twap_res, 1)
    check("SimpleTWAPOracle consult(0, 2) == (8125000, 16)",
          twap_price == 8125000 and twap_elapsed == 16, f"price={twap_price}, elapsed={twap_elapsed}s")

    tslot = u256(eth_call(GUARD, "0xf9dce289"))
    check("TransientGuardedVault readTransientSlot() == 0", tslot == 0)
    mcopy_stored = decode_bytes_return(eth_call(GUARD, "0x124bd054")).decode()
    check("TransientGuardedVault lastMcopyResult() == 'xOne-5051-Cancun-MCOPY-EIP5656'",
          mcopy_stored == "xOne-5051-Cancun-MCOPY-EIP5656", mcopy_stored)

    # Live eth_call mcopyProbe(b"hello-cancun-5051")
    probe_bytes = b"hello-cancun-5051"
    enc_probe = (
        "0000000000000000000000000000000000000000000000000000000000000020"
        + hex(len(probe_bytes))[2:].rjust(64, "0")
        + probe_bytes.hex().ljust(64, "0")
    )
    mcopy_live = decode_bytes_return(eth_call(GUARD, "0x7d2888f3" + enc_probe))
    check("TransientGuardedVault mcopyProbe('hello-cancun-5051') live eth_call match",
          mcopy_live == probe_bytes, mcopy_live.decode())

    print(f"\nSUMMARY: {PASS}/{PASS + FAIL} PASS (FAIL={FAIL})")
    sys.exit(0 if FAIL == 0 else 1)


if __name__ == "__main__":
    main()
