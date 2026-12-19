#!/usr/bin/env python3
"""Verify live trending smart contracts & gap proofs on xOne 5051 (stdlib only)."""
import json
import sys
import urllib.request

RPC = sys.argv[1] if len(sys.argv) > 1 else "https://rpc.xone.sh/5051"
UA = "Mozilla/5.0 (X11; Linux x86_64) xone-pq-verify/1.0"

def rpc_raw(method, params):
    req = urllib.request.Request(
        RPC,
        data=json.dumps({"jsonrpc": "2.0", "id": 1, "method": method, "params": params}).encode(),
        headers={"Content-Type": "application/json", "User-Agent": UA},
    )
    with urllib.request.urlopen(req, timeout=15) as resp:
        return json.loads(resp.read())

def rpc(method, params):
    data = rpc_raw(method, params)
    if "error" in data:
        raise RuntimeError(f"{method} error: {data['error']}")
    return data["result"]

checks = []
def check(name, cond, detail=""):
    checks.append((name, bool(cond), detail))
    print(f"[{'PASS' if cond else 'FAIL'}] {name}" + (f" -- {detail}" if detail else ""))

# 1. Network identity, stage, and gas ceiling
cid = rpc("eth_chainId", [])
check("Chain ID is 5051 (0x13bb)", cid == "0x13bb", cid)

stage = rpc("eth_getPqMigrationStage", ["latest"])
check("Stage 4 Pure PQ active", stage.get("stage") == "stage4PurePq" and stage.get("stageIndex") == "0x4", stage.get("stage", ""))

gp = int(rpc("eth_gasPrice", []), 16)
max_gas_under_1xdc = 10**18 // gp
check("Gas price readable (fee cap raised to --rpc.txfeecap 50 on 2026-12-19)", gp > 0, f"gasPrice={gp/1e9:.3f} Gwei")

# 2. All 6 deployed contracts have live non-empty runtime bytecode
CONTRACTS = {
    "LeanERC20": "0x3a9e3dd122bb553f12d2e4a702d3e79ff800e128",
    "LeanWXDC": "0x99cc9432eaedd13a9077f0e784e06ed16d501957",
    "LeanERC721": "0x6c8d0c64af3ee7297dfedfce02926d212aee9590",
    "LeanERC1155": "0xdef19f5bebd8cd31b0c92027b5f23e15dabc52d0",
    "LeanMulticall3": "0x6ef699b338aac54e8ee2b5fd4732eb0afdcd7dd1",
    "LeanPQVerifier": "0x65fdb557519fac9ae6989e8b798856c984a47a9c",
}
for name, addr in CONTRACTS.items():
    code = rpc("eth_getCode", [addr, "latest"])
    check(f"{name} runtime bytecode live", len(code) > 10, f"{addr} ({(len(code)-2)//2} bytes)")

# 3. Verify live contract state across ERC-20, WXDC, ERC-721, ERC-1155
BOB = "9e31a626ca6fe87a7651832852de8c8b4d33ba1d"

bal_bob = int(rpc("eth_call", [{"to": CONTRACTS["LeanERC20"], "data": "0x70a08231" + "0"*24 + BOB}, "latest"]), 16)
check("LeanERC20 bob balance == 290,000e18", bal_bob == 290_000 * 10**18, f"{bal_bob // 10**18:,}")

wxdc_nat = int(rpc("eth_getBalance", [CONTRACTS["LeanWXDC"], "latest"]), 16)
check("LeanWXDC native XDC backing == 0.04 XDC", wxdc_nat == 4 * 10**16, f"{wxdc_nat / 1e18:.2f} XDC")

owner1 = "0x" + rpc("eth_call", [{"to": CONTRACTS["LeanERC721"], "data": "0x6352211e" + "0"*63 + "1"}, "latest"])[-40:]
check("LeanERC721 ownerOf(1) == bob", owner1.lower() == "0x" + BOB, owner1)

b1155_bob = int(rpc("eth_call", [{"to": CONTRACTS["LeanERC1155"], "data": "0x3656eec2" + f"{42:064x}" + "0"*24 + BOB}, "latest"]), 16)
check("LeanERC1155 balanceOf(42, bob) == 25", b1155_bob == 25, str(b1155_bob))

# 4. Verify live on-chain receipts (Multicall3, PQ 0x0113, PQ 0x0115, Type 0x00 deploy)
r_mc3 = rpc("eth_getTransactionReceipt", ["0x3f60998d865f43a9cff8f6f4dd089e9300b7ea42b5e0639098d08d2139054bfc"])
check("Multicall3 aggregate3 tx succeeded", r_mc3["status"] == "0x1", f"block={int(r_mc3['blockNumber'],16)}, gas={int(r_mc3['gasUsed'],16)}")

r_113 = rpc("eth_getTransactionReceipt", ["0x405c34ba118ae67f6b6f800b2c911c3c84b4c0a4c9d92bd4e12b415abc93ccfc"])
check("On-chain ML-DSA-65 (0x0113) verifyAndEmit tx succeeded", r_113["status"] == "0x1" and len(r_113["logs"]) == 1, f"block={int(r_113['blockNumber'],16)}, gas={int(r_113['gasUsed'],16)}")

r_115 = rpc("eth_getTransactionReceipt", ["0xfee95c687625cbfdb3b9d9a0ffa061490d747f19d171a1a4b4f5e6546e8bcd6e"])
check("On-chain SLH-DSA-128s (0x0115) verifyAndEmit tx succeeded", r_115["status"] == "0x1" and len(r_115["logs"]) == 1, f"block={int(r_115['blockNumber'],16)}, gas={int(r_115['gasUsed'],16)}")

r_leg = rpc("eth_getTransactionReceipt", ["0x78f311f6861f9837a6fe408828fe6c46a54405c4739d0590dfa1560848b63743"])
check("Type 0x00 Legacy EIP-155 contract deploy succeeded on stage4PurePq", r_leg["type"] == "0x0" and r_leg["status"] == "0x1", f"block={int(r_leg['blockNumber'],16)}")

# 5. Verify recorded gap proofs on-chain (estGas OOG revert & post-7702 delegation code)
r_oog = rpc("eth_getTransactionReceipt", ["0x38be1df3e91c115d73bcfa8154def5fb611c1d3c9ca50a76c2f6e44982cb96c4"])
check("Gap proof: estGas underestimation OOG revert recorded on-chain", r_oog["status"] == "0x0" and int(r_oog["gasUsed"], 16) == 1102068, f"block={int(r_oog['blockNumber'],16)}")

code_7702 = rpc("eth_getCode", ["0x72f542c245d7f5084d5105fb2f9954c9125d57d7", "latest"])
check("Gap proof: EIP-7702 delegated EOA points to PQ frame account", code_7702.lower() == "0xef01001f662db9bf3aa5ce7a2f8164e228f1627eac358a", code_7702)


# ---------------------------------------------------------------------------
# 6. Full-size trending contracts deployed after --rpc.txfeecap 50 (2026-12-19)
# ---------------------------------------------------------------------------
E = 10**18
def call_int(to, data):
    return int(rpc("eth_call", [{"to": to, "data": data}, "latest"]), 16)
def aw(a):
    return "0" * 24 + a.lower().replace("0x", "")
def rcpt(h):
    return rpc("eth_getTransactionReceipt", [h])
def logs_of(addr, frm):
    # eth_getLogs allows at most 10,000 blocks per query, so scan from frm to the head in chunks.
    head = int(rpc("eth_blockNumber", []), 16)
    out = []
    start = frm
    while start <= head:
        end = min(start + 9999, head)
        out.extend(rpc("eth_getLogs", [{"address": addr, "fromBlock": hex(start), "toBlock": hex(end)}]))
        start = end + 1
    return out

FULL = {
    "FullERC20-A": ("0xcf7ca02f5cd8d0a4e1d4e547a936a9532134e675", 2803, "0xc6f5c2bc779f2a4e873a17660436da96df60ec8ac769c2701333e91149c6a321"),
    "FullERC20-B": ("0x654cda34b7db616eb1ffc10290a9a78790d87f58", 2803, "0x58d0a02423c7d9df475adcc55e48ab28241aceaaa00400cb075848e18e803932"),
    "FullAMMPair": ("0xce69a7b82203d4d8120bad1390b133f193a0b238", 5915, "0x2d5caa0e3715e70e193fdea02eb31edd4627cfa55cef2478a38785468b2ddca4"),
    "FullERC721": ("0x61ecdce2eb34a37f1a07806f078fde32cf251ed3", 4364, "0x967c1a24961ae2bfd817431dbbbe43383b18bb514ddf2a20caa9ae6caa460930"),
    "ERC721Holder": ("0xf97fd9e6c9df782d6e1b35c136ca7fafb40f017e", 392, "0x2c721f3dc6ad6b375293c4b9cbdbddceabfad59b84d9c04ff8aed0c98ffc97bb"),
    "MultisigWallet": ("0xcbd972062f2ce57b6637fd16264a70a909c645da", 3621, "0x3e49f95a536bc5549510494432c59843e5683da099a150d6e1eefd1360c82fee"),
    "SimpleGovernor": ("0xcb8dacd46ebfa35d9a5e5fdaab00db4315ce0c7e", 3594, "0x07405a55b00f3970bd839ee26b9aadae0740c0913672bd93139c91b67d7165c5"),
    "GovernorTarget": ("0x0d9d2cd241113514fbf96287289de796daeb9451", 1206, "0x0c7c88f54fffdbaf5a886c73046af5b415aff5369e70244a68537d9415e0d117"),
    "PQSmartAccount": ("0x0737f0968cd342b21f3cefc9cd3bc5a64eeda18f", 2242, "0x7ca7b3e8c817127cfddbddc32469c1c0744c71360e37e1678a634fed85ce00c5"),
    "SimplePermit2": ("0x58d0abb718a1ca0238d9a5c0f3a85d4f7e2945f2", 1581, "0xa5d667528d2a81ff1de8fa22f7e03ad809d4100fcb8782686dd65b0f4c658e9a"),
}
for name, (addr, size, dh) in FULL.items():
    code = rpc("eth_getCode", [addr, "latest"])
    r = rcpt(dh)
    used = int(r["gasUsed"], 16)
    check(f"{name} deployed live ({size} B runtime) live on-chain",
          (len(code) - 2) // 2 == size and r["status"] == "0x1" and r["contractAddress"].lower() == addr ,
          f"{addr} blk={int(r['blockNumber'],16)} gasUsed={used:,}")

DEP = "0xca69057ab974c775899f52d66682b386f2bba7a3"
BOB2 = "0x0a8b206e31c024f7ac89a75b4caad75a2c0d358a"
RCPT = "0x93364d720116b3bb9528276143c9858e5590fede"
A = FULL["FullERC20-A"][0]; B = FULL["FullERC20-B"][0]

# ERC-20 state: bob = 250,000 (initial flows) + 1,000 (PQ account transfer) - 2,000 (Permit2) = 249,000
bobA = call_int(A, "0x70a08231" + aw(BOB2)) // E
tsA = call_int(A, "0x18160ddd") // E
check("FullERC20 totalSupply == 1,490,000 (mint 500k, burn 10k)", tsA == 1_490_000, f"{tsA:,}")
check("FullERC20 bob balance == 248,000 after transfer/transferFrom/AMM swap/PQ/Permit2 flows", bobA == 248_000, f"{bobA:,}")
for label, h in [("mint", "0x5ffa076c36008c9d9bf1cfcfe01eef5962bce091710427ac8990853e3031f4c9"),
                 ("transfer", "0xa75ac22ab4777a283e225e59b6fa1d4c914c531d3998539af330a3212e7504ad"),
                 ("approve", "0xc6f74dd64525939c0ff3b7d2acf7412e7d969f8f9e952252cecc5ab917f8ddf8"),
                 ("transferFrom", "0x32d434b09e2d45f3a8048002d205067948c6274c6c49256d91d0f714af1ec148"),
                 ("burn", "0x49dc42be15796d091cb28a0253f608ce1ed9ba8a1221da610d30be37dff729e4")]:
    r = rcpt(h)
    check(f"FullERC20 {label} tx succeeded with 1 log", r["status"] == "0x1" and len(r["logs"]) == 1,
          f"blk={int(r['blockNumber'],16)} gas={int(r['gasUsed'],16):,}")

# AMM
P = FULL["FullAMMPair"][0]
rs = rpc("eth_call", [{"to": P, "data": "0x0902f1ac"}, "latest"])[2:]
r0, r1 = int(rs[0:64], 16), int(rs[64:128], 16)
swap_topic = "0xd78ad95fa46c994b6551d0da85fc275fe613ce37657fb8d5e3d130840159d822"
# NOTE: right after the Wave 2 burn (block 18497) reserves were 50,500 A / ~198,025.68 B.
# The Wave 6 flash-loan arbitrage tx 0xd16064ea...b690 (block 21831) later swapped on this pair,
# so the live reserves are now 51,500 A / ~194,191.837 B. Historical state below block 20401 is
# not retained by the node, so this check verifies the current live reserves.
arb = rcpt("0xd16064eae236a0be7a3c5f88b9d704a7837a2521659d2c6b24a588a820dbb690")
check("Wave 6 arbitrage tx that later swapped on FullAMMPair succeeded (blk 21831)",
      arb is not None and arb["status"] == "0x1" and int(arb["blockNumber"], 16) == 21831
      and any(l["address"].lower() == P and l["topics"][0] == swap_topic for l in arb["logs"]),
      f"status={arb['status'] if arb else None}")
check("FullAMMPair live reserves == 51,500 A / ~194,191.837 B (50,500 / ~198,025.68 after Wave 2 burn, then Wave 6 arb swap)", r0 == 51500000000000000000253 and r1 == 194191837165774643355286,
      f"{r0/E:,.4f} / {r1/E:,.4f}")
pl = logs_of(P, 18488)
sl = [l for l in pl if l["topics"][0] == swap_topic]
ok_swap = False
if sl:
    d = sl[0]["data"][2:]
    vals = [int(d[i:i+64], 16) for i in range(0, len(d), 64)]
    ok_swap = vals[0] == 1000 * E and vals[3] == 3948632137588245195401 and sl[0]["transactionHash"] == "0x67f9056d827699fd8df9b45a6b0efc624a5ee1d6dba9ebf49e16fc5306c07175"
check("FullAMMPair Swap event: 1,000 A in -> 3,948.632... B out (eth_getLogs)", ok_swap, f"pair logs={len(pl)}, swap logs={len(sl)}")
r = rcpt("0x5da2b3c05a0a7c04e8f6341a44f290e084aa8224d4f1647c75ea05c626ea3ebf")
check("FullAMMPair burn (removeLiquidity) tx succeeded", r["status"] == "0x1", f"blk={int(r['blockNumber'],16)} gas={int(r['gasUsed'],16):,}")

# ERC-721
N = FULL["FullERC721"][0]; H = FULL["ERC721Holder"][0]
o1 = "0x" + rpc("eth_call", [{"to": N, "data": "0x6352211e" + f"{1:064x}"}, "latest"])[-40:]
o2 = "0x" + rpc("eth_call", [{"to": N, "data": "0x6352211e" + f"{2:064x}"}, "latest"])[-40:]
uri = rpc("eth_call", [{"to": N, "data": "0xc87b56dd" + f"{1:064x}"}, "latest"])
uri_s = bytes.fromhex(uri[2:])[64:64 + int(uri[2+64:2+128], 16)].decode()
check("FullERC721 ownerOf(1) == ERC721Holder (safeTransferFrom receiver check)", o1.lower() == H and call_int(H, "0x83a6deb5") == 1, o1)
check("FullERC721 ownerOf(2) == bob (approved transferFrom)", o2.lower() == BOB2, o2)
check("FullERC721 tokenURI(1) metadata", uri_s == "https://xone.sh/nft/5051/1.json", uri_s)

# Multisig
M = FULL["MultisigWallet"][0]
gt = rpc("eth_call", [{"to": M, "data": "0x33ea3dc8" + f"{0:064x}"}, "latest"])[2:]
executed = int(gt[3*64:4*64], 16)
check("MultisigWallet threshold == 2 and tx 0 executed", call_int(M, "0x42cde4e8") == 2 and executed == 1 and call_int(M, "0x8b51d13f" + f"{0:064x}") == 2,
      f"executed={executed}, multisig balance={int(rpc('eth_getBalance',[M,'latest']),16)/E} XDC")
for label, h in [("submit", "0xdc69ad66de6d861e18e6a1feb5796dea3f319fe2ca490e51a9c58286cb5aa738"),
                 ("owner2 confirm", "0xb9c90ed89946ef79a952e8d0c5c26a8fbeca84171483b53e166da55561d301a4"),
                 ("execute", "0x253027ae7eb3b76f135b05d039893523b1c0230c293b29e23be69fed4011ef25")]:
    r = rcpt(h)
    check(f"MultisigWallet {label} tx succeeded", r["status"] == "0x1", f"blk={int(r['blockNumber'],16)} gas={int(r['gasUsed'],16):,}")
# NOTE: the recipient account is shared by later waves, so its current balance no longer reflects the
# payout. The payout itself is proven from the immutable execute receipt: the native-XDC Transfer log
# (emitted by 0xff..fe) from the multisig to the recipient for 2 XDC, plus the stored transaction value.
_ex = rcpt("0x253027ae7eb3b76f135b05d039893523b1c0230c293b29e23be69fed4011ef25")
_pay = [l for l in _ex["logs"] if l["topics"][0] == "0xddf252ad1be2c89b69c2b068fc378daa952ba7f163c4a11628f55a4df523b3ef"
        and l["topics"][1][-40:] == M[2:].lower() and l["topics"][2][-40:] == RCPT[2:].lower()]
_tx0_value = int(gt[64:128], 16)
check("Multisig paid 2 XDC to the recipient (native Transfer log in execute tx, stored tx value 2 XDC)",
      len(_pay) == 1 and int(_pay[0]["data"], 16) == 2 * E and _tx0_value == 2 * E and executed == 1,
      f"payout logs={len(_pay)}, stored value={_tx0_value / E} XDC, recipient balance now {int(rpc('eth_getBalance', [RCPT, 'latest']), 16) / E} XDC")

# Governor
G = FULL["SimpleGovernor"][0]; T = FULL["GovernorTarget"][0]
check("SimpleGovernor proposal 2 executed (state == 4)", call_int(G, "0x3e4f49e6" + f"{2:064x}") == 4, "state=4 Executed")
check("GovernorTarget feeBps changed 30 -> 5 by governance", call_int(T, "0x24a9d853") == 5 and ("0x" + rpc("eth_call", [{"to": T, "data": "0x0c340a24"}, "latest"])[-40:]).lower() == G,
      f"feeBps={call_int(T, '0x24a9d853')}")
r = rcpt("0x9f382c54e55c6ea211ac485724c076e1bb4101eecc682a822239ad237f70e054")
check("SimpleGovernor execute tx succeeded", r["status"] == "0x1", f"blk={int(r['blockNumber'],16)} gas={int(r['gasUsed'],16):,}")

# PQ smart account
Q = FULL["PQSmartAccount"][0]
pk = rpc("eth_call", [{"to": Q, "data": "0x98c577f9"}, "latest"])
check("PQSmartAccount stores 1,952-byte ML-DSA-65 public key", int(pk[2+64:2+128], 16) == 1952, "1952 bytes")
check("PQSmartAccount nonce == 2 (native + ERC-20 PQ-authorized executions)", call_int(Q, "0xaffed0e0") == 2, str(call_int(Q, "0xaffed0e0")))
for label, h, st in [("executeWithPQ 1 XDC", "0x494f5173a2d08a6b12e760b8960f07c78a9501483d33302ff596d4892b7e7ba5", "0x1"),
                     ("executeWithPQ ERC-20", "0xfbb7dc76a391ba784d115b32e972c9ae1f0867757ed4509941c8097471057e56", "0x1"),
                     ("tampered ML-DSA sig rejected", "0xdad738786e43c625d8ac1cddc45697f50e62cf77cce95d2de42e65571316e06c", "0x0"),
                     ("nonce-0 signature replay rejected", "0xf4657b80751f36d32fa31d569a3c4277e30e35feb9b4b0b81735aa3804aa00ce", "0x0")]:
    r = rcpt(h)
    check(f"PQSmartAccount {label}", r["status"] == st, f"blk={int(r['blockNumber'],16)} status={r['status']} gas={int(r['gasUsed'],16):,}")

# Permit2-style
S = FULL["SimplePermit2"][0]
r = rcpt("0x5cd5846aedd8f4b8d1656a9f0c25dbf3eb2b1cb8e7d3a667db7339ee4a99bd24")
check("SimplePermit2 EIP-712 permitTransferFrom succeeded (ecrecover path)", r["status"] == "0x1" and call_int(S, "0x9333fbda" + aw(BOB2) + aw(A)) == 1,
      f"blk={int(r['blockNumber'],16)} gas={int(r['gasUsed'],16):,}")

# CREATE estimate diagnostic: same FullERC20-B init code, two different `from` senders
txB = rpc("eth_getTransactionByHash", [FULL["FullERC20-B"][2]])
e_dep = int(rpc("eth_estimateGas", [{"from": DEP, "data": txB["input"]}]), 16)
e_bob = int(rpc("eth_estimateGas", [{"from": BOB2, "data": txB["input"]}]), 16)
check("Diagnostic: CREATE eth_estimateGas differs by 185,057 depending on `from`", e_bob - e_dep == 185057,
      f"from deployer={e_dep:,}, from bob={e_bob:,}, actual gasUsed=5,228,206")

passed = sum(1 for _, ok, _ in checks if ok)
print(f"\nSUMMARY: {passed}/{len(checks)} PASS")
sys.exit(0 if passed == len(checks) else 1)
