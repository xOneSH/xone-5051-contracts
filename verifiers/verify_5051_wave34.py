#!/usr/bin/env python3
"""Zero-dependency Python 3 standalone verifier for Wave 34 on xOne 5051 (staged 2026-12-23).

Wave 34: Full 5-Precompile Calibrated PQ Suite (0x0114 ML-DSA-44, 0x0113 ML-DSA-65, 0x0026 ML-DSA-87,
0x0115 SLH-DSA-SHA2-128s, 0x0101 PQ_VERIFY) & Multi-Tier Post-Quantum Treasury Router.

Default mode (--rpc https://rpc.xone.sh/5051):
  replays the stored live hex test vectors from wave34_results_20261223.json:
  16 live cryptographic eth_calls (valid=1 / tampered=0 across the 4 direct precompiles and
  0x0101 x algIds 8, 2, 3, 4), 2 wrong-layout negative tests (0x0114, 0x0026),
  eth_getPqPrecompiles calibration check, GAP-13 admission check, manifest integrity.

Local mode (--rpc http://127.0.0.1:<port>):
  verifies deployed contracts, mock precompiles, all receipts, balances, nonces, key hashes,
  and 8/8 negative tests via eth_call@(blk-1).

Usage:
  python3 verify_5051_wave34.py
  python3 verify_5051_wave34.py --rpc http://127.0.0.1:18547
"""
import argparse
import hashlib
import json
import os
import sys
import time
import urllib.error
import urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
UA = "xOne-5051-Verifier/1.0"
LIVE_JSON = (os.path.join(HERE, "wave34_results_20261223.json") if os.path.exists(os.path.join(HERE, "wave34_results_20261223.json")) else os.path.join(HERE, "..", "deployments", "wave34.json"))
DRY_JSON = os.path.join(HERE, "wave34_results_20261223_localdryrun.json")


# ---- pure-Python Keccak-256 ----
_RC = [
    0x0000000000000001, 0x0000000000008082, 0x800000000000808A, 0x8000000080008000,
    0x000000000000808B, 0x0000000080000001, 0x8000000080008081, 0x8000000000008009,
    0x000000000000008A, 0x0000000000000088, 0x0000000080008009, 0x000000008000000A,
    0x000000008000808B, 0x800000000000008B, 0x8000000000008089, 0x8000000000008003,
    0x8000000000008002, 0x8000000000000080, 0x000000000000800A, 0x800000008000000A,
    0x8000000080008081, 0x8000000000008080, 0x0000000080000001, 0x8000000080008008,
]
_ROT = [[0, 36, 3, 41, 18], [1, 44, 10, 45, 2], [62, 6, 43, 15, 61], [28, 55, 25, 21, 56], [27, 20, 39, 8, 14]]
M64 = (1 << 64) - 1


def _rol(x, n):
    return ((x << n) | (x >> (64 - n))) & M64 if n else x


def _keccak_f(st):
    for rc in _RC:
        c = [st[x][0] ^ st[x][1] ^ st[x][2] ^ st[x][3] ^ st[x][4] for x in range(5)]
        dd = [c[(x - 1) % 5] ^ _rol(c[(x + 1) % 5], 1) for x in range(5)]
        for x in range(5):
            for y in range(5):
                st[x][y] ^= dd[x]
        b = [[0] * 5 for _ in range(5)]
        for x in range(5):
            for y in range(5):
                b[y][(2 * x + 3 * y) % 5] = _rol(st[x][y], _ROT[x][y])
        for x in range(5):
            for y in range(5):
                st[x][y] = b[x][y] ^ ((~b[(x + 1) % 5][y]) & b[(x + 2) % 5][y])
        st[0][0] ^= rc
    return st


def keccak256(data):
    rate = 136
    data = bytearray(data)
    data.append(0x01)
    while len(data) % rate:
        data.append(0)
    data[-1] ^= 0x80
    st = [[0] * 5 for _ in range(5)]
    for off in range(0, len(data), rate):
        blk = data[off:off + rate]
        for i in range(rate // 8):
            st[i % 5][i // 5] ^= int.from_bytes(blk[8 * i:8 * i + 8], "little")
        _keccak_f(st)
    return b"".join(st[i % 5][i // 5].to_bytes(8, "little") for i in range(4))[:32]



def sel(sig):
    return keccak256(sig.encode())[:4].hex()


def rpc_raw(url, method, params=None):
    payload = json.dumps({"jsonrpc": "2.0", "id": 1, "method": method, "params": params or []}).encode()
    req = urllib.request.Request(url, data=payload, headers={"Content-Type": "application/json", "User-Agent": UA})
    for i in range(10):
        try:
            with urllib.request.urlopen(req, timeout=60) as r:
                return json.loads(r.read().decode())
        except urllib.error.HTTPError as e:
            if e.code != 429:
                raise
            time.sleep(min(2 * (i + 1), 15))
    raise RuntimeError(f"RPC {method}: persistent HTTP 429")


def rpc(url, method, params=None):
    j = rpc_raw(url, method, params)
    if "error" in j:
        raise RuntimeError(f"RPC {method} error: {j['error']}")
    return j["result"]


def eth_call_int(url, to, data_hex, block="latest"):
    out = rpc(url, "eth_call", [{"to": to, "data": data_hex}, block])
    return int(out, 16) if out and out != "0x" else None


def call_word(url, to, sig, args_hex=""):
    return rpc(url, "eth_call", [{"to": to, "data": "0x" + sel(sig) + args_hex}, "latest"])


def revert_selector(url, to, data_hex, block, sender):
    r = rpc_raw(url, "eth_call", [{"to": to, "data": data_hex, "from": sender}, block])
    if "error" not in r:
        return None
    data = r["error"].get("data")
    if isinstance(data, dict):
        data = data.get("data")
    if isinstance(data, str) and data.startswith("0x") and len(data) >= 10:
        return "0x" + data[2:10]
    return None


passed = 0
failed = 0


def check(name, cond, detail=""):
    global passed, failed
    if cond:
        passed += 1
        print(f"  PASS  {name}" + (f"  [{detail}]" if detail else ""))
    else:
        failed += 1
        print(f"  FAIL  {name}" + (f"  [{detail}]" if detail else ""))


def addr_of(short):
    return "0x" + "0" * 36 + short[2:]


EXPECTED_LAYOUTS = {
    "0x0114": ("MLDSA44VERIFY", 8, 1312, 2420, "publicKey || message(32) || signature"),
    "0x0113": ("VERIFY_MLDSA65", 2, 1952, 3309, "publicKey || signature || message"),
    "0x0026": ("VERIFY_MLDSA87", 3, 2592, 4627, "message(32) || signature || publicKey"),
    "0x0115": ("VERIFY_SLHDSA_SHA2_128S", 4, 32, 7856, "publicKey || signature || message"),
}


def verify_live(url, live_json):
    print(f"\n--- Wave 34 live 5051 verification ({url}) ---")
    m = json.load(open(live_json))
    lp = m["live5051Probe"]

    cid = int(rpc(url, "eth_chainId"), 16)
    blk = int(rpc(url, "eth_blockNumber"), 16)
    cv = rpc(url, "web3_clientVersion")
    check("live chainId == 5051", cid == 5051, f"got {cid}")
    print(f"  info  clientVersion={cv} latestBlock={blk} ({hex(blk)}) recordedProbeBlock={lp['block']}")
    stage = rpc(url, "eth_getPqMigrationStage")
    check("live migration stage == stage4PurePq", stage.get("stage") == "stage4PurePq", str(stage.get("stage")))

    # Manifest integrity
    vecs = lp["liveTestVectors"]
    digest = hashlib.sha256(json.dumps(vecs, sort_keys=True).encode()).hexdigest()
    check("manifest integrity: liveTestVectors sha256 matches", digest == lp["liveTestVectorsSha256"], digest[:16] + "...")
    check("manifest integrity: wave == 34 and chainId == 5051", m["meta"].get("wave") == 34 and m["meta"].get("chainId") == 5051)
    check("manifest integrity: 8 stored vector groups (4 direct + 4 x 0x0101)", len(vecs) == 8, str(len(vecs)))
    alt = os.path.join(HERE, "wave34.json")
    if os.path.exists(alt):
        check("manifest integrity: wave34.json identical to dated live manifest",
              open(alt, "rb").read() == open(live_json, "rb").read())

    # Calibration
    pcs = {p["address"].lower(): p for p in rpc(url, "eth_getPqPrecompiles")}
    check("live eth_getPqPrecompiles lists all 5 PQ precompiles",
          all(addr_of(a) in pcs for a in list(EXPECTED_LAYOUTS) + ["0x0101"]), ",".join(sorted(a[-6:] for a in pcs)))
    for a, (name, alg, pkl, sigl, lay) in EXPECTED_LAYOUTS.items():
        p = pcs.get(addr_of(a), {})
        ok = (p.get("name") == name and int(p.get("algId", "0x0"), 16) == alg and int(p.get("publicKeyBytes", "0x0"), 16) == pkl
              and int(p.get("signatureBytes", "0x0"), 16) == sigl and p.get("input") == lay and p.get("gasIsPlaceholder") is False)
        check(f"calibration {a} {name}: algId={alg} pk={pkl} sig={sigl} layout '{lay}' gasIsPlaceholder=false", ok,
              f"baseGas={int(p.get('baseGas', '0x0'), 16)}")
    p101 = pcs.get(addr_of("0x0101"), {})
    check("calibration 0x0101 PQ_VERIFY ABI layout (residual GAP-04: gasIsPlaceholder recorded)",
          p101.get("name") == "PQ_VERIFY" and p101.get("input", "").startswith("abi.encode(uint256 schemeId"),
          f"gasIsPlaceholder={p101.get('gasIsPlaceholder')}")

    # Replay 16 live cryptographic eth_calls
    n = 0
    for key in sorted(vecs, key=lambda k: (k.startswith("0x0101"), k)):
        v = vecs[key]
        to = addr_of(v["precompile"])
        vb = bytes.fromhex(v["validInput"][2:])
        tb = bytes.fromhex(v["tamperedInput"][2:])
        if v["precompile"] == "0x0101":
            sid = int.from_bytes(vb[0:32], "big")
            layout_ok = sid == v["algId"] and len(vb) == len(tb)
        else:
            exp_len = {"0x0114": 3764, "0x0113": 5293, "0x0026": 7251, "0x0115": 7920}[v["precompile"]]
            layout_ok = len(vb) == exp_len and len(tb) == exp_len
        rv = eth_call_int(url, to, v["validInput"])
        rt = eth_call_int(url, to, v["tamperedInput"])
        n += 2
        check(f"replay {key}: valid==1", rv == 1 and layout_ok, f"got {rv}, {len(vb)} B")
        check(f"replay {key}: tampered==0", rt == 0, f"got {rt}")
    check("replayed 16 live cryptographic eth_calls", n == 16, str(n))

    for key, w in lp["wrongLayoutNegativeTests"].items():
        r = eth_call_int(url, addr_of(w["precompile"]), w["input"])
        check(f"wrong-layout negative {key}: pk||sig||msg returns 0", r == 0, f"got {r}")

    # GAP-13 check: recorded admission probes all rejected, and stage4 active
    adm = lp["admissionProbes"]
    blocked = all(isinstance(adm.get(k), dict) and "frozen" in str(adm[k].get("message", ""))
                  for k in ("type0x00_legacy", "type0x01_eip2930", "type0x02_eip1559", "type0x04_eip7702"))
    check("GAP-13: recorded admission probes for Types 0x00/0x01/0x02/0x04 all rejected (frozen)", blocked and lp["gap13Blocked"] is True)
    check("GAP-13: recorded live status consistent", m["meta"]["liveStatus"] == ("BLOCKED_BY_GAP13_STAGE4_FREEZE" if blocked else "READY"),
          m["meta"]["liveStatus"])
    check("recorded live probe 16/16 eth_call PASS", lp["liveEthCallPass"] == 16 and lp["liveEthCallCount"] == 16)
    check("recorded 8 live eth_estimateGas measurements", lp["liveEstimateGasCount"] == 8 and all(
        isinstance(x.get("estimateGas"), int) for x in lp["liveEstimateGas"].values()))


def verify_local(url, dry_json):
    print(f"\n--- Wave 34 local Anvil verification ({url}) ---")
    m = json.load(open(dry_json))
    cid = int(rpc(url, "eth_chainId"), 16)
    check("local chainId == 5051", cid == 5051, f"got {cid}")

    for a, n in m["mockPrecompileCodeBytes"].items():
        code = bytes.fromhex(rpc(url, "eth_getCode", [a, "latest"])[2:])
        check(f"mock precompile code at {a[-6:]}", len(code) == n and n > 0, f"{len(code)} B")

    for c in m["creates"]:
        code = bytes.fromhex(rpc(url, "eth_getCode", [c["address"], "latest"])[2:])
        check(f"contract {c['name']} @ {c['address']}", len(code) == c["runtimeBytes"] and "0x" + keccak256(code).hex() == c["runtimeKeccak256"],
              f"{len(code)} B")

    C = m["contracts"]
    vault, usd = C["PQTieredTreasuryVault"], C["W34USD"]
    tv = call_word(url, vault, "token()")
    vv = call_word(url, vault, "verifier()")
    check("vault.token == W34USD", tv[-40:].lower() == usd[2:].lower())
    check("vault.verifier == PQMultiTierVerifier", vv[-40:].lower() == C["PQMultiTierVerifier"][2:].lower())
    check("W34USD decimals == 6", int(call_word(url, usd, "decimals()"), 16) == 6)

    negs = 0
    for t in m["txs"]:
        rc = rpc(url, "eth_getTransactionReceipt", [t["tx"]])
        ok = (rc is not None and int(rc["status"], 16) == t["status"] and int(rc["blockNumber"], 16) == t["block"]
              and int(rc["gasUsed"], 16) == t["gasUsed"])
        if t.get("negId"):
            txo = rpc(url, "eth_getTransactionByHash", [t["tx"]])
            s = revert_selector(url, txo["to"], txo["input"], hex(t["block"] - 1), txo["from"])
            exp = "0x" + sel(t["expectedError"])
            good = ok and t["status"] == 0 and s == exp
            negs += 1 if good else 0
            check(f"{t['label']}", good, f"status={t['status']} blk={t['block']} sel={s} exp={exp} {t['expectedError']}")
        else:
            check(f"tx {t['label']}", ok and t["status"] == 1, f"blk={t['block']} gas={t['gasUsed']}")
    check("8/8 negative tests verified", negs == 8 and len(m["negativeTests"]) == 8, f"{negs}/8")
    check("negative test ids cover NEG-01..NEG-08", sorted(t["negId"] for t in m["negativeTests"]) == [f"NEG-0{i}" for i in range(1, 9)])

    fs = m["finalState"]
    for f in ("tier1PkHash", "tier2PkHash", "tier3PkHash", "guardianSlhPkHash"):
        got = call_word(url, vault, f + "()")
        check(f"vault.{f} == manifest", got.lower() == fs[f].lower(), got[:18] + "...")
    rot = m["pubkeyHashes"]["rotated"]
    check("rotated tier hashes == epoch-2 key hashes", all(fs[f + "PkHash"].lower() == rot[f].lower() for f in ("tier1", "tier2", "tier3")))
    check("guardian hash unchanged by rotation", fs["guardianSlhPkHash"].lower() == m["pubkeyHashes"]["initial"]["guardian"].lower())
    for f in ("tier1Nonce", "tier2Nonce", "tier3Nonce", "guardianNonce", "keyEpoch"):
        got = int(call_word(url, vault, f + "()"), 16)
        check(f"vault.{f} == {fs[f]}", got == fs[f], str(got))
    check("vault.frozen == false after rotation+unfreeze", int(call_word(url, vault, "frozen()"), 16) == (1 if fs["frozen"] else 0))
    check("frozen state recorded before rotation", m["states"]["frozen"]["frozen"] is True)
    check("keyEpoch advanced 1 -> 2", m["states"]["afterRotation"]["keyEpoch"] == 2)

    tot = 0
    for name in ("vault", "recipient1", "recipient2", "recipient3"):
        a = vault if name == "vault" else m["actors"][name]
        got = int(call_word(url, usd, "balanceOf(address)", a[2:].lower().rjust(64, "0")), 16)
        tot += got
        check(f"W34USD balance {name} == {fs['balances'][name]}", got == fs["balances"][name], str(got))
    check("W34USD conservation == minted 500,000", tot == fs["mintedToVault"] == int(call_word(url, usd, "totalSupply()"), 16), str(tot))
    for f in m["positiveFlows"]:
        rc = rpc(url, "eth_getTransactionReceipt", [f["tx"]])
        check(f"positive flow receipt ok: {f['label']}", rc is not None and int(rc["status"], 16) == 1 and f["recipientDelta"] == f["amount"])


def main():
    ap = argparse.ArgumentParser(description="Wave 34 standalone zero-dependency verifier")
    ap.add_argument("--rpc", default="https://rpc.xone.sh/5051")
    ap.add_argument("--live-json", default=LIVE_JSON)
    ap.add_argument("--dry-run-json", default=DRY_JSON)
    a = ap.parse_args()
    if "127.0.0.1" in a.rpc or "localhost" in a.rpc:
        verify_local(a.rpc, a.dry_run_json)
    else:
        verify_live(a.rpc, a.live_json)
    total = passed + failed
    print(f"\nSUMMARY: {passed}/{total} PASS ({failed} FAIL)")
    sys.exit(0 if failed == 0 and total > 0 else 1)


if __name__ == "__main__":
    main()
