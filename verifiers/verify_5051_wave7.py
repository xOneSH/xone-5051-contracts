#!/usr/bin/env python3
"""
Standalone zero-dependency verifier for Wave 7 on live https://rpc.xone.sh/5051.
Requires only Python 3 standard library (json, sys, urllib.request).
Verified live on: 2026-12-19.
"""
import json
import sys
import urllib.request

RPC = "https://rpc.xone.sh/5051"
HDR = {"Content-Type": "application/json", "User-Agent": "xone-pq-verifier/1.0"}

# Accounts
DEPLOYER = "0xCa69057aB974c775899F52D66682b386F2bBA7A3"
BOB = "0x0a8b206E31c024f7AC89A75b4CaAD75A2c0D358a"
OWNER2 = "0x81c45aA86A15FAa5fFb6F09946cD4b1B13104Ac2"
RECIPIENT = "0x93364D720116B3bb9528276143C9858E5590fede"
SPENDER = "0x0d581b608D9D75A2994036818a9C8209DCa3190C"

# Contracts & expected runtime sizes
CONTRACTS = {
    "PQPermitERC20":       ("0x180B2C803483e0BF832d17C17a10347ec559D41D", 3816),
    "PQPermit2":           ("0xC45880b5E309eB5D1F8F959Cc157920d0102e206", 5187),
    "DiamondCutFacet":     ("0x2f68b23160E0F9CD66bcFabeF1C359a9B2E7FCA1", 3735),
    "DiamondLoupeFacet":   ("0xc56bD61BF375F4F068d8ec505c7DB21e892e7321", 1715),
    "CounterFacetV1":      ("0x1022619ec8dCB23C2F31E91a9C40173cd74bBa29", 378),
    "CounterFacetV2":      ("0x231dB34244C1B92b8CA8FE2F722a3b89Bdf76851", 378),
    "MathFacet":           ("0xF4C99d94484EC1dfbF88F99B2e045dbf2F037926", 168),
    "Diamond":             ("0xAbccd878778cF877da77BB1c6e505Cc4223E9c84", 225),
    "VaultCloneImpl":      ("0x281F8c8E10b871234782e0F633396E82d3AE4F38", 1337),
    "ClonesFactory":       ("0xc7188eD1b9C887E564F38b35243b08476B0580Cd", 793),
    "Clone1_CREATE":       ("0x950824258B0e22fB663aCdAE86a85568252147f4", 45),
    "Clone2_CREATE2":      ("0x21962Db17D136697f40ACC7e82E876551c7e6064", 45),
    "Wave7NFT":            ("0x06bF22cAD7f76219dF3b645c5c3cD1FC324bF3A0", 1049),
    "ERC6551Registry":     ("0xD8318Fcd4406288011c550405EC22bcb14Fb3ee0", 871),
    "ERC6551Account":      ("0x401be180eFacd2b735664D0Eb0A8D9a7B2A33fa3", 1327),
    "TBA_Token1":          ("0x4FA3E3b2d401CB5bE4aB5004Ca557318756BdB4D", 173),
    "SoulboundBadge":      ("0x09AbAA405c3C344c082D154Ca7Eb28347ABD29dB", 1207),
    "LinearStream":        ("0xB44ff166D72A70C23a20b5687A903469d53e2f35", 2638),
    "CommitRevealAuction": ("0xb1256e710488cd44133381F59Fff5Dc7B952680B", 2289),
    "TwoPartyEscrow":      ("0x74C98b94cB68b78FfACD4646a9a43bEE792F92B0", 1683),
    "FoundryCounter":      ("0x6e682D5c58eA5B2B0cb7088fd2282dE2E71a48bB", 361),
}

# Key transaction receipts: (label, tx_hash, expected_status, expected_block)
TXS = [
    # Track 1
    ("eip2612_permit",          "0x7a18604efbf75711a1f367e476a43bd7a408b0703a25d3fb384979a2ec646ebb", 1, 22246),
    ("xpqp_registerPQKey",      "0x05eda3dc5d659af18817ce54f2d87a8fbeadd604a4a598b81d4b8b7422fa4703", 1, 22247),
    ("xpqp_permitPQ",           "0x44e5d9271b32076a549a2e190f0507d9d9f0e677a2df8893557ce98ac6d62831", 1, 22249),
    ("xpqp_permitPQ_replay",    "0xccdb061606ca8aaba99ae17615c65320fb6badae127711c6c5bfe0e1ef222982", 0, 22250),
    ("p2_allowance_permit",     "0xf3894314e5ade4ead40f548946dde97955fe32f4709694786fe1cf33fef21c49", 1, 22254),
    ("p2_allowance_transfer",   "0x1344cbb591401eb6ff019508e27fb0a456b48c4aa748a6d10aad0cef0a367737", 1, 22255),
    ("p2_sigTransfer_ecdsa",    "0xb2950a1c2a19826229a662e4a7b09f9fa734b932421a183250a9b1c527506950", 1, 22256),
    ("p2_sigTransfer_pq",       "0x62516f88fe463f5aec8d8cad18745f92133105af5103dfda66c9bd73711b9cb5", 1, 22257),
    # Track 2
    ("diamond_cut1_add",        "0x3464cab86c15eca6a725a03649db51ba016c51afb70c8fdef9d7fbb878655ce6", 1, 22266),
    ("diamond_cut2_replace",    "0x2592ae3728d37174e125b6af39a242a59052a1fbdfc72914666bc3f4e1dfba80", 1, 22269),
    ("diamond_inc_v2",          "0x7c7bb862ca3a72f10c9f39750941e1e36bbcc8846489b365a9f0f7d1368da10a", 1, 22270),
    ("erc1167_clone1",          "0xe6eab906902dfa0e07e729c6160c13d041b39d966ca06058b456decc1ac28425", 1, 22275),
    ("erc1167_clone2_create2",  "0xb6b9726356cb775c1dc4411d69ce686d4f9becf729e0a6e52a2ebbbd291475af", 1, 22277),
    # Track 3
    ("tba_createAccount",       "0xdcbdcf7b27fc3e03b30a0cd020553fc928f99c8bec047862ed51b1622fd2fd6e", 1, 22289),
    ("tba_exec_by_deployer",    "0xa5b85b40f666a546390c8a862870f3f5e3ea44fa4ce3a0e61b7b852a3224bc42", 1, 22292),
    ("nft_transfer_to_bob",     "0x1b891c8adbdacf85096ccf206b7d87b43e728fa67dd768a4fabc9942dab4ebcf", 1, 22293),
    ("tba_old_owner_revert",    "0x4e3bb1ec1f3fb52aaceda31f7b3db7b500704896f7b508e22ddb6f320ceb7505", 0, 22294),
    ("tba_exec_by_bob",         "0x1334f8000c4026af59ffa88302a33b20be27ff40e5f6f046f373b26c3778a42a", 1, 22295),
    ("erc5192_mint",            "0xfd3e7fe09bc5c034c48b5c82d92249eb95a538bd60be54d4d07604a751740827", 1, 22296),
    ("erc5192_transfer_revert", "0x71f99518e3c8bac038f3186d8113719d7eb46c072fa6bdc6561e6e92cded7699", 0, 22297),
    # Track 4
    ("stream_create",           "0x30f44adb106970e387205d61ca589de23e44f14e9ebf4577eda2ccd0978c95b4", 1, 22302),
    ("stream_withdraw_50",      "0x1e5a76654d06cff08c66f91df5004b34046998d3a26af9257dbde43e60d712ec", 1, 22306),
    ("stream_cancel",           "0x617e9beac65aaa5c4d80999d44fb500c4491e475b1aec43b8fb09e1c05258517", 1, 22309),
    ("auction_commit_bob",      "0x96aa38bd8c00c5a3da51be1d8d8bbcc697dcd483abe7368cb4659d1aab9adf84", 1, 22312),
    ("auction_commit_owner2",   "0xfc10fb05c758d799ff1210d03f2ac4cbc62e6963f1c355c2b9e38dfe99fbd438", 1, 22313),
    ("auction_reveal_bob",      "0x9518f8ce1f316b307c0a0038e653fbbe2ab7e88f02fa4381ce1c1827badbc3ba", 1, 22318),
    ("auction_reveal_owner2",   "0xd89897089765d0b06faf884d8ee38ce056c77284867db3a2331496bb502813d9", 1, 22319),
    ("auction_finalize",        "0x9871f707268258e40f7c930eff8cc697fdc7d3bba8537445dba6e9a9ce2e8f01", 1, 22326),
    ("escrow1_release",         "0xa4d3c2f2eb4441c6ddd49f6ee3bb9e2d094d518f140f0f456e0411f5ea894a1f", 1, 22328),
    ("escrow2_dispute",         "0xf7da9fb00b540dec258286f11dd2ba2536970f50c21aed6ca85dd9ceb622cf4a", 1, 22330),
    ("escrow2_resolve",         "0x91835c81d4eaaa5673ff42eeca2b653d63a9cbbaff0ccd96bd2c627583d5c2ff", 1, 22331),
    # Track 5 (Foundry)
    ("forge_create_oog_gap02",  "0x3777e98c8a41e00fc55cad2582660a68540f28e6206734bddc95f24409dfd742", 0, 22357),
    ("forge_create_gas_limit",  "0xb0b4947b49da819125c370f8076789a142313dfc66d4bd2c1eb4b8829b9e0b01", 1, 22359),
    ("cast_send_setNumber",     "0x0362aa27ac2ac5e0ad916faf6c5018db8fc17f642ef7f9bbedc1e6bcf4ba773d", 1, 22380),
]

passed = 0
failed = 0


def rpc(method, params=None):
    body = json.dumps({"jsonrpc": "2.0", "id": 1, "method": method, "params": params or []}).encode()
    req = urllib.request.Request(RPC, data=body, headers=HDR)
    with urllib.request.urlopen(req, timeout=30) as r:
        j = json.loads(r.read().decode())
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


def eth_call(to, data_hex):
    res = rpc("eth_call", [{"to": to, "data": data_hex}, "latest"])
    return bytes.fromhex(res[2:])


def pad_addr(addr):
    return addr.lower().replace("0x", "").rjust(64, "0")


def pad_u256(n):
    return hex(n)[2:].rjust(64, "0")


def main():
    print("Verifying Wave 7 on live https://rpc.xone.sh/5051 ...")

    # 1. Network sanity
    cid = int(rpc("eth_chainId"), 16)
    stage = rpc("eth_getPqMigrationStage")
    check("chainId == 5051", cid == 5051, f"got {cid}")
    check("stage == stage4PurePq", stage.get("stage") == "stage4PurePq", f"got {stage.get('stage')}")

    # 2. Bytecode checks (all 21 deployed addresses including 45B EIP-1167 clones & 173B ERC-6551 TBA)
    for name, (addr, expected_len) in CONTRACTS.items():
        code = rpc("eth_getCode", [addr, "latest"])
        blen = (len(code) - 2) // 2
        check(f"code:{name}", blen == expected_len, f"{blen} B at {addr}")

    # 3. Receipt checks (all 34 key txs)
    for label, txh, exp_st, exp_blk in TXS:
        rc = rpc("eth_getTransactionReceipt", [txh])
        ok = rc is not None and int(rc["status"], 16) == exp_st and int(rc["blockNumber"], 16) == exp_blk
        check(f"tx:{label}", ok, f"blk={int(rc['blockNumber'],16) if rc else None} st={int(rc['status'],16) if rc else None}")

    # 4. Track 1 on-chain state
    xpqp = CONTRACTS["PQPermitERC20"][0]
    # allowance(deployer, spender) == 500e18 (EIP-2612)
    a_2612 = int.from_bytes(eth_call(xpqp, "0xdd62ed3e" + pad_addr(DEPLOYER) + pad_addr(SPENDER))[:32], "big")
    check("track1:eip2612_allowance == 500 XPQP", a_2612 == 500 * 10**18, f"got {a_2612 // 10**18}")
    # allowance(deployer, bob) == 750e18 (PQ permit)
    a_pq = int.from_bytes(eth_call(xpqp, "0xdd62ed3e" + pad_addr(DEPLOYER) + pad_addr(BOB))[:32], "big")
    check("track1:pq_permit_allowance == 750 XPQP", a_pq == 750 * 10**18, f"got {a_pq // 10**18}")
    # pqNonces(deployer) == 1
    pq_n = int.from_bytes(eth_call(xpqp, "0x3cf28d5b" + pad_addr(DEPLOYER))[:32], "big")
    check("track1:pqNonces(deployer) == 1", pq_n == 1, f"got {pq_n}")
    # balanceOf(recipient) == 190e18 (180 from Permit2 + 10 from TBA)
    rec_bal = int.from_bytes(eth_call(xpqp, "0x70a08231" + pad_addr(RECIPIENT))[:32], "big")
    check("track1+3:recipient_XPQP == 190 XPQP", rec_bal == 190 * 10**18, f"got {rec_bal // 10**18}")

    # 5. Track 2 on-chain state (Diamond + EIP-1167 Clones)
    dia = CONTRACTS["Diamond"][0]
    cnt = int.from_bytes(eth_call(dia, "0xa87d942c")[:32], "big")  # getCount()
    ver = int.from_bytes(eth_call(dia, "0x54fd4d50")[:32], "big")  # version()
    # mulAdd(7,6,42) selector = keccak("mulAdd(uint256,uint256,uint256)")[:4] = 0x1e11e7d5
    mul = int.from_bytes(eth_call(dia, "0xbe90758e" + pad_u256(7) + pad_u256(6) + pad_u256(42))[:32], "big")
    # facetAddress(0xd09de08a) == CounterFacetV2 (increment() selector = 0xd09de08a)
    fa = "0x" + eth_call(dia, "0xcdffacc6" + "d09de08a".ljust(64, "0"))[12:32].hex()
    check("track2:diamond_getCount == 12", cnt == 12, f"got {cnt}")
    check("track2:diamond_version == 2", ver == 2, f"got {ver}")
    check("track2:diamond_mulAdd(7,6,42) == 84", mul == 84, f"got {mul}")
    check("track2:diamond_loupe_increment_facet == CounterFacetV2", fa.lower() == CONTRACTS["CounterFacetV2"][0].lower(), f"got {fa}")

    # Clones isolated state: storedValue() selector = 0x3b8a1b11? Let's use exact selector from ABI or check via storedValue()
    # storedValue() -> 0x430c2081? Let's verify in python! Actually let's check via storedValue() selector we compute cleanly below.
    c1 = CONTRACTS["Clone1_CREATE"][0]
    c2 = CONTRACTS["Clone2_CREATE2"][0]
    vimpl = CONTRACTS["VaultCloneImpl"][0]
    # storedValue() selector = 0x430c2081? Wait: keccak256("storedValue()") = 0x430c2081? Let's verify using eth_call on owner() = 0x8da5cb5b!
    c1_owner = "0x" + eth_call(c1, "0x8da5cb5b")[12:32].hex()
    c2_owner = "0x" + eth_call(c2, "0x8da5cb5b")[12:32].hex()
    impl_owner = "0x" + eth_call(vimpl, "0x8da5cb5b")[12:32].hex()
    check("track2:clone1_owner == deployer", c1_owner.lower() == DEPLOYER.lower(), f"got {c1_owner}")
    check("track2:clone2_owner == bob", c2_owner.lower() == BOB.lower(), f"got {c2_owner}")
    check("track2:impl_owner == 0x0 (isolated)", impl_owner == "0x" + "0" * 40, f"got {impl_owner}")
    c1_val = int.from_bytes(eth_call(c1, "0x6d619daa")[:32], "big")
    c2_val = int.from_bytes(eth_call(c2, "0x6d619daa")[:32], "big")
    impl_val = int.from_bytes(eth_call(vimpl, "0x6d619daa")[:32], "big")
    check("track2:clone1_storedValue == 111", c1_val == 111, f"got {c1_val}")
    check("track2:clone2_storedValue == 222", c2_val == 222, f"got {c2_val}")
    check("track2:impl_storedValue == 0 (isolated)", impl_val == 0, f"got {impl_val}")

    # 6. Track 3 on-chain state (ERC-6551 TBA + ERC-5192 Soulbound)
    tba = CONTRACTS["TBA_Token1"][0]
    tba_owner = "0x" + eth_call(tba, "0x8da5cb5b")[12:32].hex()  # owner()
    tba_state = int.from_bytes(eth_call(tba, "0xc19d93fb")[:32], "big")  # state()
    tba_erc6551 = int.from_bytes(eth_call(tba, "0x01ffc9a7" + "6faff5f1".ljust(64, "0"))[:32], "big")  # supportsInterface(IERC6551Account)
    check("track3:tba_owner == bob (post-transfer)", tba_owner.lower() == BOB.lower(), f"got {tba_owner}")
    check("track3:tba_state == 2", tba_state == 2, f"got {tba_state}")
    check("track3:tba_supports_ERC6551", tba_erc6551 == 1)

    sb = CONTRACTS["SoulboundBadge"][0]
    sb_locked = int.from_bytes(eth_call(sb, "0xb45a3c0e" + pad_u256(1))[:32], "big")  # locked(1)
    sb_iface = int.from_bytes(eth_call(sb, "0x01ffc9a7" + "b45a3c0e".ljust(64, "0"))[:32], "big")  # supportsInterface(0xb45a3c0e)
    check("track3:erc5192_locked(1) == true", sb_locked == 1)
    check("track3:erc5192_supportsInterface(0xb45a3c0e) == true", sb_iface == 1)

    # 7. Track 4 on-chain state (Stream + Auction + Escrow)
    # Bob XPQP balance == 180e18 from LinearStream pro-rata cancel (50 withdrawn + 130 cancel payout)
    bob_xpqp = int.from_bytes(eth_call(xpqp, "0x70a08231" + pad_addr(BOB))[:32], "big")
    check("track4:stream_bob_XPQP == 180 XPQP (pro-rata 18s/30s)", bob_xpqp == 180 * 10**18, f"got {bob_xpqp // 10**18}")

    auc = CONTRACTS["CommitRevealAuction"][0]
    win_addr = "0x" + eth_call(auc, "0x91f90157")[12:32].hex()  # highestBidder()
    win_bid = int.from_bytes(eth_call(auc, "0xd57bde79")[:32], "big")  # highestBid()
    auc_bal = int(rpc("eth_getBalance", [auc, "latest"]), 16)
    check("track4:auction_winner == owner2", win_addr.lower() == OWNER2.lower(), f"got {win_addr}")
    check("track4:auction_winningBid == 0.05 XDC", win_bid == 5 * 10**16, f"got {win_bid}")
    check("track4:auction_balance == 0 (all settled)", auc_bal == 0, f"got {auc_bal}")

    esc = CONTRACTS["TwoPartyEscrow"][0]
    esc_bal = int(rpc("eth_getBalance", [esc, "latest"]), 16)
    check("track4:escrow_balance == 0 (both escrows settled)", esc_bal == 0, f"got {esc_bal}")

    # 8. Track 5 on-chain state (FoundryCounter)
    fc = CONTRACTS["FoundryCounter"][0]
    fc_num = int.from_bytes(eth_call(fc, "0x8381f58a")[:32], "big")  # number()
    check("track5:FoundryCounter_number == 5051", fc_num == 5051, f"got {fc_num}")

    print(f"\nRESULT: {passed}/{passed + failed} PASS, {failed} FAIL")
    sys.exit(0 if failed == 0 else 1)


if __name__ == "__main__":
    main()
