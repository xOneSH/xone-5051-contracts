#!/usr/bin/env python3
"""Standalone zero-dependency verifier for Wave 42 on xOne 5051.
Uses Python standard library only (urllib, json, sys, time, argparse).
"""
import argparse
import json
import os
import sys
import time
import urllib.error
import urllib.request

W42 = os.path.dirname(os.path.abspath(__file__))
LIVE_JSON = os.path.join(W42, "wave42_results_20261224.json")
LIVE_ALIAS = os.path.join(W42, "wave42.json")
EVIDENCE_JSON = os.path.join(W42, "wave42_blocked_admission_evidence.json")
LOCAL_JSON = os.path.join(W42, "wave42_results_20261224_localdryrun.json")

DEFAULT_RPC = "https://rpc.xone.sh/5051"
UA = "xOne-5051-Verifier/1.0"

passed = 0
failed = 0


def check(name, cond, detail=""):
    global passed, failed
    if cond:
        passed += 1
        print(f"  [PASS] {name}" + (f" ({detail})" if detail else ""))
    else:
        failed += 1
        print(f"  [FAIL] {name}" + (f" ({detail})" if detail else ""))


def rpc(url, method, params=None):
    body = json.dumps({"jsonrpc": "2.0", "id": 1, "method": method, "params": params or []}).encode()
    for attempt in range(6):
        time.sleep(0.25)
        req = urllib.request.Request(url, data=body, headers={"Content-Type": "application/json", "User-Agent": UA})
        try:
            with urllib.request.urlopen(req, timeout=25) as r:
                return json.loads(r.read())
        except urllib.error.HTTPError as e:
            if e.code in (429, 502, 503, 504) and attempt < 5:
                time.sleep(1.0 * (attempt + 1))
                continue
            raise
        except Exception:
            if attempt < 5:
                time.sleep(0.8 * (attempt + 1))
                continue
            raise


def as_int(v):
    if v in (None, "0x"):
        return 0
    return int(v, 16) if isinstance(v, str) else int(v)


def verify_live(rpc_url):
    print(f"=== Wave 42 Live 5051 Verification ({rpc_url}) ===")
    live = json.load(open(LIVE_JSON))
    alias = json.load(open(LIVE_ALIAS))
    ev = json.load(open(EVIDENCE_JSON))

    cv = rpc(rpc_url, "web3_clientVersion").get("result", "")
    cid = as_int(rpc(rpc_url, "eth_chainId").get("result"))
    blk = as_int(rpc(rpc_url, "eth_blockNumber").get("result"))
    gp = as_int(rpc(rpc_url, "eth_gasPrice").get("result"))
    pqs = rpc(rpc_url, "eth_getPqPrecompiles").get("result") or []
    stage = rpc(rpc_url, "eth_getPqMigrationStage").get("result") or {}

    check("recorded wave == 42", live.get("wave") == 42 and alias.get("wave") == 42)
    check("wave42.json matches wave42_results_20261224.json", live == alias)
    check("live chainId == 5051", cid == 5051, f"chainId={cid}")
    check("live clientVersion matches build", "v0.2.21-c1ba0729-24122026" in cv, cv)
    check("live blockNumber >= recorded block", blk >= live["blockNumber"], f"live={blk} >= rec={live['blockNumber']}")
    check("live gasPrice > 0", gp > 0, f"{gp} wei")
    check("live migration stage is stage4PurePq", stage.get("stage") == "stage4PurePq", stage.get("stage"))
    check("eth_getPqPrecompiles returns >= 5 entries", len(pqs) >= 5, f"count={len(pqs)}")

    # Re-verify all 4 direct PQ precompile probes live
    for p in live["precompileProbes"]:
        addr = p["address"]
        v = rpc(rpc_url, "eth_call", [{"to": addr, "data": p["validInputHex"]}, "latest"]).get("result")
        t = rpc(rpc_url, "eth_call", [{"to": addr, "data": p["tamperedInputHex"]}, "latest"]).get("result")
        est = as_int(rpc(rpc_url, "eth_estimateGas", [{"from": "0x1111111111111111111111111111111111111111", "to": addr, "data": p["validInputHex"]}]).get("result"))
        check(f"{p['precompile']} {p['scheme']} live valid == 1", as_int(v) == 1)
        check(f"{p['precompile']} {p['scheme']} live tampered == 0", as_int(t) == 0)
        check(f"{p['precompile']} {p['scheme']} estimateGas >= 64*B floor", est >= p["calldataFloor64"], f"est={est} floor={p['calldataFloor64']}")
        check(f"{p['precompile']} {p['scheme']} recorded est == dummy EOA", p["estimateGas"] == p["dummyEoaSameLengthEstimateGas"], f"est={p['estimateGas']}")

    # Re-verify wrong-layout negatives
    for w in live["wrongLayoutNegatives"]:
        check(f"{w['precompile']} wrong-layout ({w['wrongLayout']}) rejected", w["rejected"] is True)

    # Re-verify all 4 universal 0x0101 probes live
    pc101 = "0x" + "0101".rjust(40, "0")
    for u in live["pqVerify0101Probes"]:
        uv = rpc(rpc_url, "eth_call", [{"to": pc101, "data": u["validInputHex"]}, "latest"]).get("result")
        ut = rpc(rpc_url, "eth_call", [{"to": pc101, "data": u["tamperedInputHex"]}, "latest"]).get("result")
        check(f"0x0101 algId={u['algId']} {u['scheme']} live valid == 1", as_int(uv) == 1)
        check(f"0x0101 algId={u['algId']} {u['scheme']} live tampered == 0", as_int(ut) == 0)

    # Verify GAP-13 evidence
    for k in ("type_0x00_legacy", "type_0x02_eip1559", "type_0x04_eip7702"):
        err = (ev.get("probes", {}).get(k) or {}).get("error") or {}
        check(f"GAP-13 evidence {k} rejected -32000", err.get("code") == -32000, err.get("message", ""))


def verify_local():
    print("=== Wave 42 Local Anvil Dry-Run Verification ===")
    loc = json.load(open(LOCAL_JSON))
    check("local wave == 42", loc.get("wave") == 42)
    check("local chainId == 5051", loc.get("chainId") == 5051)
    check("4 contracts deployed", len(loc.get("contracts", {})) == 4)

    txs = loc.get("transactions", [])
    s = loc.get("summary", {})
    ok_txs = [t for t in txs if t["status"] == 1]
    rev_txs = [t for t in txs if t["status"] == 0]
    check("total transactions == 55", len(txs) == 55 and s.get("totalTransactions") == 55, f"count={len(txs)}")
    check("successful transactions == 34", len(ok_txs) == 34 and s.get("successfulTransactions") == 34)
    check("expected negative reverts == 21", len(rev_txs) == 21 and s.get("expectedNegativeReverts") == 21)

    for t in txs:
        if t["expectedError"] is None:
            check(f"tx[{t['index']:02d}] OK {t['label']}", t["status"] == 1, f"cd={t['calldataBytes']}B gas={t['gasUsedAnvil']}")
        else:
            check(
                f"tx[{t['index']:02d}] REV({t['expectedError']}) {t['label']}",
                t["status"] == 0 and t["actualError"] == t["expectedError"] and bool(t["errorSelector"]),
                f"sel={t['errorSelector']}",
            )

    for a in loc.get("stateAssertions", []):
        check(f"state assertion: {a['label']}", a["passed"] is True, a.get("detail", ""))

    m = loc["metrics"]["merkleAmortizationN8_MLDSA65"]
    check("Merkle marginal fill == 324 B", m["marginalFillCalldataBytes"] == 324)
    check("Merkle marginal calldata cut vs ML-DSA-65 > 15x", m["marginalCalldataReductionVsDirect65"] > 15.0, f"{m['marginalCalldataReductionVsDirect65']}x")
    check("Merkle marginal calldata cut vs SLH-DSA-128s > 25x", m["marginalCalldataReductionVsDirectSlh"] > 25.0, f"{m['marginalCalldataReductionVsDirectSlh']}x")
    check("Merkle 8-order amortized calldata cut vs ML-DSA-65 > 5x", m["amortized8OrderCalldataReductionVsDirect65"] > 5.0, f"{m['amortized8OrderCalldataReductionVsDirect65']}x")

    dual = loc["metrics"]["hybridDualGate"]
    check("Dual-PQ calldata > Single-PQ calldata", dual["dualAboveThreshold65PlusSlh"]["calldataBytes"] > dual["singleBelowThresholdMLDSA65"]["calldataBytes"])


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--rpc", default=DEFAULT_RPC)
    ap.add_argument("--live", action="store_true")
    ap.add_argument("--local", action="store_true")
    args = ap.parse_args()
    if not args.live and not args.local:
        args.live = True
    if args.live:
        verify_live(args.rpc)
    if args.local:
        verify_local()
    print(f"\nRESULT: {passed}/{passed + failed} PASS, {failed} FAIL")
    sys.exit(0 if failed == 0 else 1)


if __name__ == "__main__":
    main()
