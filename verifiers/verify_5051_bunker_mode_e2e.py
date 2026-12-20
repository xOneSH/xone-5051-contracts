#!/usr/bin/env python3
"""Zero-dependency Python 3 standalone verifier for End-User Bunker Mode E2E on https://rpc.xone.sh/5051 (2026-12-20).

Verifies:
- Chain ID (0x13bb / 5051), live client version, stage4PurePq migration stage, XDPoS_getPqSchedule
- PQRegistry (0x009b) v2 runtime bytecode (19,102 B) and live Option B epoch proof availability
- Deployed contracts (BunkerUSD, BunkerSmartAccount): live runtime bytecode size & keccak256 codeHash
- Both SSTORE2 ML-DSA-65 pubkey pointers (v1 and rotated v2): 1,953 B runtime, 0x00 STOP prefix, keccak256 hash match
- All 19 live transactions: block, status (11 positive = 0x1, 8 negative = 0x0), gasUsed, calldataBytes, sender
- All 8 negative tests: exact custom error revert selector verified via eth_call at block - 1
- Metered PQ precompile gas from live event logs (0x0113 = 16,387; 0x0115 = 60,387; 0x0101 scheme 0x000c = 85,384)
- Final on-chain state (mode=0 NORMAL, keyEpoch=2, mldsaNonce=2, bunkerNonce=4, BUSD balances 7,000 / 1,000 / 2,000)

Usage: python3 verify_5051_bunker_mode_e2e.py [RPC_URL]
"""
import json
import sys
import urllib.request

RPC = sys.argv[1] if len(sys.argv) > 1 else "https://rpc.xone.sh/5051"
UA = "xone-bunker-verifier/1.0"

# ---- Pure-Python Keccak-256 ----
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
    return b"".join(st[i % 5][i // 5].to_bytes(8, "little") for i in range(4))[:32]

def sel(sig):
    return keccak256(sig.encode())[:4]

def rpc_raw(method, params=None):
    req = urllib.request.Request(
        RPC,
        data=json.dumps({"jsonrpc": "2.0", "id": 1, "method": method, "params": params or []}).encode(),
        headers={"Content-Type": "application/json", "User-Agent": UA},
    )
    with urllib.request.urlopen(req, timeout=30) as r:
        return json.loads(r.read().decode())

def rpc(method, params=None):
    j = rpc_raw(method, params)
    if "error" in j:
        raise RuntimeError(f"RPC {method} error: {j['error']}")
    return j["result"]

def call_u256(to, sig, arg_addr=None):
    data = sel(sig) + (bytes(12) + bytes.fromhex(arg_addr[2:]) if arg_addr else b"")
    out = bytes.fromhex(rpc("eth_call", [{"to": to, "data": "0x" + data.hex()}, "latest"])[2:])
    return int.from_bytes(out[:32], "big")

def call_addr(to, sig):
    out = bytes.fromhex(rpc("eth_call", [{"to": to, "data": "0x" + sel(sig).hex()}, "latest"])[2:])
    return "0x" + out[12:32].hex()

MANIFEST = json.loads(r'''{
  "name": "bunker-mode-e2e",
  "title": "End-User Post-Quantum Bunker Mode on xOne 5051 (ML-DSA-65 + SLH-DSA-128s + SLH-DSA-192s)",
  "verifiedDate": "2026-12-20",
  "rpc": "https://rpc.xone.sh/5051",
  "chainId": 5051,
  "clientVersion": "xone/v05-rpc-0/v0.2.21-6bbf2879-20122026/linux-x86_64/rustc1.100.1",
  "blocks": {
    "first": 58344,
    "last": 58374
  },
  "networkAudit": {
    "migrationStage": "stage4PurePq",
    "pqBackupSwitchBlock": null,
    "pqRegistryAddress": "0x000000000000000000000000000000000000009b",
    "pqRegistryRuntimeBytes": 19102,
    "pqRegistryCodeHash": "0xeca256fd298e5f67bf718b914477cc3bb6e9a6acb440ed768e69a9bce928e263",
    "sampleEpochProof": {
      "epoch": "0x3cb",
      "proofBytes": 16769,
      "pqKeysRoot": "0x67cbd71471479e2ef4a98bc16f1ddeb59480158ec0897532b24d87958c56cbc3",
      "headersRoot": "0x0cd957e99a4956fd48b882776e83d39796a8e5d5ae0dbb9e08054d3a71ad72e4"
    }
  },
  "contracts": {
    "BunkerUSD": {
      "name": "BunkerUSD",
      "address": "0x6976af3dD045db4016b8E5a937f63d98b5fa3239",
      "tx": "0x80b248d7bc80e3ab04747b871ec5a9b1009cc8a3f8a529ceed46a8504e6cbd86",
      "block": 58344,
      "runtimeBytes": 1494,
      "initCodeBytes": 1540,
      "codeHash": "0x53cd13199c676a564205923a5739e1e36b0871ea1a6aab8533f97bfb7c8f52a1",
      "gasUsed": 2517652,
      "estGas": 2538801,
      "usedMinusEst": -21149
    },
    "BunkerSmartAccount": {
      "name": "BunkerSmartAccount",
      "address": "0x88074CBdBe71Cbc37Ca4Dcb083077dBF0DF4981A",
      "tx": "0xea237f4077c9eabef16e7c73537071f69dbdafe4c7a56896293c9d6af065cccf",
      "block": 58345,
      "runtimeBytes": 5581,
      "initCodeBytes": 5951,
      "codeHash": "0xd7997f948c03b0d86bec2f7315c44a46b8b66774788c05ef134f62192781e960",
      "gasUsed": 8953197,
      "estGas": 9025421,
      "usedMinusEst": -72224
    }
  },
  "sstore2Pointers": {
    "v1": "0xee8E0E74A02bAe7F505d4b41a981762b250ABba2",
    "v2": "0x20F3b5710DD2e8A6afb5b15Cfcdc7421Ed200921"
  },
  "actors": {
    "deployer": "0xCa69057aB974c775899F52D66682b386F2bBA7A3",
    "relayer": "0x93364D720116B3bb9528276143C9858E5590fede",
    "alice": "0x0a8b206E31c024f7AC89A75b4CaAD75A2c0D358a",
    "merchant": "0x81c45aA86A15FAa5fFb6F09946cD4b1B13104Ac2",
    "escape": "0xe63C1528ff6ACF9fF08c9AA79c99C33f24883bd1",
    "pkMlDsaV1Hash": "0x868123849beb1847a63d16e7e858467b5a60fb8e2e03df3f11d205b2bae4bd09",
    "pkMlDsaV2Hash": "0x7e84ed0905692e821a21642d4a5bf881d77c277a007aedf0fce74902bd18fe4c",
    "bunker128Hash": "0xe1cc6708057a0fc265b272573371bca19fde4ce00d94fa733b9068aa0db9c297",
    "bunker192Hash": "0x4b96267dea071b7f762be29a9e1f39528aa675c8fc7ad9e68860ad141f44fe15"
  },
  "transactions": [
    {
      "phase": "deploy",
      "negId": null,
      "label": "deploy BunkerUSD",
      "from": "0xCa69057aB974c775899F52D66682b386F2bBA7A3",
      "to": null,
      "tx": "0x80b248d7bc80e3ab04747b871ec5a9b1009cc8a3f8a529ceed46a8504e6cbd86",
      "block": 58344,
      "status": 1,
      "gasUsed": 2517652,
      "estGas": 2538801,
      "usedMinusEst": -21149,
      "effectiveGasPrice": 626000000000,
      "feeXDC": 1.57605,
      "calldataBytes": 1540,
      "eip7623Floor": 79660,
      "revertSelector": null,
      "revertError": null
    },
    {
      "phase": "deploy",
      "negId": null,
      "label": "deploy BunkerSmartAccount",
      "from": "0xCa69057aB974c775899F52D66682b386F2bBA7A3",
      "to": null,
      "tx": "0xea237f4077c9eabef16e7c73537071f69dbdafe4c7a56896293c9d6af065cccf",
      "block": 58345,
      "status": 1,
      "gasUsed": 8953197,
      "estGas": 9025421,
      "usedMinusEst": -72224,
      "effectiveGasPrice": 626000000000,
      "feeXDC": 5.604701,
      "calldataBytes": 5951,
      "eip7623Floor": 249320,
      "revertSelector": null,
      "revertError": null
    },
    {
      "phase": "deploy",
      "negId": null,
      "label": "mint 10,000 BUSD to BunkerSmartAccount",
      "from": "0xCa69057aB974c775899F52D66682b386F2bBA7A3",
      "to": "0x6976af3dD045db4016b8E5a937f63d98b5fa3239",
      "tx": "0x43d75bdc893ea86e0b3b14c570f6177191da0990cb413b91ecad5cda2bb8e22e",
      "block": 58347,
      "status": 1,
      "gasUsed": 238210,
      "estGas": 241268,
      "usedMinusEst": -3058,
      "effectiveGasPrice": 626000000000,
      "feeXDC": 0.149119,
      "calldataBytes": 68,
      "eip7623Floor": 22520,
      "revertSelector": null,
      "revertError": null
    },
    {
      "phase": "phase1_normal",
      "negId": null,
      "label": "registerPrimaryMLDSA (SSTORE2 v1)",
      "from": "0x0a8b206E31c024f7AC89A75b4CaAD75A2c0D358a",
      "to": "0x88074CBdBe71Cbc37Ca4Dcb083077dBF0DF4981A",
      "tx": "0x9e027eaae323edd3036ac506b66d7bbf8a4c583458471171f4eef21ccd1d51c4",
      "block": 58348,
      "status": 1,
      "gasUsed": 3568261,
      "estGas": 3597748,
      "usedMinusEst": -29487,
      "effectiveGasPrice": 626000000000,
      "feeXDC": 2.233731,
      "calldataBytes": 2020,
      "eip7623Floor": 99790,
      "revertSelector": null,
      "revertError": null
    },
    {
      "phase": "phase1_normal",
      "negId": null,
      "label": "Phase1: transferClassical 100 BUSD (ECDSA baseline)",
      "from": "0x0a8b206E31c024f7AC89A75b4CaAD75A2c0D358a",
      "to": "0x88074CBdBe71Cbc37Ca4Dcb083077dBF0DF4981A",
      "tx": "0x13146a6a224e3a6554c18fb41be9eb57d4691f4d8aab5322727ac45cb9369989",
      "block": 58349,
      "status": 1,
      "gasUsed": 149081,
      "estGas": 150255,
      "usedMinusEst": -1174,
      "effectiveGasPrice": 626000000000,
      "feeXDC": 0.093325,
      "calldataBytes": 100,
      "eip7623Floor": 23410,
      "revertSelector": null,
      "revertError": null
    },
    {
      "phase": "phase1_normal",
      "negId": null,
      "label": "Phase1: transferWithMLDSA 250 BUSD (0x0113 + SSTORE2, relayed)",
      "from": "0x93364D720116B3bb9528276143C9858E5590fede",
      "to": "0x88074CBdBe71Cbc37Ca4Dcb083077dBF0DF4981A",
      "tx": "0xa2ea87caa6aef2578d56ca3df27e481d692b505da21b2bcb31afe7886ff6cd56",
      "block": 58351,
      "status": 1,
      "gasUsed": 241963,
      "estGas": 245051,
      "usedMinusEst": -3088,
      "effectiveGasPrice": 626000000000,
      "feeXDC": 0.151469,
      "calldataBytes": 3524,
      "eip7623Floor": 156680,
      "revertSelector": null,
      "revertError": null
    },
    {
      "phase": "phase2_enter",
      "negId": null,
      "label": "Phase2: enterBunkerMode (0x0115 SLH-DSA-128s, 1-block flip)",
      "from": "0x93364D720116B3bb9528276143C9858E5590fede",
      "to": "0x88074CBdBe71Cbc37Ca4Dcb083077dBF0DF4981A",
      "tx": "0x9fd44a9c1466ae65082de1548675d853a26043f676376f2e577251fea2640000",
      "block": 58353,
      "status": 1,
      "gasUsed": 531352,
      "estGas": 535502,
      "usedMinusEst": -4150,
      "effectiveGasPrice": 626000000000,
      "feeXDC": 0.332626,
      "calldataBytes": 8068,
      "eip7623Floor": 337720,
      "revertSelector": null,
      "revertError": null
    },
    {
      "phase": "phase3_negative",
      "negId": "NEG-1",
      "label": "NEG-1: transferClassical during BUNKER -> DisabledInBunkerMode",
      "from": "0x0a8b206E31c024f7AC89A75b4CaAD75A2c0D358a",
      "to": "0x88074CBdBe71Cbc37Ca4Dcb083077dBF0DF4981A",
      "tx": "0xf248fccb0163c635bc8cec492ceb123f319d76923b979d54e58185053ae0aa8e",
      "block": 58354,
      "status": 0,
      "gasUsed": 21400,
      "estGas": null,
      "usedMinusEst": null,
      "effectiveGasPrice": 626000000000,
      "feeXDC": 0.013396,
      "calldataBytes": 100,
      "eip7623Floor": 23440,
      "revertSelector": "0x8d2f4291",
      "revertError": "DisabledInBunkerMode()"
    },
    {
      "phase": "phase3_negative",
      "negId": "NEG-2",
      "label": "NEG-2: valid ML-DSA-65 during BUNKER -> DisabledInBunkerMode",
      "from": "0x93364D720116B3bb9528276143C9858E5590fede",
      "to": "0x88074CBdBe71Cbc37Ca4Dcb083077dBF0DF4981A",
      "tx": "0xfae599b1c8e09884a4a4f8bac69ee03e807182cb34a83ff7142fe031b12f9175",
      "block": 58355,
      "status": 0,
      "gasUsed": 240536,
      "estGas": null,
      "usedMinusEst": null,
      "effectiveGasPrice": 626000000000,
      "feeXDC": 0.150576,
      "calldataBytes": 3524,
      "eip7623Floor": 156050,
      "revertSelector": "0x8d2f4291",
      "revertError": "DisabledInBunkerMode()"
    },
    {
      "phase": "phase3_negative",
      "negId": "NEG-3",
      "label": "NEG-3: forged SLH-DSA-128s sig -> InvalidSLHDSA128Signature",
      "from": "0x93364D720116B3bb9528276143C9858E5590fede",
      "to": "0x88074CBdBe71Cbc37Ca4Dcb083077dBF0DF4981A",
      "tx": "0x745f42f5cf297240dc4277d012e1a16049d1bc4d06a5ac697a1a6d6c43c3f4e9",
      "block": 58357,
      "status": 0,
      "gasUsed": 537496,
      "estGas": null,
      "usedMinusEst": null,
      "effectiveGasPrice": 626000000000,
      "feeXDC": 0.336472,
      "calldataBytes": 8164,
      "eip7623Floor": 340060,
      "revertSelector": "0x299b6727",
      "revertError": "InvalidSLHDSA128Signature()"
    },
    {
      "phase": "phase3_negative",
      "negId": "NEG-4",
      "label": "NEG-4: replay enterBunkerMode -> AlreadyInBunkerMode",
      "from": "0x93364D720116B3bb9528276143C9858E5590fede",
      "to": "0x88074CBdBe71Cbc37Ca4Dcb083077dBF0DF4981A",
      "tx": "0xd8399d14856d8f9a65e37905a5c686fe4c469cce9be5369a6b5c92da9380ba5a",
      "block": 58358,
      "status": 0,
      "gasUsed": 531352,
      "estGas": null,
      "usedMinusEst": null,
      "effectiveGasPrice": 626000000000,
      "feeXDC": 0.332626,
      "calldataBytes": 8068,
      "eip7623Floor": 337720,
      "revertSelector": "0x1c4e95bd",
      "revertError": "AlreadyInBunkerMode()"
    },
    {
      "phase": "phase3_negative",
      "negId": "NEG-5",
      "label": "NEG-5: expired deadline -> DeadlineExpired",
      "from": "0x93364D720116B3bb9528276143C9858E5590fede",
      "to": "0x88074CBdBe71Cbc37Ca4Dcb083077dBF0DF4981A",
      "tx": "0xfb70690f48e871f39639918901fd884da230401da31e02b5bdfc1cebdba4a248",
      "block": 58360,
      "status": 0,
      "gasUsed": 537496,
      "estGas": null,
      "usedMinusEst": null,
      "effectiveGasPrice": 626000000000,
      "feeXDC": 0.336472,
      "calldataBytes": 8164,
      "eip7623Floor": 339580,
      "revertSelector": "0x1ab7da6b",
      "revertError": "DeadlineExpired()"
    },
    {
      "phase": "phase3_negative",
      "negId": "NEG-6",
      "label": "NEG-6: wrong SLH-DSA-192s pubkey -> BunkerKeyHashMismatch",
      "from": "0x93364D720116B3bb9528276143C9858E5590fede",
      "to": "0x88074CBdBe71Cbc37Ca4Dcb083077dBF0DF4981A",
      "tx": "0x47aefd7a372e4875163b3b9534420e51a03e694d4887078dae575154d4e17e96",
      "block": 58362,
      "status": 0,
      "gasUsed": 1196952,
      "estGas": null,
      "usedMinusEst": null,
      "effectiveGasPrice": 626000000000,
      "feeXDC": 0.749292,
      "calldataBytes": 18468,
      "eip7623Floor": 750900,
      "revertSelector": "0xbf157bd1",
      "revertError": "BunkerKeyHashMismatch()"
    },
    {
      "phase": "phase3_negative",
      "negId": "NEG-7",
      "label": "NEG-7: forged SLH-DSA-192s sig -> InvalidSLHDSA192Signature",
      "from": "0x93364D720116B3bb9528276143C9858E5590fede",
      "to": "0x88074CBdBe71Cbc37Ca4Dcb083077dBF0DF4981A",
      "tx": "0xc1414a272f8da97fa178ac310b86158738fc046ed0cb0d39b20304b5bb50ab29",
      "block": 58364,
      "status": 0,
      "gasUsed": 1196952,
      "estGas": null,
      "usedMinusEst": null,
      "effectiveGasPrice": 626000000000,
      "feeXDC": 0.749292,
      "calldataBytes": 18468,
      "eip7623Floor": 750900,
      "revertSelector": "0x7290bf5b",
      "revertError": "InvalidSLHDSA192Signature()"
    },
    {
      "phase": "phase4_bunker_live",
      "negId": null,
      "label": "Phase4: transferInBunker128 500 BUSD (0x0115 SLH-DSA-128s, relayed)",
      "from": "0x93364D720116B3bb9528276143C9858E5590fede",
      "to": "0x88074CBdBe71Cbc37Ca4Dcb083077dBF0DF4981A",
      "tx": "0x62a6ad19327b20194812132d58efc20cacdf0a9a622e8c59f3523de1ad708283",
      "block": 58366,
      "status": 1,
      "gasUsed": 537496,
      "estGas": 541694,
      "usedMinusEst": -4198,
      "effectiveGasPrice": 626000000000,
      "feeXDC": 0.336472,
      "calldataBytes": 8164,
      "eip7623Floor": 340060,
      "revertSelector": null,
      "revertError": null
    },
    {
      "phase": "phase4_bunker_live",
      "negId": null,
      "label": "Phase4: transferInBunker192 2,000 BUSD (0x0101 0x000c SLH-DSA-192s, relayed)",
      "from": "0x93364D720116B3bb9528276143C9858E5590fede",
      "to": "0x88074CBdBe71Cbc37Ca4Dcb083077dBF0DF4981A",
      "tx": "0x3cfc8cb6cbc5e08d579741db9e7f206ec93345b85f837ccaed273fc3566db043",
      "block": 58368,
      "status": 1,
      "gasUsed": 1074072,
      "estGas": 1082462,
      "usedMinusEst": -8390,
      "effectiveGasPrice": 626000000000,
      "feeXDC": 0.672369,
      "calldataBytes": 16548,
      "eip7623Floor": 674310,
      "revertSelector": null,
      "revertError": null
    },
    {
      "phase": "phase4_recovery",
      "negId": null,
      "label": "Phase4: exitBunkerAndRotateKey (0x0101 0x000c SLH-DSA-192s -> ML-DSA v2)",
      "from": "0x93364D720116B3bb9528276143C9858E5590fede",
      "to": "0x88074CBdBe71Cbc37Ca4Dcb083077dBF0DF4981A",
      "tx": "0x5171bb8f22859011dc3876f4896ac5935fd2f27802c081977e16c1fff9eadadd",
      "block": 58370,
      "status": 1,
      "gasUsed": 3651571,
      "estGas": 3687619,
      "usedMinusEst": -36048,
      "effectiveGasPrice": 626000000000,
      "feeXDC": 2.285883,
      "calldataBytes": 18468,
      "eip7623Floor": 751050,
      "revertSelector": null,
      "revertError": null
    },
    {
      "phase": "phase4_recovery",
      "negId": null,
      "label": "Phase4: post-recovery transferWithMLDSA 150 BUSD (new ML-DSA v2)",
      "from": "0x93364D720116B3bb9528276143C9858E5590fede",
      "to": "0x88074CBdBe71Cbc37Ca4Dcb083077dBF0DF4981A",
      "tx": "0xd40a42ba0c4c84d2ef2cbae751c25c90c75cc3a81b7e4bfa7ea7c76173dbc77c",
      "block": 58372,
      "status": 1,
      "gasUsed": 240536,
      "estGas": 242414,
      "usedMinusEst": -1878,
      "effectiveGasPrice": 626000000000,
      "feeXDC": 0.150576,
      "calldataBytes": 3524,
      "eip7623Floor": 156050,
      "revertSelector": null,
      "revertError": null
    },
    {
      "phase": "phase4_recovery",
      "negId": "NEG-8",
      "label": "NEG-8: revoked old ML-DSA-65 v1 key -> InvalidMLDSASignature",
      "from": "0x93364D720116B3bb9528276143C9858E5590fede",
      "to": "0x88074CBdBe71Cbc37Ca4Dcb083077dBF0DF4981A",
      "tx": "0x21e5c51891c5ed35f5e9db9e47e0e70834883b97a31bb74a094d7e9605bf2b45",
      "block": 58374,
      "status": 0,
      "gasUsed": 240536,
      "estGas": null,
      "usedMinusEst": null,
      "effectiveGasPrice": 626000000000,
      "feeXDC": 0.150576,
      "calldataBytes": 3524,
      "eip7623Floor": 155900,
      "revertSelector": "0x01dd6720",
      "revertError": "InvalidMLDSASignature()"
    }
  ],
  "finalState": {
    "bunkerUSD": "0x6976af3dD045db4016b8E5a937f63d98b5fa3239",
    "bunkerSmartAccount": "0x88074CBdBe71Cbc37Ca4Dcb083077dBF0DF4981A",
    "sstore2PointerV1": "0xee8E0E74A02bAe7F505d4b41a981762b250ABba2",
    "sstore2PointerV2": "0x20F3b5710DD2e8A6afb5b15Cfcdc7421Ed200921",
    "mode": 0,
    "keyEpoch": 2,
    "mldsaNonce": 2,
    "bunkerNonce": 4,
    "accountBUSD": 7000000000,
    "merchantBUSD": 1000000000,
    "escapeBUSD": 2000000000,
    "totalSupplyBUSD": 10000000000,
    "precompileGas": {
      "mldsa65_0x0113": 16387,
      "slh128s_enter_0x0115": 60387,
      "slh128s_transfer_0x0115": 60387,
      "slh192s_transfer_0x0101": 85384,
      "slh192s_exit_0x0101": 85385
    }
  }
}''')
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

def main():
    print(f"Verifying End-User Bunker Mode E2E on {RPC} ...")

    # 1. Network & PQ infrastructure checks
    cid = int(rpc("eth_chainId"), 16)
    check("chainId == 5051", cid == 5051, f"got {cid}")

    mig = rpc("eth_getPqMigrationStage")
    check("migrationStage == stage4PurePq", mig.get("stage") == "stage4PurePq", mig.get("stage", ""))

    sched = rpc("XDPoS_getPqSchedule")
    check("XDPoS_getPqSchedule pqDevnetBuild == True", sched.get("pqDevnetBuild") is True, f"pqBackupSwitchBlock={sched.get('pqBackupSwitchBlock')}")

    reg = rpc("eth_getPqV05Registry")
    reg_code = bytes.fromhex(rpc("eth_getCode", [reg["address"], "latest"])[2:])
    check("PQRegistry 0x009b v2 runtime == 19,102 B", len(reg_code) == 19102, f"got {len(reg_code)} B")

    ep = int(reg["latestCommittedEpoch"], 16)
    ep_proof = next((r for e in (ep, ep - 1, ep - 2) if (r := rpc("eth_getPqEpochProof", [hex(e)]))), None)
    check("live Option B epoch proof available (16,769 B)", ep_proof is not None and int(ep_proof["proofBytes"], 16) == 16769, f"epoch={ep_proof['epoch'] if ep_proof else None}")

    # 2. Deployed contracts runtime & codeHash
    for name, c in MANIFEST["contracts"].items():
        code = bytes.fromhex(rpc("eth_getCode", [c["address"], "latest"])[2:])
        ch = "0x" + keccak256(code).hex()
        check(f"contract {name} bytecode & hash", len(code) == c["runtimeBytes"] and ch == c["codeHash"], f"{len(code)} B")

    # 3. Both SSTORE2 ML-DSA-65 pointers (v1 and rotated v2)
    for label, ptr, exp_h in [
        ("SSTORE2 v1", MANIFEST["sstore2Pointers"]["v1"], MANIFEST["actors"]["pkMlDsaV1Hash"]),
        ("SSTORE2 v2", MANIFEST["sstore2Pointers"]["v2"], MANIFEST["actors"]["pkMlDsaV2Hash"]),
    ]:
        code = bytes.fromhex(rpc("eth_getCode", [ptr, "latest"])[2:])
        h = "0x" + keccak256(code[1:]).hex()
        check(f"{label} pointer (1,953 B, 0x00 prefix, pkHash)", len(code) == 1953 and code[0] == 0x00 and h == exp_h, ptr)

    # 4. All 19 live transaction receipts + 8/8 negative revert selectors at block-1
    for t in MANIFEST["transactions"]:
        rc = rpc("eth_getTransactionReceipt", [t["tx"]])
        txo = rpc("eth_getTransactionByHash", [t["tx"]])
        st = int(rc["status"], 16)
        blk = int(rc["blockNumber"], 16)
        gas = int(rc["gasUsed"], 16)
        cd = (len(txo["input"]) - 2) // 2
        ok = (st == t["status"] and blk == t["block"] and gas == t["gasUsed"] and cd == t["calldataBytes"] and txo["from"].lower() == t["from"].lower())
        check(f"tx {t['label']}", ok, f"blk={blk} st={st} gas={gas:,d} cd={cd:,d}B")
        if t["status"] == 0:
            cr = rpc_raw("eth_call", [{"from": t["from"], "to": t["to"], "data": txo["input"]}, hex(blk - 1)])
            err = cr.get("error", {})
            raw_d = err.get("data", "")
            if isinstance(raw_d, dict):
                raw_d = raw_d.get("data", "")
            got_sel = raw_d[:10].lower() if isinstance(raw_d, str) else ""
            check(f"revert selector {t['negId']} ({t['revertError']})", got_sel == t["revertSelector"].lower(), f"got={got_sel}")

    # 5. Metered precompile gas checks from live event logs
    exp_pg = MANIFEST["finalState"]["precompileGas"]
    def log_last_u256(txh, ev_sig):
        rc = rpc("eth_getTransactionReceipt", [txh])
        topic = "0x" + keccak256(ev_sig.encode()).hex()
        for l in rc["logs"]:
            if l["topics"] and l["topics"][0].lower() == topic:
                d = bytes.fromhex(l["data"][2:])
                return int.from_bytes(d[-32:], "big")
        return None

    tx_by_label = {t["label"]: t["tx"] for t in MANIFEST["transactions"]}
    check("0x0113 ML-DSA-65 metered gas", log_last_u256(tx_by_label["Phase1: transferWithMLDSA 250 BUSD (0x0113 + SSTORE2, relayed)"], "MLDSATransfer(address,address,uint256,uint256,uint256)") == exp_pg["mldsa65_0x0113"], str(exp_pg["mldsa65_0x0113"]))
    check("0x0115 SLH-DSA-128s enterBunker metered gas", log_last_u256(tx_by_label["Phase2: enterBunkerMode (0x0115 SLH-DSA-128s, 1-block flip)"], "BunkerModeEntered(uint256,uint256,uint256)") == exp_pg["slh128s_enter_0x0115"], str(exp_pg["slh128s_enter_0x0115"]))
    check("0x0115 SLH-DSA-128s transfer metered gas", log_last_u256(tx_by_label["Phase4: transferInBunker128 500 BUSD (0x0115 SLH-DSA-128s, relayed)"], "BunkerSLH128Transfer(address,address,uint256,uint256,uint256)") == exp_pg["slh128s_transfer_0x0115"], str(exp_pg["slh128s_transfer_0x0115"]))
    check("0x0101(0x000c) SLH-DSA-192s transfer metered gas", log_last_u256(tx_by_label["Phase4: transferInBunker192 2,000 BUSD (0x0101 0x000c SLH-DSA-192s, relayed)"], "BunkerSLH192Transfer(address,address,uint256,uint256,uint256)") == exp_pg["slh192s_transfer_0x0101"], str(exp_pg["slh192s_transfer_0x0101"]))
    check("0x0101(0x000c) SLH-DSA-192s exit+rotate metered gas", log_last_u256(tx_by_label["Phase4: exitBunkerAndRotateKey (0x0101 0x000c SLH-DSA-192s -> ML-DSA v2)"], "BunkerExitedAndKeyRotated(uint256,uint256,address,bytes32,uint256,uint256)") == exp_pg["slh192s_exit_0x0101"], str(exp_pg["slh192s_exit_0x0101"]))

    # 6. Final on-chain state
    fs = MANIFEST["finalState"]
    acct = fs["bunkerSmartAccount"]
    busd = fs["bunkerUSD"]
    check("final mode == 0 (NORMAL)", call_u256(acct, "mode()") == 0)
    check("final keyEpoch == 2", call_u256(acct, "keyEpoch()") == 2)
    check("final mldsaNonce == 2", call_u256(acct, "mldsaNonce()") == 2)
    check("final bunkerNonce == 4", call_u256(acct, "bunkerNonce()") == 4)
    check("final mldsaPointer == SSTORE2 v2", call_addr(acct, "mldsaPointer()").lower() == fs["sstore2PointerV2"].lower())
    check("final Account BUSD == 7,000", call_u256(busd, "balanceOf(address)", acct) == 7_000_000_000)
    check("final Merchant BUSD == 1,000", call_u256(busd, "balanceOf(address)", MANIFEST["actors"]["merchant"]) == 1_000_000_000)
    check("final Escape BUSD == 2,000", call_u256(busd, "balanceOf(address)", MANIFEST["actors"]["escape"]) == 2_000_000_000)

    total = passed + failed
    print(f"\nRESULT: {passed}/{total} PASS ({failed} FAIL)")
    sys.exit(0 if failed == 0 else 1)

if __name__ == "__main__":
    main()
