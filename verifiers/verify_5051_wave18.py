#!/usr/bin/env python3
"""Zero-dependency Python 3 standalone verifier for Wave 18 (top x402 HTTP 402 payment use cases) on
https://rpc.xone.sh/5051 (verified 2026-12-20).

Patterns:
  1) Pay-per-request API: X402USD (ERC-20 + EIP-3009) settled by X402Facilitator
  2) Post-quantum x402 authorization: X402PQFacilitator with 0x0113 ML-DSA-65 and 0x0115 SLH-DSA-SHA2-128s
  3) Prepaid metered credit tab: X402MeteredTab
  4) Atomic 70/25/5 revenue split: X402RevenueSplit
  5) Permanent unlock and time-boxed access pass: X402PaywallPass
  6) SLA-backed conditional escrow with refund: X402Escrow
  7) Real HTTP 402 -> X-PAYMENT -> 200 roundtrips (EIP-3009 and ML-DSA-65), checked via the settlement receipts

Usage: python3 verify_5051_wave18.py [RPC_URL]
"""
import json
import sys
import urllib.request

RPC = sys.argv[1] if len(sys.argv) > 1 else "https://rpc.xone.sh/5051"
UA = "xone-5051-wave18-verifier/1.0"

PAYER = "0xca69057ab974c775899f52d66682b386f2bba7a3"      # client / payer / buyer
RELAYER = "0x0a8b206e31c024f7ac89a75b4caad75a2c0d358a"     # facilitator relayer, escrow provider
CREATOR = "0x81c45aa86a15faa5ffb6f09946cd4b1b13104ac2"     # data/model creator, unlock buyer
FACILITATOR_FEE = "0xe63c1528ff6acf9ff08c9aa79c99c33f24883bd1"
PROVIDER = "0x93364d720116b3bb9528276143c9858e5590fede"    # API provider / merchant

USD = "0x09e89582261401742102ACc4CF1fc6d97974e39f"
FAC = "0x0d4a928eE02BeF2C31F769d936562fbEb648f1FB"
PQF = "0x8181D860bd530FeAf055f7b527D00E3801bd4193"
TAB = "0x332154955acCfB94dB376731Ba4C9233C1fe36E8"
SPLIT = "0x85500e275E537806783ba4450f15760883802Bce"
PASS = "0x85b90313FEa151854D0a56DDB6952654F6398d91"
ESC = "0xe13220Cf9Cee1867243bC5F4e67Ee690bED7dA53"

ML_KEY_HASH = "749188229eed05314e68a2bcbdcf1e0257b2731c8d94834394e1d5b0e6e683a3"
SLH_KEY_HASH = "60b69a09620b4492e222b056ded6404d0b529b8caa0810399edba71fa4bf2eef"
P1_NONCE = "a78745ba515591877c5ef9acaee55395dee10278c2ddebe8a03b5bdc54de12b4"
RESOURCE = "9b01d388c0bb3d186fec9e42228cfa12b4b3b87d2d3001cf748424827a95f6e7"
JOB_A = "9aace3f0d5a423b1c48a9a153daba23f8ea548525514ab295873a1b44d0e9ee9"
JOB_B = "698628a154341f31ed2fa3c3a26375a96f451fe629436577f1573fb175c8a5de"
DELIVERY_A = "38212b4d0a67f7834ffe781e1df2369accc5b28fbdcd4260e605519196835a91"

TOPIC_SETTLED = "0xa527b2891a99d5dbb2a1df907381d305a243d0308261f9e38fefe1c9e3f24e04"
TOPIC_PQ_SETTLED = "0xdf3abe47f2ccfd4a8e0c43c28b1ebd04ee789e2443b5969959e543884e277b36"
TOPIC_SPLIT = "0x59949d008bde70992e8de3e5661abd2a5262f197355546c80e7285234fc92993"

CONTRACTS = {
    "X402USD": (USD, 2565, "0x2f36896e49016ba757a066e4373e689cd3d6bb08566c9fe34fd29a0cfc0b4051", 34142, 4403498),
    "X402Facilitator": (FAC, 530, "0xe4ed8071f3b252a7212fa86298f1bcd7e74642a0543d620579dcc422ea8542b4", 34143, 1029132),
    "X402PQFacilitator": (PQF, 2084, "0xdd10043aa4b7d7a3fecbc3da6e5540887da475e81e75adb88a496220762d6b63", 34144, 3434177),
    "X402MeteredTab": (TAB, 2127, "0x7ee380000ee3625909cbaf53f14525eb998ffe648d344c88e7b9f47ab4975d04", 34145, 3501172),
    "X402RevenueSplit": (SPLIT, 1435, "0xa229fa9125d172726fa3257195c806bc81ab10b52efdc89eff98108f0f031a5e", 34146, 2429695),
    "X402PaywallPass": (PASS, 1523, "0x1aba4d7405d5f2cc99dad37ac569547280283b2f392d8656232aac2aaae8f401", 34147, 2564059),
    "X402Escrow": (ESC, 1723, "0x448e70c1a49f13b967056c8ad9b3e12009afbccfb897813bbff6aa4385d007fd", 34148, 2873362),
}

TXS = [
    ("p1 tampered EIP-3009 signature reverts", "0xbdc770cdb4bec8a6bc6f75411f11cd24f4b231a6c7d98aad09644e1ed5200867", 34172, 0),
    ("p1 valid EIP-3009 pay-per-request settles", "0x720d783b2b423e43ea3c2b01d7ad283154936fa95e99cf9e3670505b0a0acb2e", 34173, 1),
    ("p1 replayed nonce reverts", "0x0a12cbc3132bcc8a0332bb5fdaf56e47239eb56f7c23d746a65f83998d89be58", 34174, 0),
    ("p1 expired validBefore reverts", "0xc79a13898c0e056588b1ae7a70d6287a5bb9d585c221a9e46cc1c139b34fcd66", 34175, 0),
    ("p2 tampered ML-DSA-65 payment reverts", "0xe7967689e191f6edb14c108260183c45aecb17d7d3a587aa86de5479cf68a09d", 34185, 0),
    ("p2 valid ML-DSA-65 (0x0113) payment settles", "0xa8c8610c21f0a9b4680e948aa6556e3ebcbafe9aa0d86b78179af9b9b1de9245", 34186, 1),
    ("p2 replayed ML-DSA-65 payment reverts", "0xbc2b5d2e4536447e53c66ffc6115ae873e6e59641924a8333a2da9b8996cf7e3", 34187, 0),
    ("p2 valid SLH-DSA-SHA2-128s (0x0115) payment settles", "0x16f8a9a293cb466bcabefe6d91cd99e9bd205cd523a7f599c2401e11bd44e0a6", 34189, 1),
    ("p3 deposit 1.00 into metered tab", "0x9211466cc90050d9623e73267719f4c63d29d4607937087f9b423383841f5cbf", 34200, 1),
    ("p3 metered debit #1 (120 calls)", "0x01edf03f8701d282c79a0d032ab2027ebec21ce580394f425bd25cff17619f0f", 34201, 1),
    ("p3 metered debit #2 (80 calls)", "0xc0655ea1fcc8bf3fc32439bbb9d0c024075496792e2a67009f5c8e94e0f41b0c", 34202, 1),
    ("p3 over-limit debit reverts", "0xccd1c22cb78317ef17a5e862075523b8b7029fb097460f94cdcec5b06957486b", 34203, 0),
    ("p3 refund unused tab balance", "0x82667daabbd3b2e206288a5a4bfa53caef85027b463635304ff9ff53468c0ad3", 34204, 1),
    ("p4 atomic 70/25/5 revenue split", "0x29df58cd6f30dc6850e44a9d71d9dcb3b511c69b9487430804875eadce897245", 34206, 1),
    ("p5 buy 120-second access pass", "0xdc5e394b5d997aebf3e51756f8ec7d7a9c0e204750f5135c48fb22c491a0abca", 34210, 1),
    ("p5 permanent resource unlock", "0xab42325b9ce02f7e29d7a8d138ca600eb54fffb5aee8f23e1de802bc2b8faece", 34314, 1),
    ("p6a lock payment for job A", "0x146fc18ceddb37c9f9891a27b694dc767f3bed0644f7c1d4ebd671747900f129", 34274, 1),
    ("p6a provider fulfills job A", "0x1b3d05239a78a1aac94975e716539da318f864a7fefd7e969960e990fa88c08c", 34275, 1),
    ("p6b lock payment for job B", "0xb60e0fcad5fbe0df07103c275e0d919edcc1fd67fc845e1d6afc67cad3aba026", 34276, 1),
    ("p6b refund before deadline reverts", "0x62fda29c6d31cc84a4683126d272b47aad57b084965bf13b2258ca63683864d9", 34277, 0),
    ("p6b buyer refund after missed SLA", "0x1163cf0726ffc9cd74f725f05dd7f8611bcf39be457de5b5adfe51aa1c47bba0", 34308, 1),
    ("http EIP-3009 402 -> settlement -> 200", "0x622bab404ebdf544bf3cf1c2caae0b37e35f604fe2d061145383f3ba754ddcce", 34327, 1),
    ("http ML-DSA-65 402 -> settlement -> 200", "0x90f5e08160b3dd7395599f61562ce558d12973a6a341f615ba1984be102fc8c6", 34329, 1),
]

passed = 0
failed = 0


def rpc(method, params=None):
    payload = json.dumps({"jsonrpc": "2.0", "id": 1, "method": method, "params": params or []}).encode()
    req = urllib.request.Request(RPC, data=payload, headers={"Content-Type": "application/json", "User-Agent": UA})
    with urllib.request.urlopen(req, timeout=30) as r:
        j = json.loads(r.read().decode())
    if "error" in j:
        raise RuntimeError(f"{method} error: {j['error']}")
    return j["result"]


def check(label, cond, detail=""):
    global passed, failed
    if cond:
        passed += 1
        print(f"  [PASS] {label}" + (f" ({detail})" if detail else ""))
    else:
        failed += 1
        print(f"  [FAIL] {label}" + (f" ({detail})" if detail else ""))


def eth_call(to, data_hex):
    return rpc("eth_call", [{"to": to, "data": data_hex}, "latest"])


def pad32(h):
    return h.lower().replace("0x", "").rjust(64, "0")


def word(h, i):
    h = h[2:] if h.startswith("0x") else h
    return int(h[64 * i:64 * i + 64], 16)


def addr_of(topic):
    return "0x" + topic[-40:].lower()


def receipt(txh):
    return rpc("eth_getTransactionReceipt", [txh])


def logs_from(rc, addr, topic0):
    return [l for l in rc["logs"] if l["address"].lower() == addr and l["topics"][0].lower() == topic0]


def main():
    print(f"Verifying Wave 18 (x402 HTTP 402 payment use cases) live against {RPC}...")
    cid = int(rpc("eth_chainId"), 16)
    check("eth_chainId == 5051", cid == 5051, hex(cid))
    stage = rpc("eth_getPqMigrationStage")
    check("eth_getPqMigrationStage == stage4PurePq", stage.get("stage") == "stage4PurePq", str(stage.get("stage")))
    p_addrs = {p["address"].lower() for p in rpc("eth_getPqPrecompiles")}
    check("PQ precompiles 0x0113 & 0x0115 advertised",
          "0x0000000000000000000000000000000000000113" in p_addrs and
          "0x0000000000000000000000000000000000000115" in p_addrs)

    print("Deployed contracts")
    for name, (addr, rt, txh, blk, gas) in CONTRACTS.items():
        code = rpc("eth_getCode", [addr, "latest"])
        check(f"{name} runtime bytecode == {rt} B", (len(code) - 2) // 2 == rt, addr)
        rc = receipt(txh)
        check(f"{name} deploy receipt status=1 blk={blk} gasUsed={gas}",
              rc is not None and int(rc["status"], 16) == 1 and int(rc["blockNumber"], 16) == blk
              and int(rc["gasUsed"], 16) == gas and (rc.get("contractAddress") or "").lower() == addr)

    print("Workflow transactions")
    rcs = {}
    for label, txh, blk, exp in TXS:
        rc = receipt(txh)
        rcs[txh] = rc
        ok = rc is not None and int(rc["status"], 16) == exp and int(rc["blockNumber"], 16) == blk
        check(f"tx {label}", ok, f"blk={blk} status={exp}")

    print("Pattern 1: EIP-3009 pay-per-request")
    rc = rcs["0x720d783b2b423e43ea3c2b01d7ad283154936fa95e99cf9e3670505b0a0acb2e"]
    ev = logs_from(rc, FAC, TOPIC_SETTLED)
    check("p1 X402PaymentSettled emitted by X402Facilitator", len(ev) == 1)
    if ev:
        e = ev[0]
        check("p1 settled payer == client and payTo == API provider", addr_of(e["topics"][2]) == PAYER and addr_of(e["topics"][3]) == PROVIDER)
        check("p1 settled amount == 0.01 X402USD (10000)", word(e["data"], 0) == 10000, str(word(e["data"], 0)))
    used = int(eth_call(USD, "0xe94a0102" + pad32(PAYER) + P1_NONCE), 16)
    check("p1 authorizationState[payer][nonce] == true (replay protection)", used == 1, str(used))
    for label, txh in [("tampered", TXS[0][1]), ("replay", TXS[2][1]), ("expired", TXS[3][1])]:
        check(f"p1 {label} attempt emitted no settlement event", len(logs_from(rcs[txh], FAC, TOPIC_SETTLED)) == 0)

    print("Pattern 2: post-quantum x402 authorization")
    for label, txh, kh, scheme, pg in [("ML-DSA-65", TXS[5][1], ML_KEY_HASH, 0, 16355),
                                      ("SLH-DSA-SHA2-128s", TXS[7][1], SLH_KEY_HASH, 1, 60355)]:
        ev = logs_from(rcs[txh], PQF, TOPIC_PQ_SETTLED)
        check(f"p2 {label} PQX402PaymentSettled emitted", len(ev) == 1)
        if ev:
            e = ev[0]
            check(f"p2 {label} payer key hash matches", e["topics"][2][2:].lower() == kh)
            check(f"p2 {label} scheme == {scheme}, amount == 0.02 X402USD", word(e["data"], 0) == scheme and word(e["data"], 1) == 20000)
            check(f"p2 {label} measured precompile gas == {pg} (placeholder pricing, GAP-04)", word(e["data"], 3) == pg, str(word(e["data"], 3)))
    for kh, label in [(ML_KEY_HASH, "ML-DSA-65"), (SLH_KEY_HASH, "SLH-DSA-SHA2-128s")]:
        n = int(eth_call(PQF, "0xe0d9b780" + kh), 16)
        b = int(eth_call(PQF, "0xf1320d20" + kh), 16)
        exp_n, exp_b = (2, 970000) if kh == ML_KEY_HASH else (1, 980000)
        check(f"p2 {label} nonceOfKey == {exp_n}", n == exp_n, str(n))
        check(f"p2 {label} balanceOfKey == {exp_b}", b == exp_b, str(b))

    print("Pattern 3: prepaid metered tab")
    c = int(eth_call(TAB, "0xd5d44d80" + pad32(PAYER)), 16)
    n = int(eth_call(TAB, "0xed2a2d64" + pad32(PAYER)), 16)
    s = int(eth_call(TAB, "0xe54e4699" + pad32(PROVIDER)), 16)
    check("p3 credit[payer] == 0 after refund", c == 0, str(c))
    check("p3 nonceOf[payer] == 2 (two settled debits, over-limit debit not counted)", n == 2, str(n))
    check("p3 settledTotal[provider] == 0.20 X402USD", s == 200000, str(s))
    check("p3 tab contract holds 0 X402USD", int(eth_call(USD, "0x70a08231" + pad32(TAB)), 16) == 0)

    print("Pattern 4: atomic revenue split")
    ev = logs_from(rcs[TXS[13][1]], SPLIT, TOPIC_SPLIT)
    check("p4 X402SplitSettled emitted", len(ev) == 1)
    if ev:
        d = ev[0]["data"]
        check("p4 split amounts == 1.00 -> 0.70 / 0.25 / 0.05",
              [word(d, i) for i in range(4)] == [1000000, 700000, 250000, 50000], str([word(d, i) for i in range(4)]))
    roles = [("provider", "0x085d4883", PROVIDER), ("creator", "0x02d05d3f", CREATOR), ("facilitator", "0x7797cee4", FACILITATOR_FEE)]
    for label, s4, exp in roles:
        a = "0x" + eth_call(SPLIT, s4)[-40:].lower()
        check(f"p4 {label}() == configured recipient", a == exp, a)
    check("p4 splitter holds 0 X402USD after split", int(eth_call(USD, "0x70a08231" + pad32(SPLIT)), 16) == 0)

    print("Pattern 5: paywall unlock and access pass")
    un = int(eth_call(PASS, "0x79872e08" + pad32(CREATOR) + RESOURCE), 16)
    check("p5 unlocked[buyer][resource] == true", un == 1, str(un))
    ha = int(eth_call(PASS, "0x7d294e62" + pad32(CREATOR) + RESOURCE), 16)
    check("p5 hasAccess(unlock buyer, resource) == true", ha == 1, str(ha))
    pe = int(eth_call(PASS, "0x26484705" + pad32(PROVIDER)), 16)
    check("p5 passExpiry[pass buyer] recorded", pe > 0, str(pe))
    latest_ts = int(rpc("eth_getBlockByNumber", ["latest", False])["timestamp"], 16)
    hp = int(eth_call(PASS, "0x7d294e62" + pad32(PROVIDER) + RESOURCE), 16)
    check("p5 expired pass grants no access (passExpiry < latest block time, hasAccess == false)",
          pe < latest_ts and hp == 0, f"expiry={pe} latest={latest_ts} hasAccess={hp}")

    print("Pattern 6: SLA escrow")
    ja = eth_call(ESC, "0x38ed7cfc" + JOB_A)
    jb = eth_call(ESC, "0x38ed7cfc" + JOB_B)
    check("p6 job A status == 2 (fulfilled)", word(ja, 4) == 2, str(word(ja, 4)))
    check("p6 job A delivery hash recorded", ja[2:][64 * 5:64 * 6].lower() == DELIVERY_A)
    check("p6 job B status == 3 (refunded)", word(jb, 4) == 3, str(word(jb, 4)))
    check("p6 escrow holds 0 X402USD", int(eth_call(USD, "0x70a08231" + pad32(ESC)), 16) == 0)

    print("HTTP 402 roundtrip settlements")
    for label, txh, to, topic in [("EIP-3009", TXS[21][1], FAC, TOPIC_SETTLED), ("ML-DSA-65", TXS[22][1], PQF, TOPIC_PQ_SETTLED)]:
        rc = rcs[txh]
        ev = logs_from(rc, to, topic)
        amt = word(ev[0]["data"], 0) if (ev and to == FAC) else (word(ev[0]["data"], 1) if ev else None)
        check(f"http {label} settlement receipt status=1, to facilitator, 0.01 X402USD to provider",
              int(rc["status"], 16) == 1 and (rc.get("to") or "").lower() == to and len(ev) == 1 and amt == 10000
              and addr_of(ev[0]["topics"][3]) == PROVIDER, f"amount={amt}")

    print(f"\nSUMMARY: {passed}/{passed + failed} PASS ({failed} FAIL)")
    sys.exit(0 if failed == 0 else 1)


if __name__ == "__main__":
    main()
