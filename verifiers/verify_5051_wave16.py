#!/usr/bin/env python3
"""Zero-dependency Python 3 standalone verifier for Wave 16 on https://rpc.xone.sh/5051 (verified 2026-12-19).

Tracks: 1) EIP-8565 VOUCH (0xa5) probe + DELEGATECALL TSTORE vouch-spoofing on a 0xef0101 account,
        2) Hybrid secp256k1 AND ML-DSA-65 (0x0113) account with one-way dropClassicalKey(),
        3) ERC-8547 anchorDailyRoot on-chain completion (Wave 14 Track 4),
        4) ERC-7683 cross-chain intent settlement escrow with ML-DSA-65 (0x0113) filler quotes.
Usage: python3 verify_5051_wave16.py [RPC_URL]
"""
import json
import sys
from pathlib import Path
import urllib.request

RPC = sys.argv[1] if len(sys.argv) > 1 else "https://rpc.xone.sh/5051"
UA = "xone-5051-wave16-verifier/1.0"

DEPLOYER = "0xca69057ab974c775899f52d66682b386f2bba7a3"
RECIPIENT = "0x93364d720116b3bb9528276143c9858e5590fede"
MIGRATED = "0xe5f6682985429b39811e219f9ec618fbfe8467ff"
XFER_TOPIC = "0xddf252ad1be2c89b69c2b068fc378daa952ba7f163c4a11628f55a4df523b3ef"

CONTRACTS = {
    "VouchProbe": ("0xf7c7de12eca984d8c9d5b7ddac1a37d996133d48", 13, "0x6728c500469ceb9667c982077c219b4cf8e225a2d5e051fd7d1a2568ac110d5b", 28585, 227898, 44677),
    "ControlProbe": ("0x0fd0453f77199859445f2b654388a93837f5acfa", 13, "0x1152bd22307fb05f5a505e64205820e5c3be55378a87de91393b7607bd3dfb93", 28586, 227898, 44677),
    "TStoreDelegateLib": ("0x0261024f5adA95F7c04eda587d154D492D1C4CFA", 153, "0xf21153f5117c1085bc6db3d1426214a09f1f3dbd5af9a81bbcd3d5f9a5b9a6cf", 28597, 444603, 264242),
    "MigratedSpoofAccount": ("0xacd152Fd05D4215C38c30212023B63115450411E", 888, "0x5741c361a6d77344d49c7c45249347d3cd2818b5d2ffaf0d02cec9a48dad8cd9", 28598, 1582447, 1411116),
    "UnupgradeableEcRecoverVerifier": ("0xCdc61F03d0428cC148096A73a2317ca47346751c", 779, "0xdd741f7cb828e90900cb85350f0a2f3c5ad0769d81c70e92cd81dda7f7d992d4", 28599, 1414645, 1241982),
    "HybridK1AndMLDSAAccount": ("0x1f86376FBe7687f129887e582AFE9626a0C50D05", 1506, "0x3ad091151b62f3d62353cd8caafdce8f809081077b0d711d0939d766f3866293", 28780, 2538191, 2374445),
    "ERC7683PQSettler": ("0x6E4E9CdeDA819422bdC5AB0AA9656D6E2C5feE00", 1836, "0x9c11e5c9f09d64badf7f76d732b119d4a4651c328309c483fb406b7943ff00ea", 28808, 3048368, 2888672),
}
PROBE_RUNTIME = "0x6001602aa560015f5260205ff3"

T1_TXS = [
    ("T1a on-chain VouchProbe call (0xa5) halts INVALID", "0xbc0c75ac493f60c66092ec3cc20297b7215b48bc2c5b138bd9b34ad3e885e620", 0, 28588, CONTRACTS["VouchProbe"][0]),
    ("T1a on-chain ControlProbe call (0x5b) succeeds", "0x24763b3685c66848084a40727ae0a7e564e0b68356a1a0112484ad95c494969b", 1, 28589, CONTRACTS["ControlProbe"][0]),
    ("T1b Type 0x04 delegate migrated EOA -> MigratedSpoofAccount", "0x3ee5c1156159b2dffcca7237af08db6cd7e8bc5561867b046bcace796fcbe63f", 1, 28611, MIGRATED),
    ("T1b upgradeTo7851 (SETSELFDELEGATE 0xA7) -> 0xef0101", "0x278ccc72fcbfdf9d1720994727e4ed08d2fc4ea6df830515fbd5feba88145c8b", 1, 28613, MIGRATED),
    ("T1b-A direct release() with migrated ECDSA sig, no vouch REVERTS", "0x53635d10ae9864e7d75899e75817d81e1226bd3c94d8a9e49f65573cf41474ed", 0, 28697, CONTRACTS["UnupgradeableEcRecoverVerifier"][0]),
    ("T1b-B spoofViaLibrary: DELEGATECALL TSTORE vouch + release SUCCEEDS", "0x0711cd0cea45b255681cf9c28e20e186314bb97bb48629193c92a49685f23043", 1, 28699, MIGRATED),
    ("T1b-C benignLibraryWrite(scratch slot == vouch slot) SUCCEEDS", "0x790b971335d6993caae742d58c00e29e7ff2abf4a40e2065116d6c60e3e15e78", 1, 28701, MIGRATED),
    ("T1b-C direct release() in next tx REVERTS (transient vouch cleared)", "0xdc7344ec4f53491422112e1a2ef6468fab6711b359cdcd5d4cfb256445ee1b77", 0, 28702, CONTRACTS["UnupgradeableEcRecoverVerifier"][0]),
]
HYB = CONTRACTS["HybridK1AndMLDSAAccount"][0]
T2_TXS = [
    ("T2 fund hybrid account 0.05 XDC", "0xb5d853beabed7a7f4d3c5586cc46054bea58a1734305b5c4d0a6ca60441c0886", 1, 28781),
    ("T2-1 valid k1 + tampered ML-DSA-65 REVERTS", "0x6707010d583992584440931cf5b45cab66d85212b2ce3bf417de7c78036fe206", 0, 28782),
    ("T2-2 tampered k1 + valid ML-DSA-65 REVERTS", "0x504a3ad128233635e7d87454c5905b86a14f7cad4e22f821ae8e82cfeba9f9f0", 0, 28784),
    ("T2-3 valid k1 AND valid ML-DSA-65 execute 0.01 XDC SUCCEEDS", "0x6c19dc986c150e325bfc3ae21702f72121fa20f598d73b67d391260cea52b801", 1, 28786),
    ("T2-4a dropClassicalKey tampered k1 REVERTS", "0x6818cb994528a686b9661fc8631f87560d3d5f587df3b1659f496ea496fb6348", 0, 28788),
    ("T2-4b dropClassicalKey tampered ML-DSA-65 REVERTS", "0x98c81554a9877306676cc3e61cc61ee372d99f06c0c0bccc407d14842db33bc5", 0, 28789),
    ("T2-4 dropClassicalKey valid k1 AND valid ML-DSA-65 SUCCEEDS", "0x9b5d6f94720d2c4cf39ba6c22fac676ef213ea6c9dec0331edd9727a67231289", 1, 28790),
    ("T2-5a post-drop execute with non-empty k1 sig REVERTS", "0x327d4efad7a478b173a61244679cff3b1ac88fabae411b9f97644e7396b936f5", 0, 28792),
    ("T2-5 post-drop execute 0.01 XDC with ML-DSA-65 only SUCCEEDS", "0x86d1e6020461cf9807af20a9f58dbd564a0f53dd2af8c7f0ed90b6d132108219", 1, 28793),
    ("T2-6 dropClassicalKey again post-drop REVERTS (one-way)", "0x2ae902c504f5a222b8111a009bf9526516fcd0a9533555523b2a75a2dc7476d9", 0, 28795),
    ("T2-7 post-drop execute tampered ML-DSA-65 REVERTS", "0xffd992536dc8cc211028e85e59ee987bd3f017b384f7b34250fbb4a39773ed54", 0, 28796),
]
ERC8547 = "0xF4b0ceD4C62215B54c73e3180AEe3861089C1726"
T3_ANCHOR_TX = "0x54d088a816a4ce307b46958fd75e7761e6fb11a40b000e8322f8d984698e1ecf"
T3_DUP_TX = "0x7d35cf8d2826803516999d01a906fe12ee38efb9b4522e3a138e81bf9f2bc5d5"
T3_ROOT = "0x1a1eff449d21283dc5446040c9f1f2a6d007a774f46737d26a7034863f7b7fec"
T3_SLOT = "0x794719be69e2d0c69e37401d21ce486fd90446a9f4b451482f77db46a4b138da"
T3_LEAF0 = "0x13b5a5cad32eb0e9a169aa1bcdf240f06e60b84846e92ba15f99425b8b5fd652"
T3_PROOF0 = ["0xddec422a5ec0e1159e654a0ceeada8555d7533764e7664d203e0ea68d4bb5055", "0x9fd3fcd3fdc636a3161747f4928076d561d0e815d658a2ff29a7add04878bab6"]
T3_FORGED = "0x37162b3ba001bd03da46e3c47dc21c8449062535ac788c7a53e21b567f779500"

SETTLER = CONTRACTS["ERC7683PQSettler"][0]
ORDER1 = "82d957e8d670cfa811009cd0bba473df0977000d9b155d29ce8b6f43d5d044e8"
ORDER2 = "e1e382a4e7954bdcf8eee88945bbb58288627ed183eec52271e05ef209b439ad"
T4_TXS = [
    ("T4 openOrder #1 (0.02 XDC escrow)", "0xba06855a713a3530e1aaa18add15fe712e0b8a04a4a79dbe923845642563fce2", 1, 28810),
    ("T4 fill #1 tampered ML-DSA-65 filler quote REVERTS", "0x04352bcc751a5de23f38fcd1bc52968cc6a2e277a9293a54be71f49c29ea0624", 0, 28812),
    ("T4 fill #1 unregistered filler pubkey REVERTS", "0xfe0b75173889e62a6c570e400003363631b3fa9cf259db63dfa6457496cb824f", 0, 28814),
    ("T4 fill #1 valid ML-DSA-65 quote settles 0.02 XDC", "0x3b9607e067059ac2ace0f4eb3bb516a02d4a61a3e93055561f7c26ff06d4afa1", 1, 28815),
    ("T4 fill #1 again (already filled) REVERTS", "0x602d8dc0e516615f5af68ee317bbaf983699637f58c4f0e1408fead0c7cb629a", 0, 28816),
    ("T4 openOrder #2 (0.01 XDC escrow, short deadline)", "0x41d5b50b5c012b7aba20cc9120220df22b2c081ae4b7fd50590dc9ff4985c6ac", 1, 28818),
    ("T4 refundExpired #2 before deadline REVERTS", "0xc6fbf0d05c0ecd47c1518473f5eb1d1a4cb7654a6b71014b244dbe8293a4c8de", 0, 28820),
    ("T4 refundExpired #2 after deadline returns 0.01 XDC", "0xf7e6411f7497218853cf77ac56def4cdd09070807a53e89267ac35b4dc02b756", 1, 28838),
]

SEL = {"nonce": "0xaffed0e0", "classicalDropped": "0xe767fb83", "classicalSigner": "0x1528ae6d",
       "orderCount": "0x2453ffa8", "getOrder": "0x5778472a", "dailyRoot": "0xb49286dd", "verifyActionInclusion": "0x2769a777"}

passed = 0
failed = 0


def rpc_raw(method, params=None):
    data = json.dumps({"jsonrpc": "2.0", "id": 1, "method": method, "params": params or []}).encode()
    req = urllib.request.Request(RPC, data=data, headers={"Content-Type": "application/json", "User-Agent": UA})
    with urllib.request.urlopen(req, timeout=30) as r:
        return json.loads(r.read().decode())


def rpc(method, params=None):
    j = rpc_raw(method, params)
    if "error" in j:
        raise RuntimeError(f"{method} error: {j['error']}")
    return j["result"]


def check(name, cond, detail=""):
    global passed, failed
    if cond:
        passed += 1
        print(f"[PASS] {name}" + (f" -- {detail}" if detail else ""))
    else:
        failed += 1
        print(f"[FAIL] {name}" + (f" -- {detail}" if detail else ""))


def call(to, data):
    return rpc_raw("eth_call", [{"to": to, "data": data}, "latest"])


def call_u256(to, data):
    return int(call(to, data)["result"], 16)


def words(hexstr):
    h = hexstr[2:]
    return [h[i:i + 64] for i in range(0, len(h), 64)]


def receipt_check(label, txh, status, block, to=None):
    rc = rpc("eth_getTransactionReceipt", [txh])
    tx = rpc("eth_getTransactionByHash", [txh])
    ok = rc is not None and int(rc["status"], 16) == status and int(rc["blockNumber"], 16) == block
    if to is not None and tx is not None:
        ok = ok and (tx.get("to") or "").lower() == to.lower()
    detail = f"tx={txh} blk={int(rc['blockNumber'], 16) if rc else None} st={rc['status'] if rc else None} gasUsed={int(rc['gasUsed'], 16) if rc else None}"
    check(label, ok, detail)
    return rc


def main():
    print(f"Wave 16 verifier against {RPC} (verification date 2026-12-19)\n")
    check("Chain ID == 0x13bb (5051)", rpc("eth_chainId") == "0x13bb")
    cv = rpc("web3_clientVersion")
    check("web3_clientVersion includes v0.2.21-b094d581 or v0.2.21-006270e6", any(v in cv for v in ("v0.2.21-b094d581", "v0.2.21-006270e6")), cv)
    st = rpc("eth_getPqMigrationStage", [])
    check("PQ migration stage == stage4PurePq", st.get("stage") == "stage4PurePq", str(st.get("stage")))
    pre = {p["address"].lower(): p for p in rpc("eth_getPqPrecompiles", [])}
    check("Precompile 0x0113 ML-DSA-65 active", pre.get("0x" + "0" * 36 + "0113", {}).get("name") == "VERIFY_MLDSA65")
    check("Precompile 0x0115 SLH-DSA-SHA2-128s active", pre.get("0x" + "0" * 36 + "0115", {}).get("name") == "VERIFY_SLHDSA_SHA2_128S")

    for name, (addr, size, dtx, dblk, used, est) in CONTRACTS.items():
        code = rpc("eth_getCode", [addr, "latest"])
        check(f"Deploy bytecode {name} ({size} B)", (len(code) - 2) // 2 == size, f"{(len(code) - 2) // 2} B at {addr}")
        rc = rpc("eth_getTransactionReceipt", [dtx])
        ok = rc is not None and int(rc["status"], 16) == 1 and int(rc["blockNumber"], 16) == dblk and (rc.get("contractAddress") or "").lower() == addr
        check(f"Deploy receipt {name} status 0x1", ok, f"blk={dblk} gasUsed={int(rc['gasUsed'], 16) if rc else None}")
        gu = int(rc["gasUsed"], 16) if rc else 0
        check(f"GAP-02 CREATE estimate shortfall recorded {name}", gu == used and est < gu, f"est={est} used={gu} est-used={est - gu}")

    probe = CONTRACTS["VouchProbe"][0]
    check("VouchProbe runtime == PUSH1 01 PUSH1 2a VOUCH(a5) ... RETURN", rpc("eth_getCode", [probe, "latest"]).lower() == PROBE_RUNTIME)
    r = call(probe, "0x")
    msg = r.get("error", {}).get("message", "")
    check("T1a eth_call VouchProbe -> invalid opcode 0xa5 not defined (GAP-12)", "error" in r and "0xa5" in msg, msg or r.get("result"))
    e = rpc_raw("eth_estimateGas", [{"from": DEPLOYER, "to": probe, "data": "0x"}])
    check("T1a eth_estimateGas VouchProbe -> invalid opcode 0xa5", "error" in e and "0xa5" in e.get("error", {}).get("message", ""), str(e.get("error", {}).get("message", e.get("result"))))
    rc_ctrl = call(CONTRACTS["ControlProbe"][0], "0x")
    check("T1a eth_call ControlProbe (JUMPDEST instead of 0xa5) returns 1", rc_ctrl.get("result", "").endswith("1"), str(rc_ctrl.get("result")))
    for label, txh, status, block, to in T1_TXS:
        rc = receipt_check(label, txh, status, block, to)
        if "VouchProbe" in label and rc:
            tx = rpc("eth_getTransactionByHash", [txh])
            check("T1a VouchProbe tx consumed its full gas limit (exceptional halt)", int(rc["gasUsed"], 16) == int(tx["gas"], 16), f"gasUsed={int(rc['gasUsed'], 16)} gasLimit={int(tx['gas'], 16)}")

    code_m = rpc("eth_getCode", [MIGRATED, "latest"]).lower()
    check("T1b migrated EOA code == 0xef0101 || MigratedSpoofAccount", code_m == "0xef0101" + CONTRACTS["MigratedSpoofAccount"][0][2:], code_m)
    ver = CONTRACTS["UnupgradeableEcRecoverVerifier"][0]
    check("T1b verifier nonce == 1 (exactly one spoofed release)", call_u256(ver, SEL["nonce"]) == 1)
    tr = rpc_raw("debug_traceTransaction", [T1_TXS[5][1], {"tracer": "callTracer"}])
    if "result" in tr:
        kinds, ecrec, paid = [], None, None

        def walk(c):
            nonlocal ecrec, paid
            kinds.append(c["type"])
            if (c.get("to") or "").lower() == "0x" + "0" * 39 + "1":
                ecrec = c.get("output")
            if (c.get("to") or "").lower() == RECIPIENT:
                paid = int(c.get("value", "0x0"), 16)
            for k in c.get("calls", []) or []:
                walk(k)
        walk(tr["result"])
        check("T1b-B trace: migrated account DELEGATECALLs TStoreDelegateLib", "DELEGATECALL" in kinds, str(kinds))
        check("T1b-B trace: ecrecover returned the 0xef0101 migrated address (vouched)", (ecrec or "").lower().endswith(MIGRATED[2:]), str(ecrec))
        check("T1b-B trace: verifier paid 0.002 XDC to recipient", paid == 2 * 10**15, str(paid))
    else:
        # The trace is no longer available once the spoof block leaves the RPC's retained-state window.
        # Re-check the same three facts from the spoof transaction, its receipt logs and the verified sources.
        print(f"[INFO] debug_traceTransaction unavailable for spoof tx: {tr.get('error')}; using receipt, log and source evidence")
        spoof_tx = rpc("eth_getTransactionByHash", [T1_TXS[5][1]]) or {}
        spoof_rc = rpc("eth_getTransactionReceipt", [T1_TXS[5][1]]) or {}
        inp = (spoof_tx.get("input") or "0x").lower()
        lib = CONTRACTS["TStoreDelegateLib"][0].lower()
        called_lib = "0x" + inp[10 + 24:10 + 64] if len(inp) >= 10 + 64 else ""
        called_ver = "0x" + inp[10 + 64 + 24:10 + 128] if len(inp) >= 10 + 128 else ""
        try:
            src = (Path(__file__).resolve().parent.parent / "contracts" / "wave16" / "Wave16.sol").read_text()
        except OSError:
            src = ""
        body = src.split("function spoofViaLibrary(", 1)[1].split("function benignLibraryWrite(", 1)[0] if "function spoofViaLibrary(" in src else ""
        lib_has_tstore = "tstore(" in src.split("contract TStoreDelegateLib", 1)[1].split("contract ", 1)[0] if "contract TStoreDelegateLib" in src else False
        check("T1b-B receipt evidence: spoofViaLibrary tx to the migrated account succeeded, named TStoreDelegateLib as lib and the verifier, and the source DELEGATECALLs the TSTORE library",
              int(spoof_rc.get("status", "0x0"), 16) == 1 and (spoof_tx.get("to") or "").lower() == MIGRATED.lower()
              and inp.startswith("0x12a7c1e4") and called_lib == lib and called_ver == ver.lower()
              and "lib.delegatecall(" in body and lib_has_tstore,
              f"to={spoof_tx.get('to')} lib={called_lib} verifier={called_ver} selector={inp[:10]}")
        released = [l for l in spoof_rc.get("logs", []) if l["address"].lower() == ver.lower() and len(l["topics"]) >= 2]
        signer = ("0x" + released[0]["topics"][1][-40:]).lower() if released else ""
        check("T1b-B receipt evidence: verifier Released log names the 0xef0101 migrated address as signer (vouched)",
              signer == MIGRATED, signer)
        native = [l for l in spoof_rc.get("logs", [])
                  if l["address"].lower() == "0x" + "f" * 39 + "e"
                  and l["topics"][0].lower() == "0xddf252ad1be2c89b69c2b068fc378daa952ba7f163c4a11628f55a4df523b3ef"
                  and len(l["topics"]) >= 3
                  and ("0x" + l["topics"][1][-40:]).lower() == ver.lower()
                  and ("0x" + l["topics"][2][-40:]).lower() == RECIPIENT.lower()]
        paid_amt = int(native[0]["data"], 16) if native else None
        check("T1b-B receipt evidence: EIP-7708 native Transfer log shows the verifier paid 0.002 XDC to recipient",
              paid_amt == 2 * 10**15, str(paid_amt))
    gap10_tx = "0xf0343ff6b4fd60fed67c6ef9db663814c5e0dbd7e972138318567fa5020a0ec9"
    print(f"[INFO] GAP-10 observation: Type 0x04 tx {gap10_tx} from 0xef0101 EOA receipt={rpc('eth_getTransactionReceipt', [gap10_tx])}")

    for label, txh, status, block in T2_TXS:
        receipt_check(label, txh, status, block, HYB)
    check("T2 hybrid nonce() == 3", call_u256(HYB, SEL["nonce"]) == 3, str(call_u256(HYB, SEL["nonce"])))
    check("T2 hybrid classicalDropped() == true", call_u256(HYB, SEL["classicalDropped"]) == 1)
    signer = call(HYB, SEL["classicalSigner"]).get("result", "")
    check("T2 hybrid classicalSigner() == 0x2881fec7...5625", signer.lower().endswith("2881fec70afaef9e4558d7fc762e66a71ac45625"), signer)
    bal = int(rpc("eth_getBalance", [HYB, "latest"]), 16)
    check("T2 hybrid balance == 0.03 XDC (0.05 funded - 2 x 0.01 paid)", bal == 3 * 10**16, str(bal))

    rc = receipt_check("T3 ERC-8547 anchorDailyRoot(20261219) on-chain status 0x1", T3_ANCHOR_TX, 1, 28469, ERC8547)
    tx = rpc("eth_getTransactionByHash", [T3_ANCHOR_TX])
    check("T3 anchor tx gasUsed == 363,416 and selector anchorDailyRoot", rc is not None and int(rc["gasUsed"], 16) == 363416 and tx["input"].startswith("0x6fa542f2"), f"gasUsed={int(rc['gasUsed'], 16)}")
    receipt_check("T3 duplicate dayEpoch anchor on-chain REVERTS", T3_DUP_TX, 0, 28471, ERC8547)
    root = call(ERC8547, SEL["dailyRoot"] + f"{20261219:064x}").get("result", "")
    check("T3 dailyRoot(20261219) readback == merkleRoot", root.lower() == T3_ROOT, root)
    check("T3 storage slot readback == merkleRoot", rpc("eth_getStorageAt", [ERC8547, T3_SLOT, "latest"]).lower() == T3_ROOT)

    def inc(leaf):
        return SEL["verifyActionInclusion"] + f"{20261219:064x}" + leaf[2:] + f"{96:064x}" + f"{len(T3_PROOF0):064x}" + "".join(p[2:] for p in T3_PROOF0)
    check("T3 verifyActionInclusion(valid leaf) == true", call_u256(ERC8547, inc(T3_LEAF0)) == 1)
    check("T3 verifyActionInclusion(forged leaf) == false", call_u256(ERC8547, inc(T3_FORGED)) == 0)

    for label, txh, status, block in T4_TXS:
        receipt_check(label, txh, status, block, SETTLER)
    check("T4 settler orderCount() == 2", call_u256(SETTLER, SEL["orderCount"]) == 2)
    o1 = words(call(SETTLER, SEL["getOrder"] + ORDER1).get("result", "0x"))
    o2 = words(call(SETTLER, SEL["getOrder"] + ORDER2).get("result", "0x"))
    check("T4 order #1 status == 2 (filled), amount 0.02 XDC", len(o1) == 5 and int(o1[4], 16) == 2 and int(o1[2], 16) == 2 * 10**16, f"status={int(o1[4], 16) if len(o1) == 5 else None}")
    check("T4 order #1 recipient == recipient EOA", len(o1) == 5 and o1[1].endswith(RECIPIENT[2:]))
    check("T4 order #2 status == 3 (refunded), amount 0.01 XDC", len(o2) == 5 and int(o2[4], 16) == 3 and int(o2[2], 16) == 10**16, f"status={int(o2[4], 16) if len(o2) == 5 else None}")
    check("T4 settler balance == 0 (escrow fully settled/refunded)", int(rpc("eth_getBalance", [SETTLER, "latest"]), 16) == 0)
    logs = rpc("eth_getTransactionReceipt", [T4_TXS[3][1]]).get("logs", [])
    check("T4 fill tx emitted OrderFilled log for order #1", any(l["topics"][0].lower() == "0x5d716cb733ba007da5869c217db6eac4fcdce6d909b0d84271286fdc8f6234e1" and l["topics"][1].lower() == "0x" + ORDER1 for l in logs), f"logs={len(logs)}")
    check("T4 fill tx native XDC transfer log settler -> recipient (0.02 XDC)", any(l["topics"][0].lower() == XFER_TOPIC and l["topics"][1].endswith(SETTLER[2:]) and l["topics"][2].endswith(RECIPIENT[2:]) and int(l["data"], 16) == 2 * 10**16 for l in logs))
    rlogs = rpc("eth_getTransactionReceipt", [T4_TXS[7][1]]).get("logs", [])
    check("T4 refund tx emitted OrderRefunded log for order #2", any(l["topics"][0].lower() == "0x5573a774401f48f00a6daf92475b23c21e67cb0de431cf3d63cd0558188d155c" and l["topics"][1].lower() == "0x" + ORDER2 for l in rlogs), f"logs={len(rlogs)}")
    check("T4 refund tx native XDC transfer log settler -> opener (0.01 XDC)", any(l["topics"][0].lower() == XFER_TOPIC and l["topics"][1].endswith(SETTLER[2:]) and l["topics"][2].endswith(DEPLOYER[2:]) and int(l["data"], 16) == 10**16 for l in rlogs))

    print(f"\nSUMMARY: {passed}/{passed + failed} PASS, {failed} FAIL")
    sys.exit(0 if failed == 0 else 1)


if __name__ == "__main__":
    main()
