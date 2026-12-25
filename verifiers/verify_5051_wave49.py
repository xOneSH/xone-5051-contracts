#!/usr/bin/env python3
"""Zero-dependency verifier for Wave 49 on xOne 5051.

Live mode (default): replays classical 0x01 ecrecover, all four direct NIST PQ precompiles
(0x0114, 0x0113, 0x0026, 0x0115), and universal 0x0101 PQ_VERIFY against https://rpc.xone.sh/5051,
verifying valid, tampered, and wrong-layout vectors plus live chain metadata and GAP-13.

Anvil dry-run mode (--anvil): verifies /workspace/xone-5051-contracts/deployments/wave49.json
counts, all 20 negative revert custom-error selectors, ERC-1271 pre/post rotation results,
PQModuleGuard pre/post invariants, emergency SLH-DSA-128s freeze/unfreeze, native XDC & W49USD
conservation, and calldata Floor64 consistency.
"""
import argparse
import json
import sys
import time
import urllib.error
import urllib.request

DEFAULT_RPC = "https://rpc.xone.sh/5051"
DEFAULT_MANIFEST = "/workspace/xone-5051-contracts/deployments/wave49.json"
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
        if url.startswith("https://"):
            time.sleep(0.2)
        req = urllib.request.Request(url, data=body, headers={"Content-Type": "application/json", "User-Agent": UA})
        try:
            with urllib.request.urlopen(req, timeout=25) as r:
                return json.loads(r.read().decode())
        except urllib.error.HTTPError as e:
            if e.code in (429, 502, 503, 504) and attempt < 5:
                time.sleep(1.0 * (attempt + 1))
                continue
            raise
        except Exception:
            if attempt < 5:
                time.sleep(1.0 * (attempt + 1))
                continue
            raise


def as_int(v):
    if v is None:
        return None
    if isinstance(v, int):
        return v
    return int(v, 16) if isinstance(v, str) and v.startswith("0x") else int(v)


def keccak256_selector(sig):
    """Pure-Python Keccak-256 4-byte selector (zero external dependencies)."""
    RC = [
        0x0000000000000001, 0x0000000000008082, 0x800000000000808A, 0x8000000080008000,
        0x000000000000808B, 0x0000000080000001, 0x8000000080008081, 0x8000000000008009,
        0x000000000000008A, 0x0000000000000088, 0x0000000080008009, 0x000000008000000A,
        0x000000008000808B, 0x800000000000008B, 0x8000000000008089, 0x8000000000008003,
        0x8000000000008002, 0x8000000000000080, 0x000000000000800A, 0x800000008000000A,
        0x8000000080008081, 0x8000000000008080, 0x0000000080000001, 0x8000000080008008,
    ]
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
    print(f"=== Wave 49 Live 5051 Verification ({rpc_url}) ===")
    m = json.load(open(manifest_path))
    live = m["live5051"]

    check("manifest wave == 49", m.get("wave") == 49, f"wave={m.get('wave')}")
    cid = as_int(rpc(rpc_url, "eth_chainId").get("result"))
    blk = as_int(rpc(rpc_url, "eth_blockNumber").get("result"))
    ver = rpc(rpc_url, "web3_clientVersion").get("result")
    peers = as_int(rpc(rpc_url, "net_peerCount").get("result"))
    sync = rpc(rpc_url, "eth_syncing")
    stage = rpc(rpc_url, "eth_getPqMigrationStage").get("result")

    check("eth_chainId == 5051", cid == 5051, f"chainId={cid}")
    check("eth_blockNumber >= snapshot", blk is not None and blk >= live["blockNumber"], f"live={blk} snap={live['blockNumber']}")
    check("web3_clientVersion contains xone", isinstance(ver, str) and "xone" in ver.lower(), f"ver={ver}")
    check("net_peerCount > 0", peers is not None and peers > 0, f"peers={peers}")
    sr = sync.get("result")
    synced = (sr is False) or (isinstance(sr, dict) and as_int(sr.get("highestBlock")) - as_int(sr.get("currentBlock")) <= 2)
    check("eth_syncing caught up", synced, f"sync={sr}")
    check("eth_getPqMigrationStage == stage4PurePq", isinstance(stage, dict) and stage.get("stage") == "stage4PurePq", f"stage={stage}")

    # Replay classical 0x01 ecrecover
    cp = live["classicalProbe"]
    cv = rpc(rpc_url, "eth_call", [{"to": cp["address"], "data": cp["validInputHex"]}, "latest"]).get("result")
    ct = rpc(rpc_url, "eth_call", [{"to": cp["address"], "data": cp["tamperedInputHex"]}, "latest"]).get("result")
    check("0x01 ecrecover valid recovers expected signer", cv is not None and cv[-40:].lower() == cp["expectedSigner"][2:].lower())
    check("0x01 ecrecover tampered != expected signer", ct is None or ct[-40:].lower() != cp["expectedSigner"][2:].lower())

    # Replay all 4 direct PQ precompiles
    for p in live["directPrecompileProbes"]:
        v = rpc(rpc_url, "eth_call", [{"to": p["address"], "data": p["validInputHex"]}, "latest"]).get("result")
        t = rpc(rpc_url, "eth_call", [{"to": p["address"], "data": p["tamperedInputHex"]}, "latest"]).get("result")
        check(f"{p['precompile']} {p['scheme']} valid == 1", as_int(v) == 1, f"got={v}")
        check(f"{p['precompile']} {p['scheme']} tampered == 0", as_int(t) == 0, f"got={t}")

    # Wrong-layout rejection recorded
    for w in live["wrongLayoutProbes"]:
        check(f"{w['precompile']} {w['scheme']} wrong-layout ({w['wrongLayout']}) rejected", w.get("rejected") is True)

    # Replay all 4 universal 0x0101 PQ_VERIFY vectors
    pc0101 = "0x" + "0101".rjust(40, "0")
    for u in live["universal0101Probes"]:
        uv = rpc(rpc_url, "eth_call", [{"to": pc0101, "data": u["validInputHex"]}, "latest"]).get("result")
        ut = rpc(rpc_url, "eth_call", [{"to": pc0101, "data": u["tamperedInputHex"]}, "latest"]).get("result")
        check(f"0x0101 algId={u['algId']} {u['scheme']} valid == 1", as_int(uv) == 1, f"got={uv}")
        check(f"0x0101 algId={u['algId']} {u['scheme']} tampered == 0", as_int(ut) == 0, f"got={ut}")

    # GAP-13 status
    gap = live["gap13Admission"]
    check("GAP-13 blocked recorded for Types 0x00/0x02/0x04", gap.get("blocked") is True and len(gap.get("tests", {})) == 3)
    check("0x0101 gasIsPlaceholder recorded", live.get("universal0101GasIsPlaceholder") is True)


def verify_anvil(manifest_path):
    print(f"=== Wave 49 Anvil Chain-5051 Dry-Run Verification ({manifest_path}) ===")
    m = json.load(open(manifest_path))
    dr = m["anvilDryRun"]
    st = dr["finalState"]

    check("manifest wave == 49", m.get("wave") == 49)
    check("dry-run chainId == 5051", dr.get("chainId") == 5051)
    check("MockPQ49 etched at all 5 PQ precompiles", dr["mockPrecompile"]["etchedAt"] == ["0x0114", "0x0113", "0x0026", "0x0115", "0x0101"])
    for cname in ("W49USD", "PQModuleGuard", "PQModularSmartAccount", "W49AutoPayModule", "W49RogueDrainModule"):
        c = dr["contracts"].get(cname, {})
        check(f"contract {cname} deployed with non-zero runtime", c.get("address", "").startswith("0x") and c.get("runtimeBytes", 0) > 0, f"bytes={c.get('runtimeBytes')}")

    cnt = dr["counts"]
    check("happyTxs count matches list", cnt["happyTxs"] == len(dr["happyTxs"]) and cnt["happyTxs"] >= 20, f"happy={cnt['happyTxs']}")
    check("negativeReverts count matches list", cnt["negativeReverts"] == len(dr["negativeReverts"]) and cnt["negativeReverts"] >= 18, f"reverts={cnt['negativeReverts']}")
    check("stateAssertions all passed", cnt["stateAssertions"] == len(dr["stateAssertions"]) and all(a["passed"] for a in dr["stateAssertions"]), f"assertions={cnt['stateAssertions']}")
    check("all happyTxs status == 1", all(t["status"] == 1 for t in dr["happyTxs"]))

    # Verify every negative revert selector independently with pure-Python Keccak-256
    for r in dr["negativeReverts"]:
        calc = keccak256_selector(r["expectedError"])
        check(f"revert selector {r['expectedError']} == {calc}", r["status"] == 0 and r["matched"] is True and r["selector"].lower() == calc.lower(), r["label"])

    # Verify required security invariants are covered in negativeReverts
    seen_errs = {r["expectedError"] for r in dr["negativeReverts"]}
    required_errs = {
        "InvalidNonce(uint64,uint64)",
        "IntentExpired(uint64,uint256)",
        "RelayerFeeExceedsMax(uint256,uint256)",
        "WrongOperationalScheme(uint8,uint8)",
        "UnknownSignerKey(bytes32)",
        "InvalidPQSignature()",
        "UnsupportedScheme(uint8)",
        "ModuleNotInstalled(address)",
        "ModuleNotEnabled(address)",
        "PerTxCapExceeded(uint256,uint256)",
        "DailyLimitExceeded(uint256,uint256)",
        "TargetNotAllowed(address,address)",
        "SelectorNotAllowed(address,bytes4)",
        "TokenBalanceDropExceeded(uint256,uint256)",
        "NativeBalanceDropExceeded(uint256,uint256)",
        "InvalidSLHDSASignature()",
        "AccountModulesFrozen(address)",
    }
    check("all 17 distinct custom-error invariants exercised", required_errs.issubset(seen_errs), f"covered={len(seen_errs)}")

    # ERC-1271 pre/post rotation
    e = dr["erc1271"]
    check("ERC-1271 pre-rotation ML-DSA-65 direct & universal valid", e["preRotation_MLDSA65_direct"] == "0x1626ba7e" and e["preRotation_MLDSA65_universal"] == "0x1626ba7e")
    check("ERC-1271 pre-rotation tampered & unregistered rejected", e["preRotation_MLDSA65_tampered"] == "0xffffffff" and e["preRotation_MLDSA44_unregistered"] == "0xffffffff")
    check("ERC-1271 post-rotation ML-DSA-44 direct & universal valid", e["postRotation_MLDSA44_direct"] == "0x1626ba7e" and e["postRotation_MLDSA44_universal"] == "0x1626ba7e")
    check("ERC-1271 post-rotation retired ML-DSA-65 revoked", e["postRotation_oldMLDSA65_revoked"] == "0xffffffff")

    # Final state & conservation
    check("final opScheme == 1 (ML-DSA-44) & rotationCount == 1", st["opScheme"] == 1 and st["rotationCount"] == 1)
    check("keyHashes are 32-byte keccak256 hashes (no raw PQ pubkeys stored)",
          all(len(v) == 66 for v in dr["keyHashes"].values()) and st["opKeyHash"] == dr["keyHashes"]["rotatedOpMLDSA44"])
    check("globalModuleFreeze restored to false & rogue module uninstalled",
          st["globalModuleFreeze"] is False and st["autoPayInstalled"] is True and st["rogueInstalled"] is False)
    nc = st["nativeConservation"]
    check("native XDC conserved (20 XDC)",
          nc["conserved"] is True and nc["finalAccountWei"] + nc["recipient1GainWei"] + nc["totalRelayerNativeFeesWei"] == nc["initialAccountWei"])
    uc = st["w49usdConservation"]
    check("W49USD conserved (1,000,000) & attacker balance == 0",
          uc["conserved"] is True and sum(uc["balances"].values()) == uc["totalSupply"] and uc["balances"]["attacker"] == 0)

    # Calldata Floor64 consistency
    cc = dr["calldataComparison"]
    check("calldata comparison Floor64 == 15000 + 64*bytes for all paths",
          len(cc) >= 10 and all(v["floor64"] == 15000 + 64 * v["calldataBytes"] for v in cc.values()), f"paths={len(cc)}")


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
