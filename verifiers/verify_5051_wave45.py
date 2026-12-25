#!/usr/bin/env python3
"""Zero-dependency Python 3 stdlib urllib verifier for Wave 45 on xOne 5051.
Usage:
  python3 verify_5051_wave45.py           # live 5051 RPC + manifest verification (default)
  python3 verify_5051_wave45.py --anvil   # local Anvil dry-run manifest verification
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
DEFAULT_MANIFEST = os.path.join(os.path.dirname(HERE), "deployments", "wave45.json")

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
            time.sleep(0.2)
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


def verify_live(rpc_url, manifest_path):
    print(f"=== Wave 45 Live 5051 Verification ({rpc_url}) ===")
    m = json.load(open(manifest_path))
    live = m["live5051"]

    check("manifest wave == 45", m.get("wave") == 45, f"wave={m.get('wave')}")
    cid = as_int(rpc(rpc_url, "eth_chainId").get("result"))
    blk = as_int(rpc(rpc_url, "eth_blockNumber").get("result"))
    ver = rpc(rpc_url, "web3_clientVersion").get("result")
    peers = as_int(rpc(rpc_url, "net_peerCount").get("result"))
    stg = rpc(rpc_url, "eth_getPqMigrationStage").get("result")
    pqs = rpc(rpc_url, "eth_getPqPrecompiles").get("result")

    check("eth_chainId == 5051 (0x13bb)", cid == 5051, f"chainId={cid}")
    check("eth_blockNumber >= manifest block", blk is not None and blk >= live["blockNumber"], f"live={blk}, manifest={live['blockNumber']}")
    check("web3_clientVersion non-empty", isinstance(ver, str) and "xone" in ver.lower(), f"ver={ver}")
    check("net_peerCount > 0", peers is not None and peers > 0, f"peers={peers}")
    check("eth_getPqMigrationStage returned", isinstance(stg, dict) and stg.get("stage") == "stage4PurePq", f"stage={stg.get('stage') if isinstance(stg, dict) else stg}")
    check("eth_getPqPrecompiles lists >= 5 entries", isinstance(pqs, list) and len(pqs) >= 5, f"count={len(pqs) if isinstance(pqs, list) else 0}")

    # Replay 0x01 classical ecrecover
    cp = live["classicalProbe"]
    ec_v = rpc(rpc_url, "eth_call", [{"to": cp["address"], "data": cp["validInputHex"]}, "latest"]).get("result")
    ec_t = rpc(rpc_url, "eth_call", [{"to": cp["address"], "data": cp["tamperedInputHex"]}, "latest"]).get("result")
    check("live 0x01 ecrecover valid recovers expected signer",
          isinstance(ec_v, str) and ec_v[-40:].lower() == cp["expectedSigner"][2:].lower(),
          f"recovered=0x{ec_v[-40:] if isinstance(ec_v, str) else ''}")
    check("live 0x01 ecrecover tampered != expected signer",
          isinstance(ec_t, str) and ec_t[-40:].lower() != cp["expectedSigner"][2:].lower())

    # Replay all 4 direct NIST PQ precompiles
    for p in live["directPrecompileProbes"]:
        v = as_int(rpc(rpc_url, "eth_call", [{"to": p["address"], "data": p["validInputHex"]}, "latest"]).get("result"))
        t = as_int(rpc(rpc_url, "eth_call", [{"to": p["address"], "data": p["tamperedInputHex"]}, "latest"]).get("result"))
        check(f"live {p['precompile']} {p['scheme']} valid == 1", v == 1, f"in={p['inputBytes']}B est={p['estimateGas']}")
        check(f"live {p['precompile']} {p['scheme']} tampered == 0", t == 0)

    # Check wrong-layout rejection recorded
    for w in live["wrongLayoutProbes"]:
        check(f"manifest {w['precompile']} wrong-layout ({w['wrongLayout']}) rejected", w.get("rejected") is True)

    # Replay all 4 universal 0x0101 PQ_VERIFY entries
    pc_0101 = "0x" + "0101".rjust(40, "0")
    for u in live["universal0101Probes"]:
        v = as_int(rpc(rpc_url, "eth_call", [{"to": pc_0101, "data": u["validInputHex"]}, "latest"]).get("result"))
        t = as_int(rpc(rpc_url, "eth_call", [{"to": pc_0101, "data": u["tamperedInputHex"]}, "latest"]).get("result"))
        check(f"live 0x0101 algId={u['algId']} {u['scheme']} valid == 1", v == 1, f"est={u['estimateGas']}")
        check(f"live 0x0101 algId={u['algId']} {u['scheme']} tampered == 0", t == 0)

    # Verify GAP-13 admission evidence recorded
    gap = live["gap13Admission"]
    check("GAP-13 admission tests recorded for Types 0x00/0x02/0x04",
          all(k in gap["tests"] for k in ("type_0x00_legacy", "type_0x02_eip1559", "type_0x04_eip7702")))
    for k, v in gap["tests"].items():
        msg = (v.get("error") or {}).get("message", "")
        check(f"GAP-13 {k} frozen error recorded", "frozen" in msg.lower(), msg)


def verify_anvil(manifest_path):
    print("=== Wave 45 Local Anvil (Chain 5051) Dry-Run Manifest Verification ===")
    m = json.load(open(manifest_path))
    dr = m["dryRunAnvil5051"]
    s = dr["summary"]
    st = dr["finalState"]

    check("dry-run chainId == 5051", dr["chainId"] == 5051)
    check("3 contracts deployed under 24,576 B EIP-170 cap",
          len(dr["contracts"]) == 3 and all(0 < c["runtimeBytes"] < 24576 for c in dr["contracts"].values()),
          ", ".join(f"{k}={v['runtimeBytes']}B" for k, v in dr["contracts"].items()))
    check("happyTxs == 22", s["happyTxs"] == 22 and len(dr["happyTransactions"]) == 22)
    check("negativeReverts >= 20 (actual 25)", s["negativeReverts"] == 25 and len(dr["negativeReverts"]) == 25)
    check("all 22 happy txs status == 1 and exact Floor64",
          all(t["status"] == 1 and t["floor64"] == 15000 + 64 * t["calldataBytes"] for t in dr["happyTransactions"]))
    check("all 25 negative reverts status == 0 with matched exact selector",
          all(r["status"] == 0 and r["matched"] is True and len(r["selector"]) == 10 for r in dr["negativeReverts"]))

    for a in dr["assertions"]:
        check(f"state assertion: {a['name']}", a["passed"] is True)

    check("W45USD conservation invariant",
          st["w45UsdVault"] + st["w45UsdPayoutRecipient"] + st["w45UsdDest1"] + st["w45UsdDest2"] == st["w45UsdTotalSupply"],
          f"totalSupply={st['w45UsdTotalSupply']}")
    check("stored commitment & guardianKeyHash are 32-byte keccak hashes",
          len(st["storedCommitment"]) == 66 and len(st["storedGuardianKeyHash"]) == 66)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--rpc", default=DEFAULT_RPC)
    ap.add_argument("--manifest", default=DEFAULT_MANIFEST)
    ap.add_argument("--anvil", action="store_true")
    args = ap.parse_args()

    if args.anvil:
        verify_anvil(args.manifest)
    else:
        verify_live(args.rpc, args.manifest)

    print(f"\nSUMMARY: {passed} PASS, {failed} FAIL")
    sys.exit(0 if failed == 0 else 1)


if __name__ == "__main__":
    main()
