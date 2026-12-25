#!/usr/bin/env python3
"""Zero-dependency Python 3 urllib verifier for Wave 44 on xOne 5051.
Usage:
  python3 verify_5051_wave44.py           # live 5051 RPC verification (default)
  python3 verify_5051_wave44.py --anvil   # local Anvil dry-run artifact verification
"""
import argparse
import json
import os
import sys
import time
import urllib.error
import urllib.request

DEFAULT_RPC = "https://rpc.xone.sh/5051"
UA = "xOne-5051-Verifier/1.0"
HERE = os.path.dirname(os.path.abspath(__file__))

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
    if v is None:
        return None
    if isinstance(v, int):
        return v
    return int(v, 16) if isinstance(v, str) and v.startswith("0x") else int(v)


def verify_live(rpc_url):
    print(f"=== Wave 44 Live 5051 Verification ({rpc_url}) ===")
    live = json.load(open(os.path.join(HERE, "wave44.json")))
    ev = json.load(open(os.path.join(HERE, "wave44_blocked_admission_evidence.json")))

    cid = as_int(rpc(rpc_url, "eth_chainId").get("result"))
    blk = as_int(rpc(rpc_url, "eth_blockNumber").get("result"))
    ver = rpc(rpc_url, "web3_clientVersion").get("result")
    stg = rpc(rpc_url, "eth_getPqMigrationStage").get("result")
    pqs = rpc(rpc_url, "eth_getPqPrecompiles").get("result")

    check("live chainId == 5051", cid == 5051, f"cid={cid}")
    check("live blockNumber >= recorded block", blk is not None and blk >= live["blockNumber"], f"now={blk} rec={live['blockNumber']}")
    check("web3_clientVersion non-empty", isinstance(ver, str) and len(ver) > 0, f"ver={ver}")
    check("eth_getPqMigrationStage returns stage4PurePq", isinstance(stg, dict) and stg.get("stage") == "stage4PurePq", f"stage={stg.get('stage') if isinstance(stg, dict) else stg}")
    check("eth_getPqPrecompiles returns >= 4 entries", isinstance(pqs, list) and len(pqs) >= 4, f"count={len(pqs) if isinstance(pqs, list) else 0}")

    for p in live["precompileProbes"]:
        addr = p["address"]
        v = rpc(rpc_url, "eth_call", [{"to": addr, "data": p["validInputHex"]}, "latest"]).get("result")
        t = rpc(rpc_url, "eth_call", [{"to": addr, "data": p["tamperedInputHex"]}, "latest"]).get("result")
        est = as_int(rpc(rpc_url, "eth_estimateGas", [{"from": "0x1111111111111111111111111111111111111111", "to": addr, "data": p["validInputHex"]}]).get("result"))
        check(f"{p['precompile']} {p['scheme']} live valid == 1", as_int(v) == 1)
        check(f"{p['precompile']} {p['scheme']} live tampered == 0", as_int(t) == 0)
        check(f"{p['precompile']} {p['scheme']} estimateGas >= 64*B floor", est is not None and est >= p["calldataFloor64"], f"est={est} floor={p['calldataFloor64']}")
        check(f"{p['precompile']} {p['scheme']} recorded est == dummy EOA", p["estimateGas"] == p["dummyEoaSameLengthEstimateGas"], f"est={p['estimateGas']}")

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
        err = ev.get("probes", {}).get(k, {}).get("error")
        check(f"GAP-13 {k} rejected with -32000", isinstance(err, dict) and err.get("code") == -32000, f"msg={err.get('message') if isinstance(err, dict) else err}")


def find_tx(txs, label):
    for t in txs:
        if t["label"] == label:
            return t
    return None


def verify_anvil():
    print("=== Wave 44 Local Anvil Dry-Run Verification ===")
    loc = json.load(open(os.path.join(HERE, "wave44_results_20261224_localdryrun.json")))
    txs = loc["transactions"]
    s = loc["summary"]

    check("chainId == 5051", loc["chainId"] == 5051)
    check("5 core contracts deployed", len(loc["contracts"]) == 5)
    check("totalTxs == len(transactions)", s["totalTxs"] == len(txs), f"total={s['totalTxs']}")
    check("happyTxs == 20", s["happyTxs"] == 20, f"happy={s['happyTxs']}")
    check("negativeReverts >= 20 (exact 28)", s["negativeReverts"] == 28, f"neg={s['negativeReverts']}")
    check("all state assertions passed", s["stateAssertionsPassed"] == s["stateAssertionsTotal"] == 22)

    for a in loc["assertions"]:
        check(f"state assertion: {a['description']}", a["passed"] is True)

    required = {
        "POS_bindAccount": None,
        "POS_mint_10000_W44USD_to_account": None,
        "POS_registerSession_A_MLDSA44_payout": None,
        "POS_registerSession_B_MLDSA65_rebalance": None,
        "POS_SessionA_epoch1_payout_400": None,
        "POS_SessionA_epoch1_payout_500": None,
        "POS_SessionA_epoch2_payout_300": None,
        "POS_SessionA_epoch2_payout_100_maxUses4": None,
        "POS_SessionB_MLDSA65_rebalance_1500": None,
        "POS_root_MLDSA87_revokeSession_A": None,
        "POS_SessionB_MLDSA65_rebalance_1000_after_A_revoked": None,
        "POS_cold_SLHDSA128s_emergencyFreezeAll": None,
        "POS_cold_SLHDSA128s_rootEmergencySweep_6200": None,
        "NEG-01_registerSession_wrong_root_key_hash": "RootKeyHashMismatch",
        "NEG-02_registerSession_tampered_root_sig": "InvalidRootSignature",
        "NEG-03_registerSession_wrong_root_sig_length": "InvalidSignatureLength",
        "NEG-04_registerSession_invalid_scheme": "UnsupportedSessionScheme",
        "NEG-05_registerSession_invalid_cap_config": "InvalidCapConfig",
        "NEG-06_registerSession_duplicate_sessionId": "SessionAlreadyExists",
        "NEG-07_registerSession_wrong_admin_nonce": "InvalidAdminNonce",
        "NEG-08_execute_unlisted_target": "TargetNotAllowed",
        "NEG-09_execute_disallowed_selector": "SelectorNotAllowed",
        "NEG-10_execute_perTxCap_exceeded_600": "PerTxCapExceeded",
        "NEG-11_execute_epochCap_exceeded_200_after_900": "EpochCapExceeded",
        "NEG-12_execute_tampered_MLDSA44_sig": "InvalidSessionSignature",
        "NEG-13_execute_wrong_session_pubkey_hash": "SessionKeyHashMismatch",
        "NEG-14_execute_expired_deadline": "ExecutionExpired",
        "NEG-15_execute_replay_stale_sessionNonce": "InvalidSessionNonce",
        "NEG-16_execute_session_not_yet_valid": "SessionNotYetValid",
        "NEG-17_execute_session_expired_validUntil": "SessionExpired",
        "NEG-18_execute_maxUses_exceeded_SessionA": "MaxUsesExceeded",
        "NEG-19_execute_revoked_SessionA": "SessionRevokedError",
        "NEG-20_revokeSession_already_revoked": "SessionAlreadyRevoked",
        "NEG-21_sweep_before_globalFreeze": "FreezeRequiredForSweep",
        "NEG-22_emergencyFreezeAll_wrong_cold_key_hash": "ColdKeyHashMismatch",
        "NEG-23_emergencyFreezeAll_tampered_SLH_sig": "InvalidColdSignature",
        "NEG-24_execute_SessionB_after_globalFreeze": "GlobalFreezeActive",
        "NEG-25_registerSession_after_globalFreeze": "GlobalFreezeActive",
        "NEG-26_sweep_tampered_SLH_sig": "InvalidColdSignature",
        "NEG-27_sweep_nothing_to_sweep": "NothingToSweep",
        "NEG-28_registry_direct_consume_unauthorized_caller": "OnlyBoundAccount",
    }

    for label, err in required.items():
        t = find_tx(txs, label)
        if err is None:
            check(f"scenario OK: {label}", t is not None and t["status"] == 1)
        else:
            check(f"scenario REV({err}): {label}", t is not None and t["status"] == 0 and t["actualError"] == err and t["errorSelector"] is not None,
                  f"sel={t['errorSelector'] if t else None}")

    # Ordering invariants
    t_ep1_cap = find_tx(txs, "NEG-11_execute_epochCap_exceeded_200_after_900")
    t_ep2_ok = find_tx(txs, "POS_SessionA_epoch2_payout_300")
    t_rev_a = find_tx(txs, "POS_root_MLDSA87_revokeSession_A")
    t_b_after_rev = find_tx(txs, "POS_SessionB_MLDSA65_rebalance_1000_after_A_revoked")
    t_freeze = find_tx(txs, "POS_cold_SLHDSA128s_emergencyFreezeAll")
    t_sweep = find_tx(txs, "POS_cold_SLHDSA128s_rootEmergencySweep_6200")

    check("epoch rollover: epoch2 payout succeeds after epoch1 cap hit", t_ep1_cap["index"] < t_ep2_ok["index"])
    check("selective revocation: Session B succeeds after Session A revoked", t_rev_a["index"] < t_b_after_rev["index"])
    check("cold recovery sequence: freeze precedes sweep", t_freeze["index"] < t_sweep["index"])

    for op_k, op in loc["metrics"]["opsByScheme"].items():
        check(f"metric {op_k}: floor64 == 15000 + 64*B", op["floor64Gas5051"] == 15000 + 64 * op["calldataBytes"],
              f"cd={op['calldataBytes']}B floor={op['floor64Gas5051']} anvil={op['gasUsedAnvil']}")
        check(f"metric {op_k}: EIP-7623 floor binds (floor64 > Anvil exec gas)", op["floor64Gas5051"] > op["gasUsedAnvil"])

    fs = loc["finalState"]
    check("finalState token conservation == 10,000 W44USD",
          fs["accountBalance"] + fs["recipient1Balance"] + fs["targetVaultBalance"] + fs["coldVaultBalance"] == fs["totalSupply"] == 10_000 * 10**6)
    check("finalState coldVault recovered 6,200 W44USD", fs["coldVaultBalance"] == 6_200 * 10**6)
    check("finalState globalFreeze == True and unlistedDrainCount == 0", fs["globalFreeze"] is True and fs["unlistedDrainCount"] == 0)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--anvil", action="store_true", help="Verify local Anvil dry-run artifacts")
    ap.add_argument("--rpc", default=DEFAULT_RPC, help="Live RPC endpoint")
    args = ap.parse_args()
    if args.anvil:
        verify_anvil()
    else:
        verify_live(args.rpc)
    print(f"\nSUMMARY: {passed}/{passed + failed} PASSED, {failed} FAILED")
    sys.exit(0 if failed == 0 else 1)


if __name__ == "__main__":
    main()
