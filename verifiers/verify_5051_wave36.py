#!/usr/bin/env python3
"""Zero-dependency Python 3 standalone verifier for Wave 36 on xOne 5051 (staged 2026-12-24).

Wave 36: PQ Orbit EIP-8558 two-tier (Core + Sampled) committee light client, EIP-8483 validator PQ
key registry & cutover, EIP-8576 prover-free core_root verification, finality-gated W36USD bridge consumer.

Usage:
  python3 verify_5051_wave36.py --mode live   # replays live 5051 node, precompile & GAP-13 probes
  python3 verify_5051_wave36.py --mode local  # verifies local Anvil dry-run receipts, selectors & state
"""
import argparse
import json
import os
import sys
import time
import urllib.error
import urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
LIVE_JSON = (os.path.join(HERE, "wave36_results_20261224.json") if os.path.exists(os.path.join(HERE, "wave36_results_20261224.json")) else os.path.join(HERE, "..", "deployments", "wave36.json"))
DRY_JSON = os.path.join(HERE, "wave36_results_20261224_localdryrun.json")
EVIDENCE_JSON = os.path.join(HERE, "wave36_blocked_admission_evidence.json")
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
    print(f"=== Wave 36 Live Verifier ({rpc_url}) ===")
    data = json.load(open(LIVE_JSON))
    cid = int(rpc(rpc_url, "eth_chainId")["result"], 16)
    blk = int(rpc(rpc_url, "eth_blockNumber")["result"], 16)
    ver = rpc(rpc_url, "web3_clientVersion")["result"]
    peers = int(rpc(rpc_url, "net_peerCount")["result"], 16)
    syncing = rpc(rpc_url, "eth_syncing")["result"]
    latest = rpc(rpc_url, "eth_getBlockByNumber", ["latest", False])["result"]
    check("chainId == 5051", cid == 5051, f"got {cid}")
    check("blockNumber >= recorded", blk >= data["blockNumber"], f"live={blk} recorded={data['blockNumber']}")
    check(f"clientVersion build == {EXPECTED_BUILD}", EXPECTED_BUILD in ver, ver)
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
        check(f"{p['precompile']} {p['scheme']} input {exp_in[p['precompile']]} B", p["inputBytes"] == exp_in[p["precompile"]], f"got {p['inputBytes']}")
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
    print("=== Wave 36 Local Dry-Run Verifier ===")
    d = json.load(open(DRY_JSON))
    check("chainId == 5051", d["chainId"] == 5051)
    check("4 contracts deployed", len(d["contracts"]) == 4 and all(d["contracts"].values()), ", ".join(d["contracts"]))
    check("dry-run ran because live GAP-13 was open", d.get("liveGap13Open") is True)
    txs = d["transactions"]
    by = {t["label"]: t for t in txs}
    c = d["counts"]
    check("47 dry-run transactions recorded (30 success + 17 negative)", len(txs) == 47 and c["successful"] == 30 and c["negativeReverts"] == 17, json.dumps(c))

    positives = [
        "deploy_W36USD", "deploy_PQValidatorRegistry", "deploy_PQOrbitLightClient", "setLightClient",
        "deploy_PQFinalityBridgeConsumer", "fund_bridge_500000_W36USD",
        "addValidator_1_tier1", "addValidator_2_tier1", "addValidator_3_tier1", "addValidator_4_tier1",
        "addValidator_5_tier1", "addValidator_11_tier2", "addValidator_12_tier2", "addValidator_13_tier2",
        "registerPqKey_1_scheme1_PoP", "registerPqKey_2_scheme2_PoP", "registerPqKey_3_scheme1_PoP",
        "registerPqKey_4_scheme2_PoP", "registerPqKey_11_scheme1_PoP", "registerPqKey_12_scheme2_PoP",
        "registerPqKey_13_scheme1_PoP", "anchorCoreRoot_epoch1", "finalizeCheckpoint_epoch1_core1+2_sampled11+12",
        "bridge_claim_epoch1_1000_W36USD", "submitEquivocationSlash_validator3_anchor_epoch3",
        "finalizeCheckpoint_epoch3_post_slash", "bridge_claim_epoch3_2500_W36USD",
        "enforceCutoverExit_validator5_no_pq_key", "guardian_slh_emergency_freeze", "anchorCoreRoot_epoch4",
    ]
    for lbl in positives:
        t = by.get(lbl)
        check(f"tx {lbl} status == 1", t is not None and t["status"] == 1,
              f"blk={t['blockNumber']} gas={t['gasUsed']} cd={t['calldataBytes']}B" if t else "missing")

    f1 = by["finalizeCheckpoint_epoch1_core1+2_sampled11+12"]
    check("epoch-1 finalize calldata carries individual PQ sigs (> 19,000 B)", f1["calldataBytes"] > 19000, f"{f1['calldataBytes']} B, 64 g/B floor {f1['calldataFloor64']}")
    g = by["guardian_slh_emergency_freeze"]
    check("guardian SLH-DSA-128s freeze calldata ~8,100 B", 8000 <= g["calldataBytes"] <= 8200, f"{g['calldataBytes']} B")

    negs = d["negativeChecks"]
    check("17/17 negative checks recorded", len(negs) == 17, f"got {len(negs)}")
    expected = {
        "NEG01_claim_before_finality": "CheckpointNotFinalized", "NEG02_bridge_double_claim": "TransferAlreadyClaimed",
        "NEG03_bridge_wrong_state_root": "CheckpointNotFinalized", "NEG04_equivocation_identical_hashes": "IdenticalBlockHashes",
        "NEG05_core_quorum_not_met": "CoreQuorumNotMet", "NEG06_sampled_quorum_not_met": "SampledQuorumNotMet",
        "NEG07_stale_core_merkle_proof": "InvalidCoreMerkleProof", "NEG08_tampered_core_pq_signature": "InvalidPqSignature",
        "NEG09_unsorted_core_signers": "UnsortedOrDuplicateSigner", "NEG10_tampered_sampled_pq_signature": "InvalidPqSignature",
        "NEG11_slashed_validator_vote": "ValidatorInactive", "NEG12_epoch1_already_finalized": "CheckpointAlreadyFinalized",
        "NEG13_bad_possession_proof": "InvalidPossessionProof", "NEG14_cutover_exit_before_cutover": "CutoverNotReached",
        "NEG15_register_pq_key_after_cutover": "CutoverPassed", "NEG16_bad_guardian_slh_signature": "InvalidGuardianSignature",
        "NEG17_finalize_while_frozen": "LightClientFrozen",
    }
    nb = {n["label"]: n for n in negs}
    for lbl, err in expected.items():
        n = nb.get(lbl)
        t = by.get(lbl)
        ok = n is not None and t is not None and t["status"] == 0 and n["expectedError"] == err and n["observedData"].startswith(n["selector"])
        check(f"{lbl} -> {err} ({n['selector'] if n else '?'})", ok)

    fs = d["finalState"]
    v = fs["validators"]
    check("validator 3 equivocation-slashed (slashed, exited, stake 0)", v["3"]["slashed"] and v["3"]["exited"] and v["3"]["stake"] == 0)
    check("validator 5 exited at cutover without PQ key", v["5"]["exited"] and not v["5"]["registered"])
    check("validators 1,2,4,11,12,13 registered & active", all(v[k]["registered"] and not v[k]["exited"] and not v[k]["slashed"] for k in ("1", "2", "4", "11", "12", "13")))
    cp = fs["checkpoints"]
    check("checkpoint epoch 1 finalized (coreStake 70, sampled 2)", cp["1"]["finalized"] and cp["1"]["coreStakeSigned"] == 70 and cp["1"]["sampledSigned"] == 2)
    check("checkpoint epoch 3 finalized post-slash (coreStake 70, sampled 2)", cp["3"]["finalized"] and cp["3"]["coreStakeSigned"] == 70 and cp["3"]["sampledSigned"] == 2)
    check("checkpoints epoch 2 & 4 not finalized", not cp["2"]["finalized"] and not cp["4"]["finalized"])
    check("post-slash core_root epoch 3 differs from epoch 1", fs["coreRootEpoch1"] != fs["coreRootEpoch3"])
    check("registry.lightClient == PQOrbitLightClient", fs["registryLightClient"].lower() == d["contracts"]["PQOrbitLightClient"].lower())
    check("light client frozen by guardian, guardianNonce == 1", fs["frozen"] is True and fs["guardianNonce"] == 1)
    b = fs["balancesW36USD"]
    check("W36USD conserved (500,000 + 496,500 + 3,500 = 1,000,000)", b["deployer"] == 500000 and b["bridge"] == 496500 and b["recipient"] == 3500 and b["total"] == 1000000, json.dumps(b))
    check("bridge claims 101 & 103 marked claimed", fs["claimed"]["101"] and fs["claimed"]["103"])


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
