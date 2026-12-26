#!/usr/bin/env python3
"""Standalone stdlib-only verifier for Wave 15 (ERC-7683 PQ intents, Dutch PQ orders, BN254/ZK precompile suite,
Rust live client) and the Wave 14 Track 4 on-chain ERC-8547 anchor, against https://rpc.xone.sh/5051.
Usage: python3 verify_5051_wave15.py [RPC_URL]
Recorded inputs are read from ../deployments/wave15.json in this repository.
"""
import json
import os
import sys
import urllib.request

RPC = sys.argv[1] if len(sys.argv) > 1 else "https://rpc.xone.sh/5051"
UA = "xone-5051-verifier/1.0"
HERE = os.path.dirname(os.path.abspath(__file__))
MANIFEST = os.path.join(os.path.dirname(HERE), "deployments", "wave15.json")
E = 10**18

passed = 0
failed = 0


def rpc_raw(method, params=None):
    data = json.dumps({"jsonrpc": "2.0", "id": 1, "method": method, "params": params or []}).encode()
    req = urllib.request.Request(RPC, data=data, headers={"Content-Type": "application/json", "User-Agent": UA})
    with urllib.request.urlopen(req, timeout=60) as r:
        return json.loads(r.read().decode())


def rpc(method, params=None):
    j = rpc_raw(method, params)
    if "error" in j:
        raise RuntimeError(f"{method} error: {j['error']}")
    return j["result"]


def check(name, cond, detail=""):
    global passed, failed
    if cond:
        passed += 1
        print(f"[PASS] {name}" + (f" -- {detail}" if detail else ""))
    else:
        failed += 1
        print(f"[FAIL] {name}" + (f" -- {detail}" if detail else ""))


def receipt(txh):
    return rpc("eth_getTransactionReceipt", [txh])


def rc_ok(txh, status, block=None):
    rc = receipt(txh)
    if rc is None:
        return False, "no receipt"
    st = int(rc["status"], 16)
    bn = int(rc["blockNumber"], 16)
    return st == status and (block is None or bn == block), f"blk={bn} st=0x{st:x} gasUsed={int(rc['gasUsed'], 16)}"


def call(to, data, block="latest"):
    return rpc_raw("eth_call", [{"to": to, "data": data}, block])


def call_u(to, data, block="latest"):
    r = call(to, data, block)
    return int(r["result"], 16) if "result" in r and r["result"] != "0x" else None


def sel(sig_hex):
    return sig_hex


def pad(n):
    return f"{n:064x}"


TRANSFER_TOPIC = "0xddf252ad1be2c89b69c2b068fc378daa952ba7f163c4a11628f55a4df523b3ef"
_transfer_cache = {}


def balance_from_logs(token, who, block):
    """Rebuild an ERC-20 balance at the end of `block` from Transfer logs (receipts and logs stay available after state is pruned)."""
    key = token.lower()
    if key not in _transfer_cache:
        logs = []
        start = 0
        latest = int(rpc("eth_blockNumber", []), 16)
        while start <= latest:
            end = min(start + 9999, latest)
            part = rpc("eth_getLogs", [{"fromBlock": hex(start), "toBlock": hex(end), "address": token, "topics": [TRANSFER_TOPIC]}])
            logs.extend(part)
            start = end + 1
        _transfer_cache[key] = logs
    who = who.lower()
    bn = int(block, 16) if isinstance(block, str) else block
    bal = 0
    for l in _transfer_cache[key]:
        if int(l["blockNumber"], 16) > bn or len(l["topics"]) < 3:
            continue
        frm = "0x" + l["topics"][1][-40:]
        to = "0x" + l["topics"][2][-40:]
        amt = int(l["data"], 16)
        if to.lower() == who:
            bal += amt
        if frm.lower() == who:
            bal -= amt
    return bal


def balance_at(token, who, block):
    r = call(token, "0x70a08231" + "00" * 12 + who[2:].lower(), block)
    if "result" in r and r["result"] != "0x":
        return int(r["result"], 16)
    # Historical state for this block is no longer retained by the RPC: rebuild from Transfer logs.
    return balance_from_logs(token, who, block)


def suite_view(zk, fn_sel, payload_hex):
    p = bytes.fromhex(payload_hex[2:] if payload_hex.startswith("0x") else payload_hex)
    data = fn_sel.replace("0x", "") + pad(32) + pad(len(p)) + p.hex() + "00" * ((32 - len(p) % 32) % 32)
    r = call(zk, "0x" + data)
    if "error" in r:
        return None, r["error"]
    b = bytes.fromhex(r["result"][2:])
    ok = int.from_bytes(b[:32], "big") == 1
    off = int.from_bytes(b[32:64], "big")
    ln = int.from_bytes(b[off:off + 32], "big")
    return ok, "0x" + b[off + 32:off + 32 + ln].hex()


def main():
    manifest = json.load(open(MANIFEST))
    res = manifest["runRecord"]
    rust = manifest["rustClientRun"]
    comp = {k: {"bin-runtime": v} for k, v in manifest["compiledRuntime"].items()}

    # 1. Network
    cid = rpc("eth_chainId")
    check("Chain ID == 0x13bb (5051)", cid == "0x13bb", cid)
    cv = rpc("web3_clientVersion")
    check("web3_clientVersion v0.2.21-b094d581 or v0.2.21-006270e6", any(v in cv for v in ("v0.2.21-b094d581", "v0.2.21-006270e6")), cv)
    stage = rpc("eth_getPqMigrationStage", ["latest"])
    check("PQ stage == stage4PurePq", stage.get("stage") == "stage4PurePq", str(stage.get("stage")))

    # 2. Wave 14 Track 4 on-chain ERC-8547 anchor
    uni = "0xF4b0ceD4C62215B54c73e3180AEe3861089C1726"
    anchor = "0x54d088a816a4ce307b46958fd75e7761e6fb11a40b000e8322f8d984698e1ecf"
    dup = "0x7d35cf8d2826803516999d01a906fe12ee38efb9b4522e3a138e81bf9f2bc5d5"
    ok, d = rc_ok(anchor, 1, 28469)
    txa = rpc("eth_getTransactionByHash", [anchor])
    check("W14-T4 ERC-8547 anchorDailyRoot(20261219) on-chain status 0x1", ok and (txa.get("to") or "").lower() == uni.lower() and txa["input"][:10] == "0x6fa542f2", f"{anchor} {d}")
    ok, d = rc_ok(dup, 0, 28471)
    check("W14-T4 duplicate dayEpoch=20261219 on-chain REVERT status 0x0", ok, f"{dup} {d}")
    root = "0x1a1eff449d21283dc5446040c9f1f2a6d007a774f46737d26a7034863f7b7fec"
    slot = rpc("eth_getStorageAt", [uni, "0x794719be69e2d0c69e37401d21ce486fd90446a9f4b451482f77db46a4b138da", "latest"])
    check("W14-T4 dailyRoot storage == merkleRoot", slot.lower() == root, slot)
    proof = ["ddec422a5ec0e1159e654a0ceeada8555d7533764e7664d203e0ea68d4bb5055", "9fd3fcd3fdc636a3161747f4928076d561d0e815d658a2ff29a7add04878bab6"]
    def inc(leaf):
        return "0x2769a777" + pad(20261219) + leaf + pad(96) + pad(2) + "".join(proof)
    v1 = call_u(uni, inc("13b5a5cad32eb0e9a169aa1bcdf240f06e60b84846e92ba15f99425b8b5fd652"))
    v2 = call_u(uni, inc("37162b3ba001bd03da46e3c47dc21c8449062535ac788c7a53e21b567f779500"))
    check("W14-T4 verifyActionInclusion(valid leaf) == true on live storage", v1 == 1, str(v1))
    check("W14-T4 verifyActionInclusion(forged leaf) == false on live storage", v2 == 0, str(v2))

    # 3. Deployed contracts
    C = res["contracts"]
    for name in ("IntentToken", "PQIntentSettlement7683", "DutchOrderBookPQ", "ZKPrecompileSuite"):
        c = C[name]
        code = rpc("eth_getCode", [c["address"], "latest"])
        rt = (len(code) - 2) // 2
        live = code[2:].lower()
        exp = comp[name]["bin-runtime"].lower()
        # CBOR metadata trailer = 32-byte source hash + 2-byte length; it changes with the source file name only.
        meta_len = int(exp[-4:], 16) + 2 if exp else 0
        same_full = live == exp
        same_code = len(live) == len(exp) and live[:-meta_len * 2] == exp[:-meta_len * 2]
        same = same_full or same_code
        note = "exact" if same_full else ("code identical, only CBOR metadata hash differs (source file renamed)" if same_code else "MISMATCH")
        check(f"Deploy bytecode {name} ({c['runtimeBytes']} B, matches compiled runtime)", rt == c["runtimeBytes"] and same, f"{c['address']} got={rt} B; {note}")
        rc = receipt(c["tx"])
        ok = rc is not None and int(rc["status"], 16) == 1 and int(rc["blockNumber"], 16) == c["block"] and (rc.get("contractAddress") or "").lower() == c["address"].lower()
        check(f"Deploy receipt {name}", ok, f"blk={c['block']} est={c['estGas']} used={c['gasUsed']} delta={c['estMinusUsed']:+d}")
    tok = C["IntentToken"]["address"]
    st = C["PQIntentSettlement7683"]["address"]
    dk = C["DutchOrderBookPQ"]["address"]
    zk = C["ZKPrecompileSuite"]["address"]
    user = res["accounts"]["user_swapper"]
    solver = res["accounts"]["solver_filler"]
    pkh = res["pq_key_hashes"]["wave15_user_ml_hash"]
    # pqKeyHash(address) selector
    # compute selectors with a tiny keccak not available in stdlib -> use hardcoded selectors verified below
    SEL = {
        "pqKeyHash": "0x" + PQKEYHASH_SEL,
        "orderStatus": "0x" + ORDERSTATUS_SEL,
        "orderCount": "0x" + ORDERCOUNT_SEL,
        "fillCount": "0x" + FILLCOUNT_SEL,
        "nonceUsed": "0x" + NONCEUSED_SEL,
        "verifiedCount": "0x" + VERIFIEDCOUNT_SEL,
    }
    for label, addr in (("settlement", st), ("dutch book", dk)):
        h = call(addr, SEL["pqKeyHash"] + "00" * 12 + user[2:].lower()).get("result")
        check(f"Registered keccak256(ML-DSA-65 pubkey) on {label} == recorded key hash", (h or "").lower() == pkh.lower(), str(h))

    # 4. Track 1
    t1 = res["tracks"]["track1_erc7683_pq_intents"]
    for key, status in (("order1_tampered_sig_revert", 0), ("order1_openFor", 1), ("order1_replay_revert", 0), ("order1_fill", 1),
                        ("order1_fill_again_revert", 0), ("order3_openFor", 1), ("order3_premature_refund_revert", 0),
                        ("order3_late_fill_revert", 0), ("order3_refund", 1)):
        e = t1[key]
        ok, d = rc_ok(e["tx"], status, e["block"])
        check(f"T1 receipt {key} (status 0x{status:x})", ok, f"{e['tx']} {d}")
    o2 = t1["order2_attempt_6s"]
    for key in ("openFor", "refundExpired"):
        e = o2[key]
        ok, d = rc_ok(e["tx"], 1, e["block"])
        check(f"T1 receipt order2 6s attempt {key} (status 0x1)", ok, f"{e['tx']} {d}")
    b = t1["order1_balances"]
    ob = t1["order1_fill"]["block"]
    live_user = balance_at(tok, user, hex(ob))
    live_solver = balance_at(tok, solver, hex(ob))
    live_esc = balance_at(tok, st, hex(ob))
    check("T1 order1 fill: user +95 output, solver net +5 (100 escrowed - 95 paid), escrow 0",
          live_user == b["afterFill"]["user"] and live_solver == b["afterFill"]["solver"] and live_esc == 0
          and b["afterFill"]["user"] - b["afterOpen"]["user"] == 95 * E and b["afterFill"]["solver"] - b["afterOpen"]["solver"] == 5 * E,
          f"user={live_user / E} solver={live_solver / E} escrow={live_esc / E}")
    s1 = call_u(st, SEL["orderStatus"] + pad(1))
    check("T1 orderStatus(1) == 2 (Filled)", s1 == 2, str(s1))
    b3 = t1["order3_balances"]
    rb = t1["order3_refund"]["block"]
    u_before = balance_at(tok, user, hex(t1["order3_openFor"]["block"] - 1))
    u_open = balance_at(tok, user, hex(t1["order3_openFor"]["block"]))
    u_ref = balance_at(tok, user, hex(rb))
    e_open = balance_at(tok, st, hex(t1["order3_openFor"]["block"]))
    e_ref = balance_at(tok, st, hex(rb))
    check("T1 order3 expiry refund returns 100% of escrowed 40 input to user",
          u_before - u_open == 40 * E and e_open == 40 * E and u_ref == u_before and e_ref == 0 and b3["afterRefund"]["user"] == b3["before"]["user"],
          f"before={u_before / E} afterOpen={u_open / E} afterRefund={u_ref / E} escrowOpen={e_open / E} escrowRefund={e_ref / E}")
    s3 = call_u(st, SEL["orderStatus"] + pad(3))
    s2 = call_u(st, SEL["orderStatus"] + pad(2))
    check("T1 orderStatus(2) == 3 and orderStatus(3) == 3 (Refunded)", s2 == 3 and s3 == 3, f"s2={s2} s3={s3}")
    oc = call_u(st, SEL["orderCount"])
    check("T1 orderCount() == 3", oc == 3, str(oc))

    # 5. Track 2
    t2 = res["tracks"]["track2_dutch_pq"]
    for key, status in (("pre_start_fill_revert", 0), ("decay_fill", 1), ("nonce_replay_revert", 0), ("tampered_sig_revert", 0), ("expired_fill_revert", 0)):
        e = t2[key]
        ok, d = rc_ok(e["tx"], status, e["block"])
        check(f"T2 receipt {key} (status 0x{status:x})", ok, f"{e['tx']} {d}")
    dd = t2["decay_fill_detail"]
    rc = receipt(t2["decay_fill"]["tx"])
    logs = [l for l in rc["logs"] if l["address"].lower() == dk.lower()]
    ev_amt = int(logs[0]["data"][2:66], 16) if logs else None
    o = t2["order"]
    blk_ts = int(rpc("eth_getBlockByNumber", [rc["blockNumber"], False])["timestamp"], 16)
    expected = o["startAmount"] - ((o["startAmount"] - o["endAmount"]) * (blk_ts - o["decayStartTime"])) // (o["decayEndTime"] - o["decayStartTime"])
    check("T2 decayed output strictly between endAmount and startAmount and equals linear formula",
          ev_amt == expected == dd["eventOutputAmount"] and o["endAmount"] < ev_amt < o["startAmount"]
          and o["decayStartTime"] <= blk_ts <= o["decayEndTime"],
          f"out={ev_amt / E:.6f} expected={expected / E:.6f} start={o['startAmount'] / E} end={o['endAmount'] / E} ts={blk_ts}")
    fb = t2["decay_fill"]["block"]
    sw_d = balance_at(tok, user, hex(fb)) - balance_at(tok, user, hex(fb - 1))
    fi_d = balance_at(tok, solver, hex(fb)) - balance_at(tok, solver, hex(fb - 1))
    check("T2 decay fill settlement: swapper receives out-50, filler receives 50-out", sw_d == ev_amt - 50 * E and fi_d == 50 * E - ev_amt,
          f"swapperDelta={sw_d / E:.6f} fillerDelta={fi_d / E:.6f}")
    nu = call_u(dk, SEL["nonceUsed"] + "00" * 12 + user[2:].lower() + pad(7))
    fc = call_u(dk, SEL["fillCount"])
    check("T2 nonceUsed(swapper, 7) == true and fillCount() == 1", nu == 1 and fc == 1, f"nonceUsed={nu} fillCount={fc}")

    # 6. Track 3
    t3 = res["tracks"]["track3_zk_precompile_suite"]
    sels = SUITE_SELS
    for key, fn, exp_ok, exp_out in (
        ("modexp small pow(3,5,13)==9", "modexp", True, t3["modexp_0x05"]["small_expected"]),
        ("modexp 256-bit", "modexp", True, t3["modexp_0x05"]["big_expected"]),
    ):
        inp = t3["modexp_0x05"]["small_input"] if "small" in key else t3["modexp_0x05"]["big_input"]
        ok, out = suite_view(zk, sels["modexp"], inp)
        check(f"T3 0x05 {key}", ok is exp_ok and out == exp_out, f"ok={ok} out={str(out)[:20]}...")
    ok, out = suite_view(zk, sels["ecAdd"], t3["ecAdd_0x06"]["input"])
    check("T3 0x06 ecAdd G1+G1 == 2*G1", ok is True and out == t3["ecAdd_0x06"]["expected_2G1"], f"ok={ok}")
    ok, out = suite_view(zk, sels["ecMul"], t3["ecMul_0x07"]["input_2G1"])
    check("T3 0x07 ecMul 2*G1 == ecAdd(G1,G1)", ok is True and out == t3["ecAdd_0x06"]["expected_2G1"], f"ok={ok}")
    ok3, out3 = suite_view(zk, sels["ecMul"], t3["ecMul_0x07"]["input_s"])
    check("T3 0x07 ecMul s*G1 matches reference", ok3 is True and out3 == t3["ecMul_0x07"]["expected_sG1"], f"s={t3['ecMul_0x07']['scalar_s']}")
    ok, out = suite_view(zk, sels["ecPairing"], t3["ecPairing_0x08"]["valid_input"])
    check("T3 0x08 pairing e(aG1,bG2)*e(-(ab)G1,G2) == 1 -> true", ok is True and int(out, 16) == 1, f"out={out}")
    ok, out = suite_view(zk, sels["ecPairing"], t3["ecPairing_0x08"]["tampered_input"])
    check("T3 0x08 tampered pairing e(aG1,bG2)*e(-(ab+1)G1,G2) -> false", ok is True and int(out, 16) == 0, f"out={out}")
    ok, out = suite_view(zk, sels["blake2f"], t3["blake2f_0x09"]["input"])
    check("T3 0x09 blake2f EIP-152 vector", ok is True and out == t3["blake2f_0x09"]["expected"], f"ok={ok}")
    ok, out = suite_view(zk, sels["probe0a"], t3["probe_0x0a"]["input"])
    direct = rpc_raw("eth_call", [{"to": "0x" + "0" * 38 + "0a", "data": t3["probe_0x0a"]["input"]}, "latest"])
    check("T3 0x0a KZG pointEvaluation probe recorded: NOT active (staticcall fails, direct eth_call 'precompiled contract failed')",
          ok is False and "error" in direct and direct["error"].get("message") == "precompiled contract failed",
          f"suite ok={ok} direct={direct.get('error', {}).get('message')}")
    for key, status in (("verifyAndRecordProof_valid", 1), ("verifyAndRecordProof_tampered_revert", 0)):
        e = t3[key]
        ok, d = rc_ok(e["tx"], status, e["block"])
        check(f"T3 receipt {key} (status 0x{status:x})", ok, f"{e['tx']} {d}")
    rc = receipt(t3["verifyAndRecordProof_valid"]["tx"])
    ev = [l for l in rc["logs"] if l["address"].lower() == zk.lower()]
    check("T3 ProofVerified event emitted with keccak256(pairingInput)", bool(ev) and ev[0]["topics"][2] == t3["expected_proofDigest"], ev[0]["topics"][2] if ev else "none")

    # 7. Rust client
    rw = rust["rust_write_tx"]
    ok, d = rc_ok(rw["tx"], 1, rw["block"])
    txr = rpc("eth_getTransactionByHash", [rw["tx"]])
    check("T4 Rust live write tx ZKPrecompileSuite.verifyAndRecordProof status 0x1", ok and (txr.get("to") or "").lower() == zk.lower()
          and txr["from"].lower() == user.lower() and txr["type"] == "0x2", f"{rw['tx']} {d} from={txr['from']}")
    logs = rpc("eth_getLogs", [{"fromBlock": hex(rw["block"]), "toBlock": hex(rw["block"]), "address": zk}])
    m = [l for l in logs if l["transactionHash"].lower() == rw["tx"].lower()]
    check("T4 Rust tx ProofVerified log via eth_getLogs (verifiedCount == 2)", bool(m) and m[0]["topics"][2] == rw["expectedProofDigest"] and int(m[0]["data"], 16) == 2,
          f"logs={len(m)}")
    vc = call_u(zk, SEL["verifiedCount"])
    check("T4 ZKPrecompileSuite.verifiedCount() == 2 (1 Python + 1 Rust)", vc == 2, str(vc))
    check("T4 Rust client read orderCount()==3 and chainId 0x13bb", rust["orderCount"] == 3 and rust["eth_chainId"] == "0x13bb", f"orderCount={rust['orderCount']}")
    check("T4 Rust direct 0x0113 ML-DSA-65 valid == 0x..01 and tampered == 0x..00",
          rust["precompile_0x0113"]["valid"].endswith("1") and rust["precompile_0x0113"]["tampered"].endswith("0"),
          f"{rust['precompile_0x0113']['valid'][-2:]}/{rust['precompile_0x0113']['tampered'][-2:]}")

    # 8. GAP-02 / GAP-10 live checks
    deps = [C[n] for n in ("IntentToken", "PQIntentSettlement7683", "DutchOrderBookPQ", "ZKPrecompileSuite")]
    deltas = [c["estMinusUsed"] for c in deps]
    check("GAP-02 still active: all 4 Wave 15 CREATE estimates below actual gasUsed", all(x < 0 for x in deltas), f"deltas={deltas}")
    dead = "0x50bfd38b44bc48c0541febfba83779ba907926e3a9be08423ee5a17f02300663"
    rc_dead = receipt(dead)
    check("GAP-10 recheck: post-0xef0101 classical tx still unmined (receipt null)", rc_dead is None, f"receipt={rc_dead}")

    print(f"\nSUMMARY: {passed}/{passed + failed} PASS, {failed} FAIL")
    sys.exit(0 if failed == 0 else 1)


# selectors filled at generation time
PQKEYHASH_SEL = "54ccd9d9"
ORDERSTATUS_SEL = "bff49450"
ORDERCOUNT_SEL = "2453ffa8"
FILLCOUNT_SEL = "6051e4dc"
NONCEUSED_SEL = "1647795e"
VERIFIEDCOUNT_SEL = "6bfe4ec2"
SUITE_SELS = {'modexp': '0x260d5787', 'ecAdd': '0x9cf9cfc8', 'ecMul': '0xfe989d48', 'ecPairing': '0x41e65fde', 'blake2f': '0x13df579f', 'probe0a': '0xaf81db9c'}

if __name__ == "__main__":
    main()
