#!/usr/bin/env python3
"""Zero-dependency Python 3 standalone verifier for Wave 33 on https://rpc.xone.sh/5051 (2026-12-24).

Wave 33: Private Post-Quantum Account Abstraction — Unlinkable Policy-Authorized PQ Accounts
(EIP-8141 + EIP-8288 Readiness on xOne 5051)

Modes:
1. Live 5051 probe (default --rpc https://rpc.xone.sh/5051):
   - Verifies chainId == 5051, eth_getPqMigrationStage, eth_getPqPrecompiles calibrated gas
     (0x0113 = 20,000, 0x0115 = 105,000, gasIsPlaceholder == false),
     live read-only eth_call on BN254 0x06/0x07/0x08, and reports GAP-13 admission block.
   - If --dry-run-json is also supplied, validates the recorded dry-run manifest schema,
     unlinkability invariants, balance conservation, and 8/8 negative revert selectors.
2. Live local Anvil verification (--rpc http://127.0.0.1:18546 --dry-run-json <path>):
   - Re-queries every deployed contract bytecode, zero mutable storage slots (0..5) on
     Account A & Account B, all 20 tx receipts, all 8 eth_call@(blk-1) custom error selectors,
     registry epoch/root/nullifiers, and final W33USD + native XDC balances.

Usage:
  python3 verify_5051_wave33.py [--rpc URL] [--dry-run-json PATH]
"""
import argparse
import json
import os
import sys
import urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
UA = "xOne-5051-Verifier/1.0"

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


def pad_addr(a):
    return a.lower().replace("0x", "").rjust(64, "0")


def pad_b32(h):
    return h.lower().replace("0x", "").rjust(64, "0")


def u256_hex(v):
    return hex(v)[2:].rjust(64, "0")


def rpc_raw(url, method, params=None):
    payload = json.dumps({"jsonrpc": "2.0", "id": 1, "method": method, "params": params or []}).encode()
    req = urllib.request.Request(url, data=payload, headers={"Content-Type": "application/json", "User-Agent": UA})
    with urllib.request.urlopen(req, timeout=60) as r:
        return json.loads(r.read().decode())


def rpc(url, method, params=None):
    j = rpc_raw(url, method, params)
    if "error" in j:
        raise RuntimeError(f"RPC {method} error: {j['error']}")
    return j["result"]


def eth_call_bytes(url, to, data_hex, block="latest"):
    o = {"to": to, "data": "0x" + data_hex.replace("0x", "")}
    return bytes.fromhex(rpc(url, "eth_call", [o, block])[2:])


def revert_selector(url, to, data_hex, block, sender):
    o = {"to": to, "data": data_hex, "from": sender}
    r = rpc_raw(url, "eth_call", [o, block])
    if "error" not in r:
        return None, "unexpected_success"
    err = r["error"]
    data = err.get("data")
    if isinstance(data, dict):
        data = data.get("data")
    if isinstance(data, str) and data.startswith("0x") and len(data) >= 10:
        return "0x" + data[2:10], err.get("message")
    return None, err.get("message")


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


def verify_live_5051_read_only(url):
    print(f"\n--- Live 5051 Read-Only Verification ({url}) ---")
    cid = int(rpc(url, "eth_chainId"), 16)
    blk = int(rpc(url, "eth_blockNumber"), 16)
    cv = rpc(url, "web3_clientVersion")
    check("live chainId == 5051", cid == 5051, f"got {cid}")
    print(f"  info  clientVersion={cv} latestBlock={blk} ({hex(blk)})")

    stage = rpc(url, "eth_getPqMigrationStage")
    check("live eth_getPqMigrationStage returned", "stage" in stage, f"stage={stage.get('stage')}")

    precompiles = rpc(url, "eth_getPqPrecompiles")
    pmap = {p["address"].lower(): p for p in precompiles}
    p113 = pmap.get("0x0000000000000000000000000000000000000113", {})
    p115 = pmap.get("0x0000000000000000000000000000000000000115", {})
    check(
        "live 0x0113 VERIFY_MLDSA65 calibrated (20,000 gas, gasIsPlaceholder=false)",
        int(p113.get("baseGas", "0x0"), 16) == 20000 and p113.get("gasIsPlaceholder") is False,
        f"baseGas={p113.get('baseGas')} placeholder={p113.get('gasIsPlaceholder')}",
    )
    check(
        "live 0x0115 VERIFY_SLHDSA_SHA2_128S calibrated (105,000 gas, gasIsPlaceholder=false)",
        int(p115.get("baseGas", "0x0"), 16) == 105000 and p115.get("gasIsPlaceholder") is False,
        f"baseGas={p115.get('baseGas')} placeholder={p115.get('gasIsPlaceholder')}",
    )

    # Live BN254 0x06 / 0x07 / 0x08 checks
    p_bn = 21888242871839275222246405745257275088696311157297823662689037894645226208583
    ecadd_in = u256_hex(1) + u256_hex(2) + u256_hex(1) + u256_hex(2)
    ecmul_in = u256_hex(1) + u256_hex(2) + u256_hex(2)
    out6 = eth_call_bytes(url, "0x0000000000000000000000000000000000000006", ecadd_in)
    out7 = eth_call_bytes(url, "0x0000000000000000000000000000000000000007", ecmul_in)
    check("live 0x06 BN254 ecAdd (G1+G1) == 0x07 ecMul (2*G1)", len(out6) == 64 and out6 == out7, f"64 B match")

    g2 = (
        u256_hex(0x198E9393920D483A7260BFB731FB5D25F1AA493335A9E71297E485B7AEF312C2)
        + u256_hex(0x1800DEEF121F1E76426A00665E5C4479674322D4F75EDADD46DEBD5CD992F6ED)
        + u256_hex(0x090689D0585FF075EC9E99AD690C3395BC4B313370B38EF355ACDADCD122975B)
        + u256_hex(0x12C85EA5DB8C6DEB4AAB71808DCB408FE3D1E7690C43D37B4CE6CC0166FA7DAA)
    )
    pair_ok = eth_call_bytes(url, "0x0000000000000000000000000000000000000008", u256_hex(1) + u256_hex(2) + g2 + u256_hex(1) + u256_hex(p_bn - 2) + g2)
    pair_bad = eth_call_bytes(url, "0x0000000000000000000000000000000000000008", u256_hex(1) + u256_hex(2) + g2 + u256_hex(1) + u256_hex(2) + g2)
    check(
        "live 0x08 BN254 ecPairing (valid==1, invalid==0)",
        int.from_bytes(pair_ok, "big") == 1 and int.from_bytes(pair_bad, "big") == 0,
        f"valid={int.from_bytes(pair_ok, 'big')}, invalid={int.from_bytes(pair_bad, 'big')}",
    )


def verify_local_rpc_against_manifest(url, m):
    print(f"\n--- Live Local Anvil Verification ({url}) ---")
    cid = int(rpc(url, "eth_chainId"), 16)
    check("local chainId == 5051", cid == 5051, f"got {cid}")

    C = m["contracts"]
    A = m["actors"]
    usd = C["W33USD"]
    factory = C["PQPrivateAccountFactory"]
    registry = C["PQPolicyCommitmentRegistry"]
    acct_a = C["PQPrivateAccount_A"]
    acct_b = C["PQPrivateAccount_B"]

    # 1. Deployed bytecode checks
    for c in m["creates"]:
        code = bytes.fromhex(rpc(url, "eth_getCode", [c["address"], "latest"])[2:])
        check(f"code {c['name']} @ {c['address']}", len(code) == c["runtimeBytes"], f"{len(code)} B")
    for c in m["internalCreates"]:
        code = bytes.fromhex(rpc(url, "eth_getCode", [c["address"], "latest"])[2:])
        check(f"internal code {c['name']} @ {c['address']}", len(code) == c["runtimeBytes"], f"{len(code)} B")

    # 2. Unlinkability: zero mutable storage slots (0..5) on Account A & Account B
    zero_word = "0x" + "00" * 32
    sa = [rpc(url, "eth_getStorageAt", [acct_a, hex(i), "latest"]) for i in range(6)]
    sb = [rpc(url, "eth_getStorageAt", [acct_b, hex(i), "latest"]) for i in range(6)]
    check("Account A has zero mutable storage slots (0..5)", all(w == zero_word for w in sa))
    check("Account B has zero mutable storage slots (0..5)", all(w == zero_word for w in sb))
    check("Account A != Account B (distinct CREATE2 addresses)", acct_a.lower() != acct_b.lower())

    # 3. Receipts & 8/8 negative revert selectors via eth_call@(blk-1)
    for t in m["txs"]:
        rc = rpc(url, "eth_getTransactionReceipt", [t["tx"]])
        ok_rc = (
            rc is not None
            and int(rc["status"], 16) == t["status"]
            and int(rc["blockNumber"], 16) == t["block"]
            and int(rc["gasUsed"], 16) == t["gasUsed"]
        )
        if t.get("negId"):
            txo = rpc(url, "eth_getTransactionByHash", [t["tx"]])
            s, _ = revert_selector(url, txo["to"], txo["input"], hex(t["block"] - 1), txo["from"])
            exp = "0x" + sel(t["expectedError"])
            check(f"{t['negId']} {t['label']}", ok_rc and t["status"] == 0 and s == exp, f"blk={t['block']} sel={s} exp={exp}")
        else:
            check(f"tx {t['label']}", ok_rc and t["status"] == 1, f"blk={t['block']} gas={t['gasUsed']}")

    # 4. Registry state: epoch == 2, policyRoot == epoch2Root, all 4 nullifiers spent
    ep = int.from_bytes(eth_call_bytes(url, registry, sel("currentEpoch()")), "big")
    rt = "0x" + eth_call_bytes(url, registry, sel("policyRoot()")).hex()
    rn = int.from_bytes(eth_call_bytes(url, registry, sel("rotationNonce()")), "big")
    check("registry currentEpoch == 2", ep == 2, str(ep))
    check("registry policyRoot == epoch2Root", rt.lower() == m["policyRoots"]["epoch2Root"].lower(), rt[:18] + "...")
    check("registry rotationNonce == 1", rn == 1, str(rn))
    for i, nf in enumerate(m["policyRoots"]["nullifiersSpent"], 1):
        spent = int.from_bytes(eth_call_bytes(url, registry, sel("spentNullifiers(bytes32)") + pad_b32(nf)), "big")
        check(f"nullifier #{i} marked spent", spent == 1, nf[:18] + "...")

    # 5. Final balance conservation
    bal_a = int.from_bytes(eth_call_bytes(url, usd, sel("balanceOf(address)") + pad_addr(acct_a)), "big")
    bal_m = int.from_bytes(eth_call_bytes(url, usd, sel("balanceOf(address)") + pad_addr(A["merchantA"])), "big")
    bal_r = int.from_bytes(eth_call_bytes(url, usd, sel("balanceOf(address)") + pad_addr(A["relayer"])), "big")
    bal_b_xdc = int(rpc(url, "eth_getBalance", [acct_b, "latest"]), 16)
    check("W33USD conservation (347 + 150 + 3 == 500)", bal_a == 347 * 10**6 and bal_m == 150 * 10**6 and bal_r == 3 * 10**6, f"{bal_a/1e6}/{bal_m/1e6}/{bal_r/1e6}")
    check("Account B native XDC remaining == 1.22 XDC", bal_b_xdc == 122 * 10**16, f"{bal_b_xdc/1e18} XDC")


def verify_dry_run_json_offline(m):
    print("\n--- Dry-Run Manifest Integrity Verification ---")
    check("manifest liveStatus == LOCAL_DRYRUN_COMPLETE", m.get("meta", {}).get("liveStatus") == "LOCAL_DRYRUN_COMPLETE")
    check("manifest has 20 txs", len(m.get("txs", [])) == 20, str(len(m.get("txs", []))))
    check("manifest has 8/8 negative tests", len(m.get("negativeTests", [])) == 8 and all(n["status"] == 0 for n in m["negativeTests"]))
    for n in m.get("negativeTests", []):
        exp = "0x" + sel(n["expectedError"])
        got = (n.get("ethCallRevert") or {}).get("selector")
        check(f"manifest {n['negId']} selector matches {n['expectedError']}", got == exp, f"{got}")
    u = m.get("unlinkabilityChecks", {})
    check("manifest zeroMutableStorageVerified == True", u.get("zeroMutableStorageVerified") is True)
    fs = m.get("finalState", {})
    wb = fs.get("w33usdBalances", {})
    check("manifest W33USD conservation == 500 W33USD", wb.get("totalConserved") == 500 * 10**6 and wb.get("accountA") == 347 * 10**6)
    check("manifest Account B XDC == 1.22 XDC", fs.get("nativeXdcBalances", {}).get("accountB") == 122 * 10**16)
    lp = m.get("live5051Probe", {})
    lt = lp.get("liveEthCallTests", {})
    check("recorded live 0x0113 eth_call PASS", lt.get("0x0113_VERIFY_MLDSA65", {}).get("pass") is True)
    check("recorded live 0x0115 eth_call PASS", lt.get("0x0115_VERIFY_SLHDSA_SHA2_128S", {}).get("pass") is True)
    check("recorded live BN254 0x06/0x07/0x08 PASS", all(lt.get(k, {}).get("pass") is True for k in ("0x06_BN254_ecAdd", "0x07_BN254_ecMul", "0x08_BN254_ecPairing")))
    check("recorded GAP-13 live admission block == True", lp.get("gap13Blocked") is True)


def main():
    ap = argparse.ArgumentParser(description="Wave 33 standalone zero-dependency verifier")
    ap.add_argument("--rpc", default="https://rpc.xone.sh/5051", help="JSON-RPC URL")
    ap.add_argument("--dry-run-json", default=None, help="Path to wave33_results_20261224_localdryrun.json")
    args = ap.parse_args()

    is_local = "127.0.0.1" in args.rpc or "localhost" in args.rpc
    if is_local:
        jpath = args.dry_run_json or (os.path.join(HERE, "wave33_results_20261224_localdryrun.json") if os.path.exists(os.path.join(HERE, "wave33_results_20261224_localdryrun.json")) else os.path.join(HERE, "..", "deployments", "wave33.json"))
        m = json.load(open(jpath))
        verify_local_rpc_against_manifest(args.rpc, m)
    else:
        verify_live_5051_read_only(args.rpc)
        if args.dry_run_json:
            m = json.load(open(args.dry_run_json))
            verify_dry_run_json_offline(m)
        else:
            print("\n  NOTE: Live 5051 contract deployments are blocked by GAP-13 (Stage 4 classical tx freeze).")
            print("        Pass --dry-run-json wave33_results_20261224_localdryrun.json to also verify local dry-run artifacts.")

    total = passed + failed
    print(f"\nSUMMARY: {passed}/{total} PASS ({failed} FAIL)")
    sys.exit(0 if failed == 0 else 1)


if __name__ == "__main__":
    main()
