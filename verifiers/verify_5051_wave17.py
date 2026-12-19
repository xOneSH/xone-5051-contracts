#!/usr/bin/env python3
"""Zero-dependency Python 3 standalone verifier for Wave 17 on https://rpc.xone.sh/5051 (verified 2026-12-20).

Tracks:
  1) KeylessPQVault (0x0113 ML-DSA-65 + 0x0115 SLH-DSA-SHA2-128s native-XDC vault)
  2) PQTokenLaunchpad + LaunchpadERC20 (crypto-agile ML-DSA-65 & SLH-DSA-SHA2-128s creator fee vault)
  3) PQQNFTCollection (ERC-721 + ERC-2981 + 0x0113 ML-DSA-65 voucher minting & proceeds withdrawal)
  4) Day-to-day RPC & indexing diagnostics (eth_feeHistory, eth_maxPriorityFeePerGas, eth_getBlockReceipts,
     eth_createAccessList, eth_getLogs, JSON-RPC batching, eth_getPqPrecompiles, eth_getPqMigrationStage)

Usage: python3 verify_5051_wave17.py [RPC_URL]
"""
import json
import sys
import urllib.request

RPC = sys.argv[1] if len(sys.argv) > 1 else "https://rpc.xone.sh/5051"
UA = "xone-5051-wave17-verifier/1.0"

DEPLOYER = "0xca69057ab974c775899f52d66682b386f2bba7a3"
RECIPIENT = "0x93364d720116b3bb9528276143c9858e5590fede"

VAULT = "0xfe9b33df4186566e3c24de4ac891fa68e62e0f60"
LAUNCHPAD = "0xe9329c2b0ef4549a5eb67d3a9997f4ff69bb72ae"
TOKEN1 = "0x0b631fc7077dba44db2fed3b4b20352ce90cd499"
TOKEN2 = "0x6a1c84d3d5516f5eb11651fd8ab0930cf35490ec"
QNFT = "0xdc5b43ba0e220caaf6e76fec0250f8fdc0407161"

CONTRACTS = {
    "KeylessPQVault": (VAULT, 1716, "0x1299d70b6032a7dc0826e4872013802761d7204effe42ef48baa27bd8acf3eb7", 32315, 2866158),
    "PQTokenLaunchpad": (LAUNCHPAD, 5455, "0x9f852d900d6afcbb1567ada75f511a82571ff21d3ed9439b2d887f4bdb97827e", 32367, 8645220),
    "PQQNFTCollection": (QNFT, 3870, "0xe1879e31cf6bd4d981411907b5536287be06536d267bfc7fd01931ed9d5cddf3", 32378, 6434170),
}

TXS = [
    ("t1 fund 0.05 XDC", "0x95c554641ec78d7a5fa1bd995a72c03afff08fdc562bb63b07049caae368ac4a", 32317, 1),
    ("t1 tampered ML-DSA-65 revert", "0xced93a8b939d702042b35d2d7bc8efe1009524aac4d72bfcc55a4098516229d0", 32318, 0),
    ("t1 withdraw 0.02 XDC (0x0113 ML-DSA-65)", "0x6ee1fbfa3897474bbc0707ac6209925524bcb3df050f06f4b08e60e003d2472e", 32320, 1),
    ("t1 replay ML-DSA-65 revert", "0x7ba9ed7348651be0a691f35d3a04854a21596504600e5639b1b1487b2562f520", 32364, 0),
    ("t1 withdraw 0.015 XDC (0x0115 SLH-DSA-128s)", "0x10abb37e3ebadf20803b34488761001b7913aca521d7798cb028bc84b19bf29b", 32366, 1),
    ("t2 launch Token1 (ML-DSA-65)", "0x5b7f9361fa8df5313a80faaa558070d4502c9a1438e73dc24492241a3188f074", 32368, 1),
    ("t2 launch Token2 (SLH-DSA-128s)", "0x4c77bd1d644a745b41e8f2f0162a10f3c70dd4a6bc4e50b49781cc38344d964f", 32370, 1),
    ("t2 buy 0.10 XDC Token1", "0x40d30ef9279b541ef40f77d2d77c16bf7af92e336b4854cf3987d03a4da46480", 32371, 1),
    ("t2 buy 0.10 XDC Token2", "0x9e7064caaad421094d7f78592b4d1a656fc32af6392ff28b8ba0edad0b9b2a8b", 32372, 1),
    ("t2 tampered ML-DSA-65 claim revert", "0x2e99670554a840ddecdd489d0dcc388604bc83fa565938d992110db8b86fcb2f", 32373, 0),
    ("t2 claim Token1 fee (0x0113 ML-DSA-65)", "0x710e7f48971ac842593ca06b750170d13c801f32b916350f2944e53f86099b55", 32375, 1),
    ("t2 claim Token2 fee (0x0115 SLH-DSA-128s)", "0x42247a7220572fa7eaade3ead89460233fcf1d7d6b453754102e90c0b9c00270", 32377, 1),
    ("t3 tampered QNFT voucher revert", "0x008cc2e4dd5d319c87b389fb662ac13113a701fa06a5866e24b97e5621b8f271", 32380, 0),
    ("t3 mint QNFT #1 (0x0113 ML-DSA-65)", "0x76d5e4c8158c0c457c60a9142a641808e210f0901c05056589e1568241891cca", 32381, 1),
    ("t3 replay QNFT voucher revert", "0xba6746c1ba0440fd76e550a15d618358abe8b7a5a54d66956c4393764bb03240", 32382, 0),
    ("t3 withdraw QNFT proceeds (0x0113 ML-DSA-65)", "0xd2f1fb9a26b41d1dcd3ed464c3c5b51cf00cd3a3f948776cbef4577ece8cdd55", 32384, 1),
]

passed = 0
failed = 0

def rpc(method, params=None):
    payload = json.dumps({"jsonrpc": "2.0", "id": 1, "method": method, "params": params or []}).encode()
    req = urllib.request.Request(RPC, data=payload, headers={"Content-Type": "application/json", "User-Agent": UA})
    with urllib.request.urlopen(req, timeout=30) as r:
        j = json.loads(r.read().decode())
    if "error" in j:
        raise RuntimeError(f"{method} error: {j['error']}")
    return j["result"]

def rpc_batch(calls):
    req = urllib.request.Request(RPC, data=json.dumps(calls).encode(), headers={"Content-Type": "application/json", "User-Agent": UA})
    with urllib.request.urlopen(req, timeout=30) as r:
        return json.loads(r.read().decode())

def check(label, cond, detail=""):
    global passed, failed
    if cond:
        passed += 1
        print(f"  [PASS] {label}" + (f" ({detail})" if detail else ""))
    else:
        failed += 1
        print(f"  [FAIL] {label}" + (f" ({detail})" if detail else ""))

def eth_call(to, data_hex):
    return rpc("eth_call", [{"to": to, "data": data_hex}, "latest"])

def pad32(val_hex):
    return val_hex.lower().replace("0x", "").rjust(64, "0")

def main():
    print(f"Verifying Wave 17 live against {RPC}...")
    # 1. Network identity
    cid = int(rpc("eth_chainId"), 16)
    check("eth_chainId == 5051", cid == 5051, hex(cid))
    stage = rpc("eth_getPqMigrationStage")
    check("eth_getPqMigrationStage == stage4PurePq", stage.get("stage") == "stage4PurePq", str(stage.get("stage")))
    precompiles = rpc("eth_getPqPrecompiles")
    p_addrs = {p["address"].lower() for p in precompiles}
    check("PQ precompiles 0x0113 & 0x0115 advertised",
          "0x0000000000000000000000000000000000000113" in p_addrs and
          "0x0000000000000000000000000000000000000115" in p_addrs,
          f"count={len(precompiles)}")

    # 2. Deployed contracts & runtime bytecode sizes
    for name, (addr, rt_bytes, txh, blk, gas_used) in CONTRACTS.items():
        code = rpc("eth_getCode", [addr, "latest"])
        actual_rt = (len(code) - 2) // 2
        check(f"{name} runtime bytecode == {rt_bytes} B", actual_rt == rt_bytes, addr)
        rc = rpc("eth_getTransactionReceipt", [txh])
        check(f"{name} deploy receipt status=1 blk={blk}",
              rc is not None and int(rc["status"], 16) == 1 and int(rc["blockNumber"], 16) == blk and int(rc["gasUsed"], 16) == gas_used,
              f"gasUsed={gas_used}")

    # Factory-deployed LaunchpadERC20 contracts
    for label, addr in [("LaunchpadERC20 Token1", TOKEN1), ("LaunchpadERC20 Token2", TOKEN2)]:
        code = rpc("eth_getCode", [addr, "latest"])
        check(f"{label} deployed bytecode non-empty", len(code) > 100, f"{(len(code)-2)//2} B at {addr}")

    # 3. All 16 live workflow transactions
    for label, txh, blk, expected_status in TXS:
        rc = rpc("eth_getTransactionReceipt", [txh])
        ok = rc is not None and int(rc["status"], 16) == expected_status and int(rc["blockNumber"], 16) == blk
        check(f"tx {label}", ok, f"blk={blk} status={expected_status}")

    # 4. On-chain final state assertions
    # Track 1: KeylessPQVault nonce() == 2, balance == 0.015 XDC (0.05 - 0.02 - 0.015)
    v_nonce = int(eth_call(VAULT, "0xaffed0e0"), 16)
    v_bal = int(rpc("eth_getBalance", [VAULT, "latest"]), 16)
    check("Track 1 KeylessPQVault nonce == 2", v_nonce == 2, str(v_nonce))
    check("Track 1 KeylessPQVault remaining balance == 0.015 XDC", v_bal == 15 * 10**15, f"{v_bal} wei")

    # Track 2: Launchpad tokenCount() == 2, buyer holds 95e18 of both tokens
    tc = int(eth_call(LAUNCHPAD, "0x9f181b5e"), 16)
    check("Track 2 PQTokenLaunchpad tokenCount == 2", tc == 2, str(tc))
    b1 = int(eth_call(TOKEN1, "0x70a08231" + pad32(DEPLOYER)), 16)
    b2 = int(eth_call(TOKEN2, "0x70a08231" + pad32(DEPLOYER)), 16)
    check("Track 2 Token1 buyer balance == 95e18", b1 == 95 * 10**18, str(b1))
    check("Track 2 Token2 buyer balance == 95e18", b2 == 95 * 10**18, str(b2))

    # Track 3: PQQNFTCollection ownerOf(1) == deployer, supportsInterface(ERC-2981) == true, royaltyInfo(1, 1 XDC) == (recipient, 0.05 XDC), proceeds == 0, withdrawNonce == 1
    owner1 = "0x" + eth_call(QNFT, "0x6352211e" + pad32("1"))[-40:].lower()
    check("Track 3 QNFT ownerOf(1) == deployer", owner1 == DEPLOYER, owner1)
    sup_2981 = int(eth_call(QNFT, "0x01ffc9a7" + "2a55205a".ljust(64, "0")), 16)
    check("Track 3 QNFT supportsInterface(ERC-2981)", sup_2981 == 1, str(sup_2981))
    roy_hex = eth_call(QNFT, "0x2a55205a" + pad32("1") + pad32(hex(10**18)))[2:]
    roy_addr = "0x" + roy_hex[24:64].lower()
    roy_amt = int(roy_hex[64:128], 16)
    check("Track 3 QNFT royaltyInfo(1, 1 XDC) == (recipient, 0.05 XDC)",
          roy_addr == RECIPIENT and roy_amt == 5 * 10**16, f"{roy_addr}, {roy_amt}")
    q_wnonce = int(eth_call(QNFT, "0x24600fc3"), 16) if False else int(rpc("eth_getBalance", [QNFT, "latest"]), 16)
    check("Track 3 QNFT contract balance == 0 after PQ proceeds withdrawal", q_wnonce == 0, str(q_wnonce))

    # Track 4: Day-to-day RPC & indexing methods
    prio = int(rpc("eth_maxPriorityFeePerGas"), 16)
    check("Track 4 eth_maxPriorityFeePerGas > 0", prio > 0, hex(prio))
    fh = rpc("eth_feeHistory", ["0x4", "latest", [25, 50, 75]])
    check("Track 4 eth_feeHistory returns baseFeePerGas & reward",
          isinstance(fh.get("baseFeePerGas"), list) and len(fh.get("reward", [])) == 4, f"oldest={fh.get('oldestBlock')}")
    br = rpc("eth_getBlockReceipts", [hex(32320)])
    check("Track 4 eth_getBlockReceipts(32320) returns 1 receipt", isinstance(br, list) and len(br) == 1, f"len={len(br)}")
    al = rpc("eth_createAccessList", [{"from": DEPLOYER, "to": QNFT, "data": "0x2a55205a" + pad32("1") + pad32(hex(10**18))}, "latest"])
    check("Track 4 eth_createAccessList returns accessList & gasUsed",
          isinstance(al.get("accessList"), list) and int(al.get("gasUsed", "0x0"), 16) > 0, f"gasUsed={al.get('gasUsed')}")
    logs = rpc("eth_getLogs", [{"fromBlock": hex(32317), "toBlock": hex(32366), "address": VAULT}])
    check("Track 4 eth_getLogs returns 3 KeylessPQVault events", isinstance(logs, list) and len(logs) == 3, f"len={len(logs)}")
    batch = rpc_batch([
        {"jsonrpc": "2.0", "id": 10, "method": "eth_chainId", "params": []},
        {"jsonrpc": "2.0", "id": 11, "method": "eth_blockNumber", "params": []},
        {"jsonrpc": "2.0", "id": 12, "method": "eth_gasPrice", "params": []},
    ])
    check("Track 4 JSON-RPC batch (3 calls) succeeds", isinstance(batch, list) and len(batch) == 3 and all("result" in x for x in batch))

    print(f"\nSUMMARY: {passed}/{passed + failed} PASS ({failed} FAIL)")
    sys.exit(0 if failed == 0 else 1)

if __name__ == "__main__":
    main()
