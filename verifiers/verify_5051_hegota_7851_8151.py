#!/usr/bin/env python3
"""Zero-dependency Python 3 verifier for Hegotá EIP-7851 / EIP-8151 parity
and live post-EIP-7702 ECDSA / ecrecover exposure (GAP-03) on xOne 5051.
"""
import json
import sys
import urllib.request

RPC = sys.argv[1] if len(sys.argv) > 1 else "https://rpc.xone.sh/5051"
UA = "xone-5051-verifier/1.0"

# Contracts & accounts
XFA = "0xcf7ca02f5cd8d0a4e1d4e547a936a9532134e675"
PERMIT2 = "0x58d0abb718a1ca0238d9a5c0f3a85d4f7e2945f2"
PQ1271 = "0x7f82b03e9a851e59f4a1de2046485501f4f3d28b"
DAPP = "0xaedf95de9d470e2adbd9cf68bad9ed66d97d268c"
ALICE = "0x1a68f80be40bbd5ac68a5a0c4dca91f06024e362"
SPENDER = "0x0d581b608d9d75a2994036818a9c8209dca3190c"
RECIPIENT = "0x93364d720116b3bb9528276143c9858e5590fede"

# Reference transactions (Test A)
REF_7702_TX = "0xa7590422c0634337c4ffb38085436631f0f67c4b0d8334bd2e81284a8cad2c91"
REF_8141_TX = "0xbdee622a1ac430501fbd5a8a62433e6d71d58f0277fbd29a753a882d5afac65f"
REF_PQ_FRAME_ACCT = "0x1f662db9bf3aa5ce7a2f8164e228f1627eac358a"
REF_DELEGATED_EOA = "0xdae285582ee9408af12f597fc581eccc1f6ee268"

# Live GAP-03 / EIP-7851 / EIP-8151 proof transactions (Test B)
TX_B1_FUND_XDC = "0x2ecd1ad582df4615cb0ca7f25788e573c5437fc6d316cdf6534786e0a1fa571b"
TX_B2_FUND_XFA = "0x756cfa0a206bab433e62088be2712e3ae127e0c07e136cf24be0501b696283a3"
TX_B3_APPROVE = "0xb8593d3e173d8805867cf5557da4d161092783bf7c21db71540d05989dd878f6"
TX_B4_7702 = "0xce5f8fab1cf264576d513d143f4637c2a68f671127a3ddfc526710ac2e5c6aa4"
TX_B5_CLASSICAL = "0x1c0762fe32990d04257c0dde27bed0bdafff92004dde290b169343792eda4376"
TX_B6_PERMIT2 = "0x45b35ad459c17727ac910f9cb630748f131cb2967b7f8f65f65dd3de832728fd"

# Live ERC-1271 mitigation transactions (Test C)
TX_C_ML_TAMPERED = "0x645dd06492bd5bcf054f07673655c4e3db0d04b17f2d7407c29199612048de09"
TX_C_ML_VALID = "0xcd11a62ee6aef0fe970a184a867e57322366a1e8371a99d81771b316147a2704"
TX_C_SLH_TAMPERED = "0x18ad354bcec87f6d11db46a033cc2678d23a0761cc3f46b3eb0bb9eb725c2ff8"
TX_C_SLH_VALID = "0x782856b7e9fb5e5d72327501c2bcf892b64cb43b2fd9d5f70ccb13e6f860a54d"

TRANSFER_TOPIC = "0xddf252ad1be2c89b69c2b068fc378daa952ba7f163c4a11628f55a4df523b3ef"
PERMIT_TOPIC = "0x0b0bf031efffadb99b38efb3f72c13031b3153200d54c32d86704949cd7c70aa"

passed = 0
failed = 0

def rpc_raw(method, params):
    body = json.dumps({"jsonrpc": "2.0", "id": 1, "method": method, "params": params}).encode()
    req = urllib.request.Request(
        RPC, data=body, headers={"Content-Type": "application/json", "User-Agent": UA}
    )
    with urllib.request.urlopen(req, timeout=30) as resp:
        return json.loads(resp.read())

def rpc(method, params):
    r = rpc_raw(method, params)
    if "error" in r:
        raise RuntimeError(f"{method} error: {r['error']}")
    return r["result"]

def check(name, cond, detail=""):
    global passed, failed
    if cond:
        passed += 1
        print(f"[PASS] {name}" + (f" -- {detail}" if detail else ""))
    else:
        failed += 1
        print(f"[FAIL] {name}" + (f" -- {detail}" if detail else ""))

def addr_w(a):
    return "00" * 12 + a[2:].lower()

def u256(x):
    return f"{x:064x}"

def xfa_balance(a, block="latest"):
    res = rpc("eth_call", [{"to": XFA, "data": "0x70a08231" + addr_w(a)}, block])
    return int(res, 16)

def main():
    # --- Test A: Live Baseline ---
    cid = rpc("eth_chainId", [])
    check("A1 eth_chainId == 0x13bb (5051)", cid == "0x13bb", cid)

    stage = rpc("eth_getPqMigrationStage", ["latest"])
    check(
        "A2 eth_getPqMigrationStage == stage4PurePq",
        stage.get("stage") == "stage4PurePq" and stage.get("stageIndex") == "0x4",
        f"stage={stage.get('stage')} idx={stage.get('stageIndex')}",
    )

    pre = rpc("eth_getPqPrecompiles", [])
    by_addr = {p["address"].lower(): p for p in pre}
    p113 = by_addr.get("0x0000000000000000000000000000000000000113", {})
    p115 = by_addr.get("0x0000000000000000000000000000000000000115", {})
    check(
        "A3 PQ precompile 0x0113 VERIFY_MLDSA65 active",
        p113.get("name") == "VERIFY_MLDSA65" and p113.get("baseGas") == "0x3e80" and p113.get("gasIsPlaceholder") is True,
        f"baseGas={p113.get('baseGas')} placeholder={p113.get('gasIsPlaceholder')}",
    )
    check(
        "A4 PQ precompile 0x0115 VERIFY_SLHDSA_SHA2_128S active",
        p115.get("name") == "VERIFY_SLHDSA_SHA2_128S" and p115.get("baseGas") == "0xea60" and p115.get("gasIsPlaceholder") is True,
        f"baseGas={p115.get('baseGas')} placeholder={p115.get('gasIsPlaceholder')}",
    )

    r7702 = rpc("eth_getTransactionReceipt", [REF_7702_TX])
    check(
        "A5 Ref EIP-7702 Type 0x04 receipt (blk 14820)",
        r7702["type"] == "0x4" and r7702["status"] == "0x1" and int(r7702["blockNumber"], 16) == 14820,
        f"type={r7702['type']} status={r7702['status']} gasUsed={int(r7702['gasUsed'],16):,}",
    )

    r8141 = rpc("eth_getTransactionReceipt", [REF_8141_TX])
    frames = [f.get("status") for f in r8141.get("frameReceipts", [])]
    check(
        "A6 Ref EIP-8141 Type 0x06 leanSPHINCS-144 receipt (blk 14978)",
        r8141["type"] == "0x6" and r8141["status"] == "0x1" and int(r8141["blockNumber"], 16) == 14978 and frames == ["0x1", "0x1", "0x1"],
        f"type={r8141['type']} gasUsed={int(r8141['gasUsed'],16):,} frames={frames}",
    )

    code_frame = rpc("eth_getCode", [REF_PQ_FRAME_ACCT, "latest"]).lower()
    check(
        "A7 PQ frame account calls verifier 0x81a3",
        "81a3" in code_frame,
        f"len={(len(code_frame)-2)//2} B",
    )

    # --- Test B: Live GAP-03 / Missing EIP-7851 + EIP-8151 Proof ---
    rc_b1 = rpc("eth_getTransactionReceipt", [TX_B1_FUND_XDC])
    check(
        "B1 Fund fresh EOA alice (EIP-8037 NEW_ACCOUNT = 204,600 gas)",
        rc_b1["status"] == "0x1" and int(rc_b1["blockNumber"], 16) == 21308 and int(rc_b1["gasUsed"], 16) == 204600,
        f"blk=21308 gasUsed={int(rc_b1['gasUsed'],16):,}",
    )

    rc_b2 = rpc("eth_getTransactionReceipt", [TX_B2_FUND_XFA])
    rc_b3 = rpc("eth_getTransactionReceipt", [TX_B3_APPROVE])
    check(
        "B2/B3 Fund 1,000 XFA + approve SimplePermit2",
        rc_b2["status"] == "0x1" and rc_b3["status"] == "0x1",
        f"fundBlk={int(rc_b2['blockNumber'],16)} approveBlk={int(rc_b3['blockNumber'],16)}",
    )

    rc_b4 = rpc("eth_getTransactionReceipt", [TX_B4_7702])
    alice_code = rpc("eth_getCode", [ALICE, "latest"]).lower()
    want_code = "0xef0100" + PQ1271[2:].lower()
    check(
        "B4 EIP-7702 Type 0x04 delegation of alice -> PQERC1271Account",
        rc_b4["type"] == "0x4" and rc_b4["status"] == "0x1" and int(rc_b4["blockNumber"], 16) == 21311 and alice_code == want_code,
        f"blk=21311 gasUsed={int(rc_b4['gasUsed'],16):,} code={alice_code}",
    )

    rc_b5 = rpc("eth_getTransactionReceipt", [TX_B5_CLASSICAL])
    check(
        "B5 [GAP-03 / Missing EIP-7851] Post-7702 classical Type 0x02 tx from alice succeeded",
        rc_b5["type"] == "0x2" and rc_b5["status"] == "0x1" and rc_b5["from"].lower() == ALICE and int(rc_b5["blockNumber"], 16) == 21313,
        f"blk=21313 type={rc_b5['type']} from={rc_b5['from']} gasUsed={int(rc_b5['gasUsed'],16):,}",
    )

    rc_b6 = rpc("eth_getTransactionReceipt", [TX_B6_PERMIT2])
    logs_b6 = rc_b6.get("logs", [])
    has_transfer = any(
        l["address"].lower() == XFA
        and l["topics"][0].lower() == TRANSFER_TOPIC
        and l["topics"][1].lower().endswith(ALICE[2:])
        and l["topics"][2].lower().endswith(SPENDER[2:])
        and int(l["data"], 16) == 500 * 10**18
        for l in logs_b6
    )
    has_permit = any(
        l["address"].lower() == PERMIT2
        and l["topics"][0].lower() == PERMIT_TOPIC
        and l["topics"][1].lower().endswith(ALICE[2:])
        and l["topics"][2].lower().endswith(SPENDER[2:])
        for l in logs_b6
    )
    check(
        "B6a [GAP-03 / Missing EIP-8151] SimplePermit2.permitTransferFrom drained 500 XFA from delegated alice",
        rc_b6["status"] == "0x1" and int(rc_b6["blockNumber"], 16) == 21315 and has_transfer and has_permit,
        f"blk=21315 gasUsed={int(rc_b6['gasUsed'],16):,} transfer={has_transfer} permitEvent={has_permit}",
    )

    # NOTE: historical state at blocks 21314-21315 is no longer served by the pruned public RPC, so the
    # 500 XFA drain is proven from the immutable Transfer log in the permit2 receipt (alice -> spender, 500 XFA),
    # together with the receipt of the earlier transfer that gave alice 1,000 XFA.
    TRANSFER_T0 = "0xddf252ad1be2c89b69c2b068fc378daa952ba7f163c4a11628f55a4df523b3ef"
    drain = [
        l for l in rc_b6["logs"]
        if l["address"].lower() == XFA and l["topics"][0] == TRANSFER_T0
        and l["topics"][1][-40:].lower() == ALICE[2:].lower() and l["topics"][2][-40:].lower() == SPENDER[2:].lower()
    ]
    rc_fund = rpc("eth_getTransactionReceipt", [TX_B2_FUND_XFA])
    funded = [
        l for l in rc_fund["logs"]
        if l["address"].lower() == XFA and l["topics"][0] == TRANSFER_T0 and l["topics"][2][-40:].lower() == ALICE[2:].lower()
    ]
    funded_amt = sum(int(l["data"], 16) for l in funded)
    drained_amt = sum(int(l["data"], 16) for l in drain)
    check(
        "B6b Receipt logs prove 500 XFA drain: alice funded 1,000 XFA, permit2 moved 500 XFA alice -> spender (blk 21315)",
        funded_amt == 1000 * 10**18 and len(drain) == 1 and drained_amt == 500 * 10**18,
        f"alice funded={funded_amt//10**18} XFA, drained={drained_amt//10**18} XFA, alice left={(funded_amt-drained_amt)//10**18} XFA",
    )

    # --- Test C: Live Mitigation Today (Native ERC-1271 PQ Smart Account) ---
    pq_code = rpc("eth_getCode", [PQ1271, "latest"]).lower()
    check(
        "C1 PQERC1271Account has native contract bytecode (not 0xef0100, no EOA ECDSA key)",
        (len(pq_code) - 2) // 2 == 1843 and not pq_code.startswith("0xef0100"),
        f"codeBytes={(len(pq_code)-2)//2}",
    )

    actions = int(rpc("eth_call", [{"to": DAPP, "data": "0x603032d2" + addr_w(PQ1271)}, "latest"]), 16)
    check("C2 DAppPermitConsumer.actionsBy(PQERC1271Account) == 2", actions == 2, f"actionsBy={actions}")

    for label, txh, exp_status in [
        ("C3a ML-DSA-65 tampered sig reverted", TX_C_ML_TAMPERED, "0x0"),
        ("C3b ML-DSA-65 valid ERC-1271 sig succeeded", TX_C_ML_VALID, "0x1"),
        ("C3c SLH-DSA-SHA2-128s tampered sig reverted", TX_C_SLH_TAMPERED, "0x0"),
        ("C3d SLH-DSA-SHA2-128s valid ERC-1271 sig succeeded", TX_C_SLH_VALID, "0x1"),
    ]:
        r = rpc("eth_getTransactionReceipt", [txh])
        check(label, r["status"] == exp_status, f"blk={int(r['blockNumber'],16)} status={r['status']} gasUsed={int(r['gasUsed'],16):,}")

    # Permit2 ecrecover call against PQERC1271Account must revert BadSignature() (0x5cd5d233)
    p_data = (
        "0x6789ad1d"  # permitTransferFrom((address,uint256,uint256,uint256,address,address),address,uint8,bytes32,bytes32)
        + addr_w(XFA) + u256(10**18) + u256(0) + u256(2**60)
        + addr_w(SPENDER) + addr_w(SPENDER) + addr_w(PQ1271)
        + u256(27) + u256(1) + u256(1)
    )
    sim = rpc_raw("eth_call", [{"from": SPENDER, "to": PERMIT2, "data": p_data}, "latest"])
    err = sim.get("error", {})
    check(
        "C4 SimplePermit2.permitTransferFrom against PQERC1271Account reverts BadSignature()",
        err.get("code") == 3 and err.get("data") == "0x5cd5d233",
        f"error={err}",
    )

    total = passed + failed
    print(f"\nSUMMARY: {passed}/{total} PASS")
    sys.exit(0 if failed == 0 else 1)

if __name__ == "__main__":
    main()
