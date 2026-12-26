#!/usr/bin/env python3
"""Standalone Wave 9 live verifier on https://rpc.xone.sh/5051 (Python 3 stdlib only)."""
import json
import sys
import urllib.request

RPC = "https://rpc.xone.sh/5051"
HDR = {"Content-Type": "application/json", "User-Agent": "xone-wave9-verifier/1.0"}
E = 10**18

DEPLOYER = "0xCa69057aB974c775899F52D66682b386F2bBA7A3"
BOB = "0x0a8b206E31c024f7AC89A75b4CaAD75A2c0D358a"
OWNER2 = "0x81c45aA86A15FAa5fFb6F09946cD4b1B13104Ac2"

CONTRACTS = {
    "LiquidStakingXDC":       ("0x28E756cd5d255DDC2b0E68f2F932458C7CDdDd3c", 2943, 23364),
    "PUSDStablecoin":         ("0xd8672A733d589283035451469ce7b18D27Ea79c0", 1843, 23379),
    "CDPVault":               ("0xf918a6A0cFb8245dE4221b5b030aA0E25f1ed570", 3916, 23380),
    "MockPUSDC":              ("0x15738065AD0814DF05991b84e74BE691e2fcb273", 1637, 23396),
    "BinaryPredictionMarket": ("0x7D00708D974B166255721182ED4B9836b0b01B64", 4215, 23397),
    "Wave9TargetCounter_T4":  ("0x3E57922bCD550c7E439236f705E27618587c3FC9",  324, 23414),
    "DualPQRecoveryWallet":   ("0xB35fD10B0e0c7E97D23b2585bE0563469350cE41", 3010, 23415),
    "Wave9TargetCounter_T5":  ("0xa0Dfd48Aec6cad9DBecdD788c3BF44B1Cf65AEE5",  324, 23485),
    "PQMLDSAValidatorModule": ("0x6B30E366963EB7B82D7B3175477321757Bf5351a", 1062, 23486),
    "BatchExecutorModule":    ("0x84B834a82f48D3EBFAcEca819E98C6bEc6017aC8", 1175, 23487),
    "ERC7579Account":         ("0xAf0B4220C08690d9A9580138B990720Fa6cc50BC", 3546, 23488),
}

ML1_HASH = "0x548cfe959cbbacfa16364f0b032c3b1984edb5d21d44e4d05e284b28e213d16c"
ML2_HASH = "0x994852bf1b529dfca70d3e0da7d7437a676d2544eefc6f460c8ada2c20663471"
SLH_HASH = "0xe12b63b4cee09d0f21ee33efd60a2654400d024e9919018cd4a8edfa51157d19"

TX_CHECKS = [
    # Track 1: LST
    ("T1: stake UserA 2 XDC",           "0xae99a48a7010adf6a2509968b59041ba17d8cfe169c7c8bf1ca140207d5260c2", 1, 23366),
    ("T1: accrueRewards 0.5 XDC",       "0x65973e93d41af024c59a892294b935f3b6d6b8be8bffa05c5e56c93878de1b95", 1, 23368),
    ("T1: stake UserB 1.25 XDC",        "0xcd98a87770244abf8d191e33887f974cd971fbb23030afb502306165b2dd5959", 1, 23369),
    ("T1: requestWithdrawal 1 stXDC",   "0xe10bef5ffe2473a524d7c978068b500caea26121c882d8f279150b92e3a616b6", 1, 23371),
    ("T1: early claimWithdrawal revert","0xd7584b0591536ad03841cfc855ee57cc48abdfd9904beef3ca8dd7517ecc7917", 0, 23372),
    ("T1: claimWithdrawal after delay", "0x57e6a71a957b61ea4b984610956b8a8a09efe7dba2a22b3da64d26eabff8c6d0", 1, 23377),
    # Track 2: CDP + Stability Pool
    ("T2: PUSD.setVault",               "0xd0de6cc967610288709164ed4f61d7ff9a5d72a5c6e8e7dbf1989479d2e6b9f1", 1, 23381),
    ("T2: V1 deposit 10 XDC",           "0x758b60734a2927b2c12195eea9631f7f33dbcba32031a30944ab760d7cd71a24", 1, 23382),
    ("T2: V1 mint 500 PUSD",            "0x7bd6ed8d9b25411f124cf8af48672603aa2afca8ed6174984513513320a3b3cd", 1, 23383),
    ("T2: V1 repay 200 PUSD",           "0x913480b59cbc0a8124d21d7ad51c495be35e7f01abeec19fb9d1e976c80e8728", 1, 23384),
    ("T2: V1 withdraw 2 XDC",           "0x2dad5abf4198f6951ad8d86c3b10bd7d73cbcd826faa1de26649f680f31a42ce", 1, 23385),
    ("T2: SP deposit 600 PUSD",         "0x94272f0c5c5f9bfeaee9077704dacb37e6e64326f87b5c9f002d9ee04764ab9e", 1, 23389),
    ("T2: V2 bob deposit 5 XDC",        "0x27b6427b723d3c63d31fad936f88345be6b242b014374a81332a442e73663fce", 1, 23390),
    ("T2: V2 bob mint 300 PUSD",        "0x92783f52b4b502622548a0cf4caa8a5a052808d9f86ee96534e5a1692a1ecfd1", 1, 23391),
    ("T2: liquidate healthy revert",    "0xe806568841e890692c9a58a82c8f9c58d2a68ad39cacfd0a17b4746e26610fa4", 0, 23392),
    ("T2: oracle setPrice $62",         "0xe47a45c0e84d3a1854e290f79bc583e1e4f899ad277a3fbd651a257e35dab7c7", 1, 23393),
    ("T2: liquidate V2 via SP",         "0xb2f2cba2a4f196c66c09e0b5a127c7ebb43f0fdf060e3141350e90a863e5ab32", 1, 23394),
    ("T2: SP claim 4.9 XDC gain",       "0x2384fef89a3c6dee7b0fc232cf3b985d749d75de13fcd09d503bd71018c93b26", 1, 23395),
    # Track 3: Binary Prediction Market
    ("T3: createMarket #1",             "0x6d078342f352366a63f81d8ed6f49642394b3b78446825537b6d41610f9887b8", 1, 23402),
    ("T3: seedPool 500/500",            "0xa0ff669daf9a513b40300fecb8b9038f00b85b61e70c2c8864a907b07f3abb91", 1, 23404),
    ("T3: Alice swap 200 NO -> YES",    "0x1c347de3546ba99e5d350ce011086b7acda1054055ad4e3053c272b048a5834b", 1, 23406),
    ("T3: Bob merge 50 YES+NO",         "0x0f6d32a3b5f4c9b0cbb26332fc83dcd19ff8617126643b018a601323e18be4cf", 1, 23408),
    ("T3: Bob swap 50 YES -> NO",       "0x9e0c9ed362336e8b61320e74a485b9291122456713f30c57f46136616b6faae2", 1, 23409),
    ("T3: oracle resolve YES",          "0x273069adc03bea5ccf47ef5eb186e3fd581b4209025ffce1a2e375b2a9bf6261", 1, 23411),
    ("T3: Alice redeem YES 1:1",        "0x7bb392ea96216a228af0fe57c956a71d4bb5cac19a31c3fb81d9cad9663c0ee8", 1, 23412),
    ("T3: Bob losing NO redeem revert", "0xa7425a55a7d2f4ab22723bd4eb5e2dce8dcee859aaf99a2c5aba7f746714d11e", 0, 23413),
    # Track 4: Dual-Scheme PQ Social Recovery (0x0113 + 0x0115)
    ("T4: execWithMLDSA owner1 (+7)",   "0x96fc37bcf353d5b7e1b197af5f62a15361039eaf623f9b75fb567e88953c7b59", 1, 23416),
    ("T4: initRecovery #1 (0x0115 SLH)","0x7163a3e11757c2babf8e794317fbc554d26b258c17fcf71f3ccbf2bb840b0343", 1, 23418),
    ("T4: cancelRecovery #1 (0x0113)",  "0x57aa63501d4d150ad73c9c7746bacc259e860d20eb9f238d5e0edc6df922a801", 1, 23419),
    ("T4: initRecovery #2 (0x0115 SLH)","0x871098df7921008d66c022a8071a798252230967f49acabf5159452f5b2a5857", 1, 23421),
    ("T4: early finalize revert",       "0x7d57c9e9a08fc7b52f2e628becc2b5a60d9bc22587c22900faeee761e96d74c3", 0, 23422),
    ("T4: finalizeRecovery -> owner2",  "0x0c8b9fb99b30e8cc208534360260135f3a7aa3f3d78b48f54a11c8779901604b", 1, 23428),
    ("T4: old key ml1 execute revert",  "0x91102c30760dd36a3f2338bfb2c5c7940767b0bb7bc322e5edd45f00494ea3d1", 0, 23482),
    ("T4: new key ml2 execute (+35)",   "0xf90010cdbfc4cbd4c6ea48d89f710d49b1d15be894e81d93019064815be326fb", 1, 23483),
    # Track 5: ERC-7579 Modular Smart Account
    ("T5: installModule Type1 PQVal",   "0x6062432ad5c89b93dcfa5cd3206d06d547981018ab9d49557af603325e049828", 1, 23489),
    ("T5: installModule Type2 BatchEx", "0x22a887c9ccc3dd487390da4c4d3ef916adb818b8dd9450d61b3ddf66950a7b95", 1, 23490),
    ("T5: executeWithValidator (+25)",  "0x7d7fa094759cde2eca2365395e4c7d3d2ad103ca65a3ae3634c67992bec5546a", 1, 23492),
    ("T5: BatchExecutor (+12 -> 37)",   "0x7cb9ccf0d8f73efede09e0b038608cc664e38ceb35140d4c6834fdb45093947e", 1, 23494),
    ("T5: uninstallModule Type2 Exec",  "0x106fadd5e43f9abc3b0417319a01880b0d56452b8baabc84f5488d14f954ecb9", 1, 23495),
    ("T5: uninstalled executor revert", "0x144a88f94b9c27a0fa2dd497428feaf4c4c0d2e880f067911bc61e147f1d8a18", 0, 23496),
]

SEL = {
    "exchangeRate()": "0x3ba0b9a9",
    "totalPooledXDC()": "0x0c2d7ad7",
    "totalQueuedXDC()": "0x8c506ccf",
    "totalSupply()": "0x18160ddd",
    "balanceOf(address)": "0x70a08231",
    "nextTicketId()": "0x6031a52f",
    "xdcPriceE8()": "0xbc7f0c41",
    "totalSPDeposits()": "0xd1f4b25f",
    "vaults(address)": "0xa622ee7c",
    "spCollateralGains(address)": "0x62f7badd",
    "yesShares(uint256,address)": "0x578efbe9",
    "noShares(uint256,address)": "0xcaec3f78",
    "ownerKeyHash()": "0xc01bc221",
    "guardianKeyHash()": "0x4e0f3102",
    "execNonce()": "0xd5f42320",
    "recoveryNonce()": "0xed894cd3",
    "count()": "0x06661abd",
    "isModuleInstalled(uint256,address,bytes)": "0x112d3a7d",
    "nonce()": "0xaffed0e0",
    "accountKeyHash(address)": "0xf1a9c4db",
}


def rpc_raw(method, params=None):
    payload = json.dumps({"jsonrpc": "2.0", "id": 1, "method": method, "params": params or []}).encode()
    req = urllib.request.Request(RPC, data=payload, headers=HDR)
    with urllib.request.urlopen(req, timeout=30) as r:
        return json.loads(r.read().decode())


def rpc(method, params=None):
    j = rpc_raw(method, params)
    if "error" in j:
        raise RuntimeError(f"RPC {method} error: {j['error']}")
    return j["result"]


def pad_u256(n: int) -> str:
    return f"{n:064x}"


def pad_addr(a: str) -> str:
    return a.lower().replace("0x", "").rjust(64, "0")


def call_hex(to: str, data_hex: str) -> str:
    return rpc("eth_call", [{"to": to, "data": data_hex}, "latest"])


def call_u256(to: str, data_hex: str) -> int:
    return int(call_hex(to, data_hex)[:66], 16)


def main():
    passed = 0
    failed = 0

    def check(name, cond, detail=""):
        nonlocal passed, failed
        if cond:
            passed += 1
            print(f"  [PASS] {name}" + (f" ({detail})" if detail else ""))
        else:
            failed += 1
            print(f"  [FAIL] {name}" + (f" ({detail})" if detail else ""))

    # 1. Chain ID
    cid = int(rpc("eth_chainId"), 16)
    check("Chain ID == 5051", cid == 5051, f"got {cid}")

    # 2. Bytecode sizes for all 11 deployed contracts
    for name, (addr, expected_len, _) in CONTRACTS.items():
        code = rpc("eth_getCode", [addr, "latest"])
        actual_len = (len(code) - 2) // 2
        check(f"Bytecode {name}", actual_len == expected_len, f"{actual_len}B == {expected_len}B")

    # 3. Live tx receipts (positive + expected reverts)
    for label, txh, exp_status, exp_blk in TX_CHECKS:
        rc = rpc("eth_getTransactionReceipt", [txh])
        ok = rc is not None and int(rc["status"], 16) == exp_status and int(rc["blockNumber"], 16) == exp_blk
        check(f"Receipt {label}", ok, f"blk={exp_blk} status={exp_status}")

    # 4. Track 1 on-chain state
    lst = CONTRACTS["LiquidStakingXDC"][0]
    check("T1 state: exchangeRate == 1.25e18", call_u256(lst, SEL["exchangeRate()"]) == 125 * 10**16)
    check("T1 state: totalPooledXDC == 2.5 XDC", call_u256(lst, SEL["totalPooledXDC()"]) == 25 * 10**17)
    check("T1 state: totalQueuedXDC == 0", call_u256(lst, SEL["totalQueuedXDC()"]) == 0)
    check("T1 state: UserA stXDC == 1.0", call_u256(lst, SEL["balanceOf(address)"] + pad_addr(DEPLOYER)) == 1 * E)
    check("T1 state: UserB stXDC == 1.0", call_u256(lst, SEL["balanceOf(address)"] + pad_addr(BOB)) == 1 * E)
    check("T1 state: nextTicketId == 1", call_u256(lst, SEL["nextTicketId()"]) == 1)

    # 5. Track 2 on-chain state
    pusd = CONTRACTS["PUSDStablecoin"][0]
    cdp = CONTRACTS["CDPVault"][0]
    check("T2 state: xdcPriceE8 == $62", call_u256(cdp, SEL["xdcPriceE8()"]) == 62 * 10**8)
    check("T2 state: totalSPDeposits == 300 PUSD", call_u256(cdp, SEL["totalSPDeposits()"]) == 300 * E)
    check("T2 state: PUSD totalSupply == 900 PUSD", call_u256(pusd, SEL["totalSupply()"]) == 900 * E)
    v2_raw = call_hex(cdp, SEL["vaults(address)"] + pad_addr(BOB))[2:]
    v2_col, v2_debt = int(v2_raw[:64], 16), int(v2_raw[64:128], 16)
    check("T2 state: Vault2 (bob) closed (0, 0)", v2_col == 0 and v2_debt == 0, f"col={v2_col} debt={v2_debt}")
    v1_raw = call_hex(cdp, SEL["vaults(address)"] + pad_addr(DEPLOYER))[2:]
    v1_col, v1_debt = int(v1_raw[:64], 16), int(v1_raw[64:128], 16)
    check("T2 state: Vault1 (8 XDC, 300 PUSD)", v1_col == 8 * E and v1_debt == 300 * E)
    check("T2 state: SP gain claimed (0 left)", call_u256(cdp, SEL["spCollateralGains(address)"] + pad_addr(OWNER2)) == 0)

    # 6. Track 3 on-chain state
    pusdc = CONTRACTS["MockPUSDC"][0]
    pm = CONTRACTS["BinaryPredictionMarket"][0]
    check("T3 state: Alice YES redeemed (0 left)", call_u256(pm, SEL["yesShares(uint256,address)"] + pad_u256(1) + pad_addr(DEPLOYER)) == 0)
    check("T3 state: Bob YES == 0", call_u256(pm, SEL["yesShares(uint256,address)"] + pad_u256(1) + pad_addr(BOB)) == 0)
    check("T3 state: Bob losing NO == 135.9649..", call_u256(pm, SEL["noShares(uint256,address)"] + pad_u256(1) + pad_addr(BOB)) == 135964912280701754385)
    check("T3 state: Alice pUSDC == 642.8571..", call_u256(pusdc, SEL["balanceOf(address)"] + pad_addr(DEPLOYER)) == 642857142857142857142)

    # 7. Track 4 on-chain state (Dual-Scheme PQ Recovery)
    dw = CONTRACTS["DualPQRecoveryWallet"][0]
    c4 = CONTRACTS["Wave9TargetCounter_T4"][0]
    check("T4 state: ownerKeyHash rotated to ML2", call_hex(dw, SEL["ownerKeyHash()"]).lower() == ML2_HASH)
    check("T4 state: guardianKeyHash == SLH", call_hex(dw, SEL["guardianKeyHash()"]).lower() == SLH_HASH)
    check("T4 state: execNonce == 2", call_u256(dw, SEL["execNonce()"]) == 2)
    check("T4 state: recoveryNonce == 3", call_u256(dw, SEL["recoveryNonce()"]) == 3)
    check("T4 state: TargetCounter_T4 == 42", call_u256(c4, SEL["count()"]) == 42)

    # 8. Track 5 on-chain state (ERC-7579 Modular Account)
    a75 = CONTRACTS["ERC7579Account"][0]
    val = CONTRACTS["PQMLDSAValidatorModule"][0]
    exe = CONTRACTS["BatchExecutorModule"][0]
    c5 = CONTRACTS["Wave9TargetCounter_T5"][0]
    # isModuleInstalled(uint256,address,bytes): offset to bytes is 0x60, length 0
    is_val = call_u256(a75, SEL["isModuleInstalled(uint256,address,bytes)"] + pad_u256(1) + pad_addr(val) + pad_u256(96) + pad_u256(0))
    is_exe = call_u256(a75, SEL["isModuleInstalled(uint256,address,bytes)"] + pad_u256(2) + pad_addr(exe) + pad_u256(96) + pad_u256(0))
    check("T5 state: Type1 PQValidator installed", is_val == 1)
    check("T5 state: Type2 BatchExecutor uninstalled", is_exe == 0)
    check("T5 state: Validator keyHash == ML1", call_hex(val, SEL["accountKeyHash(address)"] + pad_addr(a75)).lower() == ML1_HASH)
    check("T5 state: ERC7579 nonce == 1", call_u256(a75, SEL["nonce()"]) == 1)
    check("T5 state: TargetCounter_T5 == 37", call_u256(c5, SEL["count()"]) == 37)

    # 9. Event Indexer / eth_getLogs reconciliation & range-cap check
    addrs = [v[0] for v in CONTRACTS.values()]
    logs = rpc("eth_getLogs", [{"fromBlock": hex(23364), "toBlock": hex(23496), "address": addrs}])
    check("Indexer: eth_getLogs(23364..23496) == 67", len(logs) == 67, f"got {len(logs)}")

    latest = int(rpc("eth_blockNumber"), 16)
    # Anchor the 10,000-block window at the Wave 9 deployment range once the chain tip moves more than
    # 10,000 blocks past it, so the range-cap check keeps verifying the recorded 67 Wave 9 logs.
    start_10k = max(0, latest - 9999)
    if start_10k > 23364:
        start_10k = 23364
    j_10k = rpc_raw("eth_getLogs", [{"fromBlock": hex(start_10k), "toBlock": hex(start_10k + 9999), "address": addrs}])
    check("Indexer: 10,000-block filtered query succeeds", "result" in j_10k and len(j_10k["result"]) == 67)
    j_20k = rpc_raw("eth_getLogs", [{"fromBlock": hex(max(0, latest - 19999)), "toBlock": hex(latest), "address": addrs}])
    err_msg = (j_20k.get("error") or {}).get("message", "")
    check("Indexer: 20,000-block query hits -32602 cap", "error" in j_20k and "10000" in err_msg, err_msg)

    total = passed + failed
    print(f"\n=== Wave 9 Verifier Summary: {passed}/{total} PASS ({failed} FAIL) ===")
    sys.exit(0 if failed == 0 else 1)


if __name__ == "__main__":
    main()
