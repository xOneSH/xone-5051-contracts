#!/usr/bin/env python3
"""Zero-dependency Python 3 standalone verifier for Wave 32 on https://rpc.xone.sh/5051 (2026-12-23).

Wave 32: Zero-ECDSA Native Post-Quantum Onboarding & Counterfactual Gasless First-Spend Account
- W32USD, PQZeroEcdsaFactory, CREATE2 PQNativeAccount (zero ECDSA owner, keccak256(mlDsaPk) + SSTORE2 1,953 B pointer)
- Counterfactual hijack immunity, pre-deploy code == 0x, atomic deployAndExecute first-spend
- Warm executeSstore2 vs executeCalldata gas & calldata savings
- Native XDC gasless spend, ERC-1271 isValidSignature (Epoch 1 & Epoch 2)
- SLH-DSA-SHA2-128s (0x0115) cold-key recovery & Epoch 2 spend
- 8/8 on-chain negative tests with exact eth_call@(blk-1) custom error selectors

Usage: python3 verify_5051_wave32.py [RPC_URL] [MANIFEST_JSON]
"""
import json
import os
import sys
import urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
RPC = sys.argv[1] if len(sys.argv) > 1 else "https://rpc.xone.sh/5051"
MANIFEST = sys.argv[2] if len(sys.argv) > 2 else (os.path.join(HERE, "wave32_results_20261223.json") if os.path.exists(os.path.join(HERE, "wave32_results_20261223.json")) else os.path.join(HERE, "..", "deployments", "wave32.json"))
UA = "xone-wave32-verifier/1.0"

# ---- pure-Python Keccak-256 ----
_RC = [0x0000000000000001, 0x0000000000008082, 0x800000000000808A, 0x8000000080008000,
       0x000000000000808B, 0x0000000080000001, 0x8000000080008081, 0x8000000000008009,
       0x000000000000008A, 0x0000000000000088, 0x0000000080008009, 0x000000008000000A,
       0x000000008000808B, 0x800000000000008B, 0x8000000000008089, 0x8000000000008003,
       0x8000000000008002, 0x8000000000000080, 0x000000000000800A, 0x800000008000000A,
       0x8000000080008081, 0x8000000000008080, 0x0000000080000001, 0x8000000080008008]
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


def pad_u256(v):
    return hex(v)[2:].rjust(64, "0")


def pad_b32(h):
    return h.lower().replace("0x", "").rjust(64, "0")


def abi_encode_bytes_tail(raw_hex):
    b = bytes.fromhex(raw_hex.replace("0x", ""))
    pad_len = ((len(b) + 31) // 32) * 32
    return pad_u256(len(b)) + b.hex().ljust(pad_len * 2, "0")


def rpc_raw(method, params=None):
    payload = json.dumps({"jsonrpc": "2.0", "id": 1, "method": method, "params": params or []}).encode()
    req = urllib.request.Request(RPC, data=payload, headers={"Content-Type": "application/json", "User-Agent": UA})
    with urllib.request.urlopen(req, timeout=60) as r:
        return json.loads(r.read().decode())


def rpc(method, params=None):
    j = rpc_raw(method, params)
    if "error" in j:
        raise RuntimeError(f"RPC {method} error: {j['error']}")
    return j["result"]


def eth_call_bytes(to, data_hex, block="latest", sender=None):
    o = {"to": to, "data": "0x" + data_hex.replace("0x", "")}
    if sender:
        o["from"] = sender
    return bytes.fromhex(rpc("eth_call", [o, block])[2:])


def u256(b):
    return int.from_bytes(b[:32], "big")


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


def revert_selector(to, data_hex, block, sender):
    o = {"to": to, "data": data_hex, "from": sender}
    r = rpc_raw("eth_call", [o, block])
    if "error" not in r:
        return None, "unexpected_success"
    err = r["error"]
    data = err.get("data")
    if isinstance(data, dict):
        data = data.get("data")
    if isinstance(data, str) and data.startswith("0x") and len(data) >= 10:
        return "0x" + data[2:10], err.get("message")
    return None, err.get("message")


def main():
    m = json.load(open(MANIFEST))
    meta = m.get("meta", {})
    live_status = meta.get("liveStatus")
    print(f"Wave 32 verifier | rpc={RPC} | manifest={MANIFEST} | liveStatus={live_status}")

    cid = int(rpc("eth_chainId"), 16)
    check("chainId == 5051", cid == 5051, f"got {cid}")
    cv = rpc("web3_clientVersion")
    print(f"  info  clientVersion={cv} latestBlock={int(rpc('eth_blockNumber'), 16)}")

    is_local = "127.0.0.1" in RPC or "localhost" in RPC
    allowed_status = ("COMPLETE", "LOCAL_DRYRUN_COMPLETE") if is_local else ("COMPLETE",)
    if live_status not in allowed_status or not m.get("contracts"):
        print("\n  Wave 32 live deployment is NOT complete: manifest liveStatus =", live_status)
        print("  recorded admission error:", meta.get("admissionError"))
        print("  recorded probe block:", meta.get("admissionProbeBlock"))
        check("live Wave 32 deployment complete (contracts deployed & E2E executed on 5051)", False, f"liveStatus={live_status}")
        total = passed + failed
        print(f"\nSUMMARY: {passed}/{total} PASS ({failed} FAIL) - Wave 32 not deployed live; nothing to verify on-chain")
        sys.exit(1)

    C = m["contracts"]
    A = m["actors"]
    K = m["pqKeys"]
    CF = m["counterfactual"]
    acct = C["PQNativeAccount"]
    factory = C["PQZeroEcdsaFactory"]
    usd = C["W32USD"]

    # 1. Deployed code checks
    for c in m["creates"]:
        code = bytes.fromhex(rpc("eth_getCode", [c["address"], "latest"])[2:])
        check(f"code {c['name']} @ {c['address']}", len(code) == c["runtimeBytes"], f"{len(code)} B, blk {c['block']}, gas {c['gasUsed']}")
    for c in m["internalCreates"]:
        code = bytes.fromhex(rpc("eth_getCode", [c["address"], "latest"])[2:])
        check(f"internal code {c['name']} @ {c['address']}", len(code) == c["runtimeBytes"], f"{len(code)} B")

    # 2. Pre-deploy vs post-deploy code + counterfactual prediction & hijack immunity
    pre_code = rpc("eth_getCode", [acct, hex(CF["preDeployBlock"])])
    check("pre-deploy counterfactual account code == 0x", pre_code == "0x", f"blk {CF['preDeployBlock']} code={pre_code}")
    pred = eth_call_bytes(
        factory,
        sel("predictAddress(bytes32,bytes32,bytes32)") + pad_b32(K["epoch1MlDsaPkHash"]) + pad_b32(K["slhDsaRecoveryPkHash"]) + pad_b32(meta["userSalt"]),
    )
    pred_addr = "0x" + pred[12:32].hex()
    check("factory.predictAddress matches PQNativeAccount", pred_addr.lower() == acct.lower(), pred_addr)

    pred_wrong = eth_call_bytes(
        factory,
        sel("predictAddress(bytes32,bytes32,bytes32)") + pad_b32(K["wrongMlDsaPkHash"]) + pad_b32(K["slhDsaRecoveryPkHash"]) + pad_b32(meta["userSalt"]),
    )
    pred_wrong_addr = "0x" + pred_wrong[12:32].hex()
    check("counterfactual hijack immunity (wrong pubkey -> different address)", pred_wrong_addr.lower() != acct.lower(), pred_wrong_addr)

    # 3. Receipts & 8/8 negative revert selectors
    for t in m["txs"]:
        rc = rpc("eth_getTransactionReceipt", [t["tx"]])
        ok_rc = rc is not None and int(rc["status"], 16) == t["status"] and int(rc["blockNumber"], 16) == t["block"] and int(rc["gasUsed"], 16) == t["gasUsed"]
        if t.get("negId"):
            txo = rpc("eth_getTransactionByHash", [t["tx"]])
            s, _ = revert_selector(txo["to"], txo["input"], hex(t["block"] - 1), txo["from"])
            exp = (t.get("ethCallRevert") or {}).get("selector")
            check(f"{t['negId']} {t['label']}", ok_rc and t["status"] == 0 and s == exp, f"blk={t['block']} gas={t['gasUsed']} sel={s} exp={exp}")
        else:
            check(f"tx {t['label']}", ok_rc and t["status"] == 1, f"blk={t['block']} gas={t['gasUsed']}")

    check("8 negative tests recorded", len(m["negativeTests"]) == 8 and all(n["status"] == 0 for n in m["negativeTests"]), str(len(m["negativeTests"])))

    # 4. SSTORE2 pointer lengths (1,953 B, 0x00 STOP prefix)
    ptr1 = m["tracks"]["track1_deployAndExecute"]["sstore2PointerEpoch1"]
    ptr2 = m["tracks"]["track5_slhDsaRecovery"]["sstore2PointerEpoch2"]
    c1 = bytes.fromhex(rpc("eth_getCode", [ptr1, "latest"])[2:])
    c2 = bytes.fromhex(rpc("eth_getCode", [ptr2, "latest"])[2:])
    check("SSTORE2 epoch-1 pointer == 1,953 B with 0x00 prefix", len(c1) == 1953 and c1[0] == 0x00, ptr1)
    check("SSTORE2 epoch-2 pointer == 1,953 B with 0x00 prefix", len(c2) == 1953 and c2[0] == 0x00, ptr2)
    check("SSTORE2 rotated to new pointer", ptr1.lower() != ptr2.lower(), f"{ptr1} -> {ptr2}")

    # 5. Final account state (keyEpoch, nonce, recoveryNonce, mlDsaPkPtr, mlDsaPkHash, slhDsaPkHash)
    ke = u256(eth_call_bytes(acct, sel("keyEpoch()")))
    nn = u256(eth_call_bytes(acct, sel("nonce()")))
    rn = u256(eth_call_bytes(acct, sel("recoveryNonce()")))
    cur_ptr = "0x" + eth_call_bytes(acct, sel("mlDsaPkPtr()"))[12:32].hex()
    cur_pk_hash = "0x" + eth_call_bytes(acct, sel("mlDsaPkHash()")).hex()
    cur_slh_hash = "0x" + eth_call_bytes(acct, sel("slhDsaPkHash()")).hex()
    check("final keyEpoch == 2", ke == 2, str(ke))
    check("final nonce == 5", nn == 5, str(nn))
    check("final recoveryNonce == 1", rn == 1, str(rn))
    check("final mlDsaPkPtr == epoch-2 pointer", cur_ptr.lower() == ptr2.lower(), cur_ptr)
    check("final mlDsaPkHash == epoch-2 hash", cur_pk_hash.lower() == K["epoch2MlDsaPkHash"].lower(), cur_pk_hash)
    check("final slhDsaPkHash matches cold recovery key", cur_slh_hash.lower() == K["slhDsaRecoveryPkHash"].lower(), cur_slh_hash)

    # 6. ERC-1271 checks (historical Epoch 1 + latest Epoch 2)
    E = m["erc1271"]
    def call_1271(sig_hex, blk):
        data = sel("isValidSignature(bytes32,bytes)") + pad_b32(E["hash"]) + pad_u256(64) + abi_encode_bytes_tail(sig_hex)
        return "0x" + eth_call_bytes(acct, data, block=blk)[:4].hex()

    check("ERC-1271 epoch-1 valid @ pre-rotation block -> 0x1626ba7e", call_1271(E["sigEpoch1Hex"], hex(E["epoch1CheckBlock"])) == "0x1626ba7e")
    check("ERC-1271 epoch-1 tampered @ pre-rotation block -> 0xffffffff", call_1271(E["sigEpoch1TamperedHex"], hex(E["epoch1CheckBlock"])) == "0xffffffff")
    check("ERC-1271 epoch-2 valid @ latest -> 0x1626ba7e", call_1271(E["sigEpoch2Hex"], "latest") == "0x1626ba7e")
    check("ERC-1271 stale epoch-1 @ latest -> 0xffffffff", call_1271(E["sigEpoch1PostRotationCheckHex"], "latest") == "0xffffffff")

    # 7. Token & native XDC balance conservation
    b_acct = u256(eth_call_bytes(usd, sel("balanceOf(address)") + pad_addr(acct)))
    b_merch = u256(eth_call_bytes(usd, sel("balanceOf(address)") + pad_addr(A["merchant"])))
    b_rel = u256(eth_call_bytes(usd, sel("balanceOf(address)") + pad_addr(A["relayer"])))
    check("W32USD balances exact (245 / 250 / 5, sum=500)", b_acct == 245_000_000 and b_merch == 250_000_000 and b_rel == 5_000_000, f"{b_acct}/{b_merch}/{b_rel}")

    xdc_acct = int(rpc("eth_getBalance", [acct, "latest"]), 16)
    xdc_rec = int(rpc("eth_getBalance", [A["recipient"], "latest"]), 16)
    check("Native XDC exact (account=1.45 XDC, recipient=0.50 XDC)", xdc_acct == 145 * 10**16 and xdc_rec == 50 * 10**16, f"{xdc_acct/1e18} / {xdc_rec/1e18}")

    total = passed + failed
    print(f"\nSUMMARY: {passed}/{total} PASS ({failed} FAIL)")
    sys.exit(0 if failed == 0 else 1)


if __name__ == "__main__":
    main()
