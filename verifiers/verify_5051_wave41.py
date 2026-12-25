#!/usr/bin/env python3
"""Zero-dependency Python 3 standalone verifier for Wave 41 on xOne 5051 (2026-12-24).

Wave 41: Post-Quantum Wallet Exit Rules, Forced Undelegation & Stablecoin Alt-Gas Sponsorship
(W41USD, PQForcedExitRegistry, PQExitGateAccount, PQAltGasPaymaster, PQDelegateModule).

Pure Python 3 standard library only (no third-party packages).

Usage:
  python3 verify_5051_wave41.py            # default: replays live 5051 node, precompile & GAP-13 checks
  python3 verify_5051_wave41.py --live
  python3 verify_5051_wave41.py --local    # verifies local Anvil chain-5051 dry-run receipts, selectors & state
"""
import argparse
import json
import os
import sys
import time
import urllib.error
import urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
LIVE_JSON = os.path.join(HERE, "wave41_results_20261224.json")
LIVE_JSON_ALIAS = os.path.join(HERE, "wave41.json")
DRY_JSON = os.path.join(HERE, "wave41_results_20261224_localdryrun.json")
EVIDENCE_JSON = os.path.join(HERE, "wave41_blocked_admission_evidence.json")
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


def as_int(v):
    if v in (None, "0x"):
        return 0
    return int(v, 16) if isinstance(v, str) else int(v)


def verify_live(rpc_url):
    print(f"=== Wave 41 Live 5051 Verification ({rpc_url}) ===")
    live = json.load(open(LIVE_JSON))
    alias = json.load(open(LIVE_JSON_ALIAS))
    ev = json.load(open(EVIDENCE_JSON))

    cv = rpc(rpc_url, "web3_clientVersion").get("result", "")
    cid = int(rpc(rpc_url, "eth_chainId").get("result", "0x0"), 16)
    blk = int(rpc(rpc_url, "eth_blockNumber").get("result", "0x0"), 16)
    gp = int(rpc(rpc_url, "eth_gasPrice").get("result", "0x0"), 16)
    pqs = rpc(rpc_url, "eth_getPqPrecompiles").get("result") or []
    stage = rpc(rpc_url, "eth_getPqMigrationStage").get("result") or {}

    check("recorded wave == 41", live.get("wave") == 41 and alias.get("wave") == 41)
    check("wave41.json identical to wave41_results_20261224.json", alias == live)
    check("chainId == 5051", cid == 5051, f"got {cid}")
    check("clientVersion contains v0.2.21", "v0.2.21" in cv, cv)
    check("recorded clientVersion matches 065ece0b", EXPECTED_BUILD in live.get("clientVersion", ""), live.get("clientVersion", ""))
    check("blockNumber >= recorded block", blk >= live["blockNumber"], f"live={blk} >= recorded={live['blockNumber']}")
    check("gasPrice > 0", gp > 0, f"{gp} wei")
    check("eth_getPqMigrationStage == stage4PurePq", stage.get("stage") == "stage4PurePq", str(stage.get("stage")))

    p0101 = next((p for p in pqs if str(p.get("address", "")).lower().endswith("0101")), {})
    check("0x0101 PQ_VERIFY present in eth_getPqPrecompiles", bool(p0101), str(p0101.get("address")))
    check("0x0101 gasIsPlaceholder == true", p0101.get("gasIsPlaceholder") is True, str(p0101.get("gasIsPlaceholder")))

    probe_sender = "0x1111111111111111111111111111111111111111"
    probe_eoa = "0x2222222222222222222222222222222222222222"

    check("4 direct PQ precompile probes recorded", len(live["precompileProbes"]) == 4)
    for p in live["precompileProbes"]:
        addr, name, pc = p["address"], p["scheme"], p["precompile"]
        v = as_int(rpc(rpc_url, "eth_call", [{"to": addr, "data": p["validInputHex"]}, "latest"]).get("result"))
        t = as_int(rpc(rpc_url, "eth_call", [{"to": addr, "data": p["tamperedInputHex"]}, "latest"]).get("result"))
        est = as_int(rpc(rpc_url, "eth_estimateGas", [{"from": probe_sender, "to": addr, "data": p["validInputHex"]}]).get("result"))
        eoa = as_int(rpc(rpc_url, "eth_estimateGas", [{"from": probe_sender, "to": probe_eoa, "data": "0x" + "aa" * p["inputBytes"]}]).get("result"))
        check(f"{pc} {name} valid == 1", v == 1, f"in={p['inputBytes']} B")
        check(f"{pc} {name} tampered == 0", t == 0)
        check(f"{pc} {name} estimateGas == dummyEoa (64 gas/byte calldata floor)", est == eoa and est > 0, f"est={est}")

    check("4 wrong-layout negatives recorded", len(live["wrongLayoutNegatives"]) == 4)
    for w in live["wrongLayoutNegatives"]:
        check(f"{w['precompile']} wrong-layout ({w['wrongLayout']}) rejected", w["rejected"] is True, str(w["result"]))

    pc0101 = "0x" + "0" * 36 + "0101"
    check("4 universal 0x0101 probes recorded", len(live["pqVerify0101Probes"]) == 4)
    for u in live["pqVerify0101Probes"]:
        name = u["scheme"]
        uv = as_int(rpc(rpc_url, "eth_call", [{"to": pc0101, "data": u["validInputHex"]}, "latest"]).get("result"))
        ut = as_int(rpc(rpc_url, "eth_call", [{"to": pc0101, "data": u["tamperedInputHex"]}, "latest"]).get("result"))
        uest = as_int(rpc(rpc_url, "eth_estimateGas", [{"from": probe_sender, "to": pc0101, "data": u["validInputHex"]}]).get("result"))
        check(f"0x0101 algId={u['algId']} {name} valid == 1", uv == 1, f"in={u['inputBytes']} B")
        check(f"0x0101 algId={u['algId']} {name} tampered == 0", ut == 0)
        check(f"0x0101 algId={u['algId']} {name} estimateGas > 0", uest > 0, f"est={uest}")

    e = live["ecrecover01Probe"]
    addr01 = e["address"]
    rv = rpc(rpc_url, "eth_call", [{"to": addr01, "data": e["validInputHex"]}, "latest"]).get("result") or "0x"
    rt = rpc(rpc_url, "eth_call", [{"to": addr01, "data": e["tamperedInputHex"]}, "latest"]).get("result") or "0x"
    signer = e["signer"].lower()
    check("0x01 ecrecover valid recovers signer", rv[-40:].lower() == signer[2:] and len(rv) == 66, "0x" + rv[-40:])
    check("0x01 ecrecover tampered does not recover signer", rt[-40:].lower() != signer[2:], "0x" + rt[-40:])

    check("GAP-13 open flag recorded", live.get("gap13Open") is True)
    probes = ev.get("probes", [])
    check("GAP-13 probed 3 classical tx types (0x00, 0x02, 0x04)", len(probes) == 3, f"count={len(probes)}")
    for g in probes:
        msg = (g.get("rpcError") or {}).get("message", "")
        check(f"GAP-13 {g['txType']} frozen in Stage 3/4", "frozen in post-quantum" in msg, msg)
    check("GAP-13 evidence block matches recorded block", ev.get("blockNumber") == live.get("blockNumber"), str(ev.get("blockNumber")))


def verify_local():
    print("=== Wave 41 Local Anvil Dry-Run Verification ===")
    dry = json.load(open(DRY_JSON))
    txs = dry["transactions"]
    summary = dry["summary"]

    check("mode == LOCAL_ANVIL_DRY_RUN_CHAIN_5051", dry.get("mode") == "LOCAL_ANVIL_DRY_RUN_CHAIN_5051")
    check("5 mock precompile addresses etched", len(dry.get("mockPrecompileAddresses", [])) == 5,
          ",".join(a[-4:] for a in dry.get("mockPrecompileAddresses", [])))
    c = dry.get("contracts", {})
    for k in ("W41USD", "PQForcedExitRegistry", "PQAltGasPaymaster", "PQDelegateModule", "W41Counter",
              "PQExitGateAccount_A", "PQExitGateAccount_B_0XDC", "PQExitGateAccount_C"):
        check(f"contract {k} deployed", isinstance(c.get(k), str) and c[k].startswith("0x"))

    rt = dry.get("runtimeBytecodeBytes", {})
    for name in ("W41USD", "PQForcedExitRegistry", "PQExitGateAccount", "PQAltGasPaymaster", "PQDelegateModule", "MockPQ41"):
        check(f"runtime bytecode {name} > 0 and < 24576 B", 0 < rt.get(name, 0) < 24576, f"{rt.get(name)} B")
    for k, v in dry.get("deployedRuntimeBytes", {}).items():
        check(f"deployed runtime length matches compiled {k}", v["deployed"] == v["compiled"], f"{v}")

    pcs = dry.get("precompileDefaultsResolved", {})
    check("precompile defaults resolve to 0x0114/0x0113/0x0026/0x0115",
          pcs.get("accountMlDsa44Pc", "").endswith("0114") and pcs.get("accountMlDsa65Pc", "").endswith("0113")
          and pcs.get("accountMlDsa87Pc", "").endswith("0026") and pcs.get("accountSlhPc", "").endswith("0115")
          and pcs.get("paymasterMlDsa44Pc", "").endswith("0114") and pcs.get("paymasterMlDsa65Pc", "").endswith("0113"))

    by = {t["label"]: t for t in txs}
    required = {
        "healthy daily ML-DSA-44": "POS_A_daily_MLDSA44_ping_1XDC",
        "healthy daily ML-DSA-65": "POS_A_daily_MLDSA65_ping",
        "0-XDC sponsored ML-DSA-44": "POS_B_sponsored_W41USD_transfer_MLDSA44_0XDC",
        "0-XDC sponsored ML-DSA-65": "POS_B_sponsored_W41USD_transfer_MLDSA65_0XDC",
        "delegate paused": "POS_delegate_admin_pause_A",
        "delegate bricked": "POS_delegate_admin_brick_C",
        "timelocked exit initiated while paused": "POS_A_initiateForcedExit_MLDSA87_while_paused",
        "timelocked exit completed": "POS_A_completeForcedExit_after_timelock_rescuer",
        "instant SLH emergency exit while bricked": "POS_C_emergencyExitSLH_while_bricked_to_signed_target",
        "daily blocked while paused": "NEG-14_A_daily_while_delegate_paused",
        "daily blocked while bricked": "NEG-15_C_daily_while_delegate_bricked",
        "understated calldata rejected": "NEG-07_B_sponsored_understated_calldataBytes",
        "relayer overcharge rejected": "NEG-08_B_sponsored_fee_exceeds_maxFee_relayer_overcharge",
        "complete before timelock rejected": "NEG-20_A_complete_before_timelock",
        "queued A intent invalidated": "NEG-22_A_queued_delegate_intent_v1_after_exit",
        "queued C intent invalidated": "NEG-27_C_queued_delegate_intent_v1_after_emergency_exit",
    }
    for desc, lab in required.items():
        t = by.get(lab)
        want = 1 if lab.startswith("POS") else 0
        check(f"scenario present: {desc}", t is not None and t["status"] == want, lab)

    negs = [t for t in txs if t["label"].startswith("NEG-")]
    ids = sorted(int(t["label"][4:6]) for t in negs)
    check(">= 15 negative tests NEG-01..", len(negs) >= 15, f"count={len(negs)}")
    check("negative ids contiguous from NEG-01", ids == list(range(1, len(negs) + 1)), str(ids[:3]) + ".." + str(ids[-1:]))
    check(f"totalTxs == {len(txs)}", summary.get("totalTxs") == len(txs), f"got {len(txs)}")
    check("successfulTxs == 20", summary.get("successfulTxs") == 20, str(summary.get("successfulTxs")))
    check("negativeReverts == 30", summary.get("negativeReverts") == 30, str(summary.get("negativeReverts")))
    check("allSelectorsMatched == true", summary.get("allSelectorsMatched") is True)
    check("allStateChecksPassed == true", summary.get("allStateChecksPassed") is True)

    for t in txs:
        expected_floor = 15000 + 64 * t["calldataBytes"]
        check(f"tx {t['label']} hash recorded", isinstance(t.get("txHash"), str) and t["txHash"].startswith("0x") and len(t["txHash"]) == 66)
        if t["status"] == 1:
            check(f"tx {t['label']} status=1 & floor64 exact", t["live5051CalldataFloor64"] == expected_floor and t["gasUsed"] > 0,
                  f"gas={t['gasUsed']} cd={t['calldataBytes']} B")
        else:
            check(f"tx {t['label']} status=0 & selector={t['expectedError']}",
                  t["errorSelectorMatched"] is True and t["observedErrorSelector"] is not None
                  and t["live5051CalldataFloor64"] == expected_floor,
                  f"sel={t['observedErrorSelector']}")

    sp = dry.get("sponsoredTransfers", [])
    check("2 sponsored transfers recorded", len(sp) == 2)
    pp = dry.get("paymasterPricing", {})
    for s in sp:
        cd = s["outerCalldataBytes"]
        fee = ((15000 + 64 * cd) * pp["priceWeiPerGas"] * pp["w41PerXdc"]) // 10**18
        check(f"sponsored {s['scheme']} floor fee exact", s["expectedFeeW41USD"] == fee == s["relayerReceivedW41USD"],
              f"cd={cd} B floorGas={s['floorGas64']} fee={fee}")
        check(f"sponsored {s['scheme']} account debited amount + fee", s["accountDebitedW41USD"] == s["amountW41USD"] + fee)
        check(f"sponsored {s['scheme']} payload in 3.8-5.9 KB PQ range", 3800 <= cd <= 6000, f"{cd} B")

    rc = dry.get("exitReceipts", [])
    check("2 exit receipts", len(rc) == 2)
    if len(rc) == 2:
        check("receipt 0 timelocked while paused, version 1->2", rc[0]["exitKind"] == 1 and rc[0]["wasPaused"] and rc[0]["oldVersion"] == 1 and rc[0]["newVersion"] == 2)
        check("receipt 1 emergency while bricked, version 1->2", rc[1]["exitKind"] == 2 and rc[1]["wasBricked"] and rc[1]["oldVersion"] == 1 and rc[1]["newVersion"] == 2)
        check("receipt 0 swept 5 XDC + 1000 W41USD", rc[0]["nativeSweptXdc"] == 5.0 and rc[0]["stableSweptW41USD"] == 1000.0)
        check("receipt 1 swept 3 XDC + 500 W41USD", rc[1]["nativeSweptXdc"] == 3.0 and rc[1]["stableSweptW41USD"] == 500.0)

    for s in dry.get("stateChecks", []):
        check(f"state: {s['check']}", s["passed"] is True, s.get("detail", ""))

    fs = dry.get("finalState", {})
    check("final account A native == 0", fs.get("accountA_nativeXdc") == 0.0)
    check("final account C native == 0", fs.get("accountC_nativeXdc") == 0.0)
    check("final account B native == 0 (never held XDC)", fs.get("accountB_nativeXdc") == 0.0)
    check("A delegateVersion == 2", fs.get("accountA_delegateVersion") == 2)
    check("C delegateVersion == 2", fs.get("accountC_delegateVersion") == 2)
    check("exit target holds 1000 W41USD", fs.get("exitTargetW41USD") == 1000.0, str(fs.get("exitTargetW41USD")))
    check("W41USD total supply == 1600", fs.get("usdTotalSupply") == 1600.0)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--mode", choices=["live", "local"])
    ap.add_argument("--live", action="store_true")
    ap.add_argument("--local", action="store_true")
    ap.add_argument("--rpc", default=DEFAULT_RPC)
    args = ap.parse_args()
    mode = "local" if (args.local or args.mode == "local") else "live"
    if mode == "live":
        verify_live(args.rpc)
    else:
        verify_local()
    print(f"\nRESULT: {passed}/{passed + failed} PASS ({failed} FAIL)")
    sys.exit(0 if failed == 0 else 1)


if __name__ == "__main__":
    main()
