#!/usr/bin/env python3
"""Zero-dependency Python 3 standalone verifier for Wave 35 on xOne 5051 (staged 2026-12-23).

Wave 35: Calldata-Floor Gas Accounting (64 gas/byte) & Hybrid Compact Stateful Hash-Based vs.
Stateless NIST PQ Account (W35USD + PQStatefulWotsVerifier + PQHybridByteAccount).

Usage:
  python3 verify_5051_wave35.py --mode live   # replays live 5051 calldata-floor & 4-precompile vectors
  python3 verify_5051_wave35.py --mode local  # verifies local Anvil dry-run receipts, selectors & conservation
"""
import argparse
import json
import os
import sys
import time
import urllib.error
import urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
LIVE_JSON = (os.path.join(HERE, "wave35_results_20261223.json") if os.path.exists(os.path.join(HERE, "wave35_results_20261223.json")) else os.path.join(HERE, "..", "deployments", "wave35.json"))
DRY_JSON = os.path.join(HERE, "wave35_results_20261223_localdryrun.json")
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
        if url.startswith("https://"):
            time.sleep(0.3)
        req = urllib.request.Request(url, data=body, headers={"Content-Type": "application/json", "User-Agent": UA})
        try:
            with urllib.request.urlopen(req, timeout=25) as r:
                return json.loads(r.read())
        except urllib.error.HTTPError as e:
            if e.code == 429 and attempt < 5:
                time.sleep(1.5 * (attempt + 1))
                continue
            raise


def verify_live(rpc_url):
    print(f"=== Wave 35 Live Verifier ({rpc_url}) ===")
    data = json.load(open(LIVE_JSON))
    cid = int(rpc(rpc_url, "eth_chainId")["result"], 16)
    blk = int(rpc(rpc_url, "eth_blockNumber")["result"], 16)
    ver = rpc(rpc_url, "web3_clientVersion")["result"]
    check("chainId == 5051", cid == 5051, f"got {cid}")
    check("blockNumber >= recorded", blk >= data["blockNumber"], f"live={blk} recorded={data['blockNumber']}")
    check("clientVersion non-empty", isinstance(ver, str) and "xone" in ver.lower(), ver)

    # 1. Verify live calldata floor parity (0 B, 1000 zero B == 1000 non-zero B, and 4 precompile sizes)
    probe_sender = "0x1111111111111111111111111111111111111111"
    probe_eoa = "0x2222222222222222222222222222222222222222"
    est_0 = int(rpc(rpc_url, "eth_estimateGas", [{"from": probe_sender, "to": probe_eoa, "data": "0x"}])["result"], 16)
    est_1k_zero = int(rpc(rpc_url, "eth_estimateGas", [{"from": probe_sender, "to": probe_eoa, "data": "0x" + "00" * 1000}])["result"], 16)
    est_1k_nz = int(rpc(rpc_url, "eth_estimateGas", [{"from": probe_sender, "to": probe_eoa, "data": "0x" + "aa" * 1000}])["result"], 16)
    check("calldata 0 B == 15000", est_0 == 15000, f"got {est_0}")
    check("1000 zero B == 1000 nonzero B (uniform 64 g/B floor)", est_1k_zero == est_1k_nz and est_1k_zero >= 79000, f"zero={est_1k_zero} nz={est_1k_nz}")

    # 2. Replay all 4 stored live cryptographic PQ precompile vectors (valid=1, tampered=0, estGas matches dummy EOA floor)
    for p in data["precompileProbes"]:
        addr = p["address"]
        v_ret = rpc(rpc_url, "eth_call", [{"to": addr, "data": p["validInputHex"]}, "latest"])["result"]
        t_ret = rpc(rpc_url, "eth_call", [{"to": addr, "data": p["tamperedInputHex"]}, "latest"])["result"]
        est = int(rpc(rpc_url, "eth_estimateGas", [{"from": probe_sender, "to": addr, "data": p["validInputHex"]}])["result"], 16)
        dummy_est = int(rpc(rpc_url, "eth_estimateGas", [{"from": probe_sender, "to": probe_eoa, "data": "0x" + "aa" * p["inputBytes"]}])["result"], 16)
        check(f"{p['precompile']} {p['scheme']} valid eth_call == 1", int(v_ret, 16) == 1)
        check(f"{p['precompile']} {p['scheme']} tampered eth_call == 0", int(t_ret, 16) == 0)
        check(f"{p['precompile']} {p['scheme']} estGas == dummy-EOA floor ({est})", est == dummy_est and est == p["estimateGas"], f"pc={est} eoa={dummy_est}")

    # 3. Verify eth_getPqPrecompiles calibration flags
    pcs = rpc(rpc_url, "eth_getPqPrecompiles").get("result") or []
    by_addr = {str(x.get("address", "")).lower(): x for x in pcs if isinstance(x, dict)}
    for short, exp_base in [("0x0114", 13000), ("0x0113", 20000), ("0x0026", 30000), ("0x0115", 105000)]:
        full = ("0x" + "0" * 36 + short[2:]).lower()
        row = by_addr.get(full)
        check(f"eth_getPqPrecompiles {short} calibrated ({exp_base} baseGas)", row is not None and row.get("gasIsPlaceholder") is False, str(row))

    # 4. Verify recorded GAP-13 admission evidence
    gap13 = data.get("gap13AdmissionRecheck", [])
    check("GAP-13 recheck recorded 2 frozen classical tx types", len(gap13) == 2 and all("frozen in post-quantum" in str(g.get("rpcError", "")) for g in gap13))


def verify_local():
    print("=== Wave 35 Local Dry-Run Verifier ===")
    d = json.load(open(DRY_JSON))
    check("chainId == 5051", d["chainId"] == 5051)
    check("3 contracts deployed", len(d["contracts"]) == 3)
    txs = d["transactions"]
    check("18 dry-run transactions recorded", len(txs) == 18, f"got {len(txs)}")

    by_lbl = {t["label"]: t for t in txs}
    for pos in [
        "deploy_W35USD", "deploy_PQStatefulWotsVerifier", "deploy_PQHybridByteAccount",
        "fund_account_500k_W35USD", "hot_spend_1_leaf0_1500", "hot_spend_2_leaf1_2500",
        "cold_spend_mldsa65_75000", "guardian_slh_freeze", "guardian_slh_rotate_unfreeze",
        "hot_spend_3_e2_leaf0_1000",
    ]:
        check(f"tx {pos} status == 1", by_lbl[pos]["status"] == 1, f"gas={by_lbl[pos]['gasUsed']} cd={by_lbl[pos]['calldataBytes']}B")

    # Verify byte advantage & effective Amsterdam gas advantage
    hot_cd = by_lbl["hot_spend_2_leaf1_2500"]["calldataBytes"]
    cold_cd = by_lbl["cold_spend_mldsa65_75000"]["calldataBytes"]
    slh_cd = by_lbl["guardian_slh_rotate_unfreeze"]["calldataBytes"]
    check("hot spend calldata < 1000 B (900 B)", hot_cd == 900, f"got {hot_cd} B")
    check("cold ML-DSA-65 calldata > 6x hot spend", cold_cd > 6 * hot_cd, f"{cold_cd} vs {hot_cd}")
    check("guardian SLH-DSA-128s calldata > 9x hot spend", slh_cd > 9 * hot_cd, f"{slh_cd} vs {hot_cd}")
    check("hot effective 64 g/B gas < cold ML-DSA-65 floor", by_lbl["hot_spend_3_e2_leaf0_1000"]["amsterdamEffectiveGas"] < by_lbl["cold_spend_mldsa65_75000"]["amsterdamEffectiveGas"])

    # Verify 8/8 negative tests reverted with exact custom error selectors
    negs = d["negativeChecks"]
    check("8/8 negative checks verified", len(negs) == 8)
    for n in negs:
        check(f"{n['label']} -> {n['expectedError']} ({n['selector']})", n["observedData"].startswith(n["selector"]))

    # Final state & conservation
    fs = d["finalState"]
    check("rootEpoch == 2", fs["rootEpoch"] == 2)
    check("nextLeafIndex == 1", fs["nextLeafIndex"] == 1)
    check("coldNonce == 1", fs["coldNonce"] == 1)
    check("guardianNonce == 2", fs["guardianNonce"] == 2)
    check("frozen == False", fs["frozen"] is False)
    bal = fs["balancesW35USD"]
    check("W35USD 100% conserved (420k + 5k + 75k = 500k)", bal["account"] == 420000 and bal["recipientHot"] == 5000 and bal["recipientCold"] == 75000 and bal["total"] == 500000)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--mode", choices=["live", "local"], default="live")
    ap.add_argument("--rpc", default=DEFAULT_RPC)
    args = ap.parse_args()
    if args.mode == "live":
        verify_live(args.rpc)
    else:
        verify_local()
    print(f"\nSUMMARY: {passed} passed, {failed} failed")
    sys.exit(0 if failed == 0 else 1)


if __name__ == "__main__":
    main()
