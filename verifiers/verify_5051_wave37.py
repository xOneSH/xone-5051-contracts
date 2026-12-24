#!/usr/bin/env python3
"""Zero-dependency Python 3 standalone verifier for Wave 37 on xOne 5051 (staged 2026-12-24).

Wave 37: ML-DSA-87 Post-Quantum Stablecoin Clearing & Real-Time Multilateral Net Settlement
(W37USD, PQClearingParticipantRegistry, PQNettingClearinghouse).

Usage:
  python3 verify_5051_wave37.py --mode live   # replays live 5051 node, precompile & GAP-13 probes
  python3 verify_5051_wave37.py --mode local  # verifies local Anvil dry-run receipts, selectors & state
"""
import argparse
import json
import os
import sys
import time
import urllib.error
import urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
LIVE_JSON = (os.path.join(HERE, "wave37_results_20261224.json") if os.path.exists(os.path.join(HERE, "wave37_results_20261224.json")) else os.path.join(HERE, "..", "deployments", "wave37.json"))
DRY_JSON = os.path.join(HERE, "wave37_results_20261224_localdryrun.json")
EVIDENCE_JSON = os.path.join(HERE, "wave37_blocked_admission_evidence.json")
DEFAULT_RPC = "https://rpc.xone.sh/5051"
UA = "xOne-5051-Verifier/1.0"
EXPECTED_BUILD = "v0.2.21-8c5ac638-23122026"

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
    print(f"=== Wave 37 Live Verifier ({rpc_url}) ===")
    data = json.load(open(LIVE_JSON))
    cid = int(rpc(rpc_url, "eth_chainId")["result"], 16)
    blk = int(rpc(rpc_url, "eth_blockNumber")["result"], 16)
    ver = rpc(rpc_url, "web3_clientVersion")["result"]
    peers = int(rpc(rpc_url, "net_peerCount")["result"], 16)
    syncing = rpc(rpc_url, "eth_syncing")["result"]
    latest = rpc(rpc_url, "eth_getBlockByNumber", ["latest", False])["result"]

    check("chainId == 5051", cid == 5051, f"got {cid}")
    check("blockNumber >= recorded", blk >= data["blockNumber"], f"live={blk} recorded={data['blockNumber']}")
    check("clientVersion is xone node", isinstance(ver, str) and ver.startswith("xone/"), ver)
    check("net_peerCount > 0", peers > 0, f"peers={peers}")
    caught_up = syncing is False or (isinstance(syncing, dict) and syncing.get("currentBlock") == syncing.get("highestBlock"))
    check("eth_syncing: node caught up (false or currentBlock == highestBlock)", caught_up, f"syncing={syncing}")
    check("latest block gasLimit == 420,000,000", int(latest["gasLimit"], 16) == 420_000_000, f"got {int(latest['gasLimit'], 16)}")

    probe_sender = "0x1111111111111111111111111111111111111111"
    probe_eoa = "0x2222222222222222222222222222222222222222"
    exp_in = {"0x0114": 3764, "0x0113": 5293, "0x0026": 7251, "0x0115": 7920}
    check("4 live precompile probe vectors stored", len(data["precompileProbes"]) == 4)
    for p in data["precompileProbes"]:
        addr = p["address"]
        v_ret = rpc(rpc_url, "eth_call", [{"to": addr, "data": p["validInputHex"]}, "latest"]).get("result", "0x")
        t_ret = rpc(rpc_url, "eth_call", [{"to": addr, "data": p["tamperedInputHex"]}, "latest"]).get("result", "0x")
        est = int(rpc(rpc_url, "eth_estimateGas", [{"from": probe_sender, "to": addr, "data": p["validInputHex"]}])["result"], 16)
        dummy = int(rpc(rpc_url, "eth_estimateGas", [{"from": probe_sender, "to": probe_eoa, "data": "0x" + "aa" * p["inputBytes"]}])["result"], 16)
        check(f"{p['precompile']} {p['scheme']} inputBytes == {exp_in[p['precompile']]}", p["inputBytes"] == exp_in[p["precompile"]], f"{p['inputBytes']} B")
        check(f"{p['precompile']} {p['scheme']} valid eth_call == 1", int(v_ret, 16) == 1, v_ret)
        check(f"{p['precompile']} {p['scheme']} tampered eth_call == 0", int(t_ret, 16) == 0, t_ret)
        check(f"{p['precompile']} {p['scheme']} estGas == recorded == dummy-EOA floor", est == dummy == p["estimateGas"], f"pc={est} eoa={dummy} recorded={p['estimateGas']}")

    pcs = rpc(rpc_url, "eth_getPqPrecompiles").get("result") or []
    by_addr = {str(x.get("address", "")).lower(): x for x in pcs if isinstance(x, dict)}
    for short, base in [("0x0114", 13000), ("0x0113", 20000), ("0x0026", 30000), ("0x0115", 105000)]:
        row = by_addr.get(("0x" + "0" * 36 + short[2:]).lower())
        ok = row is not None and row.get("gasIsPlaceholder") is False and int(row.get("baseGas", "0x0"), 16) == base
        check(f"eth_getPqPrecompiles {short} calibrated ({base} baseGas, gasIsPlaceholder false)", ok, str(row))
    row = by_addr.get("0x" + "0" * 36 + "0101")
    check("eth_getPqPrecompiles 0x0101 PQ_VERIFY still gasIsPlaceholder true", row is not None and row.get("gasIsPlaceholder") is True, str(row))

    gap = data.get("gap13AdmissionRecheck", [])
    frozen = len(gap) == 2 and all(g.get("rpcError") and "frozen in post-quantum" in g["rpcError"].get("message", "") for g in gap)
    check("GAP-13 status consistent (recorded admission probes vs gap13Open flag)", (frozen and data.get("gap13Open") is True) or ((not frozen) and data.get("gap13Open") is False),
          "STILL OPEN: Types 0x00/0x02 frozen at RPC admission" if frozen else "resolved")
    if data.get("gap13Open"):
        ev = json.load(open(EVIDENCE_JSON)) if os.path.exists(EVIDENCE_JSON) else {}
        check("blocked admission evidence file matches live build", EXPECTED_BUILD in ev.get("clientVersion", "") and len(ev.get("probes", [])) == 2, f"blk {ev.get('blockNumber')}")


def verify_local():
    print("=== Wave 37 Local Dry-Run Verifier ===")
    d = json.load(open(DRY_JSON))
    check("chainId == 5051", d["chainId"] == 5051)
    check("3 contracts deployed", len(d["contracts"]) == 3 and all(d["contracts"].values()), ", ".join(d["contracts"]))
    check("dry-run ran because live GAP-13 was open", d.get("liveGap13Open") is True)
    txs = d["transactions"]
    by = {t["label"]: t for t in txs}
    c = d["counts"]
    check("40 dry-run transactions recorded (24 success + 16 negative)", len(txs) == 40 and c["successful"] == 24 and c["negativeReverts"] == 16, json.dumps(c))

    positives = [
        "deploy_W37USD", "deploy_PQClearingParticipantRegistry", "deploy_PQNettingClearinghouse", "setClearinghouse",
        "registerParticipant_P1_domain101", "fund_P1_200000_W37USD", "depositPrefund_P1_200000_W37USD",
        "registerParticipant_P2_domain102", "fund_P2_200000_W37USD", "depositPrefund_P2_200000_W37USD",
        "registerParticipant_P3_domain103", "fund_P3_200000_W37USD", "depositPrefund_P3_200000_W37USD",
        "registerParticipant_P4_domain104", "fund_P4_200000_W37USD", "depositPrefund_P4_200000_W37USD",
        "pathA_settleGrossMLDSA87_P1_to_P2_15000",
        "pathB_settleNetBatchMLDSA87_epoch1_8tx_250k",
        "pathC_withdrawWithMLDSA65_P3_25000",
        "pathD_haltClearingWithSLH_nonce0",
        "pathC_requestEmergencyExit_P4_20000_halted",
        "pathC_executeEmergencyExit_P4_20000_halted",
        "pathD_resumeClearingWithSLH_nonce1",
        "pathB_settleNetBatchMLDSA87_epoch2_4tx_100k",
    ]
    for lbl in positives:
        t = by.get(lbl)
        check(f"tx {lbl} status == 1", t is not None and t["status"] == 1,
              f"blk={t['blockNumber']} gas={t['gasUsed']} cd={t['calldataBytes']}B" if t else "missing")

    gross = by["pathA_settleGrossMLDSA87_P1_to_P2_15000"]
    net1 = by["pathB_settleNetBatchMLDSA87_epoch1_8tx_250k"]
    check("Path A gross ML-DSA-87 calldata > 7,500 B", gross["calldataBytes"] > 7500, f"{gross['calldataBytes']} B, floor64={gross['calldataFloor64']}")
    check("Path B 8-tx net batch calldata reduction > 85%", d["comparison"]["calldataReductionPct"] > 85.0,
          f"{net1['calldataBytes']} B total ({d['comparison']['netBatchPerTransferCalldataBytes']} B/tx, -{d['comparison']['calldataReductionPct']}%)")
    check("Path B liquidity compression == 82.0%", d["comparison"]["liquidityCompressionPct"] == 82.0, "45k net / 250k gross")

    negs = d["negativeChecks"]
    check("16/16 negative checks recorded", len(negs) == 16, f"got {len(negs)}")
    expected = {
        "NEG01_gross_bad_engine_sig": "InvalidClearingSignature",
        "NEG02_gross_wrong_engine_pk_hash": "InvalidClearingPubkeyHash",
        "NEG03_gross_replay_transfer_id": "TransferAlreadySettled",
        "NEG04_gross_expired_deadline": "DeadlineExpired",
        "NEG05_gross_exposure_cap_exceeded": "ExposureCapExceeded",
        "NEG06_withdraw_insufficient_balance": "InsufficientClearingBalance",
        "NEG07_net_deltas_not_balanced": "NetDeltasNotBalanced",
        "NEG08_net_unsorted_or_duplicate": "DuplicateOrUnsortedParticipant",
        "NEG09_net_invalid_epoch_replay": "InvalidEpoch",
        "NEG10_net_exposure_cap_exceeded": "ExposureCapExceeded",
        "NEG11_withdraw_bad_mldsa65_sig": "InvalidParticipantSignature",
        "NEG12_withdraw_stale_nonce": "InvalidWithdrawalNonce",
        "NEG13_guardian_bad_slh_sig": "InvalidGuardianSignature",
        "NEG14_gross_while_halted": "ClearingHalted",
        "NEG15_net_batch_while_halted": "ClearingHalted",
        "NEG16_emergency_exit_before_timelock": "ExitTimelockActive",
    }
    nb = {n["label"]: n for n in negs}
    for lbl, err in expected.items():
        n = nb.get(lbl)
        t = by.get(lbl)
        ok = n is not None and t is not None and t["status"] == 0 and n["expectedError"] == err and n["observedData"].startswith(n["selector"])
        check(f"{lbl} -> {err} ({n['selector'] if n else '?'})", ok)

    fs = d["finalState"]
    ps = fs["participants"]
    check("final participant clearing balances exact (160k, 195k, 205k, 195k)",
          ps["P1"]["clearingBalanceW37USD"] == 160000 and ps["P2"]["clearingBalanceW37USD"] == 195000 and
          ps["P3"]["clearingBalanceW37USD"] == 205000 and ps["P4"]["clearingBalanceW37USD"] == 195000,
          json.dumps({k: v["clearingBalanceW37USD"] for k, v in ps.items()}))
    check("totalCustody == 755,000 W37USD", fs["totalCustodyW37USD"] == 755000)
    check("lastEpochId == 2, halted == false, guardianNonce == 2, withdrawalNonceP3 == 1",
          fs["lastEpochId"] == 2 and fs["halted"] is False and fs["guardianNonce"] == 2 and fs["withdrawalNonceP3"] == 1)
    b = fs["balancesW37USD"]
    check("W37USD 100% conserved (9,200,000 + 755,000 + 25,000 + 20,000 = 10,000,000)",
          b["deployer"] == 9200000 and b["clearinghouse"] == 755000 and b["extRecipient"] == 25000 and
          b["exitRecipient"] == 20000 and b["total"] == 10000000, json.dumps(b))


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
