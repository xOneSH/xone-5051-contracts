#!/usr/bin/env python3
"""
Standalone zero-dependency verifier for Wave 8 on live https://rpc.xone.sh/5051.
Python 3 stdlib only (urllib.request, json, sys).
"""
import json
import sys
import urllib.request

RPC = "https://rpc.xone.sh/5051"
HDR = {"Content-Type": "application/json", "User-Agent": "xone-wave8-verifier/1.0"}
E = 10**18

DEPLOYER = "0xCa69057aB974c775899F52D66682b386F2bBA7A3"
BOB = "0x0a8b206E31c024f7AC89A75b4CaAD75A2c0D358a"
OWNER2 = "0x81c45aA86A15FAa5fFb6F09946cD4b1B13104Ac2"
RECIPIENT = "0x93364D720116B3bb9528276143C9858E5590fede"

# Deployed contracts (13 total)
CONTRACTS = {
    "BridgeSourceToken":     ("0x0F91418e97AD07F5dCd3cd1352d479b79C0CC7fD", 1747, "0xbb3eaff72f4c9c8d71465dc1666c2a192b8ecbdbe4d9ea11460656b608455a64", 22783),
    "WrappedBridgeToken":    ("0x703314046F85bCf6F40959756B45ED554b0Ad426", 1522, "0x12a04e9dd6c96887d3875f25976fe8960cda4825d633609dd4b7be75fbe83d61", 22785),
    "PQGuardianBridge":      ("0xe9433CC39cA85D97B1Ff56bD8413fAd13292c211", 2828, "0x11d0bd3dca1780790a3a3713360327f9d972bf1ff99937645b09e87001f172ad", 22786),
    "SessionTargetVault":    ("0x48F8BC7eC8443Ff4D5eCdD8F8504ffeD408f987B", 1343, "0x2fe64e48accdc79f6fe3cd1666705f9068f1f687d6715b0e7ad4dccbb10fae06", 22797),
    "PQSession7702Executor": ("0x9a3862206dE5Da37962F7FbB45f1aAe38aca8A41", 3090, "0xf5e0600423513b4c74d095fe75edb0400a406b99354e976246e854114b2cf40a", 22798),
    "PQEntryPoint":          ("0x12f9522d21f630B41541C3091626d1cFf1F29105", 2129, "0x581eadb99a0b005c9a36358740d786b7216527451b4f8c1abf148ebe3d0a61ff", 22861),
    "PQVerifyingPaymaster":  ("0xe30485A9DA45bEE88ddC172531773dA62122e3f7", 1022, "0x7b62f4184aca9ef2fe3ee01a3d76f6779edfd0a0b18f7e6994038225e7f48ffd", 22862),
    "PQ4337Account":         ("0x4889c98c553D01320e20bb8D276b929D1221C2CA", 1236, "0xc281cbc1ae6a0ed6814efae248ffc053a25e5f63ce1e05de7dd5b27d97530d6c", 22863),
    "XBASE":                 ("0xf1cb759Fb645DE308488079792041EDa0c0AbaA8", 1747, "0x4588f9ba7665eba1617a92ea1beeeb2542c59722f69a2707ff7fc72b2a4088cd", 22869),
    "XQUOTE":                ("0x5A0ac01113Bdf102728b0493Cd41d73112bd7793", 1747, "0x5fbcb864443ab288d2e664fa444bdfc473c71cccb6e92010d854f0e3d5c7a64e", 22870),
    "SimpleCLOB":            ("0x54fA8066A5428b1419CbEC7E8Fa238980c4a4C78", 4078, "0xe083adf9ca691d0a323f0455d567e20d0669d092f0acee36de091e402b2da5e8", 22871),
    "PerpClearinghouse":     ("0xF15253fDc35d8fdec1312FA5B4df8fc7F2082cE6", 2679, "0x46d3dc169f3b2c577355a28aee65fdc9bc39725bbc907bf215553f9ce27031d5", 22882),
    "Wave8HardhatBox":       ("0xf6a4A404a331f6bd390991A645c1EB164305365c", 1117, "0xf18f6e3ba2133319df3b0a93d948ad464b3d775e9fd2798a9f1914ef88e70eb7", 22926),
}

DELEGATED_EOA = "0xEDaA7256d061b461dF2952836919fC7C805310aD"
SESSION_ID = "0x2dbaf577583747ec8bf8c4a15f67884a6c628e04ee8567a75dda3b655881a7aa"

passed = 0
failed = 0


def rpc(method, params=None):
    body = json.dumps({"jsonrpc": "2.0", "id": 1, "method": method, "params": params or []}).encode()
    req = urllib.request.Request(RPC, data=body, headers=HDR)
    with urllib.request.urlopen(req, timeout=30) as resp:
        j = json.loads(resp.read().decode())
    if "error" in j:
        raise RuntimeError(f"RPC {method} error: {j['error']}")
    return j["result"]


def check(name, cond, detail=""):
    global passed, failed
    if cond:
        passed += 1
        print(f"  [PASS] {name}" + (f" ({detail})" if detail else ""))
    else:
        failed += 1
        print(f"  [FAIL] {name}" + (f" ({detail})" if detail else ""))


def addr_pad(a):
    return "00" * 12 + a.lower().replace("0x", "")


def u256_pad(n):
    return f"{n:064x}"


def eth_call(to, data_hex):
    return rpc("eth_call", [{"to": to, "data": data_hex}, "latest"])


def call_u256(to, data_hex):
    return int(eth_call(to, data_hex)[2:66], 16)


def call_str(to, data_hex):
    raw = bytes.fromhex(eth_call(to, data_hex)[2:])
    off = int.from_bytes(raw[0:32], "big")
    ln = int.from_bytes(raw[off:off + 32], "big")
    return raw[off + 32:off + 32 + ln].decode("utf-8")


def verify_tx(label, txh, expect_status, expect_block, expect_type=None, expect_topic0=None):
    rc = rpc("eth_getTransactionReceipt", [txh])
    st = int(rc["status"], 16)
    blk = int(rc["blockNumber"], 16)
    ok = (st == expect_status and blk == expect_block)
    if expect_type is not None:
        ok = ok and (rc["type"].lower() == expect_type.lower())
    if expect_topic0 is not None:
        topics = [l["topics"][0].lower() for l in rc.get("logs", []) if l.get("topics")]
        ok = ok and (expect_topic0.lower() in topics)
    check(label, ok, f"blk={blk} status={st} type={rc['type']} gas={int(rc['gasUsed'],16)}")
    return rc


def main():
    print("=== Wave 8 Standalone Verifier (https://rpc.xone.sh/5051) ===")
    cid = int(rpc("eth_chainId"), 16)
    check("chainId == 5051 (0x13bb)", cid == 5051, f"got {cid}")

    # 1. Verify all 13 contract deployments + exact runtime bytecode sizes
    print("\n--- 1. Contract Deployments & Runtime Bytecode (13 contracts) ---")
    for name, (addr, exp_bytes, txh, exp_blk) in CONTRACTS.items():
        code = rpc("eth_getCode", [addr, "latest"])
        rbytes = (len(code) - 2) // 2
        rc = rpc("eth_getTransactionReceipt", [txh])
        ok = (
            rbytes == exp_bytes
            and int(rc["status"], 16) == 1
            and int(rc["blockNumber"], 16) == exp_blk
            and rc["contractAddress"].lower() == addr.lower()
        )
        check(f"deploy:{name}", ok, f"{addr[:12]}... {rbytes}B blk={exp_blk}")

    # 2. Track 1: PQGuardianBridge (2-of-3 ML-DSA-65 Quorum)
    print("\n--- 2. Track 1: Cross-Chain Lock-and-Mint Bridge (0x0113 ML-DSA-65 2-of-3) ---")
    src = CONTRACTS["BridgeSourceToken"][0]
    wrap = CONTRACTS["WrappedBridgeToken"][0]
    br = CONTRACTS["PQGuardianBridge"][0]
    verify_tx("bridge:lock500", "0x60d765b7030ae48b6e88b233bc6ce9c1746b66a7a28f83819b1912272dcad719", 1, 22789)
    verify_tx("bridge:revertDuplicateGuardian", "0xc6731b1c6553549f5863189402276e90a743af00e22fee409d4ce5884773a38f", 0, 22790)
    verify_tx("bridge:revertTamperedSig", "0x4394b4d6c5cbfa1c549ca9d253672191195366277a4920bbeeb4642c42682ad5", 0, 22791)
    verify_tx("bridge:mintWithQuorum2of3", "0x755a9af9eff2ec4a4bf277861479a153eb9355682b084caec786ea85b3ed640c", 1, 22792,
              expect_topic0="0xa6c6411539a668119ffa525d302780ce02a060ccf899f889d21ba44adf4d945d")
    verify_tx("bridge:revertReplay", "0x288f38a0d1a69f490f91d3f064e2724ea9c3e8cf68dfcafcb7c4f62e762880fb", 0, 22794)
    verify_tx("bridge:burn200", "0x65775337760969155515516ac842a6db6757f51e9d22d9aeaf863301dc2b6b33", 1, 22795)

    check("bridge:threshold == 2", call_u256(br, "0x42cde4e8") == 2)
    check("bridge:lockNonce == 1", call_u256(br, "0xb5a9096e") == 1)
    check("bridge:burnNonce == 1", call_u256(br, "0x474d6dea") == 1)
    check("bridge:locked XBS == 500", call_u256(src, "0x70a08231" + addr_pad(br)) == 500 * E)
    check("bridge:bob wXBS == 300", call_u256(wrap, "0x70a08231" + addr_pad(BOB)) == 300 * E)
    check("bridge:wXBS totalSupply == 300", call_u256(wrap, "0x18160ddd") == 300 * E)

    # 3. Track 2: EIP-7702 Batch Executor + Scoped PQ Session Keys
    print("\n--- 3. Track 2: EIP-7702 Type 0x04 Delegation + Scoped PQ Session Keys ---")
    exec7702 = CONTRACTS["PQSession7702Executor"][0]
    vault = CONTRACTS["SessionTargetVault"][0]
    eoa_code = rpc("eth_getCode", [DELEGATED_EOA, "latest"]).lower()
    check("7702:delegated EOA code == 0xef0100<executor>", eoa_code == "0xef0100" + exec7702[2:].lower(), eoa_code)
    verify_tx("7702:type04DelegateAndRegister", "0x981fa8c65d7294a53ef2e14bca66e02a3105ab22e531152b507d30ca85690f6c", 1, 22855, expect_type="0x4")
    verify_tx("7702:executeBatchWithSession", "0x49d70c607f937ba9bbf7379650a4abb72e9db4697dbc1b563ab94abbe1aa1c9e", 1, 22856,
              expect_topic0="0x05a1a1744f38c0227eafdf9dba6f8c34dd219b4cf80b40f0cd60f90a7be5083f")
    verify_tx("7702:revertReplay", "0xb8857d43fc3ec695b4bc81af798ad75917154b47df5f85ed5699549ed9d49a47", 0, 22857)
    verify_tx("7702:revertExceedSpendLimit", "0xf80161be0ab037bea0b71f9bec38a12e42e6999f30f2d87c2fb8c69d679267c9", 0, 22858)
    verify_tx("7702:revertDisallowedTarget", "0x0e6a413a230773b9b5e9ea33023374ca876598b181c390aefa7a18948262b67e", 0, 22859)

    check("7702:pqNonce == 1", call_u256(DELEGATED_EOA, "0xb7265863") == 1)
    sraw = bytes.fromhex(eth_call(DELEGATED_EOA, "0xda45b383" + SESSION_ID[2:])[2:])
    spend_limit = int.from_bytes(sraw[32:64], "big")
    spent = int.from_bytes(sraw[64:96], "big")
    active = int.from_bytes(sraw[128:160], "big")
    check("7702:session spent == 60 / 100 active", spent == 60 * E and spend_limit == 100 * E and active == 1)
    check("7702:vault recipient credits == 60", call_u256(vault, "0xfe5ff468" + addr_pad(RECIPIENT)) == 60 * E)
    check("7702:vault callCount(delegatedEOA) == 2", call_u256(vault, "0x9c018209" + addr_pad(DELEGATED_EOA)) == 2)

    # 4. Track 3: ERC-4337 EntryPoint + Verifying PQ Paymaster
    print("\n--- 4. Track 3: ERC-4337 EntryPoint + Verifying PQ Paymaster ---")
    ep = CONTRACTS["PQEntryPoint"][0]
    pm = CONTRACTS["PQVerifyingPaymaster"][0]
    a4337 = CONTRACTS["PQ4337Account"][0]
    verify_tx("4337:depositPaymaster", "0x5fe47d514fede936718479609a9e62b6ed6895f9af2564fd0de3bff21b49915e", 1, 22864)
    verify_tx("4337:revertInvalidPaymasterSig", "0xf8ab5224e26ecf6b81b453ebb3fc34903c4c3ff29c2c1f9338c92f256e3ba994", 0, 22866)
    verify_tx("4337:handleOpsSponsored", "0x22eecc8df16683b65b8bbfb9ee0c5334886de434e45bf5abe87eaba6bc5adfda", 1, 22867,
              expect_topic0="0x6d262688fd19760de0ee0df4a6b6d7f8336bf06938766cd6a2f7e31d1c8c0d7c")

    acct_xdc = int(rpc("eth_getBalance", [a4337, "latest"]), 16)
    pm_dep = call_u256(ep, "0x70a08231" + addr_pad(pm))
    check("4337:PQ4337Account XDC balance == 0", acct_xdc == 0)
    check("4337:paymaster deposit deducted accurately", pm_dep == 1618124396000000000, f"remaining={pm_dep/E:.9f} XDC")
    check("4337:account nonce == 1", call_u256(a4337, "0xaffed0e0") == 1)
    check("4337:vault callCount(PQ4337Account) == 1", call_u256(vault, "0x9c018209" + addr_pad(a4337)) == 1)
    check("4337:vault lastNote == wave8-4337-pq-paymaster", call_str(vault, "0xacddd369") == "wave8-4337-pq-paymaster")

    # 5. Track 4: SimpleCLOB + PerpClearinghouse
    print("\n--- 5. Track 4: SimpleCLOB + PerpClearinghouse ---")
    xbase = CONTRACTS["XBASE"][0]
    xquote = CONTRACTS["XQUOTE"][0]
    clob = CONTRACTS["SimpleCLOB"][0]
    perp = CONTRACTS["PerpClearinghouse"][0]

    verify_tx("clob:placeAsk1", "0xe713fcf7d01f14fa5f505448b7a47a2918c076f5ad405920f80f15fb66a0f1c7", 1, 22877)
    verify_tx("clob:placeAsk2", "0xa07e1dbb0b5b55a12e777d58849c933a3cc72e0ff12ab7d336365f3e2f57c9ed", 1, 22878)
    verify_tx("clob:matchBid3", "0x688863814847b07082ccd7e3bf26bc56e293c8fcbce67b564c330b4f592ce4a3", 1, 22879)
    verify_tx("clob:cancelAsk2", "0xcba196d22974a2121144f5e10c2001c09baf611a4533c1c2bdf7d5c9fee7c110", 1, 22880)

    check("clob:bob XBASE == 150", call_u256(xbase, "0x70a08231" + addr_pad(BOB)) == 150 * E)
    check("clob:owner2 XBASE == 50 (refunded)", call_u256(xbase, "0x70a08231" + addr_pad(OWNER2)) == 50 * E)
    check("clob:residual XBASE == 0", call_u256(xbase, "0x70a08231" + addr_pad(clob)) == 0)
    check("clob:residual XQUOTE == 0", call_u256(xquote, "0x70a08231" + addr_pad(clob)) == 0)

    verify_tx("perp:depositCollateral", "0x2d13a1e6acebdc5893cbb8e958ad375a2e9950d939c8cfd3842b7e9575cf1f69", 1, 22884)
    verify_tx("perp:openPosition", "0x8b7d26ffe423b783b0475869ccefe3b88112c5492636fcc4b532ba20009ece53", 1, 22885)
    verify_tx("perp:accrueFunding", "0xcf23d9e6d5d3f597ebf80f63394b8e7edd2ebf5e5788ec70ae82aed74bcb2ebf", 1, 22889)
    verify_tx("perp:setMarkPrice82", "0xb5eb9773cf0e11133839402ffbfa330e6cf11ced26dd1358237a7357501be2da", 1, 22890)
    verify_tx("perp:liquidateBob", "0x0f0be6d5948c0b4a7613e7c1a1ce6e8fb6d920005f5868ca5448fb0c809e0407", 1, 22891,
              expect_topic0="0x56817713f39d72f5f50d2f33627afee16073540b8230d1f8101d196669c9f237")

    check("perp:markPrice == 82e18", call_u256(perp, "0x45a15a01") == 82 * E)
    check("perp:cumulativeFundingPerUnit > 0", call_u256(perp, "0x02f8711f") > 0)
    praw = bytes.fromhex(eth_call(perp, "0x55f57510" + addr_pad(BOB))[2:])
    pos_size = int.from_bytes(praw[0:32], "big", signed=True)
    pos_col = int.from_bytes(praw[64:96], "big")
    check("perp:bob position closed (size==0, collateral==0)", pos_size == 0 and pos_col == 0)
    check("perp:owner2 XQUOTE == 119.4 (110 CLOB + 9.4 liq reward)", call_u256(xquote, "0x70a08231" + addr_pad(OWNER2)) == 1194 * E // 10)

    # 6. Track 5: Hardhat Live Deploy, Mocha/Chai, ethers v6 & viem v2
    print("\n--- 6. Track 5: Hardhat + Mocha/Chai + ethers v6 + viem v2 ---")
    hhbox = CONTRACTS["Wave8HardhatBox"][0]
    verify_tx("hh:defaultDeployOOG_GAP02", "0xb6149cc38e2120ce558c28cb5d6665c68a29a044959bbcb139287f6cb3376815", 0, 22925)
    verify_tx("hh:mochaChaiWrite", "0x0f9c3c7e66672f503e753647b6c6702ace8285433fffb2dbeea22539f068e0ed", 1, 22928,
              expect_topic0="0xb4aa5d00ffb41e4466bf77f81764fdbcd8182e9cf228b574e064c9077ada2723")
    verify_tx("hh:ethersV6Write", "0x49f48707c2c1bf67189698c330127eec78c86b2c96050b7bf667b4d7aa1c0e0a", 1, 22929,
              expect_topic0="0xb4aa5d00ffb41e4466bf77f81764fdbcd8182e9cf228b574e064c9077ada2723")
    verify_tx("hh:viemV2Write", "0x7acff07cafff7674c76ac1d3414aeb0d30878543cf3028e3459a7b8b655a381d", 1, 22930,
              expect_topic0="0xb4aa5d00ffb41e4466bf77f81764fdbcd8182e9cf228b574e064c9077ada2723")

    check("hh:value() == 5051", call_u256(hhbox, "0x3fa4f245") == 5051)
    check("hh:tag() == viem-v2-live", call_str(hhbox, "0x51f91066") == "viem-v2-live")
    check("hh:writeCount() == 3", call_u256(hhbox, "0x5f298912") == 3)

    logs = rpc("eth_getLogs", [{
        "address": hhbox,
        "fromBlock": hex(22926),
        "toBlock": hex(22930),
        "topics": ["0xb4aa5d00ffb41e4466bf77f81764fdbcd8182e9cf228b574e064c9077ada2723"],
    }])
    check("hh:eth_getLogs ValueUpdated count == 4", len(logs) == 4, f"got {len(logs)}")

    print(f"\n=== SUMMARY: {passed}/{passed + failed} PASS ({failed} FAIL) ===")
    sys.exit(0 if failed == 0 else 1)


if __name__ == "__main__":
    main()
