#!/usr/bin/env python3
"""
Standalone Wave 11 verifier for live https://rpc.xone.sh/5051 (chain ID 5051 / 0x13bb).
Uses Python 3 standard library ONLY (no third-party packages).
Verified date: 2026-12-19 (blocks 24438-24557).
"""
import json
import sys
import urllib.request

RPC = sys.argv[1] if len(sys.argv) > 1 else "https://rpc.xone.sh/5051"
HDR = {"Content-Type": "application/json", "User-Agent": "xone-wave11-verifier/1.0"}
MLDSA65_PRECOMPILE = "0x0000000000000000000000000000000000000113"

# Deployed Wave 11 contracts (13 total)
CONTRACTS = {
    "CLMMToken0": ("0x42b3d5eb7547Eb5B036e69Bee6B5333fE11c1CA5", 1777, "0x19c0abf4c03b6c7b2348c6dde7c3ebc9889418655531d14b0e7f9b2cfadca9f7"),
    "CLMMToken1": ("0xCf9dD878d6aE425de45f355141d6D56089454b11", 1777, "0xc16d49f70e25a0482f3f6188cc327eb78cf329bba13de8e6e5c2e3b6215c5351"),
    "ConcentratedPool": ("0x720225C43F747cCdEAf6909ae721a0982d3C3B90", 6477, "0xba962c8881a447f2242b66e282d4ec318dfcbbf0a4f8ac7cb8954a41daacbf60"),
    "ClearingDutchAuction": ("0x95F71259C9A9202600445450682362846744c3EE", 2413, "0x4445397c734c0da438cd70bc59cc77fe6d2f5bb89ec8c68472c6b66c6419a7f1"),
    "AirdropToken": ("0x5e871F9D4C2dD0b03Bb906240429aF039E94C62b", 1777, "0xd86b33843dba125a31fe26537db08e242d242906dc2ef92881aaf821bda7e8ad"),
    "PQMerkleDistributor": ("0x2703d8719FbeFa8D76aD9e9918E3666D7213b3a8", 2348, "0x27aa8cdcbe96324cc54d6d0d657df47b936d5c4d72c51ab28259a961e049fb1f"),
    "CoveredCallVault": ("0x2bE38077717EB10535486C6B32a9B0718B11410f", 2288, "0xe9e86e846483cbd2e3fa7163bc12a2b8bf457ce484324f03f4c44c6319767f43"),
    "TradeFinancePQEscrow": ("0xAC33f6f704C7596C9C7126A05314127E2737e4b7", 2688, "0x427220dc952c19c06cce24c6cf2cc069add2458605290598f2f3f04cfc8e47c8"),
    "VaultUSDC": ("0x36906891BEA71dF31D6E4808F0843aA4ed4a2f50", 1777, "0x26cf24fe5882557f6df4f321eb5c4d3c41d822bfdf716d361d7425d39e546358"),
    "MockYieldStrategyA": ("0x8678ad0786935E647B1162992839058a6C810Ba2", 1494, "0x3132f77837a24b02a04f503784deb9622ce4a93b58cb327cc491be887ba09af4"),
    "MockYieldStrategyB": ("0x4F69ccC97C031c10401E062384FA3cC46De7607e", 1494, "0x61a72eef9cd15585556c66ee7d68c3a4c50c88a193e999ec1217ea3444d8170d"),
    "MultiStrategyERC4626Vault": ("0x74f5E2163AD057920D278196D3b6b317D64Fa430", 4353, "0x0b77c9866d714b1a42081753eb026cb113b03074b1455a7e42771d58ca3fc1c4"),
    "TSCounterBox": ("0x5aC047B2Bea6f854c2E3bE69dA0F07BF693d9f52", 1112, "0x1d3316d80ae21c891d6a016ec09b524b859ee1b87a5ebb7736e412b05b42160d"),
}

ACCOUNTS = {
    "deployer": "0xCa69057aB974c775899F52D66682b386F2bBA7A3",
    "bob": "0x0a8b206E31c024f7AC89A75b4CaAD75A2c0D358a",
    "owner2": "0x81c45aA86A15FAa5fFb6F09946cD4b1B13104Ac2",
    "recipient": "0x93364D720116B3bb9528276143C9858E5590fede",
}

TX_CHECKS = [
    # Track 1: ConcentratedPool
    ("T1 mint pos1 [-60,60]", "0x4cd4c0082715ea87aa1a5e943a77287a8528735290e80111fad9be9ac0045c7e", 1),
    ("T1 mint pos2 [60,120]", "0x2300f8bb0e2ecd5b985734d09d6f1beb7774401fdf9bcf489385bd1c0414436c", 1),
    ("T1 swap1 cross tick 60", "0xecbed21898102c21440919873206410c21a8d8bb313822898f45497cf65011ba", 1),
    ("T1 collect pos1 after swap1", "0x9c9290681d086377595b2d067a188b61acac542741c7cc603ec2e7a279665ebf", 1),
    ("T1 collect pos2 after swap1", "0x91c98f2038f57ae8e49e03b07b3373d8c7ac83bc6ded4220d631083f6fabdafc", 1),
    ("T1 swap2 50 CLM1 in [60,120]", "0xfb6ee8a50c5dcb9bdde512dd003f5f67b1806a3ffaeb87446f2a3e278b238b8c", 1),
    ("T1 collect pos1 OOR == 0", "0xb171bb4c9274d1ae06d6892c2da20c3d9179d527de2bf12e288a4110bd4faca0", 1),
    ("T1 collect pos2 after swap2", "0x0aac97f34649726e245ba249d3e0858c63f1b6fb7e6165b6d241971a490d6dec", 1),
    # Track 2A: ClearingDutchAuction
    ("T2A dutch bid1 bob early", "0xbc508078898c9c9f1659bda08cf41f68b93b16817aec95d89a97aee883eda47b", 1),
    ("T2A dutch bid2 owner2 decayed", "0xadc351235c32d5ed61cb6247c965e1b0b38c3bbb1cd00dfebb3033e55410acbc", 1),
    ("T2A dutch finalize", "0x3705a9acf75e321abc398b9764b4b28cd4570a739d0bd8ffa5149763a1763dda", 1),
    ("T2A dutch bob claimRebate", "0x1de6f43dc28bbbdde17c57ee4a2f4707200c6b6f58b29381ce94d06e8b494ad5", 1),
    ("T2A dutch double rebate REVERT", "0x58214ffd2f5d297aa5b6876af790e7402e3dff3dce4d8833b485a8f651246a18", 0),
    # Track 2B: PQMerkleDistributor
    ("T2B merkle std claim leaf0", "0x2bdf06213992542e8a339db0a7340e95171663fb11cce5463551263d7359efc1", 1),
    ("T2B merkle std double REVERT", "0xd9eae4e130d3da784d9403a4a6c2fca0b6a3ffeec688e7c55a35ac3ee95b2500", 0),
    ("T2B merkle PQ tampered REVERT", "0xf55d004f82c0ce505a7ed8f7e7a345e3b3c9ac128bd66be7afa16615adb6fdc4", 0),
    ("T2B merkle PQ delegated 0x0113", "0xf6da0b8eee02e222c0a59cde12f28334cae4fcbdd3bccade33426c54938a9dd8", 1),
    ("T2B merkle PQ double REVERT", "0x85fc3cd05820d8a4b98a270abcce1b9d009604c7d85205d195ccd9e60b562990", 0),
    # Track 3: CoveredCallVault
    ("T3 create Series#1 ITM", "0x587cd37497c0cfee974caca9a821fcf7595c29fb48f94be959c9723e139e2b87", 1),
    ("T3 buy Series#1", "0xc199c9474e0e0f7e6077b03420336059b5ad52b707d1f29772b28c74a1aa3a31", 1),
    ("T3 create Series#2 OTM", "0x38cb21b78175c7197b968475a6421f08477db7afa921c1a5693a06686b5df4d9", 1),
    ("T3 buy Series#2", "0x8efafac67797e7f3575c33f152b7430e9ec0be24050108068a3dadcc5e411ed4", 1),
    ("T3 settle Series#1 ITM", "0x19666d6f7c1e564eb7f75d236d1fb11819a04d7c0f08f1b3da27f2e3b038236a", 1),
    ("T3 settle Series#2 OTM", "0x31744f59e0888586ef80e4e6c6aa98a0afb11a4c7417e1c151c29dc5d13c2477", 1),
    ("T3 exercise Series#1 ITM", "0x82a73c43114a613734c54744cb69c03ee394b5e336ba0d24636ea59bde1f4b04", 1),
    ("T3 double exercise REVERT", "0x7469a8a571222e15bdea7a1340f984214496aa4d4f95e5cd26c35ee77ac4f8e0", 0),
    ("T3 writer reclaim Series#1", "0xffde6b661d5b95792acf77b95a237ea3f6b04eaf2ea07524200ad563e078f0f6", 1),
    ("T3 exercise OTM Series#2 REVERT", "0x7aedb7f39fc91501433e173bf42334e78087fbe8fe2d5a828a0e65dad97bb9a6", 0),
    ("T3 writer reclaim Series#2", "0xb09b472b83aeb47e564d26481aa6da07318ab5dc179c50f6599fe0540c042638", 1),
    # Track 4: TradeFinancePQEscrow
    ("T4 createDeal 3.0 XDC", "0xc7755992d3b951a8b7031403546bd6dfd37f8f89e32bda5ac123abb3e4de669a", 1),
    ("T4 release milestone #0", "0xc2ea552b01dc008758b7056e8376238ba31105352d81ecbbdc3f4a0f7b400485", 1),
    ("T4 raiseDispute", "0x61db23c4ad3cba8f513f340923c8cabc29c285fd533b4914df15b19c918888bd", 1),
    ("T4 PQ tampered award REVERT", "0xf5e4c133ebf1b0945f216d3634ee805fae96d710c299bc95fb46f3677dfa6318", 0),
    ("T4 PQ award 40/60 via 0x0113", "0x1b0153af3646ad68bfd570d60b4a7c8f51de30ce209df58f9542d1d212e107c6", 1),
    ("T4 PQ replay award REVERT", "0x42f8c76b8070a4dab0a0fb931511548277a47fd1720c8bc7e6892ddd976b663b", 0),
    # Track 5A: MultiStrategyERC4626Vault
    ("T5A attacker deposit 1 wei", "0x1b8ec858a32a0121e73e3a1cb31b97d711d209ccaa184667a1239730b8b61a9a", 1),
    ("T5A attacker donate 1000 vUSDC", "0x7de15452f9cd04b2894be5694d8c44171d9175fac50929be6ef485159a96f9d1", 1),
    ("T5A victim deposit 1000 vUSDC", "0x04cbba925d6c0a58657d1c92afccd7542d623caa92e1de466a157880838aced2", 1),
    ("T5A allocate 800 StrategyA", "0x32a716c36ee787f12911f1c0d1f15979486cb4c9c817af9bf469d288b71370f5", 1),
    ("T5A allocate 800 StrategyB", "0x1a2b4926813f16513e1282496a57850de5fb4e304528e19d09d73f12b7ecedd4", 1),
    ("T5A yield +80 StrategyA", "0x98b1b5b7e030a078eb7b6c6fc97f57950a7f1e340d05d78092a6fa9227abbfb1", 1),
    ("T5A yield +120 StrategyB", "0xbf5286b50fd0531cc88b8920ca0eae19e880713e107f1207c08dcb5b8d3822de", 1),
    ("T5A harvest()", "0x4f40f914ecef33baaa30077d2d4f02b9c63a6c1ac60f80b9ac1b9b23c5c25557", 1),
    ("T5A victim redeem with yield", "0xa143446a71fcca83a06e58a8d4c059f36cc1dfb3e44f29827ffdc54943cbd486", 1),
    # Track 5B: TypeScript SDK (ethers v6 + viem v2)
    ("T5B ethers v6 increment(+7)", "0x1ca157115e70e58d8f09d68a77aa63b7fdeab83440c6efd37cb73ee4d6d11bb2", 1),
    ("T5B viem v2 increment(+11)", "0x6fb2b7d8cf098f51397589eeb620ebb3700f18c931a9cb16e0925c70c31011cd", 1),
]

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
        print(f"  [PASS] {name}" + (f" ({detail})" if detail else ""))
    else:
        failed += 1
        print(f"  [FAIL] {name}" + (f" ({detail})" if detail else ""))


def call_hex(to, data_hex):
    return rpc("eth_call", [{"to": to, "data": data_hex}, "latest"])


def u256(h):
    return int(h, 16)


def pad_addr(addr):
    return addr.lower().replace("0x", "").rjust(64, "0")


def pad_u256(n):
    return hex(n)[2:].rjust(64, "0")


def main():
    print("=== Wave 11 Standalone Verifier (https://rpc.xone.sh/5051) ===")
    cid = rpc("eth_chainId")
    check("eth_chainId == 0x13bb (5051)", cid == "0x13bb", cid)

    # 1. Verify all 13 deployed contracts (bytecode size + deploy receipt)
    for name, (addr, exp_bytes, dtx) in CONTRACTS.items():
        code = rpc("eth_getCode", [addr, "latest"])
        got_bytes = (len(code) - 2) // 2
        check(f"Bytecode {name}", got_bytes == exp_bytes, f"{got_bytes}B at {addr}")
        rc = rpc("eth_getTransactionReceipt", [dtx])
        check(f"Deploy receipt {name}", rc is not None and int(rc["status"], 16) == 1, f"blk={int(rc['blockNumber'],16)}")

    # 2. Verify all 46 live interaction receipts (OK + REVERT)
    for label, txh, exp_status in TX_CHECKS:
        rc = rpc("eth_getTransactionReceipt", [txh])
        ok = rc is not None and int(rc["status"], 16) == exp_status
        check(f"Receipt {label}", ok, f"status={rc['status'] if rc else None} blk={int(rc['blockNumber'],16) if rc else None}")

    # 3. Track 1 on-chain state & Collect logs
    pool = CONTRACTS["ConcentratedPool"][0]
    tick_raw = u256(call_hex(pool, "0x065e5360"))
    tick_val = tick_raw if tick_raw < 2**255 else tick_raw - 2**256
    check("T1 ConcentratedPool.currentTick == 60", tick_val == 60, f"tick={tick_val}")
    sqrt_p = u256(call_hex(pool, "0xfeee76cf"))
    sqrt_60 = u256(call_hex(pool, "0x8147b13b" + pad_u256(60)))
    check("T1 sqrtPriceWad > getSqrtPriceAtTick(60)", sqrt_p > sqrt_60, f"{sqrt_p} > {sqrt_60}")
    liq = u256(call_hex(pool, "0x1a686502"))
    check("T1 active liquidity == 100,000e18", liq == 100_000 * 10**18, str(liq))
    p_cnt = u256(call_hex(pool, "0xe7702d05"))
    check("T1 positionCount == 2", p_cnt == 2, str(p_cnt))

    # Check Collect log for OOR pos1 after Swap 2 == (0, 0)
    rc_oor = rpc("eth_getTransactionReceipt", ["0xb171bb4c9274d1ae06d6892c2da20c3d9179d527de2bf12e288a4110bd4faca0"])
    collect_topic = "0x40d0efd1a53d60ecbf40971b9daf7dc90178c3aadc7aab1765632738fa8b8f01"
    oor_logs = [lg for lg in rc_oor["logs"] if lg["topics"][0] == collect_topic]
    oor_amt0 = int(oor_logs[0]["data"][2:66], 16)
    oor_amt1 = int(oor_logs[0]["data"][66:130], 16)
    check("T1 Collect(pos1) OOR event amounts == (0, 0)", oor_amt0 == 0 and oor_amt1 == 0, f"({oor_amt0}, {oor_amt1})")

    # 4. Track 2A & 2B on-chain state
    dutch = CONTRACTS["ClearingDutchAuction"][0]
    check("T2A ClearingDutchAuction.finalized == true", u256(call_hex(dutch, "0xb3f05b97")) == 1)
    cp = u256(call_hex(dutch, "0x32a0f2d7"))
    check("T2A clearingPrice == 92857142857142858", cp == 92857142857142858, str(cp))
    check("T2A rebateClaimed(bob) == true", u256(call_hex(dutch, "0xf8a7aa8d" + pad_addr(ACCOUNTS["bob"]))) == 1)

    merkle = CONTRACTS["PQMerkleDistributor"][0]
    airtok = CONTRACTS["AirdropToken"][0]
    check("T2B PQMerkleDistributor.isClaimed(0) == true", u256(call_hex(merkle, "0x9e34070f" + pad_u256(0))) == 1)
    check("T2B PQMerkleDistributor.isClaimed(1) == true", u256(call_hex(merkle, "0x9e34070f" + pad_u256(1))) == 1)
    check("T2B PQMerkleDistributor.isClaimed(2) == false", u256(call_hex(merkle, "0x9e34070f" + pad_u256(2))) == 0)
    check("T2B AirdropToken.balanceOf(bob) == 500e18", u256(call_hex(airtok, "0x70a08231" + pad_addr(ACCOUNTS["bob"]))) == 500 * 10**18)
    check("T2B AirdropToken.balanceOf(recipient) == 750e18", u256(call_hex(airtok, "0x70a08231" + pad_addr(ACCOUNTS["recipient"]))) == 750 * 10**18)

    # 5. Track 3 on-chain state
    ccv = CONTRACTS["CoveredCallVault"][0]
    check("T3 CoveredCallVault.seriesCount == 2", u256(call_hex(ccv, "0xd7f2c0ef")) == 2)
    check("T3 CoveredCallVault residual balance == 0", int(rpc("eth_getBalance", [ccv, "latest"]), 16) == 0)

    # 6. Track 4 on-chain state
    esc = CONTRACTS["TradeFinancePQEscrow"][0]
    deal_raw = call_hex(esc, "0xdbdb2ef8" + pad_u256(1))[2:]
    d_rem = int(deal_raw[128:192], 16)
    d_disp = int(deal_raw[192:256], 16)
    d_closed = int(deal_raw[256:320], 16)
    d_nonce = int(deal_raw[320:384], 16)
    check("T4 TradeFinancePQEscrow deal#1 settled/closed/nonce=1", d_rem == 0 and d_disp == 1 and d_closed == 1 and d_nonce == 1, f"rem={d_rem} closed={d_closed} nonce={d_nonce}")
    check("T4 TradeFinancePQEscrow residual balance == 0", int(rpc("eth_getBalance", [esc, "latest"]), 16) == 0)

    # 7. Track 5A on-chain state
    vault = CONTRACTS["MultiStrategyERC4626Vault"][0]
    vusdc = CONTRACTS["VaultUSDC"][0]
    check("T5A harvestCount == 1", u256(call_hex(vault, "0x34c1d46c")) == 1)
    lh = u256(call_hex(vault, "0xf23607c7"))
    check("T5A lastHarvestTotalAssets == 2200e18+1", lh == 2200 * 10**18 + 1, str(lh))
    vic_bal = u256(call_hex(vusdc, "0x70a08231" + pad_addr(ACCOUNTS["owner2"])))
    check("T5A victim redeemed > 1000e18 (inflation defense + profit)", vic_bal == 1099724931232808202051, f"{vic_bal/1e18:.6f} vUSDC")
    check("T5A victim remaining shares == 0", u256(call_hex(vault, "0x70a08231" + pad_addr(ACCOUNTS["owner2"]))) == 0)

    # 8. Track 5B TypeScript SDK (ethers v6 + viem v2) on-chain state & logs
    tsc = CONTRACTS["TSCounterBox"][0]
    check("T5B TSCounterBox.count == 118", u256(call_hex(tsc, "0x06661abd")) == 118)
    tag_raw = bytes.fromhex(call_hex(tsc, "0x0698baa4")[2:])
    tag_len = int.from_bytes(tag_raw[32:64], "big")
    tag_str = tag_raw[64:64 + tag_len].decode()
    check("T5B TSCounterBox.lastTag == 'viem-v2-wave11'", tag_str == "viem-v2-wave11", tag_str)
    inc_logs = rpc("eth_getLogs", [{
        "address": tsc,
        "fromBlock": hex(24553),
        "toBlock": hex(24557),
        "topics": ["0xbfe6e11778f72f38464e1828a4acfd1f4ec396dd9cb9c2af8a5b62a9de053142"],
    }])
    check("T5B eth_getLogs decoded 2 Incremented events", len(inc_logs) == 2, f"count={len(inc_logs)}")

    print(f"\n=== SUMMARY: {passed}/{passed + failed} PASS ({failed} FAIL) ===")
    sys.exit(0 if failed == 0 else 1)


if __name__ == "__main__":
    main()
