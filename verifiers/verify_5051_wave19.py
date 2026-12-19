#!/usr/bin/env python3
"""Zero-dependency Python 3 standalone verifier for Wave 19 on https://rpc.xone.sh/5051 (verified 2026-12-20).

Tracks:
  1) Wave19Token (ERC-20) + PQProgrammableWallet: in-place authority rotation
     ECDSA (ecrecover) -> ML-DSA-65 (0x0113) -> SLH-DSA-SHA2-128s (0x0115) with preserved spending allowances
  2) PQ3of5Multisig: single-tx 3-of-5 ML-DSA-65 (0x0113), inline pubkeys vs 4-byte (uint32) pubkey registry
  3) GAP-02 (CREATE eth_estimateGas vs gasUsed) and GAP-04 (eth_getPqPrecompiles) recheck

Usage: python3 verify_5051_wave19.py [RPC_URL]
"""
import json
import sys
import urllib.request

RPC = sys.argv[1] if len(sys.argv) > 1 else "https://rpc.xone.sh/5051"
UA = "xone-5051-wave19-verifier/1.0"
E = 10**18

TOKEN = "0x7cf77813139de40b509fa7718a3794b128a25198"
WALLET = "0x435d0d71b092bddc31c1281224f46405a2c43b95"
MULTISIG = "0x615af6b122e8450c100c96912f8fff2f61c0339f"
ML_KEY_HASH = "0xafd5a27fb545f3138ccf22de2ad8f3b5490243dbe12e0b4b81ccc905420bf0a9"
SLH_KEY_HASH = "0xc1d570962c26e6f7efb76140f031334e5cce8c6ccaef4e49f71e47242c43762f"
MS_KEY_HASHES = ["0x667c0e36a2e89adf98196437cb1fb63e7a5861f6224f69201aeb268daa9a4d4b", "0xdc9de81b427fc89ed5db7f8bab55fe1c875d3638fa017aafb28594ed4474cfa4", "0xa12be3cba6f7806b38c1c11199ecefbdb0a978e6da97b8c7a0d0de22555577c3", "0x1fa93983ac6a7e26bf8afb2f78e9a21f0c30aa43e165aaa89bfb305c96ecfa1c", "0xdb1e7fee5501e9b8e9f5cbde82f1b82af60b360d76a7cd507ffd1989b12e36e8"]

# name: (address, runtime bytes, deploy tx, block, gasUsed, eth_estimateGas)
CREATES = {
    "Wave19Token": ("0x7cf77813139de40b509fa7718a3794b128a25198", 1350, "0x7348e9fa93ec9d8c91f8b12b47078cb78c503e2542b2709b47d54356d71bd32b", 35761, 2519874, 2355983),
    "PQProgrammableWallet": ("0x435d0d71b092bddc31c1281224f46405a2c43b95", 3582, "0x9e8ea08ee417e8a138b60830879cbce2bd038f10060936ca2dbe42f0b452825e", 35762, 6083876, 5948271),
    "PQ3of5Multisig": ("0x615af6b122e8450c100c96912f8fff2f61c0339f", 3585, "0x8cdbd4e9e8be09dad98fcd3d855ee71a3b04a3e38824c2a3d52dabdd47382057", 35822, 6311126, 6177324),
}

# (label, tx hash, block, status, gasUsed, calldata bytes incl. 4-byte selector)
TXS = [
    ("t1 fund wallet 0.06 XDC", "0x62c8ff739f2322c4a968a7a26b8e8ba4f0c353475d5ac6e1d86287610ed9ca01", 35765, 1, 21067, 0),
    ("t1 fund wallet 150 W19T", "0xd42865e73c442e4c8ab9caa9f1f8e276212e85212a7aa97620420486386d1fe1", 35766, 1, 140592, 68),
    ("t1 ECDSA spend 0.01 XDC", "0x6d1fba07fa68883387da763351725e3c3b5d0251c86b6853c19e8061029d9f0f", 35769, 1, 169903, 292),
    ("t1 ECDSA spend 30 W19T", "0x5d4c40f6d21c99fa97aefae62a9cf035516c7b34043bff24d30a6ea4784b47c1", 35771, 1, 188928, 292),
    ("t1 rotate in-place ECDSA -> ML-DSA-65 (0x0113)", "0xe57762ba4aed2c92ddea7c751e9ed490b9d23fef0de98d610df0e173f1f56f73", 35775, 1, 381164, 5668),
    ("t1 NEG1 old ECDSA signer spends 0.001 XDC -> revert", "0xc678e57f13246a4e571579494933e5ddd070be3f56f005c626a23c9b395211ac", 35778, 0, 33688, 292),
    ("t1 NEG2 ML-DSA-65 spends 71 W19T (> remaining 70) -> revert", "0xefcc604dd1d8734ef11beecf456b2dabb3b49785142a93b83fee1e237e899a4b", 35780, 0, 365464, 5476),
    ("t1 ML-DSA-65 spend 0.015 XDC", "0x944b5c5eeab536908f557015a8f04db149b1cb797aab2540134551979bc7cd34", 35783, 1, 365464, 5476),
    ("t1 ML-DSA-65 spend 40 W19T", "0x0e1d364b0bd631e3cb280af80a9ce83f023e97242e46022c1f58f9ebc2447193", 35798, 1, 365464, 5476),
    ("t1 rotate in-place ML-DSA-65 -> SLH-DSA-SHA2-128s (0x0115)", "0x0a6af0e80e15f73953a0b41464303c0f014744f6a9a549049254eda4ee31ba41", 35806, 1, 877464, 13476),
    ("t1 NEG3 old ML-DSA-65 signer spends 0.001 XDC -> revert", "0xe8b23c70fa91b1335038eeea0bc43736a3bc215b65522562bc90199607d200b8", 35809, 0, 365464, 5476),
    ("t1 SLH-DSA-128s spend 0.01 XDC", "0x3ace5579266c325b815836097df3e9c3060d99278a6e700f0731e5eb81f90ec3", 35811, 1, 533400, 8100),
    ("t1 SLH-DSA-128s spend 30 W19T (exact exhaustion)", "0x115a8ed8c2228ed6662a4a8e825022a4acc9fbc3b68703937da57369ebe62901", 35813, 1, 533400, 8100),
    ("t1 NEG4 SLH-DSA-128s spends 1 wei W19T -> revert", "0xb384b630b27105c0995dacae8654bb0ca2ca8a3b78e4cb8b8120dd4498b89889", 35816, 0, 533400, 8100),
    ("t2 fund multisig 0.05 XDC", "0x9c0b607ae016b0288d01deaf5dbbf4be8fb8a08b49b1da3b402dbbf02a4597ad", 35823, 1, 21067, 0),
    ("t2 NEGa under-threshold inline [0,1] (2 sigs) -> revert", "0x1f1c0946599a6ed7a95e9fc675a013c1a0284760f466b7a72262af6317bc4c9e", 35825, 0, 727960, 11140),
    ("t2 NEGb duplicate signer inline [0,0,1] -> revert", "0x6978ed4ecafdd714b39cff9515441e125822faa5d2358b0953859e11b14bc4fb", 35827, 0, 1076120, 16580),
    ("t2 NEGc tampered 3rd ML-DSA-65 sig inline [0,1,2] -> revert", "0xbd8a19b2756325c7929960b0881e66f2af3737c68736dd993b74da32824ce1fa", 35829, 0, 1076120, 16580),
    ("t2 POSa executeInline 3-of-5 [0,1,2] 0.01 XDC", "0xd4d69ebed621a571a70475f728bb443bf1a12ff07d5e61ba70cff69f56617d8b", 35831, 1, 1076120, 16580),
    ("t2 POSb registerPubkey id=0 (1,952 B ML-DSA-65 pk)", "0xa9f0b5e7c96874d87d38a0db064872669b0d561b5f18c4a70e9d5ef4e7913c42", 35836, 1, 6990337, 2052),
    ("t2 POSb registerPubkey id=1 (1,952 B ML-DSA-65 pk)", "0x47acedc24456b88e50ee62e320881512800f020415e3a656fb78d0183cd71ff3", 35838, 1, 6990397, 2052),
    ("t2 POSb registerPubkey id=2 (1,952 B ML-DSA-65 pk)", "0xce96f3d6b8c6c1381847dd2ab7fd675720e4a6308fa0966dd04f5a2dd77a7416", 35840, 1, 6990409, 2052),
    ("t2 NEGd registerPubkey id=3 with signer 4 key (hash mismatch) -> revert", "0xad1202913978f903157ea3e0664b467ec406e7238a8be2b7f9dceccf9a93b5af", 35842, 0, 146328, 2052),
    ("t2 NEGe executeIndexed [0,3,4] with unregistered id 3 -> revert", "0x58c265ba5a26e2375fcc27e0e90c66a6f9c194ab375ede594aeaf6541df70408", 35848, 0, 684952, 10468),
    ("t2 POSc executeIndexed 3-of-5 [0,1,2] 0.01 XDC", "0xf9eb1015ed7e226ba9b2fb15956a7ab8277a13ffab11b578f0eedb26aac4dbf9", 35851, 1, 684952, 10468),
    ("t2 NEGf executeIndexed [0,3,4] (ordered, unregistered ids 3,4) -> revert", "0xa6fd1fb982335379a9fc2c0d612aacac3f220722e11e8765f957dc3dd5beed61", 35861, 0, 684952, 10468),
]

ROTATED_TOPIC = "0x4ab4a0b1"  # AuthorityRotated(uint32,uint8,uint8,bytes32,bytes32,uint256,uint256,uint256,uint256)

passed = 0
failed = 0


def rpc(method, params=None):
    payload = json.dumps({"jsonrpc": "2.0", "id": 1, "method": method, "params": params or []}).encode()
    req = urllib.request.Request(RPC, data=payload, headers={"Content-Type": "application/json", "User-Agent": UA})
    with urllib.request.urlopen(req, timeout=60) as r:
        j = json.loads(r.read().decode())
    if "error" in j:
        raise RuntimeError(f"{method}: {j['error']}")
    return j["result"]


def check(label, cond, detail=""):
    global passed, failed
    if cond:
        passed += 1
        print(f"PASS  {label}" + (f"  [{detail}]" if detail else ""))
    else:
        failed += 1
        print(f"FAIL  {label}" + (f"  [{detail}]" if detail else ""))


def call(to, selector, arg=None):
    data = "0x" + selector + ("" if arg is None else hex(arg)[2:].rjust(64, "0") if isinstance(arg, int) else arg[2:].rjust(64, "0"))
    return rpc("eth_call", [{"to": to, "data": data}, "latest"])


def call_int(to, selector, arg=None):
    return int(call(to, selector, arg), 16)


def words(hexdata):
    h = hexdata[2:]
    return [int(h[i:i + 64], 16) for i in range(0, len(h), 64)]


def main():
    cv = rpc("web3_clientVersion")
    check("web3_clientVersion returns xone client", isinstance(cv, str) and cv.startswith("xone/"), cv)
    cid = int(rpc("eth_chainId"), 16)
    check("eth_chainId == 5051 (0x13bb)", cid == 5051, hex(cid))
    stage = rpc("eth_getPqMigrationStage")
    check("eth_getPqMigrationStage == stage4PurePq", stage.get("stage") == "stage4PurePq", str(stage.get("stage")))
    pcs = rpc("eth_getPqPrecompiles")
    names = {p["address"][-4:]: p for p in pcs}
    check("eth_getPqPrecompiles lists 0x0113 VERIFY_MLDSA65 (pk 1952 B, sig 3309 B)",
          "0113" in names and names["0113"]["name"] == "VERIFY_MLDSA65"
          and int(names["0113"]["publicKeyBytes"], 16) == 1952 and int(names["0113"]["signatureBytes"], 16) == 3309)
    check("eth_getPqPrecompiles lists 0x0115 VERIFY_SLHDSA_SHA2_128S (pk 32 B, sig 7856 B)",
          "0115" in names and names["0115"]["name"] == "VERIFY_SLHDSA_SHA2_128S"
          and int(names["0115"]["publicKeyBytes"], 16) == 32 and int(names["0115"]["signatureBytes"], 16) == 7856)
    check("GAP-04 recheck: gasIsPlaceholder flag recorded for 0x0113/0x0115",
          all("gasIsPlaceholder" in p for p in pcs),
          "gasIsPlaceholder=" + ",".join(str(p.get("gasIsPlaceholder")) for p in pcs))

    print("\n-- Deployed contracts & GAP-02 CREATE estimate deltas --")
    for name, (addr, rt, txh, blk, gas, est) in CREATES.items():
        code = rpc("eth_getCode", [addr, "latest"])
        check(f"{name} runtime bytecode == {rt} B", (len(code) - 2) // 2 == rt, f"{(len(code) - 2) // 2} B at {addr}")
        rc = rpc("eth_getTransactionReceipt", [txh])
        check(f"{name} deploy receipt status=1 blk={blk} gasUsed={gas}",
              rc is not None and int(rc["status"], 16) == 1 and int(rc["blockNumber"], 16) == blk
              and int(rc["gasUsed"], 16) == gas and rc["contractAddress"].lower() == addr)
        check(f"GAP-02 {name}: CREATE eth_estimateGas {est} < gasUsed {gas}", est < gas, f"used-est=+{gas - est}")

    print("\n-- Transactions --")
    for label, txh, blk, st, gas, cd in TXS:
        rc = rpc("eth_getTransactionReceipt", [txh])
        tx = rpc("eth_getTransactionByHash", [txh])
        if rc is None or tx is None:
            check(f"{label}", False, "missing receipt/tx")
            continue
        got_cd = (len(tx["input"]) - 2) // 2
        ok = (int(rc["status"], 16) == st and int(rc["blockNumber"], 16) == blk
              and int(rc["gasUsed"], 16) == gas and got_cd == cd)
        check(f"{label}", ok, f"blk={int(rc['blockNumber'], 16)} status={int(rc['status'], 16)} gasUsed={int(rc['gasUsed'], 16)} calldata={got_cd} B")

    print("\n-- Track 1 final state: PQProgrammableWallet --")
    check("Wave19Token decimals == 18", call_int(TOKEN, "313ce567") == 18)
    check("wallet scheme == 2 (SLH-DSA-SHA2-128s)", call_int(WALLET, "8518b0ad") == 2)
    check("wallet epoch == 2 (two in-place rotations)", call_int(WALLET, "900cf0cf") == 2)
    check("wallet nonce == 8", call_int(WALLET, "affed0e0") == 8)
    check("wallet currentAuthority == keccak256(SLH-DSA pk)", call(WALLET, "dea8dbea").lower() == SLH_KEY_HASH.lower(), SLH_KEY_HASH)
    check("wallet pqKeyHash == keccak256(SLH-DSA pk)", call(WALLET, "e10e6a89").lower() == SLH_KEY_HASH.lower())
    check("wallet pqKeyHash != keccak256(ML-DSA-65 pk) (old PQ key retired)", call(WALLET, "e10e6a89").lower() != ML_KEY_HASH.lower())
    na = call_int(WALLET, "e8e2cb09")
    ta = call_int(WALLET, "89667937")
    check("wallet native allowance remaining == 0.015 XDC", na == 15 * 10**15, f"{na} wei")
    check("wallet token allowance remaining == 0 W19T (exact exhaustion)", ta == 0, f"{ta}")
    xb = int(rpc("eth_getBalance", [WALLET, "latest"]), 16)
    tb = call_int(TOKEN, "70a08231", WALLET)
    check("wallet XDC balance == 0.025 XDC (0.06 - 0.01 - 0.015 - 0.01)", xb == 25 * 10**15, f"{xb} wei")
    check("wallet W19T balance == 50 W19T (150 - 30 - 40 - 30)", tb == 50 * E, f"{tb}")

    # Rotation events prove allowances were preserved at each rotation (same address, no asset movement)
    rots = []
    for label, txh, blk, st, gas, cd in TXS:
        if "rotate in-place" in label:
            rc = rpc("eth_getTransactionReceipt", [txh])
            for lg in rc["logs"]:
                if lg["address"].lower() == WALLET and lg["topics"][0].startswith(ROTATED_TOPIC):
                    rots.append((label, int(lg["topics"][1], 16), words(lg["data"])))
    check("2 AuthorityRotated events emitted by the same wallet address", len(rots) == 2, f"{len(rots)}")
    if len(rots) == 2:
        _, ep1, w1 = rots[0]
        _, ep2, w2 = rots[1]
        # data: oldScheme, newScheme, oldAuthority, newKeyHash, nativeAllow, tokenAllow, oldKeyPcGas, newKeyPcGas
        check("rotation 1 epoch=1 ECDSA(0) -> ML-DSA-65(1)", ep1 == 1 and w1[0] == 0 and w1[1] == 1)
        check("rotation 1 preserved allowances 0.04 XDC / 70 W19T", w1[4] == 4 * 10**16 and w1[5] == 70 * E,
              f"{w1[4]} / {w1[5]}")
        check("rotation 1 newKeyHash == keccak256(ML-DSA-65 pk)", "0x" + hex(w1[3])[2:].rjust(64, "0") == ML_KEY_HASH.lower())
        check("rotation 2 epoch=2 ML-DSA-65(1) -> SLH-DSA-SHA2-128s(2)", ep2 == 2 and w2[0] == 1 and w2[1] == 2)
        check("rotation 2 preserved allowances 0.025 XDC / 30 W19T", w2[4] == 25 * 10**15 and w2[5] == 30 * E,
              f"{w2[4]} / {w2[5]}")
        check("rotation 2 newKeyHash == keccak256(SLH-DSA pk)", "0x" + hex(w2[3])[2:].rjust(64, "0") == SLH_KEY_HASH.lower())
        print(f"      precompile gas in rotation events: rot1 new ML-DSA-65 {w1[7]}; rot2 old ML-DSA-65 {w2[6]}, new SLH-DSA-128s {w2[7]}")

    print("\n-- Track 2 final state: PQ3of5Multisig --")
    check("multisig THRESHOLD == 3", call_int(MULTISIG, "785ffb37") == 3)
    check("multisig nonce == 2 (one inline + one indexed execution)", call_int(MULTISIG, "affed0e0") == 2)
    mb = int(rpc("eth_getBalance", [MULTISIG, "latest"]), 16)
    check("multisig XDC balance == 0.03 XDC (0.05 - 0.01 - 0.01)", mb == 3 * 10**16, f"{mb} wei")
    for i in range(5):
        h = call(MULTISIG, "c5c5c599", i).lower()
        check(f"multisig signerKeyHash[{i}] matches", h == MS_KEY_HASHES[i].lower(), h)
    for i in range(5):
        ln = call_int(MULTISIG, "dab3657e", i)
        exp = 1952 if i < 3 else 0
        check(f"multisig registeredPubkeyLength({i}) == {exp}", ln == exp, f"{ln}")
    for i in range(5):
        reg = call_int(MULTISIG, "f4e9fb56", i)
        check(f"multisig isRegistered({i}) == {i < 3}", bool(reg) == (i < 3), f"{reg}")

    print(f"\nSUMMARY: {passed}/{passed + failed} PASS ({failed} FAIL)")
    sys.exit(0 if failed == 0 else 1)


if __name__ == "__main__":
    main()
