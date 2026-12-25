#!/usr/bin/env python3
"""Zero-dependency Python 3 stdlib urllib verifier for Wave 46 on xOne 5051.
Usage:
  python3 verify_5051_wave46.py           # live 5051 RPC + manifest verification (default)
  python3 verify_5051_wave46.py --anvil   # local Anvil dry-run manifest verification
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
DEFAULT_MANIFEST = os.path.join(os.path.dirname(HERE), "deployments", "wave46.json")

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


def keccak_selector(sig):
    # Minimal pure-Python Keccak-256 (no third-party dependency) for custom-error selector checks.
    RC = [0x0000000000000001, 0x0000000000008082, 0x800000000000808A, 0x8000000080008000,
          0x000000000000808B, 0x0000000080000001, 0x8000000080008081, 0x8000000000008009,
          0x000000000000008A, 0x0000000000000088, 0x0000000080008009, 0x000000008000000A,
          0x000000008000808B, 0x800000000000008B, 0x8000000000008089, 0x8000000000008003,
          0x8000000000008002, 0x8000000000000080, 0x000000000000800A, 0x800000008000000A,
          0x8000000080008081, 0x8000000000008080, 0x0000000080000001, 0x8000000080008008]
    ROT = [[0, 36, 3, 41, 18], [1, 44, 10, 45, 2], [62, 6, 43, 15, 61], [28, 55, 25, 21, 56], [27, 20, 39, 8, 14]]
    M = (1 << 64) - 1

    def rol(x, n):
        return ((x << n) | (x >> (64 - n))) & M if n else x

    def f(st):
        for rc in RC:
            c = [st[x][0] ^ st[x][1] ^ st[x][2] ^ st[x][3] ^ st[x][4] for x in range(5)]
            d = [c[(x - 1) % 5] ^ rol(c[(x + 1) % 5], 1) for x in range(5)]
            for x in range(5):
                for y in range(5):
                    st[x][y] ^= d[x]
            b = [[0] * 5 for _ in range(5)]
            for x in range(5):
                for y in range(5):
                    b[y][(2 * x + 3 * y) % 5] = rol(st[x][y], ROT[x][y])
            for x in range(5):
                for y in range(5):
                    st[x][y] = b[x][y] ^ ((~b[(x + 1) % 5][y]) & b[(x + 2) % 5][y])
            st[0][0] ^= rc
        return st

    rate = 136
    msg = bytearray(sig.encode())
    msg.append(0x01)
    while len(msg) % rate != 0:
        msg.append(0)
    msg[-1] |= 0x80
    st = [[0] * 5 for _ in range(5)]
    for off in range(0, len(msg), rate):
        blk = msg[off:off + rate]
        for i in range(rate // 8):
            st[i % 5][i // 5] ^= int.from_bytes(blk[8 * i:8 * i + 8], "little")
        st = f(st)
    out = b"".join(st[i % 5][i // 5].to_bytes(8, "little") for i in range(4))
    return "0x" + out[:4].hex()


def verify_live(rpc_url, manifest_path):
    print(f"=== Wave 46 Live 5051 Verification ({rpc_url}) ===")
    m = json.load(open(manifest_path))
    live = m["live5051"]

    check("manifest wave == 46", m.get("wave") == 46, f"wave={m.get('wave')}")
    cid = as_int(rpc(rpc_url, "eth_chainId").get("result"))
    blk = as_int(rpc(rpc_url, "eth_blockNumber").get("result"))
    ver = rpc(rpc_url, "web3_clientVersion").get("result")
    peers = as_int(rpc(rpc_url, "net_peerCount").get("result"))
    sync = rpc(rpc_url, "eth_syncing")
    gp = as_int(rpc(rpc_url, "eth_gasPrice").get("result"))
    stg = rpc(rpc_url, "eth_getPqMigrationStage").get("result")
    pqs = rpc(rpc_url, "eth_getPqPrecompiles").get("result")

    check("eth_chainId == 5051 (0x13bb)", cid == 5051, f"chainId={cid}")
    check("eth_blockNumber >= manifest block", blk is not None and blk >= live["blockNumber"], f"live={blk}, manifest={live['blockNumber']}")
    check("web3_clientVersion non-empty", isinstance(ver, str) and "xone" in ver.lower(), f"ver={ver}")
    check("net_peerCount > 0", peers is not None and peers > 0, f"peers={peers}")
    check("eth_syncing responded", "result" in sync, f"syncing={sync.get('result')}")
    check("eth_gasPrice > 0", gp is not None and gp > 0, f"gasPriceWei={gp}")
    check("PQ migration stage == stage4PurePq", isinstance(stg, dict) and stg.get("stage") == "stage4PurePq", f"stage={stg.get('stage') if isinstance(stg, dict) else stg}")
    check("eth_getPqPrecompiles lists >= 5 entries", isinstance(pqs, list) and len(pqs) >= 5, f"count={len(pqs) if isinstance(pqs, list) else 0}")

    cp = live["classicalProbe"]
    ec_v = rpc(rpc_url, "eth_call", [{"to": cp["address"], "data": cp["validInputHex"]}, "latest"]).get("result")
    ec_t = rpc(rpc_url, "eth_call", [{"to": cp["address"], "data": cp["tamperedInputHex"]}, "latest"]).get("result")
    check("live 0x01 ecrecover valid recovers expected signer",
          isinstance(ec_v, str) and ec_v[-40:].lower() == cp["expectedSigner"][2:].lower(),
          f"recovered=0x{ec_v[-40:] if isinstance(ec_v, str) else ''}")
    check("live 0x01 ecrecover tampered != expected signer",
          isinstance(ec_t, str) and ec_t[-40:].lower() != cp["expectedSigner"][2:].lower())

    for p in live["directPrecompileProbes"]:
        v = as_int(rpc(rpc_url, "eth_call", [{"to": p["address"], "data": p["validInputHex"]}, "latest"]).get("result"))
        t = as_int(rpc(rpc_url, "eth_call", [{"to": p["address"], "data": p["tamperedInputHex"]}, "latest"]).get("result"))
        check(f"live {p['precompile']} {p['scheme']} valid == 1", v == 1, f"in={p['inputBytes']}B est={p['estimateGas']}")
        check(f"live {p['precompile']} {p['scheme']} tampered == 0", t == 0)

    for w in live["wrongLayoutProbes"]:
        check(f"manifest {w['precompile']} wrong-layout ({w['wrongLayout']}) rejected", w.get("rejected") is True)

    pc_0101 = "0x" + "0101".rjust(40, "0")
    for u in live["universal0101Probes"]:
        v = as_int(rpc(rpc_url, "eth_call", [{"to": pc_0101, "data": u["validInputHex"]}, "latest"]).get("result"))
        t = as_int(rpc(rpc_url, "eth_call", [{"to": pc_0101, "data": u["tamperedInputHex"]}, "latest"]).get("result"))
        check(f"live 0x0101 algId={u['algId']} {u['scheme']} valid == 1", v == 1, f"est={u['estimateGas']}")
        check(f"live 0x0101 algId={u['algId']} {u['scheme']} tampered == 0", t == 0)

    gap = live["gap13Admission"]
    check("GAP-13 admission tests recorded for Types 0x00/0x02/0x04",
          all(k in gap["tests"] for k in ("type_0x00_legacy", "type_0x02_eip1559", "type_0x04_eip7702")))
    for k, v in gap["tests"].items():
        msg = (v.get("error") or {}).get("message", "")
        check(f"GAP-13 {k} frozen error recorded", "frozen" in msg.lower(), msg)


def verify_anvil(manifest_path):
    print("=== Wave 46 Local Anvil (Chain 5051) Dry-Run Manifest Verification ===")
    m = json.load(open(manifest_path))
    dr = m["dryRunAnvil5051"]
    s = dr["summary"]
    st = dr["finalState"]
    happy = dr["happyTransactions"]
    negs = dr["negativeReverts"]

    check("dry-run chainId == 5051", dr["chainId"] == 5051)
    check("layout-strict MockPQ46 etched at 5 PQ precompiles",
          dr["mockPrecompile"]["layoutStrict"] is True and len(dr["mockPrecompile"]["etchedAt"]) == 5)
    check("3 contracts deployed under 24,576 B EIP-170 cap",
          len(dr["contracts"]) == 3 and all(0 < c["runtimeBytes"] < 24576 for c in dr["contracts"].values()),
          ", ".join(f"{k}={v['runtimeBytes']}B" for k, v in dr["contracts"].items()))
    check(f"happyTxs == {s['happyTxs']}", s["happyTxs"] == len(happy) and s["happyTxs"] >= 15)
    check(f"negativeReverts >= 20 (actual {len(negs)})", s["negativeReverts"] == len(negs) and len(negs) >= 20)
    check("totalTxs == happy + negative", s["totalTxs"] == len(happy) + len(negs), f"total={s['totalTxs']}")
    check("all happy txs status == 1 and exact Floor64",
          all(t["status"] == 1 and t["floor64"] == 15000 + 64 * t["calldataBytes"] for t in happy))
    check("all negative reverts status == 0 with matched exact selector",
          all(r["status"] == 0 and r["matched"] is True and len(r["selector"]) == 10 for r in negs))
    check("negative selectors equal keccak(error)[:4]",
          all(keccak_selector(r["expectedError"]) == r["selector"] for r in negs))
    errs = {r["expectedError"] for r in negs}
    required = ["WrongKeyHash()", "InvalidPQSignature()", "HandoffExpired()", "NoPendingHandoff()", "InvalidScheme()",
                "RoutineLimitExceeded()", "InsufficientThreshold()", "DuplicateSigner()", "SigBudgetExceeded()", "InvalidNonce()"]
    check("required negative classes all covered", all(e in errs for e in required), f"distinct errors={len(errs)}")

    labels = [t["label"] for t in happy]
    for needle in ("routine:MLDSA65", "handoff:cancel", "handoff:propose#3_repropose", "handoff:accept", "routine:MLDSA44", "threshold:2of3", "limit:2of3"):
        check(f"happy flow present: {needle}", any(l.startswith(needle) for l in labels))

    ec = {c["label"]: c["result"] for c in dr["erc1271Calls"]}
    check("ERC-1271 pre-handoff ML-DSA-65 valid", ec.get("erc1271:MLDSA65_pre_handoff_valid") == "0x1626ba7e")
    check("ERC-1271 post-handoff ML-DSA-44 valid (continuity)", ec.get("erc1271:MLDSA44_post_handoff_valid") == "0x1626ba7e")
    check("ERC-1271 old ML-DSA-65 key rejected after handoff", ec.get("erc1271:MLDSA44_post_handoff_old_MLDSA65_key") == "0xffffffff")

    for a in dr["assertions"]:
        check(f"state assertion: {a['name']}", a["passed"] is True)
    check("stateAssertionsPassed == total", s["stateAssertionsPassed"] == s["stateAssertionsTotal"] == len(dr["assertions"]))

    check("W46USD conservation invariant",
          st["w46UsdVault"] + st["w46UsdRoutineRecipient"] + st["w46UsdDest1"] + st["w46UsdDest2"] == st["w46UsdTotalSupply"],
          f"totalSupply={st['w46UsdTotalSupply']}")
    check("native conservation invariant (10 XDC)",
          st["nativeVaultWei"] + st["nativeDest1Wei"] + st["nativeDest2Wei"] + st["nativeRoutineRecipientWei"] == 10 * 10**18)
    check("active scheme after handoff == 1 (ML-DSA-44)", st["activeScheme"] == 1)
    check("active key hash, profile hash & guardian hashes are 32-byte values",
          len(st["activeKeyHash"]) == 66 and len(st["activeProfileHash"]) == 66 and all(len(h) == 66 for h in st["guardianKeyHashes"]))
    check("per-guardian signature usage within maxSigBudget",
          all(u <= dr["params"]["maxSigBudget"] for u in st["sigUsed"]), f"sigUsed={st['sigUsed']}")

    cc = dr["calldataComparison"]
    check("calldata comparison records ML-DSA-44, ML-DSA-65 and 2-of-3 SLH-DSA-128s",
          all(k in cc for k in ("routineMLDSA44", "routineMLDSA65", "threshold2of3SLHDSA128s")))
    check("calldata comparison Floor64 consistent",
          all(cc[k]["floor64"] == 15000 + 64 * cc[k]["calldataBytes"] for k in ("routineMLDSA44", "routineMLDSA65", "threshold2of3SLHDSA128s")))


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
