#!/usr/bin/env python3
"""Zero-dependency Python 3 standalone verifier for Wave 38 on xOne 5051 (staged 2026-12-24).

Wave 38: Post-Quantum Validator Key Rotation, Attester-Slashing Pause, and Always-On Proposer
Equivocation Slashing (W38Stake, PQValidatorKeyRegistry, PQAttestationAndSlashingVault).

Usage:
  python3 verify_5051_wave38.py --mode live   # replays live 5051 node, 5-precompile & GAP-13 probes
  python3 verify_5051_wave38.py --mode local  # verifies local Anvil dry-run receipts, selectors & state
"""
import argparse
import json
import os
import sys
import time
import urllib.error
import urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
LIVE_JSON = (os.path.join(HERE, "wave38_results_20261224.json") if os.path.exists(os.path.join(HERE, "wave38_results_20261224.json")) else os.path.join(HERE, "..", "deployments", "wave38.json"))
DRY_JSON = os.path.join(HERE, "wave38_results_20261224_localdryrun.json")
EVIDENCE_JSON = os.path.join(HERE, "wave38_blocked_admission_evidence.json")
DEFAULT_RPC = "https://rpc.xone.sh/5051"
UA = "xOne-5051-Verifier/1.0"
EXPECTED_BUILD = "v0.2.21-b518351d-24122026"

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


def to_int(x):
    try:
        return int(x, 16)
    except Exception:
        return None


def verify_live(rpc_url):
    print(f"=== Wave 38 Live Verifier ({rpc_url}) ===")
    data = json.load(open(LIVE_JSON))
    cid = int(rpc(rpc_url, "eth_chainId")["result"], 16)
    blk = int(rpc(rpc_url, "eth_blockNumber")["result"], 16)
    ver = rpc(rpc_url, "web3_clientVersion")["result"]
    peers = int(rpc(rpc_url, "net_peerCount")["result"], 16)
    syncing = rpc(rpc_url, "eth_syncing")["result"]
    latest = rpc(rpc_url, "eth_getBlockByNumber", ["latest", False])["result"]
    gp = int(rpc(rpc_url, "eth_gasPrice")["result"], 16)

    check("chainId == 5051 (0x13bb)", cid == 5051, f"got {cid}")
    check("blockNumber >= recorded", blk >= data["blockNumber"], f"live={blk} recorded={data['blockNumber']}")
    check("clientVersion is xone node", isinstance(ver, str) and ver.startswith("xone/"), ver)
    check(f"recorded probe build is {EXPECTED_BUILD}", EXPECTED_BUILD in data["clientVersion"], data["clientVersion"])
    check("net_peerCount > 0", peers > 0, f"peers={peers}")
    caught_up = syncing is False or (isinstance(syncing, dict) and syncing.get("currentBlock") == syncing.get("highestBlock"))
    check("eth_syncing: node caught up (false or currentBlock == highestBlock)", caught_up, f"syncing={syncing}")
    check("latest block gasLimit == 420,000,000", int(latest["gasLimit"], 16) == 420_000_000, f"got {int(latest['gasLimit'], 16)}")
    check("eth_gasPrice > 0", gp > 0, f"{gp} wei")
    st = rpc(rpc_url, "eth_getPqMigrationStage").get("result") or {}
    check("eth_getPqMigrationStage == stage4PurePq", st.get("stage") == "stage4PurePq", str(st.get("stage")))

    probe_sender = "0x1111111111111111111111111111111111111111"
    probe_eoa = "0x2222222222222222222222222222222222222222"
    exp_in = {"0x0114": 3764, "0x0113": 5293, "0x0026": 7251, "0x0115": 7920}
    check("4 live direct precompile probe vectors stored", len(data["precompileProbes"]) == 4)
    for p in data["precompileProbes"]:
        addr = p["address"]
        v_ret = rpc(rpc_url, "eth_call", [{"to": addr, "data": p["validInputHex"]}, "latest"]).get("result", "0x")
        t_ret = rpc(rpc_url, "eth_call", [{"to": addr, "data": p["tamperedInputHex"]}, "latest"]).get("result", "0x")
        est = int(rpc(rpc_url, "eth_estimateGas", [{"from": probe_sender, "to": addr, "data": p["validInputHex"]}])["result"], 16)
        dummy = int(rpc(rpc_url, "eth_estimateGas", [{"from": probe_sender, "to": probe_eoa, "data": "0x" + "aa" * p["inputBytes"]}])["result"], 16)
        check(f"{p['precompile']} {p['scheme']} inputBytes == {exp_in[p['precompile']]}", p["inputBytes"] == exp_in[p["precompile"]], f"{p['inputBytes']} B, layout {p['layout']}")
        check(f"{p['precompile']} {p['scheme']} valid eth_call == 1", to_int(v_ret) == 1, v_ret)
        check(f"{p['precompile']} {p['scheme']} tampered eth_call == 0", to_int(t_ret) == 0, t_ret)
        check(f"{p['precompile']} {p['scheme']} estGas == recorded == dummy-EOA floor", est == dummy == p["estimateGas"], f"pc={est} eoa={dummy} recorded={p['estimateGas']}")

    wl = data.get("wrongLayoutNegatives", [])
    check("4 wrong-layout negative vectors stored", len(wl) == 4)
    for w in wl:
        check(f"{w['precompile']} wrong layout {w['wrongLayout']} rejected (recorded 0 or error)", w.get("rejected") is True,
              f"result={w.get('result')} error={w.get('error')}")

    addr0101 = "0x" + "0" * 36 + "0101"
    uni = data.get("pqVerify0101Probes", [])
    check("4 live 0x0101 PQ_VERIFY vectors stored (algIds 8,2,3,4)", sorted(u["algId"] for u in uni) == [2, 3, 4, 8])
    for u in uni:
        vr = rpc(rpc_url, "eth_call", [{"to": addr0101, "data": u["validInputHex"]}, "latest"])
        tr = rpc(rpc_url, "eth_call", [{"to": addr0101, "data": u["tamperedInputHex"]}, "latest"])
        er = rpc(rpc_url, "eth_estimateGas", [{"from": probe_sender, "to": addr0101, "data": u["validInputHex"]}])
        check(f"0x0101 algId={u['algId']} {u['scheme']} valid eth_call == 1", to_int(vr.get("result")) == 1, str(vr.get("result", vr.get("error"))))
        check(f"0x0101 algId={u['algId']} {u['scheme']} tampered eth_call == 0", to_int(tr.get("result")) == 0, str(tr.get("result", tr.get("error"))))
        check(f"0x0101 algId={u['algId']} {u['scheme']} eth_estimateGas == recorded", to_int(er.get("result")) == u["estimateGas"], f"{to_int(er.get('result'))}")

    pcs = rpc(rpc_url, "eth_getPqPrecompiles").get("result") or []
    by_addr = {str(x.get("address", "")).lower(): x for x in pcs if isinstance(x, dict)}
    for short, base in [("0x0114", 13000), ("0x0113", 20000), ("0x0026", 30000), ("0x0115", 105000)]:
        row = by_addr.get(("0x" + "0" * 36 + short[2:]).lower())
        ok = row is not None and row.get("gasIsPlaceholder") is False and int(row.get("baseGas", "0x0"), 16) == base
        check(f"eth_getPqPrecompiles {short} calibrated ({base} baseGas, gasIsPlaceholder false)", ok, str(row))
    row = by_addr.get(addr0101)
    rec = data.get("pqVerify0101GasIsPlaceholder")
    check("eth_getPqPrecompiles 0x0101 PQ_VERIFY gasIsPlaceholder matches recorded", row is not None and row.get("gasIsPlaceholder") == rec,
          f"live={row.get('gasIsPlaceholder') if row else None} recorded={rec}")
    print(f"  [INFO] 0x0101 PQ_VERIFY gasIsPlaceholder = {row.get('gasIsPlaceholder') if row else None} "
          f"({'still placeholder' if row and row.get('gasIsPlaceholder') else 'calibrated'})")

    gap = data.get("gap13AdmissionRecheck", [])
    frozen = len(gap) == 3 and all(g.get("rpcError") and "frozen in post-quantum" in g["rpcError"].get("message", "") for g in gap)
    check("GAP-13 recorded probes cover Types 0x00/0x02/0x04", sorted(g["txType"] for g in gap) == ["type_0x00_legacy", "type_0x02_eip1559", "type_0x04_eip7702"])
    check("GAP-13 status consistent (recorded admission probes vs gap13Open flag)", (frozen and data.get("gap13Open") is True) or ((not frozen) and data.get("gap13Open") is False),
          "STILL OPEN: Types 0x00/0x02/0x04 frozen at RPC admission" if frozen else "resolved")
    if data.get("gap13Open"):
        ev = json.load(open(EVIDENCE_JSON)) if os.path.exists(EVIDENCE_JSON) else {}
        check("blocked admission evidence file matches live build", EXPECTED_BUILD in ev.get("clientVersion", "") and len(ev.get("probes", [])) == 3, f"blk {ev.get('blockNumber')}")


def verify_local():
    print("=== Wave 38 Local Dry-Run Verifier ===")
    d = json.load(open(DRY_JSON))
    check("chainId == 5051", d["chainId"] == 5051)
    check("3 contracts deployed", len(d["contracts"]) == 3 and all(d["contracts"].values()), ", ".join(d["contracts"]))
    check("dry-run ran because live GAP-13 was open", d.get("liveGap13Open") is True)
    check("MockPQ38 etched at all five PQ precompiles", d["mockPrecompiles"]["addresses"] == ["0x0114", "0x0113", "0x0026", "0x0115", "0x0101"])
    txs = d["transactions"]
    by = {t["label"]: t for t in txs}
    c = d["counts"]
    check("47 dry-run transactions recorded (31 success + 16 negative)", len(txs) == 47 and c["successful"] == 31 and c["negativeReverts"] == 16, json.dumps(c))

    positives = [
        "deploy_W38Stake", "deploy_PQValidatorKeyRegistry", "deploy_PQAttestationAndSlashingVault", "setVault_on_registry",
        "registerValidator_V1", "fund_V1_10000_W38STK", "approve_V1_vault", "bondStake_V1_1000",
        "registerValidator_V2", "fund_V2_10000_W38STK", "approve_V2_vault", "bondStake_V2_1000",
        "registerValidator_V3", "fund_V3_10000_W38STK", "approve_V3_vault", "bondStake_V3_1000",
        "submitAttestation_epoch1_V1", "submitAttestation_epoch1_V2", "submitAttestation_epoch1_V3",
        "rotateHotKey_V1_mldsa87_epoch0_to_1",
        "submitAttestation_epoch2_V1_rotatedHotKey", "submitAttestation_epoch2_V2", "submitAttestation_epoch2_V3",
        "setAttesterSlashingPaused_true",
        "submitProposerEquivocation_V2_slot42_during_attester_pause",
        "setAttesterSlashingPaused_false",
        "submitAttesterEquivocation_V1_epoch1_historical_keyEpoch0",
        "emergencyColdExit_V3_slhdsa128s",
        "requestUnbond_V1_500", "withdraw_V1_after_cooldown", "withdraw_V3_cold_exit_after_cooldown",
    ]
    for lbl in positives:
        t = by.get(lbl)
        check(f"tx {lbl} status == 1", t is not None and t["status"] == 1,
              f"blk={t['blockNumber']} gas={t['gasUsed']} cd={t['calldataBytes']}B" if t else "missing")

    check("ordering: proposer slash lands while attester pause is active (after pause=true, before pause=false)",
          by["setAttesterSlashingPaused_true"]["blockNumber"] < by["submitProposerEquivocation_V2_slot42_during_attester_pause"]["blockNumber"] < by["setAttesterSlashingPaused_false"]["blockNumber"])
    check("ordering: attester equivocation on historical key lands after unpause",
          by["submitAttesterEquivocation_V1_epoch1_historical_keyEpoch0"]["blockNumber"] > by["setAttesterSlashingPaused_false"]["blockNumber"])
    check("ordering: rotation precedes epoch-2 attestation with rotated key",
          by["rotateHotKey_V1_mldsa87_epoch0_to_1"]["blockNumber"] < by["submitAttestation_epoch2_V1_rotatedHotKey"]["blockNumber"])
    check("cooldown honoured: withdraw >= request block + 5",
          by["withdraw_V1_after_cooldown"]["blockNumber"] >= by["requestUnbond_V1_500"]["blockNumber"] + 5,
          f"{by['withdraw_V1_after_cooldown']['blockNumber']} vs {by['requestUnbond_V1_500']['blockNumber']}")
    for lbl, lo in [("submitAttestation_epoch1_V1", 5500), ("rotateHotKey_V1_mldsa87_epoch0_to_1", 7400),
                    ("submitProposerEquivocation_V2_slot42_during_attester_pause", 11000),
                    ("submitAttesterEquivocation_V1_epoch1_historical_keyEpoch0", 11000), ("emergencyColdExit_V3_slhdsa128s", 8000)]:
        check(f"{lbl} carries PQ key+sig calldata > {lo} B", by[lbl]["calldataBytes"] > lo, f"{by[lbl]['calldataBytes']} B, floor64={by[lbl]['calldataFloor64']}")

    negs = d["negativeChecks"]
    check("16/16 negative checks recorded", len(negs) == 16, f"got {len(negs)}")
    expected = {
        "NEG01_attestation_tampered_mldsa65_sig": "InvalidAttestationSignature",
        "NEG02_duplicate_attestation_epoch1_V1": "DuplicateAttestation",
        "NEG03_rotate_tampered_mldsa87_sig": "InvalidWithdrawalSignature",
        "NEG04_rotate_replay_nonce0": "InvalidRotationNonce",
        "NEG05_epoch2_stale_rotated_hot_key_V1": "InvalidHotKeyEpoch",
        "NEG06_epoch2_old_key_with_current_epoch_V1": "StaleHotKey",
        "NEG07_pause_toggle_unauthorized": "UnauthorizedGovernance",
        "NEG08_attester_slash_while_paused": "AttesterSlashingPaused",
        "NEG09_proposer_identical_block_roots": "IdenticalProposals",
        "NEG10_proposer_tampered_mldsa65_sig": "InvalidProposalSignature",
        "NEG11_proposer_double_slash_slot42": "AlreadySlashed",
        "NEG12_attester_equivocation_tampered_sig": "InvalidAttestationSignature",
        "NEG13_attester_double_slash_epoch1": "AlreadySlashed",
        "NEG14_cold_exit_tampered_slhdsa_sig": "InvalidColdExitSignature",
        "NEG15_withdraw_before_cooldown_V1": "CooldownActive",
        "NEG16_attestation_by_cold_exited_V3": "ValidatorExited",
    }
    nb = {n["label"]: n for n in negs}
    for lbl, err in expected.items():
        n = nb.get(lbl)
        t = by.get(lbl)
        ok = n is not None and t is not None and t["status"] == 0 and n["expectedError"] == err and n["observedData"].startswith(n["selector"])
        check(f"{lbl} -> {err} ({n['selector'] if n else '?'})", ok)

    fs = d["finalState"]
    vs = fs["validators"]
    check("V1 stake 400 (1000 - 10% attester slash - 500 unbonded), not jailed", vs["V1"]["bond"]["stake"] == 400 and vs["V1"]["bond"]["jailed"] is False, json.dumps(vs["V1"]["bond"]))
    check("V1 keyEpoch == 1, rotationNonce == 1", vs["V1"]["keys"]["keyEpoch"] == 1 and vs["V1"]["keys"]["rotationNonce"] == 1)
    h = fs["V1_historicalHotKeyHash"]
    check("V1 historicalHotKeyHash[0] == old hot key (pre-rotation, still slashable)", h["0"] == fs["V1_oldHotKeyHash"], h["0"])
    check("V1 historicalHotKeyHash[1] == new hot key == current hotKeyHash", h["1"] == fs["V1_newHotKeyHash"] == vs["V1"]["keys"]["hotKeyHash"], h["1"])
    check("V2 stake 750 (25% proposer slash) and jailed", vs["V2"]["bond"]["stake"] == 750 and vs["V2"]["bond"]["jailed"] is True, json.dumps(vs["V2"]["bond"]))
    check("V3 cold-exited: stake 0, frozen, exitInitiated, coldExitNonce 1",
          vs["V3"]["bond"]["stake"] == 0 and vs["V3"]["bond"]["exited"] is True and vs["V3"]["keys"]["frozen"] is True and
          vs["V3"]["keys"]["exitInitiated"] is True and vs["V3"]["keys"]["coldExitNonce"] == 1)
    check("totalBondedStake == 1150", fs["totalBondedStake"] == 1150, str(fs["totalBondedStake"]))
    check("finalizedEpoch == 2; attestedStake epoch1 == epoch2 == 3000",
          fs["finalizedEpoch"] == 2 and fs["attestedStakeEpoch1"] == 3000 and fs["attestedStakeEpoch2"] == 3000)
    check("attesterSlashingPaused false at end, true during proposer slash",
          fs["attesterSlashingPaused"] is False and fs["attesterSlashingPausedDuringProposerSlash"] is True)
    check("totalBurned == 315 (225 proposer + 90 attester); whistleblower rewards == 35 (25 + 10)",
          fs["totalBurned"] == 315 and fs["totalWhistleblowerRewards"] == 35)
    b = fs["balancesW38STK"]
    check("W38STK 100% conserved (970,000 + 1,150 + 9,500 + 9,000 + 10,000 + 35 + 315 = 1,000,000)",
          b["deployer"] == 970000 and b["vault"] == 1150 and b["V1"] == 9500 and b["V2"] == 9000 and b["V3"] == 10000 and
          b["whistleblower"] == 35 and b["burn"] == 315 and b["total"] == 1000000, json.dumps(b))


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
