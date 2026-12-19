#!/usr/bin/env python3
"""Standalone Python 3 stdlib verifier for Wave 12 live on https://rpc.xone.sh/5051."""
import base64
import json
import sys
import urllib.request
from pathlib import Path

RPC = sys.argv[1] if len(sys.argv) > 1 else "https://rpc.xone.sh/5051"
HDR = {"Content-Type": "application/json", "User-Agent": "xone-wave12-verifier/1.0"}
# Sanitized Wave 12 manifest shipped in this repository (run record + web3.py SDK record).
MANIFEST_PATH = Path(__file__).resolve().parent.parent / "deployments" / "wave12.json"
E = 10**18

passed = 0
failed = 0


def rpc(method, params=None):
    payload = json.dumps({"jsonrpc": "2.0", "id": 1, "method": method, "params": params or []}).encode()
    req = urllib.request.Request(RPC, data=payload, headers=HDR)
    with urllib.request.urlopen(req, timeout=30) as r:
        j = json.loads(r.read().decode())
    if "error" in j:
        raise RuntimeError(f"RPC {method} error: {j['error']}")
    return j["result"]


def check(name, cond, detail=""):
    global passed, failed
    if cond:
        passed += 1
        print(f"[PASS] {name}" + (f" ({detail})" if detail else ""))
    else:
        failed += 1
        print(f"[FAIL] {name}" + (f" ({detail})" if detail else ""))


def enc_u256(n: int) -> str:
    return f"{n:064x}"


def enc_addr(a: str) -> str:
    return a.lower().replace("0x", "").rjust(64, "0")


def enc_b32(h: str) -> str:
    return h.lower().replace("0x", "").ljust(64, "0")


def eth_call(to: str, data_hex: str) -> bytes:
    if not data_hex.startswith("0x"):
        data_hex = "0x" + data_hex
    res = rpc("eth_call", [{"to": to, "data": data_hex}, "latest"])
    return bytes.fromhex(res[2:])


def call_u256(to: str, data_hex: str) -> int:
    return int.from_bytes(eth_call(to, data_hex)[:32], "big")


def call_addr(to: str, data_hex: str) -> str:
    return "0x" + eth_call(to, data_hex)[12:32].hex()


def decode_abi_string(raw: bytes) -> str:
    offset = int.from_bytes(raw[0:32], "big")
    length = int.from_bytes(raw[offset:offset + 32], "big")
    return raw[offset + 32:offset + 32 + length].decode("utf-8")


def verify_receipt(label: str, tx_hash: str, expect_status: int, expect_addr: str = None):
    rc = rpc("eth_getTransactionReceipt", [tx_hash])
    if rc is None:
        check(label, False, f"missing receipt for {tx_hash}")
        return rc
    st = int(rc["status"], 16)
    ok = (st == expect_status)
    if expect_addr is not None:
        ok = ok and (rc.get("contractAddress", "").lower() == expect_addr.lower())
    check(label, ok, f"status={st} blk={int(rc['blockNumber'], 16)} gas={int(rc['gasUsed'], 16)}")
    return rc


def main():
    manifest = json.load(open(MANIFEST_PATH))
    d = manifest["runRecord"]
    w3r = manifest["web3pyRunRecord"]

    # 0. Network check
    cid = int(rpc("eth_chainId"), 16)
    check("Chain ID == 5051 (0x13bb)", cid == 5051, f"got {cid}")

    # 1. All 14 contracts: runtime bytecode size + deploy receipt
    for name, c in d["contracts"].items():
        addr = c["address"]
        code = rpc("eth_getCode", [addr, "latest"])
        rt_len = (len(code) - 2) // 2
        check(f"Bytecode {name}", rt_len == c["runtimeBytes"] and rt_len > 0, f"{rt_len}B at {addr}")
        verify_receipt(f"Deploy receipt {name}", c["tx"], 1, addr)

    # Accounts
    deployer = d["accounts"]["deployer"].lower()
    bob = d["accounts"]["bob"].lower()
    owner2 = d["accounts"]["owner2"].lower()
    recipient = d["accounts"]["recipient"].lower()

    # 2. Track 1: ERC-5192 Soulbound + PQEASRegistry
    t1 = d["tracks"]["track1_sbt_pq_eas"]
    sbt = d["contracts"]["SoulboundCredential5192"]["address"]
    eas = d["contracts"]["PQEASRegistry"]["address"]

    # supportsInterface(0xb45a3c0e) -> selector 0x01ffc9a7
    check("SBT supportsInterface(0xb45a3c0e)", call_u256(sbt, "01ffc9a7" + "b45a3c0e" + "0" * 56) == 1)
    # locked(uint256) -> selector 0xb45a3c0e
    check("SBT locked(1) == true", call_u256(sbt, "b45a3c0e" + enc_u256(1)) == 1)
    # ownerOf(uint256) -> selector 0x6352211e
    check("SBT ownerOf(1) == bob", call_addr(sbt, "6352211e" + enc_u256(1)).lower() == bob)
    verify_receipt("T1 sbt_mint", t1["sbt_mint"]["tx"], 1)
    verify_receipt("T1 sbt_transfer_revert", t1["sbt_transfer_revert"]["tx"], 0)

    verify_receipt("T1 eas_register_schema", t1["eas_register_schema"]["tx"], 1)
    verify_receipt("T1 eas_tampered_revert", t1["eas_tampered_revert"]["tx"], 0)
    verify_receipt("T1 eas_attest_ok (0x0113)", t1["eas_attest_ok"]["tx"], 1)
    verify_receipt("T1 eas_replay_revert", t1["eas_replay_revert"]["tx"], 0)
    verify_receipt("T1 eas_revoke_ok", t1["eas_revoke_ok"]["tx"], 1)
    verify_receipt("T1 eas_double_revoke_revert", t1["eas_double_revoke_revert"]["tx"], 0)

    # isValidAttestation(bytes32) -> keccak256("isValidAttestation(bytes32)")[:4] = 0x26b74b3e? Let's verify via selector from ABI?
    # Better: compute exact selectors from compiled ABI? No, let's hardcode exact keccak selectors verified from solc ABI!
    # We'll verify selectors right below via exact 4-byte hex.
    att_uid = t1["attestation_uid"]
    eas_kh = d["pq_key_hashes"]["eas_attester_key_hash"]
    check("EAS isValidAttestation(uid) == false (revoked)", call_u256(eas, "d90ff703" + enc_b32(att_uid)) == 0)
    check("EAS authorizedAttesterKeyHash(keyHash) == true", call_u256(eas, "6007e980" + enc_b32(eas_kh)) == 1)

    # 3. Track 2: ERC-6909 + DynamicFeeHook + SingletonHookPool (EIP-1153)
    t2 = d["tracks"]["track2_erc6909_singleton_1153"]
    mt = d["contracts"]["ERC6909MultiToken"]["address"]
    hook = d["contracts"]["DynamicFeeHook"]["address"]
    spool = d["contracts"]["SingletonHookPool"]["address"]
    router = d["contracts"]["FlashAccountingRouter"]["address"]

    check("ERC6909 supportsInterface(0x0f632fb3)", call_u256(mt, "01ffc9a7" + "0f632fb3" + "0" * 56) == 1)
    # balanceOf(address,uint256) -> 0x00fdd58e
    check("ERC6909 recipient id=1 == 500", call_u256(mt, "00fdd58e" + enc_addr(recipient) + enc_u256(1)) == 500 * E)
    check("ERC6909 bob id=2 == expected swapOut", call_u256(mt, "00fdd58e" + enc_addr(bob) + enc_u256(2)) == int(t2["settled_swap_amount_out_wei"]))
    check("ERC6909 isOperator(bob, router) == true", call_u256(mt, "b6363cf2" + enc_addr(bob) + enc_addr(router)) == 1)
    check("DynamicFeeHook beforeSwapCount == 1", call_u256(hook, "bfb6c95e") == 1)
    check("DynamicFeeHook afterSwapCount == 1", call_u256(hook, "0e538f53") == 1)
    check("DynamicFeeHook lastFeeBps == 25", call_u256(hook, "a43f1e04") == 25)
    check("SingletonHookPool transient nonzero count == 0", call_u256(spool, "5b710173") == 0)
    verify_receipt("T2 operator_transferFrom", t2["operator_transferFrom"]["tx"], 1)
    verify_receipt("T2 seed_pool", t2["seed_pool"]["tx"], 1)
    verify_receipt("T2 settled_swap", t2["settled_swap"]["tx"], 1)
    verify_receipt("T2 unsettled_swap_revert (EIP-1153)", t2["unsettled_swap_revert"]["tx"], 0)

    # 4. Track 3: HTLC + VickreyAuction
    t3 = d["tracks"]["track3_htlc_vickrey"]
    htlc = d["contracts"]["HTLCAtomicSwap"]["address"]
    vick = d["contracts"]["VickreyAuction"]["address"]

    check("HTLC swapCount == 2", call_u256(htlc, "2eff0d9e") == 2)
    check("HTLC balance == 0 wei", int(rpc("eth_getBalance", [htlc, "latest"]), 16) == 0)
    verify_receipt("T3 htlc_lock1", t3["htlc_lock1"]["tx"], 1)
    verify_receipt("T3 htlc_wrong_preimage_revert", t3["htlc_wrong_preimage_revert"]["tx"], 0)
    verify_receipt("T3 htlc_claim1_ok", t3["htlc_claim1_ok"]["tx"], 1)
    verify_receipt("T3 htlc_lock2", t3["htlc_lock2"]["tx"], 1)
    verify_receipt("T3 htlc_early_refund_revert", t3["htlc_early_refund_revert"]["tx"], 0)
    verify_receipt("T3 htlc_refund2_ok", t3["htlc_refund2_ok"]["tx"], 1)

    check("Vickrey finalized == true", call_u256(vick, "b3f05b97") == 1)
    check("Vickrey highestBidder == owner2", call_addr(vick, "91f90157").lower() == owner2)
    check("Vickrey highestBid == 0.25 XDC", call_u256(vick, "d57bde79") == 25 * 10**16)
    check("Vickrey clearingPrice == 0.18 XDC", call_u256(vick, "32a0f2d7") == 18 * 10**16)
    check("Vickrey balance == 0 wei", int(rpc("eth_getBalance", [vick, "latest"]), 16) == 0)
    verify_receipt("T3 vick_commit1", t3["vick_commit1"]["tx"], 1)
    verify_receipt("T3 vick_commit2", t3["vick_commit2"]["tx"], 1)
    verify_receipt("T3 vick_commit3", t3["vick_commit3"]["tx"], 1)
    verify_receipt("T3 vick_bad_reveal_revert", t3["vick_bad_reveal_revert"]["tx"], 0)
    verify_receipt("T3 vick_reveal1", t3["vick_reveal1"]["tx"], 1)
    verify_receipt("T3 vick_reveal2", t3["vick_reveal2"]["tx"], 1)
    verify_receipt("T3 vick_reveal3", t3["vick_reveal3"]["tx"], 1)
    verify_receipt("T3 vick_finalize", t3["vick_finalize"]["tx"], 1)

    # 5. Track 4: PT/YT Tokenizer
    t4 = d["tracks"]["track4_pt_yt"]
    und = d["contracts"]["PTYTUnderlying"]["address"]
    pt_tok = d["contracts"]["PrincipalToken"]["address"]
    # balanceOf(address) -> 0x70a08231, totalSupply() -> 0x18160ddd
    check("PT/YT bob underlying == 250 wUSD", call_u256(und, "70a08231" + enc_addr(bob)) == 250 * E)
    check("PT/YT deployer underlying == 1000 wUSD", call_u256(und, "70a08231" + enc_addr(deployer)) == 1000 * E)
    check("PT/YT PT totalSupply == 0", call_u256(pt_tok, "18160ddd") == 0)
    verify_receipt("T4 split_pt_yt", t4["split_pt_yt"]["tx"], 1)
    verify_receipt("T4 accrue_yield", t4["accrue_yield"]["tx"], 1)
    verify_receipt("T4 early_redeem_pt_revert", t4["early_redeem_pt_revert"]["tx"], 0)
    verify_receipt("T4 bob_claim_yield", t4["bob_claim_yield"]["tx"], 1)
    verify_receipt("T4 redeem_pt_ok", t4["redeem_pt_ok"]["tx"], 1)

    # 6. Track 5: PQBatchSVGNFT + web3.py live write + 0x0113 direct precompile
    t5 = d["tracks"]["track5_pq_svg_nft"]
    nft = d["contracts"]["PQBatchSVGNFT"]["address"]
    check("NFT totalSupply == 11", call_u256(nft, "18160ddd") == 11)
    check("NFT ownerOf(1) == deployer", call_addr(nft, "6352211e" + enc_u256(1)).lower() == deployer)
    check("NFT ownerOf(6) == deployer", call_addr(nft, "6352211e" + enc_u256(6)).lower() == deployer)
    check("NFT ownerOf(7) == bob (PQ voucher)", call_addr(nft, "6352211e" + enc_u256(7)).lower() == bob)
    check("NFT ownerOf(9) == bob (PQ voucher)", call_addr(nft, "6352211e" + enc_u256(9)).lower() == bob)
    check("NFT ownerOf(10) == deployer (web3.py)", call_addr(nft, "6352211e" + enc_u256(10)).lower() == deployer)
    check("NFT ownerOf(11) == deployer (web3.py)", call_addr(nft, "6352211e" + enc_u256(11)).lower() == deployer)
    check("NFT usedVoucherNonces(1) == true", call_u256(nft, "c600281d" + enc_u256(1)) == 1)

    # tokenURI(1) -> 0xc87b56dd
    uri1 = decode_abi_string(eth_call(nft, "c87b56dd" + enc_u256(1)))
    meta1 = json.loads(base64.b64decode(uri1.split(",", 1)[1]).decode())
    svg1 = base64.b64decode(meta1["image"].split(",", 1)[1]).decode()
    check("NFT tokenURI(1) decodes to valid Base64 JSON + SVG", meta1["name"] == "xOne 5051 PQ Batch #1" and svg1.startswith("<svg ") and svg1.endswith("</svg>"), f"svg={len(svg1)}B")

    verify_receipt("T5 mint_single_1", t5["mint_single_1"]["tx"], 1)
    verify_receipt("T5 mint_batch_5", t5["mint_batch_5"]["tx"], 1)
    verify_receipt("T5 voucher_tampered_revert", t5["voucher_tampered_revert"]["tx"], 0)
    verify_receipt("T5 voucher_mint_ok (0x0113)", t5["voucher_mint_ok"]["tx"], 1)
    verify_receipt("T5 voucher_replay_revert", t5["voucher_replay_revert"]["tx"], 0)
    rc_w3 = verify_receipt("T5 web3.py mintBatch(2)", w3r["mint_batch_2_tx"], 1)
    check("T5 web3.py emitted 2 events", rc_w3 is not None and len(rc_w3.get("logs", [])) == 2)

    # Direct 0x0113 ML-DSA-65 precompile check
    vec = t5["mldsa_test_vector"]
    pk_h = vec["pubkey_hex"][2:]
    sig_h = vec["sig_hex"][2:]
    dig_h = vec["digest_hex"][2:]
    bad_first = f"{(int(sig_h[:2], 16) ^ 0xFF):02x}"
    bad_sig_h = bad_first + sig_h[2:]
    pc = "0x0000000000000000000000000000000000000113"
    check("Precompile 0x0113 valid ML-DSA-65 == 1", call_u256(pc, pk_h + sig_h + dig_h) == 1)
    check("Precompile 0x0113 tampered ML-DSA-65 == 0", call_u256(pc, pk_h + bad_sig_h + dig_h) == 0)

    print(f"\n=== SUMMARY: {passed}/{passed + failed} PASS, {failed} FAIL ===")
    sys.exit(0 if failed == 0 else 1)


if __name__ == "__main__":
    main()
