#!/usr/bin/env python3
"""Zero-dependency Python 3 stdlib urllib verifier for Wave 48 on xOne 5051.
Usage:
  python3 verify_5051_wave48.py           # live 5051 RPC + manifest verification (default)
  python3 verify_5051_wave48.py --anvil   # local Anvil dry-run manifest verification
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
DEFAULT_MANIFEST = os.path.join(os.path.dirname(HERE), "deployments", "wave48.json")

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
    print(f"=== Wave 48 Live 5051 Verification ({rpc_url}) ===")
    m = json.load(open(manifest_path))
    live = m["live5051"]

    check("manifest wave == 48", m.get("wave") == 48, f"wave={m.get('wave')}")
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
    print("=== Wave 48 Local Anvil (Chain 5051) Dry-Run Manifest Verification ===")
    m = json.load(open(manifest_path))
    dr = m["dryRunAnvil5051"]
    s = dr["summary"]
    st = dr["finalState"]
    happy = dr["happyTransactions"]
    negs = dr["negativeReverts"]

    check("dry-run chainId == 5051", dr["chainId"] == 5051)
    check("layout-strict MockPQ48 etched at 5 PQ precompiles",
          dr["mockPrecompile"]["name"] == "MockPQ48" and dr["mockPrecompile"]["layoutStrict"] is True and len(dr["mockPrecompile"]["etchedAt"]) == 5)
    check("2 contracts deployed under 24,576 B EIP-170 cap",
          len(dr["contracts"]) == 2 and all(0 < c["runtimeBytes"] < 24576 for c in dr["contracts"].values()),
          ", ".join(f"{k}={v['runtimeBytes']}B" for k, v in dr["contracts"].items()))
    check(f"happyTxs == {s['happyTxs']}", s["happyTxs"] == len(happy) and s["happyTxs"] >= 30)
    check(f"negativeReverts >= 20 (actual {len(negs)})", s["negativeReverts"] == len(negs) and len(negs) >= 20)
    check("totalTxs == happy + negative", s["totalTxs"] == len(happy) + len(negs), f"total={s['totalTxs']}")
    check("all happy txs status == 1 and exact Floor64",
          all(t["status"] == 1 and t["floor64"] == 15000 + 64 * t["calldataBytes"] for t in happy))
    check("all negative reverts status == 0 with matched exact selector",
          all(r["status"] == 0 and r["matched"] is True and len(r["selector"]) == 10 for r in negs))
    check("negative selectors equal keccak(error)[:4]",
          all(keccak_selector(r["expectedError"]) == r["selector"] for r in negs))
    errs = {r["expectedError"] for r in negs}
    required = ["SchemeNotActive(uint8,uint8)", "SchemeSunset(uint8)", "NonZeroExposure(uint8,uint256)", "PositionHealthy(address,uint256,uint256)",
                "LeverageTooHigh(uint256,uint256)", "MarginUnsafe()", "InvalidPQSignature()", "InvalidEcdsaSignature()", "InvalidNonce()",
                "DeadlineExpired()", "WrongKeyHash()", "PriceJumpTooLarge(uint256,uint256)", "OracleSeqNotMonotonic(uint256,uint256)",
                "OracleAttestationStale()", "InvalidGuardianSignature()", "OnlyEngine()", "InvalidState(uint8,uint8)"]
    check("required negative classes all covered", all(e in errs for e in required), f"distinct errors={len(errs)}")

    labels = [t["label"] for t in happy]
    for needle in ("deploy:PQCryptoAgilityRegistry", "deploy:PQPerpMarginEngine", "oracle:MLDSA87_mark_2000.00_seq2_funding",
                   "open:ecdsaA_long_20_classical_ECDSA_0x01", "open:t44_long_10_MLDSA44_direct_0x0114", "open:t65_short_10_MLDSA65_direct_0x0113",
                   "open:t65u_long_10_MLDSA65_universal_0x0101", "open:t87_short_10_MLDSA87_direct_0x0026", "open:tslh_long_10_SLHDSA128s_direct_0x0115",
                   "guardian:SLHDSA128s_deprecateScheme_ECDSA_0x01", "rotate:ecdsaA_ECDSA_to_MLDSA65",
                   "reduce:ecdsaB_close_15_short_ECDSA_reduce_only_while_DEPRECATED", "guardian:SLHDSA128s_finalizeSunset_ECDSA_0x01",
                   "oracle:MLDSA87_mark_1840.00_seq3", "liquidate:permissionless_lev"):
        check(f"happy flow present: {needle}", any(l.startswith(needle) for l in labels))
    nl = [r["label"] for r in negs]
    for needle, err in (("ecdsaA_open_increase_after_ECDSA_deprecated", "SchemeNotActive(uint8,uint8)"),
                        ("finalizeSunset_ECDSA_while_exposure_30000", "NonZeroExposure(uint8,uint256)"),
                        ("post_sunset_ecdsaB_reduce_with_ECDSA_key", "SchemeSunset(uint8)"),
                        ("rotate_ecdsaA_without_proof_of_new_MLDSA65_key", "InvalidPQSignature()"),
                        ("liquidate_healthy_position", "PositionHealthy(address,uint256,uint256)")):
        check(f"negative present: {needle} -> {err}", any(needle in r["label"] and r["expectedError"] == err for r in negs))

    tts = dr["timeToSwap"]
    dep = next(t for t in happy if t["label"].startswith("guardian:SLHDSA128s_deprecateScheme"))
    sun = next(t for t in happy if t["label"].startswith("guardian:SLHDSA128s_finalizeSunset"))
    check("Time-to-Swap blocks: deprecate/sunset blocks match receipts",
          tts["deprecateBlock"] == dep["block"] and tts["sunsetBlock"] == sun["block"])
    check("Time-to-Swap blocksToSwap == sunsetBlock - deprecateBlock > 0",
          tts["blocksToSwap"] == tts["sunsetBlock"] - tts["deprecateBlock"] > 0,
          f"blocksToSwap={tts['blocksToSwap']} ({tts['deprecateBlock']} -> {tts['sunsetBlock']})")
    check("Time-to-Swap secondsToSwap == sunsetTimestamp - deprecateTimestamp > 0",
          tts["secondsToSwap"] == tts["sunsetTimestamp"] - tts["deprecateTimestamp"] > 0, f"secondsToSwap={tts['secondsToSwap']}")
    es = st["schemes"]["ECDSA"]
    check("final ECDSA scheme record SUNSET with matching Time-to-Swap and zero exposure",
          es["state"] == 3 and es["blocksToSwap"] == tts["blocksToSwap"] and es["secondsToSwap"] == tts["secondsToSwap"]
          and es["exposure"] == 0 and es["activeAccounts"] == 0)
    check("PQ schemes 1..4 remain ACTIVE", all(st["schemes"][k]["state"] == 1 for k in ("MLDSA44", "MLDSA65", "MLDSA87", "SLHDSA128S")))

    for a in dr["assertions"]:
        check(f"state assertion: {a['name']}", a["passed"] is True)
    check("stateAssertionsPassed == total", s["stateAssertionsPassed"] == s["stateAssertionsTotal"] == len(dr["assertions"]))

    L = st["ledger"]
    check("W48USD conservation invariant",
          L["totalDeposits"] == L["sumTraderCollateral"] + L["insuranceFund"] + L["protocolFees"] + L["totalLiquidatorRewards"]
          == sum(st["collateral"].values()) + L["insuranceFund"] + L["protocolFees"] + L["totalLiquidatorRewards"],
          f"totalDeposits={L['totalDeposits']}")
    tr = st["traders"]
    check("ecdsaA final scheme == 2 (ML-DSA-65) with rotated key hash and open position intact (size 15)",
          tr["ecdsaA"]["scheme"] == 2 and tr["ecdsaA"]["keyHash"].lower() == dr["keyHashes"]["ecdsaARotatedMLDSA65"].lower()
          and tr["ecdsaA"]["size"] == 15 * 10**6)
    check("ecdsaB closed via reduce-only exit", tr["ecdsaB"]["size"] == 0)
    check("lev position closed by liquidation with zero collateral", tr["lev"]["size"] == 0 and st["collateral"]["lev"] == 0)
    lq = dr["liquidation"]
    check("liquidator reward == 2.5% of liquidated notional and equals totalLiquidatorRewards",
          lq["liquidatorReward"] == lq["event"]["notional"] * 250 // 10000 == L["totalLiquidatorRewards"], f"reward={lq['liquidatorReward']}")
    check("counters totalRotations == 1, totalLiquidations == 1", st["totalRotations"] == 1 and st["totalLiquidations"] == 1)
    check("all trader key hashes are 32-byte values (no raw PQ pubkeys)",
          all(len(t["keyHash"]) == 66 and len(t["emergencyKeyHash"]) == 66 for t in tr.values()))

    cc = dr["calldataComparison"]
    keys = ("openEcdsa", "openMLDSA44", "openMLDSA65", "openMLDSA65Universal", "openMLDSA87", "openSLHDSA128s", "oracleMLDSA87",
            "deprecateEcdsa", "rotateEcdsaToMLDSA65", "reduceOnlyEcdsaClose", "finalizeSunsetEcdsa", "liquidate")
    check("calldata comparison records all engine paths", all(k in cc for k in keys))
    check("calldata comparison Floor64 consistent", all(cc[k]["floor64"] == 15000 + 64 * cc[k]["calldataBytes"] for k in keys))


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
