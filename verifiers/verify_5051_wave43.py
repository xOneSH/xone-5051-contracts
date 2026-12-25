#!/usr/bin/env python3
"""Standalone zero-dependency verifier for Wave 43 on xOne 5051.
Uses Python standard library only (urllib, json, sys, time, argparse).

  python3 verify_5051_wave43.py --mode live
  python3 verify_5051_wave43.py --mode anvil
"""
import argparse
import json
import os
import sys
import time
import urllib.error
import urllib.request

W43 = os.path.dirname(os.path.abspath(__file__))
LIVE_JSON = os.path.join(W43, "wave43_results_20261224.json")
LIVE_ALIAS = os.path.join(W43, "wave43.json")
EVIDENCE_JSON = os.path.join(W43, "wave43_blocked_admission_evidence.json")
LOCAL_JSON = os.path.join(W43, "wave43_results_20261224_localdryrun.json")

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
    print(f"=== Wave 43 Live 5051 Verification ({rpc_url}) ===")
    live = json.load(open(LIVE_JSON))
    alias = json.load(open(LIVE_ALIAS))
    ev = json.load(open(EVIDENCE_JSON))

    cv = rpc(rpc_url, "web3_clientVersion").get("result", "")
    cid = as_int(rpc(rpc_url, "eth_chainId").get("result"))
    blk = as_int(rpc(rpc_url, "eth_blockNumber").get("result"))
    gp = as_int(rpc(rpc_url, "eth_gasPrice").get("result"))
    pqs = rpc(rpc_url, "eth_getPqPrecompiles").get("result") or []
    stage = rpc(rpc_url, "eth_getPqMigrationStage").get("result") or {}

    check("recorded wave == 43", live.get("wave") == 43 and alias.get("wave") == 43)
    check("wave43.json matches wave43_results_20261224.json", live == alias)
    check("live chainId == 5051", cid == 5051, f"chainId={cid}")
    check("live clientVersion matches recorded build", live["clientVersion"].split("/")[2] in cv, cv)
    check("live blockNumber >= recorded block", blk >= live["blockNumber"], f"live={blk} >= rec={live['blockNumber']}")
    check("live gasPrice > 0", gp > 0, f"{gp} wei")
    check("live migration stage is stage4PurePq", stage.get("stage") == "stage4PurePq", stage.get("stage"))
    check("eth_getPqPrecompiles returns >= 5 entries", len(pqs) >= 5, f"count={len(pqs)}")
    p0101 = next((p for p in pqs if str(p.get("address", "")).lower().endswith("0101")), {})
    check("0x0101 gasIsPlaceholder recorded == live", p0101.get("gasIsPlaceholder") == live.get("pqVerify0101GasIsPlaceholder"),
          f"gasIsPlaceholder={p0101.get('gasIsPlaceholder')}")

    # Classical 0x01 ecrecover
    ec = live["ecrecover01Probe"]
    e_v = rpc(rpc_url, "eth_call", [{"to": ec["address"], "data": ec["validInputHex"]}, "latest"]).get("result") or "0x"
    e_t = rpc(rpc_url, "eth_call", [{"to": ec["address"], "data": ec["tamperedInputHex"]}, "latest"]).get("result") or "0x"
    e_w = rpc(rpc_url, "eth_call", [{"to": ec["address"], "data": ec["wrongLayoutInputHex"]}, "latest"]).get("result") or "0x"
    check("0x01 ecrecover live recovers recorded signer", len(e_v) >= 42 and e_v[-40:].lower() == ec["signer"][2:].lower(), ec["signer"])
    check("0x01 ecrecover tampered s does not recover signer", e_t[-40:].lower() != ec["signer"][2:].lower())
    check("0x01 ecrecover wrong layout (digest||r||s||v) does not recover signer", e_w[-40:].lower() != ec["signer"][2:].lower())

    for p in live["precompileProbes"]:
        addr = p["address"]
        v = rpc(rpc_url, "eth_call", [{"to": addr, "data": p["validInputHex"]}, "latest"]).get("result")
        t = rpc(rpc_url, "eth_call", [{"to": addr, "data": p["tamperedInputHex"]}, "latest"]).get("result")
        est = as_int(rpc(rpc_url, "eth_estimateGas", [{"from": "0x1111111111111111111111111111111111111111", "to": addr, "data": p["validInputHex"]}]).get("result"))
        check(f"{p['precompile']} {p['scheme']} live valid == 1", as_int(v) == 1)
        check(f"{p['precompile']} {p['scheme']} live tampered == 0", as_int(t) == 0)
        check(f"{p['precompile']} {p['scheme']} estimateGas >= 64*B floor", est >= p["calldataFloor64"], f"est={est} floor={p['calldataFloor64']}")
        check(f"{p['precompile']} {p['scheme']} recorded est == dummy EOA", p["estimateGas"] == p["dummyEoaSameLengthEstimateGas"],
              f"est={p['estimateGas']}")

    for w in live["wrongLayoutNegatives"]:
        check(f"{w['precompile']} wrong-layout ({w['wrongLayout']}) rejected", w["rejected"] is True)

    pc101 = "0x" + "0101".rjust(40, "0")
    for u in live["pqVerify0101Probes"]:
        uv = rpc(rpc_url, "eth_call", [{"to": pc101, "data": u["validInputHex"]}, "latest"]).get("result")
        ut = rpc(rpc_url, "eth_call", [{"to": pc101, "data": u["tamperedInputHex"]}, "latest"]).get("result")
        check(f"0x0101 algId={u['algId']} {u['scheme']} live valid == 1", as_int(uv) == 1)
        check(f"0x0101 algId={u['algId']} {u['scheme']} live tampered == 0", as_int(ut) == 0)

    check("evidence block == recorded live block", ev.get("blockNumber") == live["blockNumber"], f"blk={ev.get('blockNumber')}")
    for k in ("type_0x00_legacy", "type_0x02_eip1559", "type_0x04_eip7702"):
        err = (ev.get("probes", {}).get(k) or {}).get("error") or {}
        if live.get("gap13Open"):
            check(f"GAP-13 evidence {k} rejected -32000", err.get("code") == -32000, err.get("message", ""))
        else:
            check(f"GAP-13 resolved: {k} admitted", (ev.get("probes", {}).get(k) or {}).get("result") is not None)


def find_tx(txs, label):
    return next((t for t in txs if t["label"] == label), None)


def verify_anvil():
    print("=== Wave 43 Local Anvil Dry-Run Verification ===")
    loc = json.load(open(LOCAL_JSON))
    check("local wave == 43", loc.get("wave") == 43)
    check("local chainId == 5051", loc.get("chainId") == 5051)
    c = loc.get("contracts", {})
    check("10 contracts deployed", len(c) == 10, f"count={len(c)}")

    txs = loc.get("transactions", [])
    s = loc.get("summary", {})
    ok_txs = [t for t in txs if t["status"] == 1]
    rev_txs = [t for t in txs if t["status"] == 0]
    check("total transactions == 74", len(txs) == 74 and s.get("totalTransactions") == 74, f"count={len(txs)}")
    check("successful transactions == 42 (>= 20)", len(ok_txs) == 42 and s.get("successfulTransactions") == 42 and len(ok_txs) >= 20)
    check("expected negative reverts == 32 (>= 18)", len(rev_txs) == 32 and s.get("expectedNegativeReverts") == 32 and len(rev_txs) >= 18)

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

    # Required scenario coverage
    required = {
        "POS_registerSlot_fleet_MODE_HYBRID_ECDSA_MLDSA65": None,
        "POS_safeTransferFrom_721_token1_to_TradingAccount": None,
        "POS_safeMint_721_token3_to_VaultAccount": None,
        "POS_safeTransferFrom_1155_id1_to_TradingAccount": None,
        "POS_safeBatchTransferFrom_1155_ids2_3_to_TradingAccount": None,
        "POS_TradingAccount_execute_approve_reactor_HYBRID": None,
        "POS_fill_DutchOrder_TradingAccount_HYBRID_midDecay": None,
        "POS_rotatePolicy_fleet_HYBRID_to_MULTISIG_2of3_PQ": None,
        "POS_fill_DutchOrder_TradingAccount_MULTISIG_2of3": None,
        "POS_fill_DutchOrder_VaultAccount_MULTISIG_2of3": None,
        "POS_TradingAccount_execute_approve_MULTISIG_2of3": None,
        "POS_VaultAccount_execute_approve_MULTISIG_2of3": None,
        "POS_rotatePolicy_fleet_MULTISIG_to_HYBRID_DUAL_PQ": None,
        "POS_fill_highValue_DutchOrder_TradingAccount_DUAL_PQ": None,
        "NEG-02_safeTransferFrom_721_to_LegacyBareAccount": "UnsafeERC721Recipient",
        "NEG-03_safeTransferFrom_1155_to_LegacyBareAccount": "UnsafeERC1155Recipient",
        "NEG-05_fill_DutchOrder_maker_LegacyBareAccount": "MakerCallReverted",
        "NEG-06_hybrid_validECDSA_tamperedMLDSA65": "InvalidMlDsa65Signature",
        "NEG-07_hybrid_tamperedECDSA_validMLDSA65": "InvalidEcdsaSignature",
        "NEG-10_replay_filled_order_nonce1": "NonceAlreadyUsed",
        "NEG-11_expired_order_deadline": "OrderExpired",
        "NEG-12_pre_decay_start_fill": "DecayNotStarted",
        "NEG-16_stale_HYBRID_order_sig_after_rotate_to_multisig": "InvalidSignatureLength",
        "NEG-19_multisig_1of3_below_threshold": "BelowThreshold",
        "NEG-20_multisig_duplicate_indices_[0,0]": "DuplicateSignerIndex",
        "NEG-21_multisig_unsorted_indices_[2,0]": "UnsortedSignerIndices",
        "NEG-22_multisig_wrong_pubkey_for_index2": "PubkeyHashMismatch",
        "NEG-23_multisig_tampered_signer2_sig": "InvalidMlDsa65Signature",
        "NEG-27_dualPQ_validMLDSA65_tamperedSLH": "InvalidSlhSignature",
        "NEG-28_dualPQ_tamperedMLDSA65_validSLH": "InvalidMlDsa65Signature",
        "NEG-17_rotatePolicy_replay_stale_auth_policyNonce0": "InvalidSignatureLength",
        "NEG-18_rotatePolicy_unauthorized_1of3_multisig": "BelowThreshold",
        "NEG-15_execute_expired_deadline": "ExecutionExpired",
        "NEG-25_execute_replay_consumed_execNonce": "InvalidMlDsa65Signature",
    }
    for label, err in required.items():
        t = find_tx(txs, label)
        if err is None:
            check(f"scenario present & OK: {label}", t is not None and t["status"] == 1)
        else:
            check(f"scenario present & REV({err}): {label}", t is not None and t["status"] == 0 and t["actualError"] == err,
                  f"sel={t['errorSelector'] if t else None}")

    rot1 = find_tx(txs, "POS_rotatePolicy_fleet_HYBRID_to_MULTISIG_2of3_PQ")
    t_after = [find_tx(txs, x) for x in ("POS_fill_DutchOrder_TradingAccount_MULTISIG_2of3", "POS_fill_DutchOrder_VaultAccount_MULTISIG_2of3")]
    check("fleet rotation is 1 tx and precedes both accounts' 2-of-3 fills",
          rot1 is not None and all(x is not None and x["index"] > rot1["index"] for x in t_after))
    stale = find_tx(txs, "NEG-16_stale_HYBRID_order_sig_after_rotate_to_multisig")
    check("stale hybrid order rejected in the tx immediately after rotatePolicy",
          rot1 is not None and stale is not None and stale["index"] == rot1["index"] + 1)

    m = loc["metrics"]["fillByMode"]
    for mode in ("SINGLE_MLDSA65", "HYBRID_ECDSA_MLDSA65", "MULTISIG_PQ_2of3", "HYBRID_DUAL_PQ"):
        e = m[mode]
        check(f"fill {mode}: floor64 == 15000 + 64*calldata", e["floor64Gas5051"] == 15000 + 64 * e["calldataBytes"],
              f"cd={e['calldataBytes']}B floor={e['floor64Gas5051']} anvil={e['gasUsedAnvil']}")
        check(f"fill {mode}: EIP-7623 floor binds (floor64 > Anvil exec gas)", e["floor64Gas5051"] > e["gasUsedAnvil"])
    check("calldata ordering single < hybrid < 2-of-3 < dual-PQ",
          m["SINGLE_MLDSA65"]["calldataBytes"] < m["HYBRID_ECDSA_MLDSA65"]["calldataBytes"] < m["MULTISIG_PQ_2of3"]["calldataBytes"] < m["HYBRID_DUAL_PQ"]["calldataBytes"])
    check("2-of-3 multisig fill floor64 >= 700,000 (loss)", m["MULTISIG_PQ_2of3"]["floor64Gas5051"] >= 700000, str(m["MULTISIG_PQ_2of3"]["floor64Gas5051"]))
    check("dual-PQ fill floor64 >= 870,000 (loss)", m["HYBRID_DUAL_PQ"]["floor64Gas5051"] >= 870000, str(m["HYBRID_DUAL_PQ"]["floor64Gas5051"]))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--rpc", default=DEFAULT_RPC)
    ap.add_argument("--mode", choices=["live", "anvil"], default="live")
    args = ap.parse_args()
    if args.mode == "live":
        verify_live(args.rpc)
    else:
        verify_anvil()
    print(f"\nRESULT: {passed}/{passed + failed} PASS, {failed} FAIL")
    sys.exit(0 if failed == 0 else 1)


if __name__ == "__main__":
    main()
