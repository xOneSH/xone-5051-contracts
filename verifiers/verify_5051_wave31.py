#!/usr/bin/env python3
"""Zero-dependency Python 3 standalone verifier for Wave 31 on https://rpc.xone.sh/5051 (2026-12-21).

Wave 31: Post-Quantum Shared Keystore & Atomic 1-Tx Fleet Key Rotation
- W31USD, PQSharedKeystore (keccak256(mlDsaPubkey) + SSTORE2 pointer + keccak256(slhDsaPubkey guardian) + keyEpoch/slotNonce/guardianNonce)
- PQKeystoreAccountFactory & 3 CREATE2 PQKeystoreAccount instances (Trading / Treasury / Vault) bound to ONE keySlot
- Epoch 1 ops (executeSSTORE2 vs executeRaw head-to-head, executeBatchSSTORE2), ERC-1271 checks
- 1-tx ML-DSA-65 (0x0113) rotation epoch 1 -> 2 and SLH-DSA-SHA2-128s (0x0115) break-glass rotation epoch 2 -> 3
- 10/10 on-chain negative tests with exact eth_call@(blk-1) custom error selectors

Reads the manifest wave31_results_20261221.json located next to this script.
Usage: python3 verify_5051_wave31.py [RPC_URL] [MANIFEST_JSON]
"""
import json
import os
import sys
import urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
RPC = sys.argv[1] if len(sys.argv) > 1 else "https://rpc.xone.sh/5051"
MANIFEST = sys.argv[2] if len(sys.argv) > 2 else (os.path.join(HERE, "wave31_results_20261221.json") if os.path.exists(os.path.join(HERE, "wave31_results_20261221.json")) else os.path.join(HERE, "..", "deployments", "wave31.json"))
UA = "xone-wave31-verifier/1.0"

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


def pad_addr(a):
    return a.lower().replace("0x", "").rjust(64, "0")


def pad_b32(h):
    return h.lower().replace("0x", "").rjust(64, "0")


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
    print(f"Wave 31 verifier | rpc={RPC} | manifest={MANIFEST} | liveStatus={meta.get('liveStatus')}")

    cid = int(rpc("eth_chainId"), 16)
    check("chainId == 5051", cid == 5051, f"got {cid}")
    cv = rpc("web3_clientVersion")
    print(f"  info  clientVersion={cv} latestBlock={int(rpc('eth_blockNumber'), 16)}")

    if meta.get("liveStatus") != "COMPLETE" or not m.get("contracts"):
        # No live Wave 31 deployment exists: confirm the recorded blocker is still observable, and fail loudly.
        print("\n  Wave 31 live deployment is NOT complete: manifest liveStatus =", meta.get("liveStatus"))
        print("  recorded admission error:", meta.get("admissionError"))
        print("  recorded probe block:", meta.get("admissionProbeBlock"))
        check("live Wave 31 deployment complete (contracts deployed & E2E executed on 5051)", False,
              f"liveStatus={meta.get('liveStatus')}")
        total = passed + failed
        print(f"\nSUMMARY: {passed}/{total} PASS ({failed} FAIL) - Wave 31 not deployed live; nothing to verify on-chain")
        sys.exit(1)

    C = m["contracts"]
    A = {k: v["address"] for k, v in m["accounts"].items()}
    slot = meta["keySlot"]

    # 1. deployed code
    for c in m["creates"]:
        code = bytes.fromhex(rpc("eth_getCode", [c["address"], "latest"])[2:])
        check(f"code {c['name']} @ {c['address']}", len(code) == c["runtimeBytes"], f"{len(code)} B, blk {c['block']}, gas {c['gasUsed']}, est {c['estGas']}")
    for c in m["internalCreates"]:
        code = bytes.fromhex(rpc("eth_getCode", [c["address"], "latest"])[2:])
        check(f"CREATE2 code {c['name']} @ {c['address']}", len(code) == c["runtimeBytes"], f"{len(code)} B")

    # 2. CREATE2 prediction
    for name, v in m["accounts"].items():
        got = eth_call_bytes(C["PQKeystoreAccountFactory"], sel("computeAddress(bytes32,bytes32)") + pad_b32(slot) + pad_b32(v["salt"]))
        got_a = "0x" + got[12:32].hex()
        check(f"CREATE2 predicted address {name}", got_a.lower() == v["address"].lower(), got_a)
        ks = "0x" + eth_call_bytes(v["address"], sel("keystore()"))[12:32].hex()
        ks_slot = "0x" + eth_call_bytes(v["address"], sel("keySlot()")).hex()
        check(f"{name} bound to keystore + shared keySlot", ks.lower() == C["PQSharedKeystore"].lower() and ks_slot == slot.lower(), f"slot={ks_slot[:10]}...")
    check("factory.keystore() == PQSharedKeystore",
          ("0x" + eth_call_bytes(C["PQKeystoreAccountFactory"], sel("keystore()"))[12:32].hex()).lower() == C["PQSharedKeystore"].lower())

    # 3. receipts
    for t in m["txs"]:
        rc = rpc("eth_getTransactionReceipt", [t["tx"]])
        ok_rc = rc is not None and int(rc["status"], 16) == t["status"] and int(rc["blockNumber"], 16) == t["block"] and int(rc["gasUsed"], 16) == t["gasUsed"]
        if t.get("negId"):
            txo = rpc("eth_getTransactionByHash", [t["tx"]])
            s, msg = revert_selector(txo["to"], txo["input"], hex(t["block"] - 1), txo["from"])
            exp = (t.get("ethCallRevert") or {}).get("selector")
            check(f"{t['negId']} {t['label']}", ok_rc and t["status"] == 0 and s == exp, f"blk={t['block']} gas={t['gasUsed']} sel={s} exp={exp}")
        else:
            check(f"tx {t['label']}", ok_rc and t["status"] == 1, f"blk={t['block']} gas={t['gasUsed']}")
    check("10 negative tests recorded", len(m["negativeTests"]) == 10 and all(n["status"] == 0 for n in m["negativeTests"]), str(len(m["negativeTests"])))
    ids = sorted(n["negId"] for n in m["negativeTests"])
    check("negative test ids NEG-01..NEG-10", ids == [f"NEG-{i:02d}" for i in range(1, 11)], ",".join(ids))

    # 4. SSTORE2 pointers
    for tag, p in m["sstore2Pointers"].items():
        code = bytes.fromhex(rpc("eth_getCode", [p["pointer"], "latest"])[2:])
        check(f"SSTORE2 pointer {tag} {p['pointer']} = STOP || 1,952 B pubkey",
              len(code) == 1953 and code[0] == 0 and "0x" + keccak256(code[1:]).hex() == p["pubkeyHash"], f"{len(code)} B")

    # 5. final slot state
    fs = m["finalState"]
    raw = eth_call_bytes(C["PQSharedKeystore"], sel("getSlot(bytes32)") + pad_b32(slot))
    got = {
        "mlDsaPubkeyHash": "0x" + raw[:32].hex(),
        "sstore2Pointer": "0x" + raw[44:64].hex(),
        "keyEpoch": u256(raw[64:96]),
        "slotNonce": u256(raw[96:128]),
        "guardianNonce": u256(raw[128:160]),
        "slhDsaPubkeyHash": "0x" + raw[160:192].hex(),
    }
    s = fs["slot"]
    check("slot.keyEpoch == 3", got["keyEpoch"] == 3 == s["keyEpoch"], str(got["keyEpoch"]))
    check("slot.slotNonce == 1", got["slotNonce"] == s["slotNonce"], str(got["slotNonce"]))
    check("slot.guardianNonce == 1", got["guardianNonce"] == s["guardianNonce"], str(got["guardianNonce"]))
    check("slot.mlDsaPubkeyHash == epoch3 key hash", got["mlDsaPubkeyHash"] == s["mlDsaPubkeyHash"] == meta["pubkeyHashes"]["e3"], got["mlDsaPubkeyHash"])
    check("slot.sstore2Pointer == epoch3 pointer", got["sstore2Pointer"].lower() == s["sstore2Pointer"].lower() == m["sstore2Pointers"]["epoch3"]["pointer"].lower(), got["sstore2Pointer"])
    check("slot.slhDsaPubkeyHash == guardian hash", got["slhDsaPubkeyHash"] == meta["pubkeyHashes"]["guardian"], got["slhDsaPubkeyHash"])
    pk = eth_call_bytes(C["PQSharedKeystore"], sel("readMlDsaPubkey(bytes32)") + pad_b32(slot))
    pk_len = u256(pk[32:64])
    check("readMlDsaPubkey returns 1,952 B epoch3 key", pk_len == 1952 and "0x" + keccak256(pk[64:64 + 1952]).hex() == meta["pubkeyHashes"]["e3"], f"len={pk_len}")

    # 6. account nonces
    for name, exp in fs["accountNonces"].items():
        n = u256(eth_call_bytes(A[name], sel("nonce()")))
        check(f"{name}.nonce() == {exp}", n == exp, str(n))

    # 7. ERC-1271: re-evaluate stored signature blobs against current (epoch 3) state
    # Re-run using stored blobs when present; recorded epoch1/epoch2 blobs are stored only for saved checks.
    for e in m["erc1271"]:
        blob = e.get("signatureBlob")
        if blob is None:
            check(f"ERC-1271 blob stored for {e['label']} / {e['account']}", False, "missing signatureBlob")
            continue
        data = sel("isValidSignature(bytes32,bytes)") + pad_b32(e["hash"]) + (64).to_bytes(32, "big").hex() + (len(bytes.fromhex(blob[2:]))).to_bytes(32, "big").hex()
        bb = blob[2:]
        bb += "00" * ((32 - (len(bb) // 2) % 32) % 32)
        r = rpc_raw("eth_call", [{"to": e["address"], "data": "0x" + data + bb}, "latest"])
        got = "0x" + r["result"][2:10] if "result" in r else "error"
        if e["signedEpoch"] == 3 and e["expected"] == "0x1626ba7e":
            exp = "0x1626ba7e"
        else:
            exp = "0xffffffff"  # epoch 1/2 signatures are stale at epoch 3; bad signatures invalid
        check(f"ERC-1271 {e['label']} / {e['account']} -> {exp}", got == exp and e["pass"], f"got {got}, recorded {e['returned']}")

    # 8. pre-signed stale ops still revert with StaleKeyEpoch
    for tag, acct in [("epoch1Trading", "Trading"), ("epoch2Treasury", "Treasury")]:
        p = m["presigned"][tag]
        s, msg = revert_selector(A[acct], p["calldata"], "latest", meta["relayer"])
        check(f"pre-signed {tag} op still reverts StaleKeyEpoch()", s == "0x" + sel("StaleKeyEpoch()"), f"sel={s}")

    # 9. conservation
    bals = {}
    for k, v in fs["balancesW31USD"].items():
        pass
    addrs = {"deployer": meta["deployer"], "relayer": meta["relayer"]}
    for i, r in enumerate(meta["recipients"]):
        addrs[f"recipient{i}"] = r
    addrs.update(A)
    tot = 0
    for k, exp in fs["balancesW31USD"].items():
        b = u256(eth_call_bytes(C["W31USD"], sel("balanceOf(address)") + pad_addr(addrs[k])))
        tot += b
        check(f"W31USD balance {k} == {exp}", b == exp, str(b))
    ts = u256(eth_call_bytes(C["W31USD"], sel("totalSupply()")))
    check("W31USD conservation: sum(balances) == totalSupply", tot == ts == fs["totalSupplyW31USD"], f"sum={tot} supply={ts}")
    nat = {k: int(rpc("eth_getBalance", [addrs[k], "latest"]), 16) for k in fs["nativeBalancesWei"]}
    for k, v in fs["nativeBalancesWei"].items():
        check(f"native balance {k} == {v}", str(nat[k]) == v, str(nat[k]))
    check("native XDC conservation: Vault + recipient3 == 2 XDC", nat["Vault"] + nat["recipient3"] == 2 * 10**18, str(nat["Vault"] + nat["recipient3"]))
    check("native XDC conservation: Trading & Treasury unchanged at 1 XDC", nat["Trading"] == 10**18 and nat["Treasury"] == 10**18)

    # 10. benchmark consistency
    b = m["benchmarks"]["epoch1HeadToHead"]
    check("head-to-head benchmark recorded (SSTORE2 vs raw)", b["rawMinusSSTORE2"] == b["executeRawGas"] - b["executeSSTORE2Gas"],
          f"ss2={b['executeSSTORE2Gas']} raw={b['executeRawGas']} delta={b['rawMinusSSTORE2']}")

    total = passed + failed
    print(f"\nSUMMARY: {passed}/{total} PASS ({failed} FAIL)")
    sys.exit(0 if failed == 0 else 1)


if __name__ == "__main__":
    main()
