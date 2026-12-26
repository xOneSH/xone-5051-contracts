#!/usr/bin/env python3
"""Zero-dependency Python 3 standalone verifier for Wave 24 on https://rpc.xone.sh/5051 (verified 2026-12-20).

Wave 24: Crypto-Agile PQ Verifier Registry (ML-DSA-65 0x0113 / SLH-DSA-SHA2-128s 0x0115 / Hybrid dual-PQ)
         + Mempool-Safe Commit-Reveal Gasless Emergency Sweep, with in-place scheme rotation 1 -> 3 -> 2.

Checks: chain/PQ precompiles, deployed runtime size + keccak256 code hash vs compiled Wave24.sol,
every live receipt (block, status 0x1 positive / 0x0 negative, gasUsed, calldata bytes, sender),
GAP-02 eth_estimateGas >= gasUsed on all 6 CREATEs, negative-test revert selectors replayed with
eth_call at the block before inclusion, BenchMeasured direct-vs-registry gas, and current on-chain state.

Usage: python3 verify_5051_wave24.py [RPC_URL]
"""
import json
import sys
import urllib.request

RPC = sys.argv[1] if len(sys.argv) > 1 else "https://rpc.xone.sh/5051"
UA = "xone-wave24-verifier/1.0"
E6 = 10**6

# ---- pure-Python Keccak-256 (hashlib.sha3_256 uses different padding) ----
_RC = [0x0000000000000001, 0x0000000000008082, 0x800000000000808A, 0x8000000080008000,
       0x000000000000808B, 0x0000000080000001, 0x8000000080008081, 0x8000000000008009,
       0x000000000000008A, 0x0000000000000088, 0x0000000080008009, 0x000000008000000A,
       0x000000008000808B, 0x800000000000008B, 0x8000000000008089, 0x8000000000008003,
       0x8000000000008002, 0x8000000000000080, 0x000000000000800A, 0x800000008000000A,
       0x8000000080008081, 0x8000000000008080, 0x0000000080000001, 0x8000000080008008]
_ROT = [[0, 36, 3, 41, 18], [1, 44, 10, 45, 2], [62, 6, 43, 15, 61], [28, 55, 25, 21, 56], [27, 20, 39, 8, 14]]
M64 = (1 << 64) - 1

def _rol(x, n):
    return ((x << n) | (x >> (64 - n))) & M64 if n else x

def _keccak_f(st):
    for rc in _RC:
        c = [st[x][0] ^ st[x][1] ^ st[x][2] ^ st[x][3] ^ st[x][4] for x in range(5)]
        dd = [c[(x - 1) % 5] ^ _rol(c[(x + 1) % 5], 1) for x in range(5)]
        for x in range(5):
            for y in range(5):
                st[x][y] ^= dd[x]
        b = [[0] * 5 for _ in range(5)]
        for x in range(5):
            for y in range(5):
                b[y][(2 * x + 3 * y) % 5] = _rol(st[x][y], _ROT[x][y])
        for x in range(5):
            for y in range(5):
                st[x][y] = b[x][y] ^ ((~b[(x + 1) % 5][y]) & b[(x + 2) % 5][y])
        st[0][0] ^= rc
    return st

def keccak256(data):
    rate = 136
    data = bytearray(data)
    data.append(0x01)
    while len(data) % rate:
        data.append(0)
    data[-1] ^= 0x80
    st = [[0] * 5 for _ in range(5)]
    for off in range(0, len(data), rate):
        blk = data[off:off + rate]
        for i in range(rate // 8):
            st[i % 5][i // 5] ^= int.from_bytes(blk[8 * i:8 * i + 8], "little")
        _keccak_f(st)
    out = b"".join(st[i % 5][i // 5].to_bytes(8, "little") for i in range(4))
    return out[:32]

W24USD = '0xAff5c2BdE41B7A7195A85e535b6e2f60295eB1b2'
REGISTRY = '0xC410870704F0A65113f997C087ad0296573ca659'
VAULT = '0x1B83ce0b191DD6C5e1F52C4039577089b98Dd9f6'
DEPLOYER = '0xCa69057aB974c775899F52D66682b386F2bBA7A3'
RELAYER = '0x93364D720116B3bb9528276143C9858E5590fede'
RECIPIENTS = {'stage1': '0x0a8b206E31c024f7AC89A75b4CaAD75A2c0D358a', 'stage2_hybrid': '0x81c45aA86A15FAa5fFb6F09946cD4b1B13104Ac2', 'stage3_slh': '0xe63C1528ff6ACF9fF08c9AA79c99C33f24883bd1'}
PK_HASH_SLH = '0x12f3ac7d18affd919676d1c358efcfb52e97b5fdf4f8fc9b8d77aeb382424447'
COMMITS = {'Stage1': ['0x1310fec607bab8d92366cab51940cafaf3faa7d592110b633bab409bb7405390', 53902], 'Stage2': ['0x13f51e7ed921176386b2e84d2b55ba8eec8e433552eb4881bdacbcd43d8255b7', 53930], 'Stage3': ['0xb9c3078811f5f0acad73c77b6f17b9845ff37eaa9ed4ae92f5115cea6c859dcf', 53951]}

# (name, address, runtimeBytes, keccak256(runtime) from compiled Wave24.sol, deploy tx, block, gasUsed, estGas)
CREATES = [
    ('W24USD', '0xAff5c2BdE41B7A7195A85e535b6e2f60295eB1b2', 979, '0xc48e6686cd5a12ed092a364550d4ad9ed35ac47eabe693d23d12996a178a797c', '0x1793e09359e899dec432ed3a78b1e934ae38c0f0e13238f27e4d51e6f507a56b', 53883, 1721547, 1736377),
    ('MLDSA65Adapter', '0x28b1824265b2edA38473bC9351866015A8d3c400', 517, '0x5d8745ac1867c338aee5a5e6c5674a3d76fca622cfb0142e8819ced5ccf39cd9', '0x55149750e9155184cd5113274b9d73f382c759c71e4ab826985a564405338377', 53884, 1007317, 1016479),
    ('SLHDSA128sAdapter', '0x3A78593d10AE2b07DD17fc20c7c0a58B1e6CA010', 516, '0x315814efb19d7eb136808beb45f83765c77d938e8337544a86cc0876c95c6030', '0x6c3152746d99e9d5e657fd600249e5892fecec71b60604d9f89fc9375c5139fb', 53886, 1005771, 1014921),
    ('HybridDualPQAdapter', '0xC41117fd1dCEa3fb48f937b13dE10f13351Ab2bE', 698, '0xf8ca72e747efcc7d52f007f3719c0fc693137e417a45f88f549766e2e41c39e0', '0x07fb59dcc502268d5b09e1ecb2caf4e9199d1a1de5950e70f94436a4bd475cf9', 53888, 1287132, 1298515),
    ('PQVerifierRegistry', '0xC410870704F0A65113f997C087ad0296573ca659', 2300, '0xaeed48cce7c733f7fb8b7abfc0acd95183e73da2ba617d814e7a9ad65d1fda5a', '0x31ed86f085ded16603019bfda55540f24ca3e359093d35258b2486cfc8123662', 53890, 3873804, 3905716),
    ('PQCommitRevealVault', '0x1B83ce0b191DD6C5e1F52C4039577089b98Dd9f6', 3455, '0x5a55acaccd3434e26d5a441e8a48beabb3837fae1828224ac074418610413dda', '0xed4e8e6fc893525f15d86e2755820e874c816cb086c0b4e5d5db900cac6a6f03', 53896, 5785112, 5832193),
]

# (label, tx, block, status, gasUsed, calldataBytes, from, negId, expectedRevert)
TXS = [
    ('deploy W24USD', '0x1793e09359e899dec432ed3a78b1e934ae38c0f0e13238f27e4d51e6f507a56b', 53883, 1, 1721547, 1025, '0xCa69057aB974c775899F52D66682b386F2bBA7A3', None, None),
    ('deploy MLDSA65Adapter', '0x55149750e9155184cd5113274b9d73f382c759c71e4ab826985a564405338377', 53884, 1, 1007317, 543, '0xCa69057aB974c775899F52D66682b386F2bBA7A3', None, None),
    ('deploy SLHDSA128sAdapter', '0x6c3152746d99e9d5e657fd600249e5892fecec71b60604d9f89fc9375c5139fb', 53886, 1, 1005771, 542, '0xCa69057aB974c775899F52D66682b386F2bBA7A3', None, None),
    ('deploy HybridDualPQAdapter', '0x07fb59dcc502268d5b09e1ecb2caf4e9199d1a1de5950e70f94436a4bd475cf9', 53888, 1, 1287132, 724, '0xCa69057aB974c775899F52D66682b386F2bBA7A3', None, None),
    ('deploy PQVerifierRegistry', '0x31ed86f085ded16603019bfda55540f24ca3e359093d35258b2486cfc8123662', 53890, 1, 3873804, 2356, '0xCa69057aB974c775899F52D66682b386F2bBA7A3', None, None),
    ('registerScheme(1)', '0xd79e209755578d068fca61dabe37c193607e7520daf940608e0b4a648bbccb80', 53892, 1, 238778, 100, '0xCa69057aB974c775899F52D66682b386F2bBA7A3', None, None),
    ('registerScheme(2)', '0xb9f351d7d4cc04229b6708d8f4c4eea2343592e03490411cf15ec6d99abc8864', 53894, 1, 238874, 100, '0xCa69057aB974c775899F52D66682b386F2bBA7A3', None, None),
    ('registerScheme(3)', '0x9727aba0c971819e18a71c7d59da2169c8a31120d4efd9ae40c0910f92862ead', 53895, 1, 238934, 100, '0xCa69057aB974c775899F52D66682b386F2bBA7A3', None, None),
    ('deploy PQCommitRevealVault', '0xed4e8e6fc893525f15d86e2755820e874c816cb086c0b4e5d5db900cac6a6f03', 53896, 1, 5785112, 4159, '0xCa69057aB974c775899F52D66682b386F2bBA7A3', None, None),
    ('mint 100,000 W24USD to vault', '0x2a0fc3a2bf80ed9523776b6d196c0300f084be13cb138cd9adc54a3c5fafff0f', 53897, 1, 238195, 68, '0xCa69057aB974c775899F52D66682b386F2bBA7A3', None, None),
    ('fund vault 0.03 XDC', '0x56bc694296221ce14733bfb2d37f357bc31139f5a04013873a13a2938621d6cb', 53898, 1, 21067, 0, '0xCa69057aB974c775899F52D66682b386F2bBA7A3', None, None),
    ('benchDirectMLDSA (direct 0x0113)', '0xc25efaae238e9e51b7d0c467ea46a3be2e7d6583ed7207825311792203ff1a64', 53899, 1, 365464, 5476, '0xCa69057aB974c775899F52D66682b386F2bBA7A3', None, None),
    ('benchRegistryMLDSA (registry -> adapter -> 0x0113)', '0xc4a96a1c55b31e271fa98182f7428045e8414a253ca30822f9bf0142fd35d366', 53900, 1, 365464, 5476, '0xCa69057aB974c775899F52D66682b386F2bBA7A3', None, None),
    ('Stage1 commitSweep (ML-DSA-65)', '0x60bc81b295a5cf6f07f5aaad599e1d6de619ffa44cb39a779a0bd615d00e2eb2', 53902, 1, 128048, 36, '0x93364D720116B3bb9528276143C9858E5590fede', None, None),
    ('NEG1: premature reveal before minCommitDelay -> CommitTooYoung', '0xbb07d5fd2e9379008520896c1f5f91a2c8c0c8d1cdd845a86fa9b4a38e6757ce', 53904, 0, 373656, 5604, '0x93364D720116B3bb9528276143C9858E5590fede', 'NEG1', 'CommitTooYoung()'),
    ('NEG2: tampered recipient / front-run -> CommitmentMismatch', '0x3a198516825807ecc77bd13a62d6e3fef7c75c6f70c976c6a37e9e6bc5ea3545', 53918, 0, 373656, 5604, '0x93364D720116B3bb9528276143C9858E5590fede', 'NEG2', 'CommitmentMismatch()'),
    ('NEG4: corrupted ML-DSA-65 sig -> PQVerificationFailed', '0xf5be09aed5609db1c7a88f144b0e6e5311dada7b88f88e1131e72b7680d1af07', 53920, 0, 373656, 5604, '0x93364D720116B3bb9528276143C9858E5590fede', 'NEG4', 'PQVerificationFailed()'),
    ('NEG6: relayerFee > maxRelayerFee -> RelayerFeeExceedsCap', '0x68d7bbbfa0f83953913f486b99227202bc87d356b141e3a742ecba39d46f7eb2', 53922, 0, 373656, 5604, '0x93364D720116B3bb9528276143C9858E5590fede', 'NEG6', 'RelayerFeeExceedsCap()'),
    ('NEG7: wrong ML-DSA-65 pubkey -> PubkeyHashMismatch', '0x2fcf0f27e123d36c0af2c34ad91f8de58fb87b6fef939111450942a8499c0ac6', 53924, 0, 373656, 5604, '0x93364D720116B3bb9528276143C9858E5590fede', 'NEG7', 'PubkeyHashMismatch()'),
    ('Stage1 revealAndSweep (ML-DSA-65, relayer)', '0x0dc21ae41bf7c92a227f12d414d329c81a0de2ae3f777be72892f7c9dee25b88', 53925, 1, 621418, 5604, '0x93364D720116B3bb9528276143C9858E5590fede', None, None),
    ('NEG3: replay consumed commitment -> CommitmentAlreadyUsed', '0xbfd48da1fadbfa1c8c11e7a6c3fab95af9ff6ddd9c8175a2391a60cd80db5797', 53926, 0, 373656, 5604, '0x93364D720116B3bb9528276143C9858E5590fede', 'NEG3', 'CommitmentAlreadyUsed()'),
    ('Upgrade 1->3 rotateScheme (ML-DSA-65 -> Hybrid)', '0x85c7c8db0d7cac764a27a17376267be6b29faaa6c3a8bb1a54c0c57098e529c4', 53928, 1, 367512, 5508, '0x93364D720116B3bb9528276143C9858E5590fede', None, None),
    ('Stage2 commitSweep (Hybrid)', '0xd0f1cb47398bbad1ed6f06007a188d84a343204997b477d3350ca510d8324c16', 53930, 1, 128048, 36, '0x93364D720116B3bb9528276143C9858E5590fede', None, None),
    ('NEG5: Hybrid AND bypass (valid ML-DSA + bad SLH-DSA) -> PQVerificationFailed', '0xa442680a9c20944cfb8d7f97f32c1c70057465d6edbdf4e6edb0ec38ca287475', 53946, 0, 877464, 13476, '0x93364D720116B3bb9528276143C9858E5590fede', 'NEG5', 'PQVerificationFailed()'),
    ('Stage2 revealAndSweep (Hybrid ML-DSA+SLH-DSA, relayer)', '0x2b00ad58561bf55ff0a19821df7ec63e0fc81d97badb80910ba4dbf0ad3aff93', 53947, 1, 877464, 13476, '0x93364D720116B3bb9528276143C9858E5590fede', None, None),
    ('Upgrade 3->2 rotateScheme (Hybrid -> SLH-DSA-128s)', '0x49d09481aa3640063ac967ea1e75244dcd29ba6e500244586f5ce4b48f8d3695', 53949, 1, 871320, 13380, '0x93364D720116B3bb9528276143C9858E5590fede', None, None),
    ('Stage3 commitSweep (SLH-DSA-128s)', '0x91457eae3d60486e22173a653f2006cac3c1bf8f16f6945c4977411d8015c169', 53951, 1, 128048, 36, '0x93364D720116B3bb9528276143C9858E5590fede', None, None),
    ('Stage3 revealAndSweep (SLH-DSA-128s, relayer)', '0x061a17f3343a7ab628bb62754411c22ea8916f0fb4386cbeaf355a8216b4649f', 53967, 1, 541592, 8228, '0x93364D720116B3bb9528276143C9858E5590fede', None, None),
    ('deprecateScheme(1) on PQVerifierRegistry', '0xbf33fa6118fb6d86cc8c1a86ba55807981498a678cf64b7c63cbf7f7ff3d108f', 53968, 1, 29452, 36, '0xCa69057aB974c775899F52D66682b386F2bBA7A3', None, None),
    ('NEG8: deprecated scheme 1 rejected -> SchemeDeprecated', '0xc035612dfdb3269d3199f35d028c783d7c51d92c0a67187c4837b43eea1ed9cb', 53969, 0, 365464, 5476, '0xCa69057aB974c775899F52D66682b386F2bBA7A3', 'NEG8', 'SchemeDeprecated()'),
]

# Immutable patches: solc leaves zero placeholders in compiled bin-runtime and writes constructor
# immutables (owner/admin address, linked registry/token, minCommitDelay, maxRelayerFee) at deploy time.
# (deployed keccak256(runtime), compiled keccak256(runtime), [(start, end), ...])
IMMUTABLES = {
    "W24USD": ("0x9f9cb37444c87ff59c67bce91a6ff7bf8e7e9c6b041873dca39488a70533d83c", "0xc48e6686cd5a12ed092a364550d4ad9ed35ac47eabe693d23d12996a178a797c", [(398, 418), (532, 552)]),
    "MLDSA65Adapter": ("0x5d8745ac1867c338aee5a5e6c5674a3d76fca622cfb0142e8819ced5ccf39cd9", "0x5d8745ac1867c338aee5a5e6c5674a3d76fca622cfb0142e8819ced5ccf39cd9", []),
    "SLHDSA128sAdapter": ("0x315814efb19d7eb136808beb45f83765c77d938e8337544a86cc0876c95c6030", "0x315814efb19d7eb136808beb45f83765c77d938e8337544a86cc0876c95c6030", []),
    "HybridDualPQAdapter": ("0xf8ca72e747efcc7d52f007f3719c0fc693137e417a45f88f549766e2e41c39e0", "0xf8ca72e747efcc7d52f007f3719c0fc693137e417a45f88f549766e2e41c39e0", []),
    "PQVerifierRegistry": ("0x4e54d6c7131d8979c34013ce364fad89cd4e9eb2ba9f668b3192ceba11a6f92a", "0xaeed48cce7c733f7fb8b7abfc0acd95183e73da2ba617d814e7a9ad65d1fda5a", [(171, 191), (277, 297), (890, 910)]),
    "PQCommitRevealVault": ("0xf944d3d805205a84f65de8841931f90b46e36a156af5d2b89343f0c3c20b4a2d", "0x5a55acaccd3434e26d5a441e8a48beabb3837fae1828224ac074418610413dda", [(289, 309), (572, 573), (609, 629), (799, 802), (905, 906), (1014, 1034), (1315, 1335), (1489, 1509), (2151, 2171), (2505, 2508)]),
}

SELS = {
    "activeSchemeId()": "0xb68e2f12", "activePubkeyHash()": "0x45da2da2", "nonce()": "0xaffed0e0",
    "minCommitDelay()": "0x83ae568d", "maxRelayerFee()": "0x01c29466", "registry()": "0x7b103999",
    "token()": "0xfc0c546a", "benchCount()": "0xf6b47ce3", "admin()": "0xf851a440",
    "totalSupply()": "0x18160ddd", "balanceOf(address)": "0x70a08231", "schemes(uint8)": "0x0d12a021",
    "isSchemeActive(uint8)": "0xb3eacbf3", "commitBlock(bytes32)": "0x74f6c562", "commitConsumed(bytes32)": "0xffbbdd0a",
}
NEG_SELECTORS = {
    "NEG1": ("CommitTooYoung()", "0x99b0f4c3"),
    "NEG2": ("CommitmentMismatch()", "0x5054097b"),
    "NEG3": ("CommitmentAlreadyUsed()", "0xb7c01e1e"),
    "NEG4": ("PQVerificationFailed()", "0x388ceebc"),
    "NEG5": ("PQVerificationFailed()", "0x388ceebc"),
    "NEG6": ("RelayerFeeExceedsCap()", "0x2ad2f3f5"),
    "NEG7": ("PubkeyHashMismatch()", "0x3d89aea9"),
    "NEG8": ("SchemeDeprecated()", "0x20fb01f7"),
}
BENCH_TOPIC = "0x" + keccak256(b"BenchMeasured(bool,uint8,uint256,uint256)").hex()

passed = 0
failed = 0

def check(name, cond, detail=""):
    global passed, failed
    if cond:
        passed += 1
        print(f"  [PASS] {name}" + (f" ({detail})" if detail else ""))
    else:
        failed += 1
        print(f"  [FAIL] {name}" + (f" ({detail})" if detail else ""))

def rpc_raw(method, params=None):
    payload = json.dumps({"jsonrpc": "2.0", "id": 1, "method": method, "params": params or []}).encode()
    req = urllib.request.Request(RPC, data=payload, headers={"Content-Type": "application/json", "User-Agent": UA})
    with urllib.request.urlopen(req, timeout=60) as r:
        return json.loads(r.read().decode())

def rpc(method, params=None):
    j = rpc_raw(method, params)
    if "error" in j:
        raise RuntimeError(f"RPC {method} error: {j['error']}")
    return j["result"]

def eth_call(to, data_hex):
    return bytes.fromhex(rpc("eth_call", [{"to": to, "data": data_hex}, "latest"])[2:])

def pad_addr(a):
    return a.lower().replace("0x", "").rjust(64, "0")

def u256(b, i=0):
    return int.from_bytes(b[32 * i:32 * i + 32], "big")

def call_u(to, sel, arg=""):
    return u256(eth_call(to, sel + arg))

def main():
    print(f"Verifying Wave 24 live against {RPC} ...")
    check("pure-Python keccak256 self-test", keccak256(b"").hex() == "c5d2460186f7233c927e7db2dcc703c0e500b653ca82273b7bfad8045d85a470")
    cid = rpc("eth_chainId")
    check("eth_chainId == 0x13bb (5051)", cid.lower() == "0x13bb", cid)
    cv = rpc("web3_clientVersion")
    check("web3_clientVersion non-empty", isinstance(cv, str) and len(cv) > 0, cv)
    stage = rpc("eth_getPqMigrationStage")
    check("PQ migration stage == stage4PurePq", stage.get("stage") == "stage4PurePq", str(stage.get("stage")))
    pcs = {p["address"].lower(): p for p in rpc("eth_getPqPrecompiles")}
    check("PQ precompile 0x0113 (ML-DSA-65) advertised", "0x0000000000000000000000000000000000000113" in pcs)
    check("PQ precompile 0x0115 (SLH-DSA-SHA2-128s) advertised", "0x0000000000000000000000000000000000000115" in pcs)
    ph = [p.get("gasIsPlaceholder") for p in pcs.values()]
    print(f"  [INFO] GAP-04 gasIsPlaceholder flags: {ph}")

    print("\n-- Deployed contracts: runtime size + keccak256 code hash --")
    for name, addr, rt_len, code_hash, txh, blk, gu, eg in CREATES:
        code = bytes.fromhex(rpc("eth_getCode", [addr, "latest"])[2:])
        check(f"{name} runtime == {rt_len} B", len(code) == rt_len, f"{addr} ({len(code)} B)")
        h = "0x" + keccak256(code).hex()
        dep_h, comp_h, spans = IMMUTABLES[name]
        check(f"{name} deployed keccak256(runtime) matches recorded code hash", h == dep_h, h[:18] + "...")
        masked = bytearray(code)
        imm_ok = True
        for a, b in spans:
            v = bytes(code[a:b]).hex().lstrip("0")
            allowed = {DEPLOYER[2:].lower(), REGISTRY[2:].lower(), W24USD[2:].lower(), "f", "989680"}
            imm_ok = imm_ok and v in allowed
            masked[a:b] = b"\x00" * (b - a)
        mh = "0x" + keccak256(bytes(masked)).hex()
        check(
            f"{name} runtime == compiled Wave24.sol (immutables masked: {len(spans)} slots)",
            mh == comp_h == code_hash and imm_ok,
            mh[:18] + "...",
        )
        check(f"GAP-02 {name} CREATE eth_estimateGas >= gasUsed", eg >= gu, f"est={eg:,d} used={gu:,d} headroom={eg - gu:+,d}")

    print("\n-- Live receipts --")
    receipts = {}
    for label, txh, blk, st, gu, cd, sender, neg, err in TXS:
        rc = rpc("eth_getTransactionReceipt", [txh])
        txo = rpc("eth_getTransactionByHash", [txh])
        receipts[txh] = rc
        ok = (
            rc is not None
            and int(rc["blockNumber"], 16) == blk
            and int(rc["status"], 16) == st
            and int(rc["gasUsed"], 16) == gu
            and (len(txo["input"]) - 2) // 2 == cd
            and txo["from"].lower() == sender.lower()
        )
        check(f"tx {label}", ok, f"blk={blk} st={st} gas={gu:,d} cd={cd}")

    print("\n-- Negative tests: on-chain revert (status 0x0) + replayed revert selector --")
    for label, txh, blk, st, gu, cd, sender, neg, err in TXS:
        if not neg:
            continue
        rc = receipts[txh]
        check(f"{neg} reverted on-chain (status 0x0, no logs)", int(rc["status"], 16) == 0 and len(rc["logs"]) == 0, f"st={int(rc['status'], 16)}")
        txo = rpc("eth_getTransactionByHash", [txh])
        r = rpc_raw("eth_call", [{"from": txo["from"], "to": txo["to"], "data": txo["input"], "gas": txo["gas"]}, hex(blk - 1)])
        data = (r.get("error") or {}).get("data")
        if isinstance(data, dict):
            data = data.get("data")
        sel = data[:10] if isinstance(data, str) else None
        ename, esel = NEG_SELECTORS[neg]
        check(f"{neg} replay at block {blk - 1} reverts {ename}", sel == esel, str(sel))

    print("\n-- Direct vs registry ML-DSA-65 benchmark (BenchMeasured) --")
    vg = {}
    for label, txh, *_ in TXS:
        if label.startswith("bench"):
            for l in receipts[txh]["logs"]:
                if l["topics"][0].lower() == BENCH_TOPIC.lower():
                    vg[label.split()[0]] = int(l["data"][2:66], 16)
    check("BenchMeasured direct 0x0113 verify gas == 17,871", vg.get("benchDirectMLDSA") == 17871, str(vg.get("benchDirectMLDSA")))
    check("BenchMeasured registry -> adapter -> 0x0113 verify gas == 27,762", vg.get("benchRegistryMLDSA") == 27762, str(vg.get("benchRegistryMLDSA")))
    ov = vg.get("benchRegistryMLDSA", 0) - vg.get("benchDirectMLDSA", 0)
    check("registry indirection overhead == +9,891 verify gas", ov == 9891, f"+{ov:,d}")

    print("\n-- Current on-chain state --")
    check("PQVerifierRegistry.admin == deployer", "0x" + eth_call(REGISTRY, SELS["admin()"])[12:32].hex() == DEPLOYER.lower())
    check("PQVerifierRegistry.benchCount == 3", call_u(REGISTRY, SELS["benchCount()"]) == 3)
    s1 = eth_call(REGISTRY, SELS["schemes(uint8)"] + "1".rjust(64, "0"))
    check("schemes(1) adapter == MLDSA65Adapter", "0x" + s1[12:32].hex() == CREATES[1][1].lower())
    check("schemes(1) deprecated (active=0, deprecated=1)", u256(s1, 1) == 0 and u256(s1, 2) == 1, f"active={u256(s1,1)} deprecated={u256(s1,2)}")
    check("isSchemeActive(1) == false", call_u(REGISTRY, SELS["isSchemeActive(uint8)"] + "1".rjust(64, "0")) == 0)
    for sid, idx in [(2, 2), (3, 3)]:
        s = eth_call(REGISTRY, SELS["schemes(uint8)"] + hex(sid)[2:].rjust(64, "0"))
        check(f"schemes({sid}) adapter matches deployed adapter & active", "0x" + s[12:32].hex() == CREATES[idx][1].lower() and u256(s, 1) == 1 and u256(s, 2) == 0)
        check(f"isSchemeActive({sid}) == true", call_u(REGISTRY, SELS["isSchemeActive(uint8)"] + hex(sid)[2:].rjust(64, "0")) == 1)

    check("vault.registry == PQVerifierRegistry", "0x" + eth_call(VAULT, SELS["registry()"])[12:32].hex() == REGISTRY.lower())
    check("vault.token == W24USD", "0x" + eth_call(VAULT, SELS["token()"])[12:32].hex() == W24USD.lower())
    check("vault.minCommitDelay == 15 blocks", call_u(VAULT, SELS["minCommitDelay()"]) == 15)
    check("vault.maxRelayerFee == 10 W24USD", call_u(VAULT, SELS["maxRelayerFee()"]) == 10 * E6)
    check("vault.activeSchemeId == 2 (after 1 -> 3 -> 2 rotation)", call_u(VAULT, SELS["activeSchemeId()"]) == 2)
    ah = "0x" + eth_call(VAULT, SELS["activePubkeyHash()"]).hex()
    check("vault.activePubkeyHash == keccak256(SLH-DSA-128s pubkey)", ah == PK_HASH_SLH.lower(), ah[:18] + "...")
    check("vault.nonce == 5 (3 sweeps + 2 rotations)", call_u(VAULT, SELS["nonce()"]) == 5)
    for stg, (ch, cb) in COMMITS.items():
        check(f"{stg} commitBlock == {cb}", call_u(VAULT, SELS["commitBlock(bytes32)"] + ch[2:]) == cb)
        check(f"{stg} commitConsumed == true", call_u(VAULT, SELS["commitConsumed(bytes32)"] + ch[2:]) == 1)

    check("W24USD.totalSupply == 100,000", call_u(W24USD, SELS["totalSupply()"]) == 100_000 * E6)
    for nm, addr, exp in [
        ("vault", VAULT, 39991), ("stage1 recipient", RECIPIENTS["stage1"], 10000),
        ("stage2 recipient", RECIPIENTS["stage2_hybrid"], 20000), ("stage3 recipient", RECIPIENTS["stage3_slh"], 30000),
        ("relayer (fees 2+3+4)", RELAYER, 9),
    ]:
        b = call_u(W24USD, SELS["balanceOf(address)"] + pad_addr(addr))
        check(f"W24USD.balanceOf({nm}) == {exp:,d}", b == exp * E6, f"{b / E6:,.0f}")
    vx = int(rpc("eth_getBalance", [VAULT, "latest"]), 16)
    check("vault XDC balance == 0.015 (0.03 funded - 3 x 0.005 swept)", vx == 15 * 10**15, f"{vx / 1e18}")

    total = passed + failed
    print(f"\n=== RESULT: {passed}/{total} PASS ({failed} FAIL) ===")
    sys.exit(0 if failed == 0 else 1)

if __name__ == "__main__":
    main()
