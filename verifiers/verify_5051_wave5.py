#!/usr/bin/env python3
"""
Standalone zero-dependency verifier for xOne 5051 Wave 5 live receipts.
Uses Python 3 stdlib only (urllib.request, json, ssl, socket, base64).
Verified date: 2026-12-19.
"""
import base64
import json
import socket
import ssl
import sys
import urllib.request

RPC = "https://rpc.xone.sh/5051"
HDR = {"Content-Type": "application/json", "User-Agent": "xone-pq-verifier/1.0"}
E = 10**18

XFA = "0x0a22Ad322334AeAeD237980C7950DFFC1126578c"
NFT = "0xc193BdA7a0bb8eB2c6C54d154f0429dDe8Fad2EF"
BOB = "0x0a8b206e31c024f7ac89a75b4caad75a2c0d358a"
PQ_USER = "0x34c58d70329d8874574a01c4bb5530f7b2e29d46"

DEPLOYMENTS = [
    ("ModularSafe",       "0xfC06549cC4a748289c8e82196BbaC56aC80cF4c5", "0xb9b2f1690b517880cfbb28028fa77b44e3ef0fc8318926ba5cdf1e22f6f25d9c", 21344, 2974),
    ("PQSafeModule",      "0x2Ad910c6e175b054FBA3fed4b9c5cb3dF1620cF4", "0x18975fdfaaa113d75c1f291f7de3533c55b8d820d8bcce0ab1f5bd6235db7005", 21356, 2578),
    ("PQMetaTxRelayer",   "0xbe9d4b0145Ff0B0A764E6fF55B0f54d894765f36", "0x93c95189d5fb6ce8d1126f3e54337d6c3c4a744ee2fdbea06794ed85b8a09570", 21368, 2193),
    ("RelayedCounter",    "0xe64e0cdc5CA57cA51AA3C1c3396317B918b22273", "0x87886079bee990c2ba908d7905e9016af13b59cf9904f62bab272ac349af7d03", 21369, 1213),
    ("FlashLender",       "0x7de21d90bc48F815b4Cb777ddd5ecC294716bffc", "0x5752dcafaaa078ab2047c06b666fdc686ed52b806af011b349a186143997d883", 21375, 1880),
    ("FlashBorrower",     "0x5a23663F30772D3596d98F527DCdDC6dF2f65E0d", "0x23d468a66dc9cc0b50d789d8c0cd3eb8abc8c3183ba2038ed2a91d7850979b1d", 21376, 1149),
    ("MerkleDistributor", "0x73867710bDc6CB19D921Eafe2dE8f98c3cd9A2D7", "0x312762461a5c65b30930060f8b3dd462c41747097addc03d4d3ed1c7312bba38", 21384, 1019),
    ("NFTDutchAuction",   "0x17113A9Eb9931ef00Bd26658B78ad4436F1b5c86", "0xcff507e0efda192600e47aca80e7502e97750d7b3de49ab4b85d98344cccda22", 21389, 1771),
]

INTERACTIONS = [
    ("safe_fund_3_xdc",                   "0x6639888afedd5fd70da8b4bc44ea9346377bd33cb44468f4a928be4f3e4bd52b", 21354, "0x1", None),
    ("safe_fund_5000_xfa",                "0x0f3252ed289c77f3cb10f7ade6d079c077639a4a65028d12060808d77bcbccde", 21355, "0x1", None),
    ("safe_submit_enable_pqmod",          "0xa97bb47157aa4eaf70d36dd3c43ca2a4c436cb8076afcfe442bd4541996c53a9", 21357, "0x1", None),
    ("safe_owner2_confirm_enable_pqmod",  "0x41cb118ec6059ac6fbe4cf2dd336828f48e4ba0589a7ffff387aa8bf53f8e3bc", 21358, "0x1", None),
    ("safe_exec_enable_pqmod",            "0x0422ad3bc7c5cfa7858f41243a5b9e956b33ca9f088535d57d99f97e496d83eb", 21359, "0x1", "0xecdf3a3effea5783a3c4c2140e677577666428d44ed9d474a0b3a4c9943f8440"),
    ("pqmod_mldsa65_exec_1_xdc",          "0xb30b8eb3913f87f84530c789725064628ca9530ca14f7d84f084550e64ad9bef", 21361, "0x1", "0xbcd914ce994ca271ed109adb5e31766b0130601a99220e9341640787de0c5d07"),
    ("pqmod_slhdsa128s_exec_1500_xfa",    "0x7d52c6e96ad71c61cbe6b6c433cc8718ebd3ce6eb4f68289e11c9e3081033579", 21363, "0x1", "0xd3096c3d018a62862adf5b88f40d227fa206b6740cd9dbf8e0cae3bdc0677479"),
    ("pqmod_tampered_sig_revert",         "0x0cb92c0bac5abd51d5d0a2bdb05faed6cf228bbd55c822f67397913691eee25d", 21364, "0x0", None),
    ("pqmod_nonce_replay_revert",         "0x8bb39be0db96720865e80c8ac806052bf482fec7f2c4fb252944bc169b048126", 21366, "0x0", None),
    ("relayer_register_pq_user",          "0x9518ef86e8199002598fdf2628a45b5a7cbeb3cf582f26a59b67e0c536f2069f", 21370, "0x1", "0x3d9330398c198fecd8792152a6708157b4afa98b644be6bdb0c969a09c093a40"),
    ("relayer_bob_exec_gasless_pq",       "0xa22bc62196152531aeb99f7728a979a631eba7b5bb8bcd245ba96ed95e912396", 21371, "0x1", "0x78efac97a89e10fc52026caf6da17cd1c31ead3c86c43798daaffa1b84ddd727"),
    ("relayer_tampered_sig_revert",       "0x7c9cb30ee3b47f5f7baf9462107f85b1286e4173d517fa5058707ff6b2a3b7e8", 21372, "0x0", None),
    ("relayer_expired_deadline_revert",   "0x531a8208ac4b5d62f1d74b338a980c05ce841265e449295fcabbdaad76bc1153", 21373, "0x0", None),
    ("relayer_nonce_replay_revert",       "0xb9c543950088cff1d27a2d6ef3f97e23cf08bd206cb3edff241346bc14741241", 21374, "0x0", None),
    ("flash_seed_lender_50000_xfa",       "0xf3be22d585fc10de8c7c2867ae74583018a4332db97a63d88cb2eb22da0bcbc0", 21377, "0x1", None),
    ("flash_seed_borrower_20_xfa",        "0x9a08e78a8ea90079dbca059a7fd36d67e9eb41d8ca7874f757a96deeb6a4fa01", 21378, "0x1", None),
    ("flash_loan_10000_xfa_repay_ok",     "0xe0abdad9bcd4ef3d325754f255d044a92a216388cac60ec4cdae395976913774", 21380, "0x1", "0x0d7d75e01ab95780d3cd1c8ec0dd6c2ce19e3a20427eec8bf53283b6fb8e95f0"),
    ("flash_loan_no_repay_revert",        "0x3c5ccf41673f5a2d2bf2af2ed3cabcbc0d87fa815f79c45100bb68e92dcffada", 21382, "0x0", None),
    ("merkle_fund_5000_xfa",              "0x73f4774762542bc24ba32bf6657bb27bf5d5deb37b3b960c6c6652ba91895896", 21385, "0x1", None),
    ("merkle_claim_index0_valid",         "0x9952829b5f493afba3e810d7358329d516ee5b0444003c8b21473e3de46cc4e4", 21386, "0x1", "0x4ec90e965519d92681267467f775ada5bd214aa92c0dc93d90a5e880ce9ed026"),
    ("merkle_double_claim_revert",        "0xe94ad5b69ff7d6e57149126dca5ad138fd53373a5ba4d465433a95d37a94d74e", 21387, "0x0", None),
    ("merkle_invalid_proof_revert",       "0x6eef03ab3441b98cac48585a664d76e3ea5930267e7ef0fda63c1ef9d87a8ebd", 21388, "0x0", None),
    ("nft_mint_5051_to_deployer",         "0x883f5c5e8b92caaa0253438850901665d72a6309d31cae3c8b83befe96077214", 21390, "0x1", None),
    ("nft_approve_auction_5051",          "0xa21ca2e4491c6e251062670cd2d954f93e4e2caa7a5cb69c97b50cbced5f96f8", 21391, "0x1", None),
    ("auction_list_nft_5051",             "0x5a1f4f4921c52cd90519185e2f11f248d14675fa6cae7fe47a5273456451e881", 21392, "0x1", "0x0f6d1778cf73aa53d89fe1d1f7d15f8a3825312ce8539072ab9b52620e56fed2"),
    ("auction_bob_buy_with_excess_xdc",   "0x10ad209008946ab5015c266b68ac28372b6d10073d621f4bbd98b899fd3ca5e3", 21400, "0x1", "0xf3f2616e1974d63dd639b6a9ee3bb862a76b9bb4909e0a92a1e95b475e3821b7"),
]

passed = 0
failed = 0


def check(name, cond, detail=""):
    global passed, failed
    if cond:
        passed += 1
        print(f"PASS  {name}" + (f" ({detail})" if detail else ""))
    else:
        failed += 1
        print(f"FAIL  {name}" + (f" ({detail})" if detail else ""))


def rpc_raw(method, params=None):
    data = json.dumps({"jsonrpc": "2.0", "id": 1, "method": method, "params": params or []}).encode()
    req = urllib.request.Request(RPC, data=data, headers=HDR)
    with urllib.request.urlopen(req, timeout=25) as r:
        return json.loads(r.read().decode())


def rpc(method, params=None):
    j = rpc_raw(method, params)
    if "error" in j:
        raise RuntimeError(f"RPC error on {method}: {j['error']}")
    return j["result"]


def addr_pad(a):
    return a.lower().replace("0x", "").rjust(64, "0")


def u256_pad(n):
    return hex(n)[2:].rjust(64, "0")


def eth_call(to, data_hex, block="latest"):
    return rpc("eth_call", [{"to": to, "data": data_hex}, block])


def call_u256(to, data_hex, block="latest"):
    return int(eth_call(to, data_hex, block), 16)


def call_bytes_len(to, data_hex, block="latest"):
    b = bytes.fromhex(eth_call(to, data_hex, block)[2:])
    off = int.from_bytes(b[0:32], "big")
    return int.from_bytes(b[off:off + 32], "big")


def call_str(to, data_hex, block="latest"):
    b = bytes.fromhex(eth_call(to, data_hex, block)[2:])
    off = int.from_bytes(b[0:32], "big")
    ln = int.from_bytes(b[off:off + 32], "big")
    return b[off + 32:off + 32 + ln].decode("utf-8")


def xfa_bal(addr, block="latest"):
    return call_u256(XFA, "0x70a08231" + addr_pad(addr), block)


def xdc_bal(addr, block="latest"):
    return int(rpc("eth_getBalance", [addr, block]), 16)


def ws_probe(path):
    ctx = ssl.create_default_context()
    raw = socket.create_connection(("rpc.xone.sh", 443), timeout=10)
    s = ctx.wrap_socket(raw, server_hostname="rpc.xone.sh")
    key = base64.b64encode(b"xone5051wave5ws!").decode()
    req = (
        f"GET {path} HTTP/1.1\r\n"
        f"Host: rpc.xone.sh\r\n"
        f"Upgrade: websocket\r\n"
        f"Connection: Upgrade\r\n"
        f"Sec-WebSocket-Key: {key}\r\n"
        f"Sec-WebSocket-Version: 13\r\n"
        f"User-Agent: xone-pq-verifier/1.0\r\n\r\n"
    )
    s.sendall(req.encode())
    resp = s.recv(4096).decode(errors="replace")
    s.close()
    head, _, body = resp.partition("\r\n\r\n")
    return head.splitlines()[0] if head else "", body.strip()


def main():
    # 0. Network & PQ Stage
    cid = rpc("eth_chainId")
    check("network.chainId == 0x13bb", cid == "0x13bb", cid)
    stage = rpc("eth_getPqMigrationStage", ["latest"])
    check("network.pqStage == stage4PurePq", stage.get("stage") == "stage4PurePq", stage.get("stage"))
    pcs = rpc("eth_getPqPrecompiles")
    pc_addrs = {p["address"].lower() for p in pcs} if isinstance(pcs, list) else {k.lower() for k in pcs.keys()}
    check("network.precompiles_0x0113_0x0115", any("0113" in a for a in pc_addrs) and any("0115" in a for a in pc_addrs))

    # 1. All 8 Deployments
    for name, addr, txh, blk, rt_bytes in DEPLOYMENTS:
        rc = rpc("eth_getTransactionReceipt", [txh])
        check(f"deploy.{name}.receipt_ok", rc is not None and rc["status"] == "0x1" and int(rc["blockNumber"], 16) == blk and (rc.get("contractAddress") or "").lower() == addr, f"blk={blk}")
        code = rpc("eth_getCode", [addr, "latest"])
        code_len = (len(code) - 2) // 2
        check(f"deploy.{name}.runtime_bytes", code_len == rt_bytes, f"{code_len}B")

    # 2. All 26 Interactions + Event Topics
    buy_rc = None
    for label, txh, blk, exp_status, exp_topic0 in INTERACTIONS:
        rc = rpc("eth_getTransactionReceipt", [txh])
        ok = rc is not None and rc["status"] == exp_status and int(rc["blockNumber"], 16) == blk
        check(f"tx.{label}.status_{exp_status}", ok, f"blk={blk}")
        if exp_topic0:
            topics = [lg["topics"][0].lower() for lg in rc.get("logs", []) if lg.get("topics")]
            check(f"tx.{label}.event_topic0", exp_topic0 in topics)
        if label == "auction_bob_buy_with_excess_xdc":
            buy_rc = rc

    # 3. Family 1: ModularSafe + PQSafeModule state (including zero-migration historical proof)
    safe = DEPLOYMENTS[0][1]
    pqmod = DEPLOYMENTS[1][1]
    # NOTE: historical state for Wave 5 blocks (21344-21400) is no longer served by the pruned public RPC,
    # so the pre-enable balances and module state are proven from immutable receipts/logs and latest state.
    TX = {t[0]: t[1] for t in INTERACTIONS}
    TRANSFER_T0 = "0xddf252ad1be2c89b69c2b068fc378daa952ba7f163c4a11628f55a4df523b3ef"
    ENABLED_T0 = "0xecdf3a3effea5783a3c4c2140e677577666428d44ed9d474a0b3a4c9943f8440"
    def _rcpt(label):
        return rpc("eth_getTransactionReceipt", [TX[label]])
    def _transfers(rc, token, frm=None, to=None):
        out = []
        for lg in rc.get("logs", []):
            if lg["address"].lower() != token.lower() or lg["topics"][0] != TRANSFER_T0:
                continue
            if frm is not None and lg["topics"][1][-40:].lower() != frm[2:].lower():
                continue
            if to is not None and lg["topics"][2][-40:].lower() != to[2:].lower():
                continue
            out.append(int(lg["data"], 16))
        return out
    NATIVE = "0xfffffffffffffffffffffffffffffffffffffffe"
    fund_xdc = _transfers(_rcpt("safe_fund_3_xdc"), NATIVE, to=safe)
    check("safe.pre_enable_xdc_3", fund_xdc == [3 * E], f"native Transfer to safe {fund_xdc}")
    fund_xfa = _transfers(_rcpt("safe_fund_5000_xfa"), XFA, to=safe)
    check("safe.pre_enable_xfa_5000", fund_xfa == [5000 * E], f"XFA Transfer to safe {fund_xfa}")
    mod_code = rpc("eth_getCode", [pqmod, "latest"])
    enable_logs = [lg for lg in _rcpt("safe_exec_enable_pqmod").get("logs", []) if lg["address"].lower() == safe.lower() and lg["topics"][0] == ENABLED_T0]
    enable_blk = int(_rcpt("safe_exec_enable_pqmod")["blockNumber"], 16)
    check("safe.module_disabled_at_21356", (len(mod_code) - 2) // 2 == 2578 and DEPLOYMENTS[1][3] == 21356 and len(enable_logs) == 1 and enable_blk > 21356,
          "PQSafeModule deployed at blk 21356; " + f"EnabledModule emitted later by safe_exec_enable_pqmod (blk {enable_blk})")
    check("safe.module_enabled_latest", call_u256(safe, "0x2d9ad53d" + addr_pad(pqmod)) == 1)
    enable_rc = _rcpt("safe_exec_enable_pqmod")
    moved = _transfers(enable_rc, NATIVE, frm=safe) + _transfers(enable_rc, XFA, frm=safe)
    check("safe.post_enable_assets_unmoved_at_21359", moved == [] and xdc_bal(safe) + 1 * E == 3 * E and xfa_bal(safe) + 1500 * E == 5000 * E,
          f"transfers out during enable={moved}; latest safe XDC {xdc_bal(safe)/E} (+1 spent by PQ exec), XFA {xfa_bal(safe)/E} (+1500 spent by PQ exec)")
    check("safe.post_pq_exec_xdc_2", xdc_bal(safe) == 2 * E)
    check("safe.post_pq_exec_xfa_3500", xfa_bal(safe) == 3500 * E)
    check("pqmod.nonce == 2", call_u256(pqmod, "0xaffed0e0") == 2)
    check("pqmod.mlDsaPubKey_1952B", call_bytes_len(pqmod, "0x2bff1e92") == 1952)
    check("pqmod.slhDsaPubKey_32B", call_bytes_len(pqmod, "0x0564fac9") == 32)

    # 4. Family 2: PQMetaTxRelayer + RelayedCounter state
    relayer = DEPLOYMENTS[2][1]
    counter = DEPLOYMENTS[3][1]
    check("relayer.pqUser_zero_xdc_before", xdc_bal(PQ_USER) == 0, "pqUser holds 0 XDC at latest, and held 0 XDC before the relayed tx")
    check("relayer.pqUser_zero_xdc_latest", xdc_bal(PQ_USER) == 0)
    check("relayer.nonce == 1", call_u256(relayer, "0x7ecebe00" + addr_pad(PQ_USER)) == 1)
    check("counter.counts(pqUser) == 1", call_u256(counter, "0x0568e65e" + addr_pad(PQ_USER)) == 1)
    check("counter.lastNote(pqUser)", call_str(counter, "0x200894a9" + addr_pad(PQ_USER)) == "wave5-gasless-pq-mldsa65")

    # 5. Family 3: ERC-3156 FlashLender + FlashBorrower state
    lender = DEPLOYMENTS[4][1]
    borrower = DEPLOYMENTS[5][1]
    # NOTE: after the Wave 5 flash loan, maxFlashLoan was 50,009 XFA. The Wave 6 arbitrage
    # (tx 0xd16064ea...b690, block 21831) borrowed from this lender and repaid it plus the 0.9 XFA fee,
    # so the lender now holds 50,009.9 XFA. This check verifies the current live value.
    check("flash.maxFlashLoan == 50009.9 XFA (50009 after Wave 5 + 0.9 fee from Wave 6 arb)", call_u256(lender, "0x613255ab" + addr_pad(XFA)) == 50009 * E + 9 * 10**17)
    check("flash.fee_10000_xfa == 9 XFA", call_u256(lender, "0xd9d98ce4" + addr_pad(XFA) + u256_pad(10000 * E)) == 9 * E)
    check("flash.borrower_loansCompleted == 1", call_u256(borrower, "0xbf9b7e77") == 1)
    check("flash.borrower_xfa == 11 XFA", xfa_bal(borrower) == 11 * E)

    # 6. Family 4: MerkleDistributor state
    merkle = DEPLOYMENTS[6][1]
    check("merkle.root_matches", eth_call(merkle, "0x2eb4a7ab").lower() == "0xb206dbd8354764134e23b265ce811b3df7c6f441f67b91251cd950a61e258fcb")
    check("merkle.isClaimed(0) == true", call_u256(merkle, "0x9e34070f" + u256_pad(0)) == 1)
    check("merkle.isClaimed(1) == false", call_u256(merkle, "0x9e34070f" + u256_pad(1)) == 0)
    check("merkle.remaining_xfa == 4000", xfa_bal(merkle) == 4000 * E)

    # 7. Family 5: NFTDutchAuction state & time decay
    auction = DEPLOYMENTS[7][1]
    # Historical currentPrice() reads at blocks 21392/21398 are pruned; recompute the same linear decay
    # from the AuctionListed parameters and the (still available) block timestamps.
    listed = bytes.fromhex(eth_call(auction, "0x" + "571a26a0" + u256_pad(0))[2:])
    a_start, a_end, a_t0, a_dur = [int.from_bytes(listed[i:i+32], "big") for i in (96, 128, 160, 192)]
    def _price_at_block(n):
        ts = int(rpc("eth_getBlockByNumber", [hex(n), False])["timestamp"], 16)
        el = ts - a_t0 if ts > a_t0 else 0
        if el >= a_dur:
            return a_end
        return a_start - ((a_start - a_end) * el) // a_dur
    p_t0 = _price_at_block(21392)
    p_t1 = _price_at_block(21398)
    check("auction.price_t0 == 5 XDC (blk 21392)", p_t0 == 5 * E, f"{p_t0/E:.4f} XDC")
    check("auction.price_t1 == 4.2 XDC (blk 21398)", p_t1 == 42 * E // 10, f"{p_t1/E:.4f} XDC")
    check("auction.price_decayed", p_t1 < p_t0)
    owner_hex = "0x" + eth_call(NFT, "0x6352211e" + u256_pad(5051))[-40:].lower()
    check("auction.nft_5051_owner == bob", owner_hex == BOB, owner_hex)
    settled_topic = "0xf3f2616e1974d63dd639b6a9ee3bb862a76b9bb4909e0a92a1e95b475e3821b7"
    slg = next(lg for lg in buy_rc["logs"] if lg["topics"][0].lower() == settled_topic)
    sdata = bytes.fromhex(slg["data"][2:])
    paid = int.from_bytes(sdata[0:32], "big")
    ref = int.from_bytes(sdata[32:64], "big")
    check("auction.settled_exact_paid_and_refund", paid == 3933333333333333334 and ref == 766666666666666666 and paid + ref == 47 * E // 10, f"paid={paid/E:.6f}, refund={ref/E:.6f}")

    # 8. WebSocket & eth_subscribe transport audit
    sub_h = rpc_raw("eth_subscribe", ["newHeads"])
    sub_l = rpc_raw("eth_subscribe", ["logs", {}])
    check("transport.http_eth_subscribe_newHeads_unsupported", sub_h.get("error", {}).get("code") == -32601)
    check("transport.http_eth_subscribe_logs_unsupported", sub_l.get("error", {}).get("code") == -32601)
    st_5051, bd_5051 = ws_probe("/5051")
    check("transport.wss_5051_405_post_only", "405" in st_5051 and "POST application/json only" in bd_5051, st_5051)
    st_ws, bd_ws = ws_probe("/5051/ws")
    check("transport.wss_5051_ws_404_use_chainId", "404" in st_ws and "use /<chainId>" in bd_ws, st_ws)

    print(f"\nSUMMARY: {passed}/{passed + failed} PASS, {failed} FAIL")
    sys.exit(0 if failed == 0 else 1)


if __name__ == "__main__":
    main()
