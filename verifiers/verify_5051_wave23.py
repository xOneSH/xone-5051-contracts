#!/usr/bin/env python3
"""Zero-dependency Python 3 standalone verifier for Wave 23 on https://rpc.xone.sh/5051 (verified 2026-12-20).

Wave 23: Post-Quantum Institutional Batch Settlement & SSTORE2 Pubkey Registry vs. Raw Calldata ML-DSA-65
         + SLH-DSA-SHA2-128s (0x0115) Emergency Key Revocation

Usage: python3 verify_5051_wave23.py [RPC_URL]
"""
import json
import sys
import urllib.request

RPC = sys.argv[1] if len(sys.argv) > 1 else "https://rpc.xone.sh/5051"
UA = "xone-wave23-verifier/1.0"
E6 = 10**6

W23USD = '0xd29c8a01d55e7ae775586094ffe860949df8fc96'
REGISTRY = '0x50de6866cb64f74da5807d733b660b6136dd08ab'
SETTLEMENT = '0xb7fee73905548d133a3e7c2ce2be4a7b70dbca0d'
SSTORE2_PTR = '0xfbaca47d7bfdd3d46c30b5b1fc86ac28632ca64b'
KEY_ID_MAIN = '0xf0eb5851844566f4b4befad6e0dea68aa47b809560dad228c38b24cf1e35ac23'
TREASURY_PK_HASH = '0xf312c2fbfe71a9fb995925fc6fe0429818e78235bdd1008fc450280e7fa791cf'
SELS = {'balanceOf(address)': '0x70a08231', 'totalSupply()': '0x18160ddd', 'guardianNonce()': '0x616c9a37', 'records(bytes32)': '0x01e64725', 'usedNonce(uint256)': '0x9723fb6d'}

CREATES = {
    'W23USD': ('0xd29c8a01d55e7ae775586094ffe860949df8fc96', 984, '0x7eaf9c180f449b64c56dab4a1852a3d7099f6bccca9c0d96a1b65bacadc45ca8', 50199, 1729277),
    'PQPubkeyCodeRegistry': ('0x50de6866cb64f74da5807d733b660b6136dd08ab', 2526, '0x231b8653ebdb71ba62053987b8920096ee85ac0ffe3f3883125d7919b788f9d6', 50201, 4115188),
    'PQBatchSettlement': ('0xb7fee73905548d133a3e7c2ce2be4a7b70dbca0d', 4243, '0x32bee88bb889607643fd640e8adaf6148969ba7ab65a8d1839d0b89d94e2909b', 50203, 6770042),
}

TXS = [
    ('deploy W23USD', '0x7eaf9c180f449b64c56dab4a1852a3d7099f6bccca9c0d96a1b65bacadc45ca8', 50199, 1, 1729277, 1030, '0xca69057ab974c775899f52d66682b386f2bba7a3'),
    ('deploy PQPubkeyCodeRegistry', '0x231b8653ebdb71ba62053987b8920096ee85ac0ffe3f3883125d7919b788f9d6', 50201, 1, 4115188, 2721, '0xca69057ab974c775899f52d66682b386f2bba7a3'),
    ('deploy PQBatchSettlement', '0x32bee88bb889607643fd640e8adaf6148969ba7ab65a8d1839d0b89d94e2909b', 50203, 1, 6770042, 4606, '0xca69057ab974c775899f52d66682b386f2bba7a3'),
    ('mint 1,000,000 W23USD to PQBatchSettlement', '0xf3f16c8a9189e047cfe55f4a1ecccefcc85747ad1a22b3372afd56696d9bdd73', 50205, 1, 238195, 68, '0xca69057ab974c775899f52d66682b386f2bba7a3'),
    ('registerPubkey (SSTORE2 internal CREATE 1,953 B)', '0x95e1f6f4fcda32bc8f1c382020971243e29770b784ce8b7d28f6de637e1a7e92', 50207, 1, 3456783, 2052, '0xca69057ab974c775899f52d66682b386f2bba7a3'),
    ('Path A: payoutClassical (N=1)', '0x68c00b6c40505e5311cd390fcbaf3b012fe97a61d90acefb9ae31e3a4f73c238', 50209, 1, 145566, 68, '0xca69057ab974c775899f52d66682b386f2bba7a3'),
    ('Path A: payoutBatchClassical (N=10, cold)', '0xa93cad7cd7bddeedae6dd1c2e649ba347afd4e2a539c017e8fbfa694fec3be4d', 50293, 1, 1174842, 772, '0xca69057ab974c775899f52d66682b386f2bba7a3'),
    ('Path A: payoutBatchClassical (N=10, warm)', '0x647bdbbbbc8352eca3e596d46244fc1ab2850e2d2865101386d8377011c528dc', 50294, 1, 195642, 772, '0xca69057ab974c775899f52d66682b386f2bba7a3'),
    ('Path B: payoutRawPubkeyMLDSA (N=1, raw pk+sig)', '0x0f122eff2e57bd89a29770ab66dfd310a1e949707b26c1cbaf87455bb8e710e3', 50296, 1, 369560, 5540, '0x93364d720116b3bb9528276143c9858e5590fede'),
    ('NEG1: forged ML-DSA-65 sig on payoutRawPubkeyMLDSA -> revert', '0x3d5986bf7f220df07e7c132e9ea7579368bc182bc25c20c12238bef768dd5ac4', 50298, 0, 369560, 5540, '0x93364d720116b3bb9528276143c9858e5590fede'),
    ('Path C: payoutRegisteredKeyMLDSA (N=1, SSTORE2 keyId+sig)', '0x031fb0bf65fc929206d04427e0fe7a85fe00a728a87c64c5de7c16c60fc6e8c7', 50300, 1, 344235, 3556, '0x93364d720116b3bb9528276143c9858e5590fede'),
    ('NEG2: forged ML-DSA-65 sig on payoutRegisteredKeyMLDSA -> revert', '0xd374acdaf0ee8b018bfd7e7806f10b23d6a6a46617458ba3861d38d8f0feffb4', 50302, 0, 242584, 3556, '0x93364d720116b3bb9528276143c9858e5590fede'),
    ('NEG3: replayed nonce=2 on payoutRegisteredKeyMLDSA -> revert', '0x35fb037b0c906745a8652ae6d4d8496a915c0de3933767a9543a2b102dfbbe4b', 50304, 0, 242584, 3556, '0x93364d720116b3bb9528276143c9858e5590fede'),
    ('NEG6: unregistered keyId on payoutRegisteredKeyMLDSA -> revert', '0xc228e9ae55ca93e6ee01eb2598adc60ff35c9fb35c7c465e20a0efeee6496176', 50305, 0, 242584, 3556, '0x93364d720116b3bb9528276143c9858e5590fede'),
    ('Path D: executeBatchMLDSA (N=1, SSTORE2, cold)', '0xb8b19c212fc763da602d03ad070ea53a88ccdd29ba20f210c796f214d4d9657e', 50306, 1, 346316, 3684, '0x93364d720116b3bb9528276143c9858e5590fede'),
    ('Path D: executeBatchRawMLDSA (N=10, raw pk+sig, warm)', '0xa210b5dd0b9ae14802c5b12e1e4afcc3deca7bbb044a9f3aa8abf673eb67404f', 50308, 1, 415597, 6244, '0x93364d720116b3bb9528276143c9858e5590fede'),
    ('Path D: executeBatchMLDSA (N=10, SSTORE2, warm)', '0xce7bf50f0ed99ebf8a5821e9ddc512f3cb8b8e657f7b2a9c5340c2e6d2328d11', 50310, 1, 396772, 4260, '0x93364d720116b3bb9528276143c9858e5590fede'),
    ('Path D: executeBatchMLDSA (N=25, SSTORE2, warm)', '0xfef2ef615ffa0c3bd428405f69cda81ec57b626dcf723486bacf9fca407c7b73', 50311, 1, 464184, 5220, '0x93364d720116b3bb9528276143c9858e5590fede'),
    ('NEG4: expired deadline on executeBatchMLDSA -> revert', '0x40b6b3a631a8d976277f7aaf0d7058e5b86bec1cf7fa2662f74046726dac2f2d', 50313, 0, 250776, 3684, '0x93364d720116b3bb9528276143c9858e5590fede'),
    ('NEG5: tampered amount on executeBatchMLDSA -> revert', '0x8b48ed7ecdb6bb39bcf65f219d10e84d411f027fe7ac1be67108583aca5699e5', 50315, 0, 250776, 3684, '0x93364d720116b3bb9528276143c9858e5590fede'),
    ('NEG9: mismatched recipients/amounts arrays on executeBatchMLDSA -> revert', '0x4d5eb033b981214debbcee31e2675cf0999027465ce628c557ee6a6963e662e5', 50317, 0, 252824, 3716, '0x93364d720116b3bb9528276143c9858e5590fede'),
    ('NEG7: forged SLH-DSA-128s sig on revokeKeyEmergency -> revert', '0xd98166d5e1bcb3e00de4bc87f05d80a1dd937f1d92c91bb0e41bb042e4605c6d', 50319, 0, 535448, 8132, '0x93364d720116b3bb9528276143c9858e5590fede'),
    ('SLH-DSA-128s: revokeKeyEmergency (relayer, nonce=0)', '0x1235ac8a8902fe6fbd56935a35ed098d9543e294a60f1261f82e04d24f799e03', 50321, 1, 535448, 8132, '0x93364d720116b3bb9528276143c9858e5590fede'),
    ('NEG8: post-revocation payout with revoked keyId -> revert', '0x4e7a7ac396847d0a83d28d1906067e79e47ee84bb99030b63da0705a450e8f34', 50396, 0, 242584, 3556, '0x93364d720116b3bb9528276143c9858e5590fede'),
]

RECIPIENTS = {'rec_a1': '0x1c586b38b6287519E752B68fAa06132206A90c09', 'rec_b1': '0xd9712a7294963E49A5Fa6a768bcC26e2500A42Bf', 'rec_c1': '0x60a4490c9b2567952168874550bc0b176A11c4b7', 'rec_d1': '0x1eC8bcE098802FE2Cc0a9fd96fa2ED2cfC2526D0', 'emp_0': '0xFD412db0C4e18282580dbD60b49E14EFaD4896F4', 'emp_5': '0xdDc392AF8Dc9D157CFbC41f818fA94C916c42427'}

passed = 0
failed = 0

def rpc(method, params=None):
    payload = json.dumps({"jsonrpc": "2.0", "id": 1, "method": method, "params": params or []}).encode()
    req = urllib.request.Request(RPC, data=payload, headers={"Content-Type": "application/json", "User-Agent": UA})
    with urllib.request.urlopen(req, timeout=60) as r:
        j = json.loads(r.read().decode())
    if "error" in j:
        raise RuntimeError(f"RPC {method} error: {j['error']}")
    return j["result"]

def eth_call(to, data_hex):
    return bytes.fromhex(rpc("eth_call", [{"to": to, "data": data_hex}, "latest"])[2:])

def pad_addr(addr):
    return addr.lower().replace("0x", "").rjust(64, "0")

def pad_u256(n):
    return hex(n)[2:].rjust(64, "0")

def check(name, cond, detail=""):
    global passed, failed
    if cond:
        passed += 1
        print(f"  [PASS] {name}" + (f" ({detail})" if detail else ""))
    else:
        failed += 1
        print(f"  [FAIL] {name}" + (f" ({detail})" if detail else ""))

def main():
    print(f"Verifying Wave 23 live against {RPC} ...")
    cid = rpc("eth_chainId")
    cv = rpc("web3_clientVersion")
    check("eth_chainId == 0x13bb (5051)", cid.lower() == "0x13bb", cid)
    check("web3_clientVersion non-empty", isinstance(cv, str) and len(cv) > 0, cv)

    pcs = rpc("eth_getPqPrecompiles")
    pc_addrs = {p["address"].lower() for p in pcs}
    check("PQ precompile 0x0113 (ML-DSA-65) advertised", "0x0000000000000000000000000000000000000113" in pc_addrs)
    check("PQ precompile 0x0115 (SLH-DSA-SHA2-128s) advertised", "0x0000000000000000000000000000000000000115" in pc_addrs)

    for name, (addr, rt_len, txh, blk, gu) in CREATES.items():
        code = bytes.fromhex(rpc("eth_getCode", [addr, "latest"])[2:])
        check(f"contract {name} bytecode == {rt_len} B", len(code) == rt_len, f"{addr} ({len(code)} B)")

    ptr_code = bytes.fromhex(rpc("eth_getCode", [SSTORE2_PTR, "latest"])[2:])
    check("SSTORE2 data contract == 1,953 B starting with 0x00", len(ptr_code) == 1953 and ptr_code[0] == 0x00, f"{SSTORE2_PTR} ({len(ptr_code)} B)")

    for label, txh, blk, st, gu, cd, sender in TXS:
        rc = rpc("eth_getTransactionReceipt", [txh])
        txo = rpc("eth_getTransactionByHash", [txh])
        ok = (
            rc is not None
            and int(rc["blockNumber"], 16) == blk
            and int(rc["status"], 16) == st
            and int(rc["gasUsed"], 16) == gu
            and (len(txo["input"]) - 2) // 2 == cd
            and txo["from"].lower() == sender
        )
        check(f"tx {label}", ok, f"blk={blk} st={st} gas={gu:,d} cd={cd}")

    ts = int.from_bytes(eth_call(W23USD, SELS["totalSupply()"])[:32], "big")
    check("W23USD.totalSupply == 1,000,000 W23USD", ts == 1_000_000 * E6, str(ts // E6))

    rem = int.from_bytes(eth_call(W23USD, SELS["balanceOf(address)"] + pad_addr(SETTLEMENT))[:32], "big")
    check("PQBatchSettlement remaining == 993,100 W23USD (6,900 disbursed)", rem == 993_100 * E6, str(rem // E6))

    for k, expected in [("rec_a1", 100), ("rec_b1", 100), ("rec_c1", 100), ("rec_d1", 100), ("emp_0", 700), ("emp_5", 600)]:
        b = int.from_bytes(eth_call(W23USD, SELS["balanceOf(address)"] + pad_addr(RECIPIENTS[k]))[:32], "big")
        check(f"W23USD.balanceOf({k}) == {expected} W23USD", b == expected * E6, str(b // E6))

    gn = int.from_bytes(eth_call(REGISTRY, SELS["guardianNonce()"])[:32], "big")
    check("PQPubkeyCodeRegistry.guardianNonce == 1", gn == 1, str(gn))

    rec_raw = eth_call(REGISTRY, SELS["records(bytes32)"] + KEY_ID_MAIN[2:])
    rec_ptr = "0x" + rec_raw[12:32].hex()
    rec_revoked = int.from_bytes(rec_raw[32:64], "big") == 1
    rec_hash = "0x" + rec_raw[64:96].hex()
    check("records(KEY_ID_MAIN).pointer == SSTORE2_PTR", rec_ptr.lower() == SSTORE2_PTR, rec_ptr)
    check("records(KEY_ID_MAIN).revoked == True", rec_revoked, str(rec_revoked))
    check("records(KEY_ID_MAIN).pubkeyHash matches", rec_hash.lower() == TREASURY_PK_HASH.lower(), rec_hash[:18] + "...")

    for n in range(1, 7):
        used = int.from_bytes(eth_call(SETTLEMENT, SELS["usedNonce(uint256)"] + pad_u256(n))[:32], "big") == 1
        check(f"PQBatchSettlement.usedNonce({n}) == True", used)

    total = passed + failed
    print(f"\n=== RESULT: {passed}/{total} PASS ({failed} FAIL) ===")
    sys.exit(0 if failed == 0 else 1)

if __name__ == "__main__":
    main()
