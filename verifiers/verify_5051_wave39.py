#!/usr/bin/env python3
"""Zero-dependency Python 3 standalone verifier for Wave 39 on xOne 5051 (2026-12-24).

Wave 39: Zero-Fee PQ Key Registration & Blinded-Policy Threshold-to-PQ Multisig Migration
(ZeroFeePQRegistry, BlindedPQMultisigVault, MigrationEscrowBridge).

Pure Python 3 standard library only (no third-party packages).

Usage:
  python3 verify_5051_wave39.py --mode live   # replays live 5051 node, 5-precompile & GAP-13 checks
  python3 verify_5051_wave39.py --mode local  # verifies local Anvil dry-run receipts, selectors & state
"""
import argparse
import json
import os
import sys
import time
import urllib.error
import urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
LIVE_JSON = (os.path.join(HERE, "wave39_results_20261224.json") if os.path.exists(os.path.join(HERE, "wave39_results_20261224.json")) else os.path.join(HERE, "..", "deployments", "wave39.json"))
DRY_JSON = os.path.join(HERE, "wave39_results_20261224_localdryrun.json")
EVIDENCE_JSON = os.path.join(HERE, "wave39_blocked_admission_evidence.json")
DEFAULT_RPC = "https://rpc.xone.sh/5051"
UA = "xOne-5051-Verifier/1.0"
EXPECTED_BUILD = "v0.2.21-065ece0b-24122026"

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


def verify_live(rpc_url):
    print(f"=== Wave 39 Live 5051 Verification ({rpc_url}) ===")
    live = json.load(open(LIVE_JSON))
    ev = json.load(open(EVIDENCE_JSON))

    cv = rpc(rpc_url, "web3_clientVersion").get("result", "")
    cid = int(rpc(rpc_url, "eth_chainId").get("result", "0x0"), 16)
    blk = int(rpc(rpc_url, "eth_blockNumber").get("result", "0x0"), 16)
    gp = int(rpc(rpc_url, "eth_gasPrice").get("result", "0x0"), 16)
    pqs = rpc(rpc_url, "eth_getPqPrecompiles").get("result") or []
    stage = rpc(rpc_url, "eth_getPqMigrationStage").get("result") or {}

    check("chainId == 5051", cid == 5051, f"got {cid}")
    check("clientVersion contains expected build or v0.2.21", "v0.2.21" in cv, cv)
    check("recorded clientVersion matches 065ece0b", EXPECTED_BUILD in live.get("clientVersion", ""), live.get("clientVersion", ""))
    check("blockNumber >= recorded block", blk >= live["blockNumber"], f"live={blk} >= recorded={live['blockNumber']}")
    check("gasPrice > 0", gp > 0, f"{gp} wei")
    check("eth_getPqMigrationStage == stage4PurePq", stage.get("stage") == "stage4PurePq", str(stage.get("stage")))

    p0101 = next((p for p in pqs if str(p.get("address", "")).lower().endswith("0101")), {})
    check("0x0101 PQ_VERIFY present in eth_getPqPrecompiles", bool(p0101), str(p0101.get("address")))
    check("0x0101 gasIsPlaceholder == true", p0101.get("gasIsPlaceholder") is True, str(p0101.get("gasIsPlaceholder")))

    probe_sender = "0x1111111111111111111111111111111111111111"
    probe_eoa = "0x2222222222222222222222222222222222222222"

    for p in live["precompileProbes"]:
        addr = p["address"]
        name = p["scheme"]
        pc = p["precompile"]
        v = int(rpc(rpc_url, "eth_call", [{"to": addr, "data": p["validInputHex"]}, "latest"]).get("result", "0x0"), 16)
        t = int(rpc(rpc_url, "eth_call", [{"to": addr, "data": p["tamperedInputHex"]}, "latest"]).get("result", "0x0"), 16)
        est = int(rpc(rpc_url, "eth_estimateGas", [{"from": probe_sender, "to": addr, "data": p["validInputHex"]}]).get("result", "0x0"), 16)
        eoa = int(rpc(rpc_url, "eth_estimateGas", [{"from": probe_sender, "to": probe_eoa, "data": "0x" + "aa" * p["inputBytes"]}]).get("result", "0x0"), 16)
        check(f"{pc} {name} valid == 1", v == 1, f"in={p['inputBytes']} B")
        check(f"{pc} {name} tampered == 0", t == 0)
        check(f"{pc} {name} estimateGas == dummyEoa", est == eoa and est > 0, f"est={est}")

    for w in live["wrongLayoutNegatives"]:
        check(f"{w['precompile']} wrong-layout ({w['wrongLayout']}) rejected", w["rejected"] is True, str(w["result"]))

    pc0101 = "0x" + "0" * 36 + "0101"
    for u in live["pqVerify0101Probes"]:
        name = u["scheme"]
        uv = int(rpc(rpc_url, "eth_call", [{"to": pc0101, "data": u["validInputHex"]}, "latest"]).get("result", "0x0"), 16)
        ut = int(rpc(rpc_url, "eth_call", [{"to": pc0101, "data": u["tamperedInputHex"]}, "latest"]).get("result", "0x0"), 16)
        uest = int(rpc(rpc_url, "eth_estimateGas", [{"from": probe_sender, "to": pc0101, "data": u["validInputHex"]}]).get("result", "0x0"), 16)
        check(f"0x0101 algId={u['algId']} {name} valid == 1", uv == 1, f"in={u['inputBytes']} B")
        check(f"0x0101 algId={u['algId']} {name} tampered == 0", ut == 0)
        check(f"0x0101 algId={u['algId']} {name} estimateGas > 0", uest > 0, f"est={uest}")

    # GAP-13 evidence checks
    check("GAP-13 open flag recorded", live.get("gap13Open") is True)
    probes = ev.get("probes", [])
    check("GAP-13 probed 3 classical tx types (0x00, 0x02, 0x04)", len(probes) == 3, f"count={len(probes)}")
    for g in probes:
        msg = (g.get("rpcError") or {}).get("message", "")
        check(f"GAP-13 {g['txType']} frozen in Stage 3/4", "frozen in post-quantum" in msg, msg)


def verify_local():
    print("=== Wave 39 Local Anvil Dry-Run Verification ===")
    dry = json.load(open(DRY_JSON))
    txs = dry["transactions"]
    summary = dry["summary"]

    check("mode == LOCAL_ANVIL_DRY_RUN_CHAIN_5051", dry.get("mode") == "LOCAL_ANVIL_DRY_RUN_CHAIN_5051")
    check("5 mock precompile addresses etched", len(dry.get("mockPrecompileAddresses", [])) == 5)
    check("4 contracts deployed", len(dry.get("contracts", {})) == 4)

    rt = dry.get("runtimeBytecodeBytes", {})
    for name in ("ZeroFeePQRegistry", "BlindedPQMultisigVault", "MigrationEscrowBridge", "MockPQ39"):
        check(f"runtime bytecode {name} > 0 and < 24576 B", 0 < rt.get(name, 0) < 24576, f"{rt.get(name)} B")

    bs = dry.get("blindedStorageCheckAtRest", {})
    check("vault slot0 policyRoot non-zero", bs.get("slot0PolicyRoot", "").startswith("0x") and int(bs["slot0PolicyRoot"], 16) != 0)
    check("vault slot1 nonce == 0 at rest", int(bs.get("slot1Nonce", "0x1"), 16) == 0)
    check("vault slot2 empty == 0 at rest", int(bs.get("slot2Empty", "0x1"), 16) == 0)

    check("totalTxs == 35", summary.get("totalTxs") == 35 and len(txs) == 35, f"got {len(txs)}")
    check("successfulTxs == 17", summary.get("successfulTxs") == 17)
    check("negativeReverts == 18", summary.get("negativeReverts") == 18)
    check("allSelectorsMatched == true", summary.get("allSelectorsMatched") is True)

    for t in txs:
        expected_floor = 15000 + 64 * t["calldataBytes"]
        if t["status"] == 1:
            check(f"tx {t['label']} status=1 & floor64 exact", t["live5051CalldataFloor64"] == expected_floor and t["gasUsed"] > 0,
                  f"gas={t['gasUsed']} cd={t['calldataBytes']} B")
        else:
            check(f"tx {t['label']} status=0 & selector={t['expectedError']}",
                  t["errorSelectorMatched"] is True and t["live5051CalldataFloor64"] == expected_floor,
                  f"sel={t['observedErrorSelector']}")

    fs = dry.get("finalState", {})
    check("final vault balance == 10.0 XDC", abs(fs.get("vaultBalanceXdc", 0) - 10.0) < 1e-9, f"{fs.get('vaultBalanceXdc')} XDC")
    check("final recipient net received == 5.0 XDC", abs(fs.get("recipientNetReceivedXdc", 0) - 5.0) < 1e-9, f"{fs.get('recipientNetReceivedXdc')} XDC")
    check("final recovery net received == 4.0 XDC", abs(fs.get("recoveryNetReceivedXdc", 0) - 4.0) < 1e-9, f"{fs.get('recoveryNetReceivedXdc')} XDC")
    check("final vault nonce == 4", fs.get("vaultNonceFinal") == 4, str(fs.get("vaultNonceFinal")))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--mode", choices=["live", "local"], default="live")
    ap.add_argument("--rpc", default=DEFAULT_RPC)
    args = ap.parse_args()
    if args.mode == "live":
        verify_live(args.rpc)
    else:
        verify_local()
    print(f"\nRESULT: {passed}/{passed + failed} PASS ({failed} FAIL)")
    sys.exit(0 if failed == 0 else 1)


if __name__ == "__main__":
    main()
