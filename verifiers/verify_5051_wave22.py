#!/usr/bin/env python3
"""Zero-dependency Python 3 standalone verifier for Wave 22 on https://rpc.xone.sh/5051 (verified 2026-12-20).

Wave 22: Post-Quantum 2-of-3 ML-DSA-65 Pull Oracle (0x0113) + Atomic Pull-Price DeFi Liquidation
         + SLH-DSA-SHA2-128s (0x0115) Oracle Circuit-Breaker & Publisher Rotation

Usage: python3 verify_5051_wave22.py [RPC_URL]
"""
import json
import sys
import urllib.request

RPC = sys.argv[1] if len(sys.argv) > 1 else "https://rpc.xone.sh/5051"
UA = "xone-wave22-verifier/1.0"
E18 = 10**18
E6 = 10**6

COLL = '0x671CB0fF5aA62e5C08Fde3EC73B55b0E5069C02C'
DEBT = '0x76DCfD68FF77cA5aBF73781F97819E59594e07DC'
ORACLE = '0x083b8F655C10352c5388392218A0735D1ADF6A81'
ENGINE = '0x1a6CBA6cbB35C7d008026C3B1fBE6EFAD6644F97'

DEPLOYER = '0xca69057ab974c775899f52d66682b386f2bba7a3'
BORROWER = '0x81c45aa86a15faa5ffb6f09946cd4b1b13104ac2'
LIQUIDATOR = '0x0a8b206e31c024f7ac89a75b4caad75a2c0d358a'
RELAYER = '0x93364d720116b3bb9528276143c9858e5590fede'

FEED_COLL_USD = '0x034c64cd6d533656d6d6f70aedd3c24da1d9d97331bff4f00fe9b50a7f469170'
PUB0_NEW_HASH = '0xfd27b4987ee148681bf42a3b458dd6c6ce23de0cf44585af4c2ca2a82fd6b3cc'
PUB1_HASH = '0x817a2fbf7f444449eae8f77c80fb5b5d1808b497a8025e4079025b9b33e489d5'
PUB2_HASH = '0x0af5ca0ffb9df6b1cb4fd230dcc1e73496320ac19cd651d9df9a3ebc7136287f'
GUARDIAN_HASH = '0x30c82bd61b17d375f4a3daa33f292437d3de93ae98aa972f418563deae55698c'
FINAL_PRICE = 160000000
FINAL_PUBLISH_TIME = 1797735057

CREATES = {
    'W22Collateral': ('0x671CB0fF5aA62e5C08Fde3EC73B55b0E5069C02C', 1447, '0x46f8b8fd820e9f194d51e8e8e6edb819a7ec29dcc4823bc252159feb3ab03dd2', 46469, 2444986, 2465558),
    'W22Debt': ('0x76DCfD68FF77cA5aBF73781F97819E59594e07DC', 1445, '0x994f7ca6d149291b4763b63c0068afa4770aa02d5cf3fa47673894ba2c8c70e3', 46471, 2441894, 2462441),
    'PQPullOracle': ('0x083b8F655C10352c5388392218A0735D1ADF6A81', 3801, '0xb5dd470948a0fc20bd9d78c82d80dc948be6dda5157f6a059cd52b3503f329fe', 46472, 6421254, 6473384),
    'PQLendingEngine': ('0x1a6CBA6cbB35C7d008026C3B1fBE6EFAD6644F97', 3693, '0x04e34b9dec78c2346e233c33f730ae0cc5d528079df68cc258cc3a3a4f229714', 46473, 5919843, 5967993),
}

TXS = [
    ('mint 1,000 W22C to borrower', '0x208c8aa8373c3ea0004ba4168a43ca422241deccd8b8d3bc827100b6a29c6df6', 46475, 1, 238246, 68, '0xca69057ab974c775899f52d66682b386f2bba7a3'),
    ('mint 5,000 W22D liquidity to PQLendingEngine', '0x8ba78d76c166ba68622c61e196231cee53302bd3c900b93c5e4cffb155a822d9', 46477, 1, 238210, 68, '0xca69057ab974c775899f52d66682b386f2bba7a3'),
    ('mint 2,000 W22D to liquidator', '0xfe0eae86ed9c272b9ef031a174b3655afa1208f520082c4f2322ecb81af3fc43', 46479, 1, 140278, 68, '0xca69057ab974c775899f52d66682b386f2bba7a3'),
    ('borrower approve 1,000 W22C', '0xad122f37ad7a9890f73d1772465bcefaf9e71e9d2da7dfac65d9baa0e368c72f', 46480, 1, 127869, 68, '0x81c45aa86a15faa5ffb6f09946cd4b1b13104ac2'),
    ('liquidator approve 2,000 W22D', '0xc095b2777d87136bfe38b7be40894105a008c01f1cb88185c43569a1932e0995', 46481, 1, 127821, 68, '0x0a8b206e31c024f7ac89a75b4caad75a2c0d358a'),
    ('baseline classical updatePriceClassical $2.00', '0xd0badbdda6722e49ea0941e69c51d2476c3f9b71e1c6015efcf3f591a168cb7f', 46483, 1, 241408, 100, '0xca69057ab974c775899f52d66682b386f2bba7a3'),
    ('PASS updatePricePQ $2.10 publishers (0,1)', '0xebd25c6cb47104842f10a640a3c49409f7b11cb2ff109ef0bfe54c089bbf8d09', 46485, 1, 721816, 11044, '0x0a8b206e31c024f7ac89a75b4caad75a2c0d358a'),
    ('NEG1 tampered ML-DSA-65 sig on updatePricePQ -> revert', '0x45b11773a3599e383b481dc4de57941ab45c2cb15d875dbdbbd3921551179193', 46487, 0, 721816, 11044, '0x0a8b206e31c024f7ac89a75b4caad75a2c0d358a'),
    ('NEG2 duplicate publisher index [1,1] -> revert', '0xe7d0e2ef6a8b9e018d943d1866e824b749f882fa7d7bac8eafab859a0fa8c8a1', 46488, 0, 721816, 11044, '0x0a8b206e31c024f7ac89a75b4caad75a2c0d358a'),
    ('NEG3 stale/replayed publishTime <= lastPublishTime -> revert', '0xe40be0cf19b6158cfcd7f6f70fc2b3d32a6eac03c26cae9f248a48cd9569d9f9', 46490, 0, 721816, 11044, '0x0a8b206e31c024f7ac89a75b4caad75a2c0d358a'),
    ('NEG4 cross-domain wrong-feed ML-DSA-65 sig -> revert', '0x44732d7de45e59eb6c04cf5216f126b963a07a39c5a67fa4891f7ac98cc95232', 46492, 0, 721816, 11044, '0x0a8b206e31c024f7ac89a75b4caad75a2c0d358a'),
    ('PASS depositCollateral 1,000 W22C', '0x1f5a024aeb8b24a0b8ea2d56b0d8c6fe46e026c9b01613d713a9f71d140ebfc5', 46493, 1, 245087, 36, '0x81c45aa86a15faa5ffb6f09946cd4b1b13104ac2'),
    ('PASS borrow 1,400 W22D at $2.10 (66.67% LTV)', '0x3586c2c8e9e02f8e61ad65b74ea26718b010d8312e614c5e2442a748e2334929', 46494, 1, 269297, 36, '0x81c45aa86a15faa5ffb6f09946cd4b1b13104ac2'),
    ('NEG5 borrow +200 W22D exceeding 75% max LTV -> revert', '0x5120ef1baf9b0ac27d375337376c894d2094ea6adc73e8d8d892df14f093549a', 46496, 0, 31109, 36, '0x81c45aa86a15faa5ffb6f09946cd4b1b13104ac2'),
    ('NEG6 liquidateWithPQPrice healthy position at $2.20 -> revert', '0x8b4cfef150c2f3dbaa7819dd1086f8bb53db77461b1d7d47d72eb0f496185ba0', 46497, 0, 723864, 11076, '0x0a8b206e31c024f7ac89a75b4caad75a2c0d358a'),
    ('PASS atomic liquidateWithPQPrice $1.50 repay 700 W22D publishers (1,2)', '0x632912d887006179ffc86899809c107a8d42dec2013b6ccc31ce1c7ef7a33d02', 46499, 1, 723864, 11076, '0x0a8b206e31c024f7ac89a75b4caad75a2c0d358a'),
    ('NEG7 tampered SLH-DSA-128s sig on emergencyPause -> revert', '0x94633932ea719a1d5c9080b447d623aad6568e9db0426323ac87bb7f1b0df750', 46501, 0, 533400, 8100, '0x93364d720116b3bb9528276143c9858e5590fede'),
    ('PASS SLH-DSA-128s emergencyPause (relayer)', '0x8310a35b7f9d46ecad1b0942191a33b8651bc1c58ec7d80a6a50a21a8f276963', 46503, 1, 533400, 8100, '0x93364d720116b3bb9528276143c9858e5590fede'),
    ('NEG8 valid 2-of-3 ML-DSA-65 updatePricePQ while paused -> revert', '0xfaff8eb4b13646c15cdd9108f40c677c50effd55595977c74b4dfc19714c5083', 46505, 0, 721816, 11044, '0x0a8b206e31c024f7ac89a75b4caad75a2c0d358a'),
    ('PASS SLH-DSA-128s unpauseAndRotatePublisher slot 0 -> key #4 (relayer)', '0x8779c51c380c8f689da729653098acadd42f4b5583a7afbd94e8750643598dcb', 46507, 1, 537496, 8164, '0x93364d720116b3bb9528276143c9858e5590fede'),
    ('NEG9 retired publisher key #0 after rotation -> revert', '0xaac10a781a26770d6d91f7875f744c98e5e837f8b11a84b2abf6b08ca5583d02', 46509, 0, 721816, 11044, '0x0a8b206e31c024f7ac89a75b4caad75a2c0d358a'),
    ('PASS post-rotation updatePricePQ $1.60 publishers (0_new,2)', '0x837a44d3b98a68c796076a76bc650c5153567e1b80c1d9e1b3ee14be7a0cb56c', 46510, 1, 721816, 11044, '0x93364d720116b3bb9528276143c9858e5590fede'),
]

SELS = {
    "paused()": "5c975abb",
    "guardianNonce()": "616c9a37",
    "publisherKeyHash(uint256)": "e8482f66",
    "guardianKeyHash()": "4e0f3102",
    "getPrice(bytes32)": "31d98b3f",
    "collateralOf(address)": "1aefb107",
    "debtOf(address)": "d283e75f",
    "positionHealth(address)": "107dec83",
    "balanceOf(address)": "70a08231",
    "totalSupply()": "18160ddd",
    "symbol()": "95d89b41",
    "decimals()": "313ce567"
}

TOPICS = {
    "PriceUpdated": "0xafbfffff2f50f7e5f35e639b817a801eb43f338226515df2d4a9f4cee81dece1",
    "LiquidatedWithPQPrice": "0x5f2c0d5b3f92247cf74c89133a122cd122f32306a014787d2498d1fe10953300",
    "OraclePausedByGuardian": "0x5e83c156dd688e861de503b2743e8154f95446916d6f1d241e07a7ee47aecc17",
    "PublisherRotatedAndUnpaused": "0xc1d09d7b6d753a5819539e98fb45c8c4715213f878ed6a8d3784a3fa47f2ed25"
}

passed = 0
failed = 0

def rpc(method, params=None):
    payload = json.dumps({"jsonrpc": "2.0", "id": 1, "method": method, "params": params or []}).encode()
    req = urllib.request.Request(RPC, data=payload, headers={"Content-Type": "application/json", "User-Agent": UA})
    with urllib.request.urlopen(req, timeout=60) as resp:
        j = json.loads(resp.read().decode())
    if "error" in j:
        raise RuntimeError(f"RPC {method} error: {j['error']}")
    return j["result"]

def check(name, cond, detail=""):
    global passed, failed
    if cond:
        passed += 1
        print(f"[PASS] {name}" + (f" ({detail})" if detail else ""))
    else:
        failed += 1
        print(f"[FAIL] {name}" + (f" ({detail})" if detail else ""))

def eth_call(to, data_hex):
    res = rpc("eth_call", [{"to": to, "data": "0x" + data_hex}, "latest"])
    return bytes.fromhex(res[2:])

def pad_addr(a):
    return a.lower().replace("0x", "").rjust(64, "0")

def pad_u256(n):
    return f"{n:064x}"

def pad_b32(h):
    return h.lower().replace("0x", "").rjust(64, "0")

def main():
    print(f"=== Wave 22 Standalone Verifier (RPC: {RPC}) ===")
    cv = rpc("web3_clientVersion")
    cid = rpc("eth_chainId")
    stage = rpc("eth_getPqMigrationStage")
    pcs = rpc("eth_getPqPrecompiles")

    check("web3_clientVersion non-empty", isinstance(cv, str) and len(cv) > 0, cv)
    check("eth_chainId == 0x13bb (5051)", cid.lower() == "0x13bb", cid)
    check("stage4PurePq active", stage.get("stage") == "stage4PurePq" and stage.get("stageIndex") == "0x4", str(stage.get("stage")))
    pc_map = {p["address"].lower(): p for p in pcs}
    check("precompile 0x0113 ML-DSA-65 listed", "0x0000000000000000000000000000000000000113" in pc_map)
    check("precompile 0x0115 SLH-DSA-128s listed", "0x0000000000000000000000000000000000000115" in pc_map)
    check("GAP-04 gasIsPlaceholder recorded", all(bool(p.get("gasIsPlaceholder")) for p in pcs), "all True")

    print("\n--- 1. Contract Deployments & Bytecodes ---")
    for name, (addr, rt_len, txh, blk, gas_used, est_gas) in CREATES.items():
        code_hex = rpc("eth_getCode", [addr, "latest"])
        actual_len = (len(code_hex) - 2) // 2
        rc = rpc("eth_getTransactionReceipt", [txh])
        ok = (
            rc is not None
            and int(rc["status"], 16) == 1
            and int(rc["blockNumber"], 16) == blk
            and int(rc["gasUsed"], 16) == gas_used
            and (rc.get("contractAddress") or "").lower() == addr
            and actual_len == rt_len
        )
        check(f"deploy {name} @ {addr}", ok, f"blk={blk} rt={actual_len}B gas={gas_used} est={est_gas}")

    print("\n--- 2. Transaction Receipts (Positive & 9 Negative Reverts) ---")
    for label, txh, blk, exp_st, exp_gas, exp_cd, exp_from in TXS:
        rc = rpc("eth_getTransactionReceipt", [txh])
        txo = rpc("eth_getTransactionByHash", [txh])
        st = int(rc["status"], 16)
        b = int(rc["blockNumber"], 16)
        g = int(rc["gasUsed"], 16)
        cd = (len(txo["input"]) - 2) // 2
        fr = txo["from"].lower()
        ok = (st == exp_st and b == blk and g == exp_gas and cd == exp_cd and fr == exp_from)
        check(f"tx {label}", ok, f"st={st} blk={b} gas={g} cd={cd}B")
        if "PASS atomic liquidateWithPQPrice" in label:
            t0s = [l["topics"][0].lower() for l in rc.get("logs", [])]
            check("atomic liquidation emitted PriceUpdated + LiquidatedWithPQPrice",
                  TOPICS["PriceUpdated"] in t0s and TOPICS["LiquidatedWithPQPrice"] in t0s)
        elif "PASS SLH-DSA-128s emergencyPause" in label:
            t0s = [l["topics"][0].lower() for l in rc.get("logs", [])]
            check("emergencyPause emitted OraclePausedByGuardian", TOPICS["OraclePausedByGuardian"] in t0s)
        elif "PASS SLH-DSA-128s unpauseAndRotatePublisher" in label:
            t0s = [l["topics"][0].lower() for l in rc.get("logs", [])]
            check("unpauseAndRotatePublisher emitted PublisherRotatedAndUnpaused", TOPICS["PublisherRotatedAndUnpaused"] in t0s)

    print("\n--- 3. Final On-Chain State (eth_call) ---")
    paused = int.from_bytes(eth_call(ORACLE, SELS["paused()"])[:32], "big")
    gnonce = int.from_bytes(eth_call(ORACLE, SELS["guardianNonce()"])[:32], "big")
    h0 = "0x" + eth_call(ORACLE, SELS["publisherKeyHash(uint256)"] + pad_u256(0))[:32].hex()
    h1 = "0x" + eth_call(ORACLE, SELS["publisherKeyHash(uint256)"] + pad_u256(1))[:32].hex()
    h2 = "0x" + eth_call(ORACLE, SELS["publisherKeyHash(uint256)"] + pad_u256(2))[:32].hex()
    hg = "0x" + eth_call(ORACLE, SELS["guardianKeyHash()"])[:32].hex()
    gp = eth_call(ORACLE, SELS["getPrice(bytes32)"] + pad_b32(FEED_COLL_USD))
    px = int.from_bytes(gp[:32], "big")
    pt = int.from_bytes(gp[32:64], "big")

    check("oracle.paused() == false", paused == 0)
    check("oracle.guardianNonce() == 2", gnonce == 2, str(gnonce))
    check("oracle.publisherKeyHash[0] == rotated key #4", h0 == PUB0_NEW_HASH, h0[:14] + "...")
    check("oracle.publisherKeyHash[1] == pub1", h1 == PUB1_HASH)
    check("oracle.publisherKeyHash[2] == pub2", h2 == PUB2_HASH)
    check("oracle.guardianKeyHash == SLH-DSA guardian", hg == GUARDIAN_HASH)
    check("oracle.getPrice(COLL/USD) == ($1.60, finalPublishTime)", px == FINAL_PRICE and pt == FINAL_PUBLISH_TIME, f"price={px} pt={pt}")

    b_coll = int.from_bytes(eth_call(ENGINE, SELS["collateralOf(address)"] + pad_addr(BORROWER))[:32], "big")
    b_debt = int.from_bytes(eth_call(ENGINE, SELS["debtOf(address)"] + pad_addr(BORROWER))[:32], "big")
    ph = eth_call(ENGINE, SELS["positionHealth(address)"] + pad_addr(BORROWER))
    ph_ltv = int.from_bytes(ph[96:128], "big")
    check("engine.collateralOf(borrower) == 510 W22C", b_coll == 510 * E18, str(b_coll // E18))
    check("engine.debtOf(borrower) == 700 W22D", b_debt == 700 * E6, str(b_debt // E6))
    check("engine.positionHealth(borrower) ltvBps == 8578 (at $1.60)", ph_ltv == 8578, str(ph_ltv))

    liq_c = int.from_bytes(eth_call(COLL, SELS["balanceOf(address)"] + pad_addr(LIQUIDATOR))[:32], "big")
    liq_d = int.from_bytes(eth_call(DEBT, SELS["balanceOf(address)"] + pad_addr(LIQUIDATOR))[:32], "big")
    eng_c = int.from_bytes(eth_call(COLL, SELS["balanceOf(address)"] + pad_addr(ENGINE))[:32], "big")
    eng_d = int.from_bytes(eth_call(DEBT, SELS["balanceOf(address)"] + pad_addr(ENGINE))[:32], "big")
    bor_d = int.from_bytes(eth_call(DEBT, SELS["balanceOf(address)"] + pad_addr(BORROWER))[:32], "big")

    check("liquidator W22C balance == 490 W22C (seized + 5% bonus)", liq_c == 490 * E18)
    check("liquidator W22D balance == 1,300 W22D (2,000 - 700 repaid)", liq_d == 1300 * E6)
    check("engine W22C balance == 510 W22C", eng_c == 510 * E18)
    check("engine W22D balance == 4,300 W22D (5,000 - 1,400 + 700)", eng_d == 4300 * E6)
    check("borrower W22D balance == 1,400 W22D", bor_d == 1400 * E6)

    total = passed + failed
    print(f"\n=== RESULT: {passed}/{total} PASS ({failed} FAIL) ===")
    sys.exit(0 if failed == 0 else 1)

if __name__ == "__main__":
    main()
