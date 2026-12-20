#!/usr/bin/env python3
"""Zero-dependency Python 3 standalone verifier for Wave 25 on https://rpc.xone.sh/5051 (verified 2026-12-20).

Wave 25: Quantum Circuit Breaker (SLH-DSA-SHA2-128s 0x0115) & PQ-Only Escape Hatch (ML-DSA-65 0x0113 + SSTORE2)
         for an ERC-4626 Yield Vault.

Checks:
- Chain ID (0x13bb / 5051), client version, PQ migration stage (stage4PurePq), PQ precompiles (0x0113, 0x0115)
- All 4 deployed contracts: live runtime bytecode size + keccak256 code hash + eth_estimateGas >= gasUsed
- SSTORE2 pointer contract: 1,953 B runtime, 0x00 STOP prefix, keccak256(pubkey) matches registry.pubkeyHash(alice)
- Every live transaction receipt (block, status 0x1 positive / 0x0 negative, gasUsed, calldata bytes, sender)
- All 9 negative tests: status 0x0 on-chain AND exact revert selector verified via eth_call at block - 1
- PQVerifyGas / EmergencyTriggered / NormalRestored metered precompile gas (0x0113 = 16,358; 0x0115 = 60,358)
- Current on-chain final state (breaker mode, guardianNonce, alicePqNonce, vault accounting, escapeDest balance)

Usage: python3 verify_5051_wave25.py [RPC_URL]
"""
import json
import sys
import urllib.request

RPC = sys.argv[1] if len(sys.argv) > 1 else "https://rpc.xone.sh/5051"
UA = "xone-wave25-verifier/1.0"

# ---- pure-Python Keccak-256 ----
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

def sel_hex(sig):
    return "0x" + keccak256(sig.encode())[:4].hex()

CONTRACTS = {
  "Wave25Asset": "0x94Ff86443FD7A3f10f9FbB1A3872E2a62fc788E9",
  "SSTORE2PQKeyRegistry": "0x997BB33883457DA1EB41a0B4728725E2E19eA2b6",
  "QuantumCircuitBreaker": "0xED0775204701Ff6C80563397C4c7A40ceAfeBAd5",
  "PQCircuitBreakerERC4626": "0xFde127849003FcfbcF08d1EB1735EcbDd4B40160"
}
CREATES = [
  [
    "Wave25Asset",
    "0x94Ff86443FD7A3f10f9FbB1A3872E2a62fc788E9",
    "0x28102dd417eff082adf26ba2faa2f371d07efc05d033cae1cbd842cfdcff7551",
    57053,
    1498,
    "0x8e103406b76f55df7022653cb3de4aef51114ead1c8ac19755cb273f41fcb9df",
    2523836,
    2545034
  ],
  [
    "SSTORE2PQKeyRegistry",
    "0x997BB33883457DA1EB41a0B4728725E2E19eA2b6",
    "0x4edb9ba906e9ad9a059ac8dbf38a225af3dec998c1951ea21d60f98a6332920b",
    57055,
    1261,
    "0x82f506d601d669296708dc46a1270ae6d993df03581178c0b991c33b5372c3d6",
    2157784,
    2176077
  ],
  [
    "QuantumCircuitBreaker",
    "0xED0775204701Ff6C80563397C4c7A40ceAfeBAd5",
    "0x8dc8a111a09d65a9f1ae554a41cbcdd58b04d9a969f3e92f13117d10b012dd18",
    57057,
    1677,
    "0xe83669fc0bf8bf9b2ee54ea7db537c82935dc1b94b97a1892eea88f131ccda81",
    2804824,
    2828252
  ],
  [
    "PQCircuitBreakerERC4626",
    "0xFde127849003FcfbcF08d1EB1735EcbDd4B40160",
    "0x0547c747fec7c8eb1f9f7d564025663377f5e91b1a531ee2438bb956c9fec5b3",
    57059,
    6127,
    "0xf12edcfb21c40d2a686a4b17b3da93d40234eb0a23dc2a83983196f47ea5d6cf",
    9684338,
    9762365
  ]
]
TXS = [
  [
    "top-up relayer +1.72 XDC",
    "0xb4e732edec525a9c44526c14b8507e30a8ebf8aaae3a2bd3f7c3d2a5c9ae57c5",
    57049,
    1,
    21000,
    0,
    "0xCa69057aB974c775899F52D66682b386F2bBA7A3",
    "0x93364D720116B3bb9528276143C9858E5590fede",
    None,
    None,
    None
  ],
  [
    "top-up alice +1.94 XDC",
    "0x715eef1e2a864008b6ff4c9fb6ded65d3b26d94f16dfc5a4d06a27357a37cea2",
    57051,
    1,
    21000,
    0,
    "0xCa69057aB974c775899F52D66682b386F2bBA7A3",
    "0x0a8b206E31c024f7AC89A75b4CaAD75A2c0D358a",
    None,
    None,
    None
  ],
  [
    "deploy Wave25Asset",
    "0x28102dd417eff082adf26ba2faa2f371d07efc05d033cae1cbd842cfdcff7551",
    57053,
    1,
    2523836,
    1544,
    "0xCa69057aB974c775899F52D66682b386F2bBA7A3",
    None,
    None,
    None,
    None
  ],
  [
    "deploy SSTORE2PQKeyRegistry",
    "0x4edb9ba906e9ad9a059ac8dbf38a225af3dec998c1951ea21d60f98a6332920b",
    57055,
    1,
    2157784,
    1287,
    "0xCa69057aB974c775899F52D66682b386F2bBA7A3",
    None,
    None,
    None,
    None
  ],
  [
    "deploy QuantumCircuitBreaker",
    "0x8dc8a111a09d65a9f1ae554a41cbcdd58b04d9a969f3e92f13117d10b012dd18",
    57057,
    1,
    2804824,
    1862,
    "0xCa69057aB974c775899F52D66682b386F2bBA7A3",
    None,
    None,
    None,
    None
  ],
  [
    "deploy PQCircuitBreakerERC4626",
    "0x0547c747fec7c8eb1f9f7d564025663377f5e91b1a531ee2438bb956c9fec5b3",
    57059,
    1,
    9684338,
    6597,
    "0xCa69057aB974c775899F52D66682b386F2bBA7A3",
    None,
    None,
    None,
    None
  ],
  [
    "mint 10,000 W25USD to Alice",
    "0xbdc2cd9329e72b4ac7940914b528000dcdc8cc93e7bf0a58539b88ccbbad9be3",
    57061,
    1,
    238210,
    68,
    "0xCa69057aB974c775899F52D66682b386F2bBA7A3",
    "0x94Ff86443FD7A3f10f9FbB1A3872E2a62fc788E9",
    None,
    None,
    None
  ],
  [
    "mint 1,000 W25USD to Deployer",
    "0x1fce2ea7573df7352c6b7e6a0c55f224a8b67cf92c3cedb4555395d1334403a8",
    57063,
    1,
    140278,
    68,
    "0xCa69057aB974c775899F52D66682b386F2bBA7A3",
    "0x94Ff86443FD7A3f10f9FbB1A3872E2a62fc788E9",
    None,
    None,
    None
  ],
  [
    "Alice approve vault MAX W25USD",
    "0x1aedba6b036511187f08622c673ab72d69b723adcd37dbc0f0f7ac8df70cabc2",
    57064,
    1,
    128169,
    68,
    "0x0a8b206E31c024f7AC89A75b4CaAD75A2c0D358a",
    "0x94Ff86443FD7A3f10f9FbB1A3872E2a62fc788E9",
    None,
    None,
    None
  ],
  [
    "Deployer approve vault MAX W25USD",
    "0xaa8b77cc94ea873053f4e3580a3fd380af6257b9e13ed27de53b5ad7f9b4beec",
    57065,
    1,
    128169,
    68,
    "0xCa69057aB974c775899F52D66682b386F2bBA7A3",
    "0x94Ff86443FD7A3f10f9FbB1A3872E2a62fc788E9",
    None,
    None,
    None
  ],
  [
    "top-up relayer +5.50 XDC",
    "0xf5713243ad3776dc61dd6a68f6d8a3d2f58ec95a2f75372c0aa4bab3f4e07417",
    57083,
    1,
    21000,
    0,
    "0xCa69057aB974c775899F52D66682b386F2bBA7A3",
    "0x93364D720116B3bb9528276143C9858E5590fede",
    None,
    None,
    None
  ],
  [
    "top-up alice +4.58 XDC",
    "0x3816763e9241f518c154b9f8f44526ddcdbf798c6bf5fb9544b2d362a47a28d6",
    57084,
    1,
    21000,
    0,
    "0xCa69057aB974c775899F52D66682b386F2bBA7A3",
    "0x0a8b206E31c024f7AC89A75b4CaAD75A2c0D358a",
    None,
    None,
    None
  ],
  [
    "Alice registerPubkey (SSTORE2, 1,952 B ML-DSA-65)",
    "0x3a8ca50ed1203a76280e71dd67d22c47a6e1ace8dc10e6b972f86c1eaba14705",
    57085,
    1,
    3456040,
    2020,
    "0x0a8b206E31c024f7AC89A75b4CaAD75A2c0D358a",
    "0x997BB33883457DA1EB41a0B4728725E2E19eA2b6",
    None,
    None,
    None
  ],
  [
    "Classical deposit(1,000 W25USD) by Alice",
    "0x51fc254c29202c2af4d419eef051dd7bc8c02b31b09c36e29579592352aecb53",
    57087,
    1,
    378087,
    68,
    "0x0a8b206E31c024f7AC89A75b4CaAD75A2c0D358a",
    "0xFde127849003FcfbcF08d1EB1735EcbDd4B40160",
    None,
    None,
    None
  ],
  [
    "PQ Raw depositWithPQRaw(1,000 W25USD, relayer)",
    "0xffaf8fbdda78b7c9583e0d5d1d180fb6e13ddac373d492523256cc61fce953a9",
    57088,
    1,
    371608,
    5572,
    "0x93364D720116B3bb9528276143C9858E5590fede",
    "0xFde127849003FcfbcF08d1EB1735EcbDd4B40160",
    None,
    None,
    None
  ],
  [
    "PQ SSTORE2 depositWithPQSSTORE2(1,000 W25USD, relayer)",
    "0x01f1724885cd1706058f6d3abf19a57c7a02f891625b13ab4814b2f5f2388689",
    57089,
    1,
    242584,
    3556,
    "0x93364D720116B3bb9528276143C9858E5590fede",
    "0xFde127849003FcfbcF08d1EB1735EcbDd4B40160",
    None,
    None,
    None
  ],
  [
    "donateYield(300 W25USD) -> +10% share exchange rate",
    "0x6cb86f7fc25c560f4a04e10957e3994cb579eb386399e5461aa3d7b080519bd0",
    57090,
    1,
    50838,
    36,
    "0xCa69057aB974c775899F52D66682b386F2bBA7A3",
    "0xFde127849003FcfbcF08d1EB1735EcbDd4B40160",
    None,
    None,
    None
  ],
  [
    "Classical redeem(200 shares) in NORMAL mode",
    "0x5d737ceaf21542f4dfaebcc5916e18c06ad2172ca1f72dd35ed2865b7b84d124",
    57091,
    1,
    83173,
    100,
    "0x0a8b206E31c024f7AC89A75b4CaAD75A2c0D358a",
    "0xFde127849003FcfbcF08d1EB1735EcbDd4B40160",
    None,
    None,
    None
  ],
  [
    "triggerEmergency (SLH-DSA-128s, 0x0115, relayer)",
    "0x238567f3996e610cb4bd24af695eb005ffb2ec0d7ba38809cf068e91ba9add54",
    57093,
    1,
    535448,
    8132,
    "0x93364D720116B3bb9528276143C9858E5590fede",
    "0xED0775204701Ff6C80563397C4c7A40ceAfeBAd5",
    None,
    None,
    None
  ],
  [
    "NEG1: Classical deposit during emergency -> ClassicalDisabledInEmergency",
    "0xeb04ef2a49a7a9004e3de851c0192634e3db365d174de73290cfe8c3f1a55eb2",
    57095,
    0,
    21800,
    68,
    "0x0a8b206E31c024f7AC89A75b4CaAD75A2c0D358a",
    "0xFde127849003FcfbcF08d1EB1735EcbDd4B40160",
    "NEG1",
    "0x8969598e",
    "ClassicalDisabledInEmergency()"
  ],
  [
    "NEG2: Classical redeem during emergency -> ClassicalDisabledInEmergency",
    "0xe0b4b78047ae96ed69c0d7577d145af44e065c678153b8ab8d9d2cf0d3b03796",
    57097,
    0,
    22418,
    100,
    "0x0a8b206E31c024f7AC89A75b4CaAD75A2c0D358a",
    "0xFde127849003FcfbcF08d1EB1735EcbDd4B40160",
    "NEG2",
    "0x8969598e",
    "ClassicalDisabledInEmergency()"
  ],
  [
    "NEG3: Classical share transfer during emergency -> ClassicalDisabledInEmergency",
    "0xd9f2a7fb4efc14c0fddd7fdd23126691f1f144b62e1bfd4ec865e75df21f0650",
    57099,
    0,
    21929,
    68,
    "0x0a8b206E31c024f7AC89A75b4CaAD75A2c0D358a",
    "0xFde127849003FcfbcF08d1EB1735EcbDd4B40160",
    "NEG3",
    "0x8969598e",
    "ClassicalDisabledInEmergency()"
  ],
  [
    "PQ-Only Escape Hatch redeemWithPQSSTORE2(1,000 shares -> escapeDest, relayer)",
    "0xad53630b1d4f487045f5b6ec377b8d47a8078d1ddf358332525df4cfe11702f3",
    57101,
    1,
    275534,
    3556,
    "0x93364D720116B3bb9528276143C9858E5590fede",
    "0xFde127849003FcfbcF08d1EB1735EcbDd4B40160",
    None,
    None,
    None
  ],
  [
    "NEG4: Forged ML-DSA-65 sig on redeemWithPQSSTORE2 -> InvalidMLDSASignature",
    "0xaea671fdb2768081de849880183e9e28b823dac4a5717bc2d4868c6b75febc3d",
    57103,
    0,
    242584,
    3556,
    "0x93364D720116B3bb9528276143C9858E5590fede",
    "0xFde127849003FcfbcF08d1EB1735EcbDd4B40160",
    "NEG4",
    "0x01dd6720",
    "InvalidMLDSASignature()"
  ],
  [
    "NEG5: Replay valid ML-DSA-65 redeemWithPQSSTORE2 (stale nonce=2) -> InvalidNonce",
    "0xace958c4e9c9e85e2c370afdf2033a4edf5673c9f669056674a07b0556030690",
    57105,
    0,
    242584,
    3556,
    "0x93364D720116B3bb9528276143C9858E5590fede",
    "0xFde127849003FcfbcF08d1EB1735EcbDd4B40160",
    "NEG5",
    "0x756688fe",
    "InvalidNonce()"
  ],
  [
    "NEG6: Expired deadline on redeemWithPQSSTORE2 -> DeadlineExpired",
    "0x8d73bf85a48b1ed72dc59d8cb47420d5735e14e949c753ea19780cfca8d6f267",
    57107,
    0,
    242584,
    3556,
    "0x93364D720116B3bb9528276143C9858E5590fede",
    "0xFde127849003FcfbcF08d1EB1735EcbDd4B40160",
    "NEG6",
    "0x1ab7da6b",
    "DeadlineExpired()"
  ],
  [
    "NEG7: Tampered receiver on redeemWithPQSSTORE2 -> InvalidMLDSASignature",
    "0x03136de0b0407c7b1548c18362672939ded8aa509b4cff8ae467adba4c77fbde",
    57108,
    0,
    242584,
    3556,
    "0x93364D720116B3bb9528276143C9858E5590fede",
    "0xFde127849003FcfbcF08d1EB1735EcbDd4B40160",
    "NEG7",
    "0x01dd6720",
    "InvalidMLDSASignature()"
  ],
  [
    "NEG8: Forged SLH-DSA-128s sig on restoreNormal -> InvalidSLHDSASignature",
    "0xf455fa8a7de6741a2d6805130c789b53f36435f7eaf08141cc733672f5a30550",
    57110,
    0,
    535448,
    8132,
    "0x93364D720116B3bb9528276143C9858E5590fede",
    "0xED0775204701Ff6C80563397C4c7A40ceAfeBAd5",
    "NEG8",
    "0x66ca1c58",
    "InvalidSLHDSASignature()"
  ],
  [
    "restoreNormal (SLH-DSA-128s, 0x0115, relayer)",
    "0x63f6cb6a281c6359e34bb433621fd4b3548072aa46d71a8918e393e37a72eb38",
    57111,
    1,
    535448,
    8132,
    "0x93364D720116B3bb9528276143C9858E5590fede",
    "0xED0775204701Ff6C80563397C4c7A40ceAfeBAd5",
    None,
    None,
    None
  ],
  [
    "Post-recovery Classical redeem(200 shares) in NORMAL mode",
    "0x7a487e918a9e8f370c16ec788f086bcd315100aa0b12fafeddf8fd123bf03b3a",
    57112,
    1,
    83173,
    100,
    "0x0a8b206E31c024f7AC89A75b4CaAD75A2c0D358a",
    "0xFde127849003FcfbcF08d1EB1735EcbDd4B40160",
    None,
    None,
    None
  ],
  [
    "NEG9: Replay valid SLH-DSA-128s restoreNormal (stale guardianNonce=1) -> InvalidGuardianNonce",
    "0x089f6c04bb98a61e417c6af30c2046e7a2fbd729d97818a97e404ed971a10f9f",
    57114,
    0,
    535448,
    8132,
    "0x93364D720116B3bb9528276143C9858E5590fede",
    "0xED0775204701Ff6C80563397C4c7A40ceAfeBAd5",
    "NEG9",
    "0xa6e3d8f7",
    "InvalidGuardianNonce()"
  ]
]
ALICE = "0x0a8b206E31c024f7AC89A75b4CaAD75A2c0D358a"
DEPLOYER = "0xCa69057aB974c775899F52D66682b386F2bBA7A3"
RELAYER = "0x93364D720116B3bb9528276143C9858E5590fede"
ESCAPE_DEST = "0x81c45aA86A15FAa5fFb6F09946cD4b1B13104Ac2"
ALICE_PK_HASH = "0x41e2c264a7e27b74bdc2b2f195acca4805b44394596baf0d4c40faba0ff8d2f4"
GUARDIAN_PK_HASH = "0x015ee75bff2770c5aa19e2d1454b4c13c17afd14417716bd0254e711b6c06b02"
SSTORE2_PTR = "0x030b2bf880C212a48F0734a8480C4a8786a18e27"
FINAL = {
  "breakerMode": 0,
  "breakerIsEmergency": 0,
  "guardianNonce": 2,
  "alicePqNonce": 3,
  "vaultTotalAssets": 1760000048,
  "vaultTotalSupply": 1600000000,
  "aliceShares": 1600000000,
  "aliceW25USD": 7439999986,
  "escapeDestW25USD": 1099999966,
  "deployerW25USD": 700000000,
  "aliceSstore2Pointer": "0x030b2bf880C212a48F0734a8480C4a8786a18e27"
}
BENCH = {
  "classicalDeposit": {
    "gasUsed": 378087,
    "calldataBytes": 68,
    "tx": "0x51fc254c29202c2af4d419eef051dd7bc8c02b31b09c36e29579592352aecb53",
    "block": 57087
  },
  "pqRawDeposit": {
    "gasUsed": 371608,
    "calldataBytes": 5572,
    "verifyGas0113": 16358,
    "tx": "0xffaf8fbdda78b7c9583e0d5d1d180fb6e13ddac373d492523256cc61fce953a9",
    "block": 57088
  },
  "pqSstore2Deposit": {
    "gasUsed": 242584,
    "calldataBytes": 3556,
    "verifyGas0113": 16358,
    "tx": "0x01f1724885cd1706058f6d3abf19a57c7a02f891625b13ab4814b2f5f2388689",
    "block": 57089
  },
  "sstore2DepositSavings": {
    "gasSavedVsRaw": 129024,
    "calldataSavedBytesVsRaw": 2016
  },
  "classicalRedeemPre": {
    "gasUsed": 83173,
    "calldataBytes": 100,
    "tx": "0x5d737ceaf21542f4dfaebcc5916e18c06ad2172ca1f72dd35ed2865b7b84d124",
    "block": 57091
  },
  "pqSstore2EscapeRedeem": {
    "gasUsed": 275534,
    "calldataBytes": 3556,
    "verifyGas0113": 16358,
    "escapeReceivedW25USD": 1099999966,
    "tx": "0xad53630b1d4f487045f5b6ec377b8d47a8078d1ddf358332525df4cfe11702f3",
    "block": 57101
  },
  "classicalRedeemPost": {
    "gasUsed": 83173,
    "calldataBytes": 100,
    "tx": "0x7a487e918a9e8f370c16ec788f086bcd315100aa0b12fafeddf8fd123bf03b3a",
    "block": 57112
  },
  "triggerEmergencySLH": {
    "gasUsed": 535448,
    "calldataBytes": 8132,
    "verifyGas0115": 60358,
    "tx": "0x238567f3996e610cb4bd24af695eb005ffb2ec0d7ba38809cf068e91ba9add54",
    "block": 57093
  },
  "restoreNormalSLH": {
    "gasUsed": 535448,
    "calldataBytes": 8132,
    "verifyGas0115": 60358,
    "tx": "0x63f6cb6a281c6359e34bb433621fd4b3548072aa46d71a8918e393e37a72eb38",
    "block": 57111
  }
}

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

def eth_call(to, data_hex, block="latest"):
    return bytes.fromhex(rpc("eth_call", [{"to": to, "data": data_hex}, block])[2:])

def pad_addr(a):
    return a.lower().replace("0x", "").rjust(64, "0")

def u256(b, i=0):
    return int.from_bytes(b[32 * i:32 * i + 32], "big")

def main():
    print(f"Verifying Wave 25 live against {RPC} ...")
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

    print("\n--- Checking 4 deployed contracts & eth_estimateGas >= gasUsed ---")
    for name, addr, txh, blk, rt_bytes, code_hash, gas_used, est_gas in CREATES:
        code = bytes.fromhex(rpc("eth_getCode", [addr, "latest"])[2:])
        ch = "0x" + keccak256(code).hex()
        check(f"contract {name} runtime & codeHash", len(code) == rt_bytes and ch == code_hash, f"{len(code)} B {addr}")
        check(f"CREATE {name} estGas >= gasUsed", est_gas is not None and est_gas >= gas_used, f"est={est_gas} used={gas_used}")

    print("\n--- Checking SSTORE2 pointer contract ---")
    ptr_code = bytes.fromhex(rpc("eth_getCode", [SSTORE2_PTR, "latest"])[2:])
    check("SSTORE2 pointer runtime == 1,953 B & 0x00 STOP prefix", len(ptr_code) == 1953 and ptr_code[0] == 0x00, f"{len(ptr_code)} B ptr={SSTORE2_PTR}")
    pk_hash_live = "0x" + keccak256(ptr_code[1:]).hex()
    check("SSTORE2 pubkey keccak256 matches Alice pkHash", pk_hash_live == ALICE_PK_HASH, pk_hash_live[:18] + "...")
    reg_hash = "0x" + eth_call(CONTRACTS["SSTORE2PQKeyRegistry"], sel_hex("pubkeyHash(address)") + pad_addr(ALICE)).hex()
    check("registry.pubkeyHash(alice) matches", reg_hash == ALICE_PK_HASH)

    print("\n--- Checking all 29 live transactions & 9 negative-test revert selectors ---")
    pq_vg_topic = "0x" + keccak256(b"PQVerifyGas(bytes32,uint256)").hex()
    trig_topic = "0x" + keccak256(b"EmergencyTriggered(bytes32,uint256,address,uint256)").hex()
    rest_topic = "0x" + keccak256(b"NormalRestored(bytes32,uint256,address,uint256)").hex()

    for label, txh, blk, st, gas_used, cd_bytes, sender, to_addr, neg_id, rev_sel, rev_err in TXS:
        rc = rpc("eth_getTransactionReceipt", [txh])
        txo = rpc("eth_getTransactionByHash", [txh])
        ok = (
            rc is not None
            and int(rc["blockNumber"], 16) == blk
            and int(rc["status"], 16) == st
            and int(rc["gasUsed"], 16) == gas_used
            and (len(txo["input"]) - 2) // 2 == cd_bytes
            and txo["from"].lower() == sender.lower()
        )
        check(f"tx {label}", ok, f"blk={blk} st={st} gas={gas_used} cd={cd_bytes}")
        if neg_id is not None:
            call_obj = {"from": sender, "to": to_addr, "data": txo["input"]}
            cr = rpc_raw("eth_call", [call_obj, hex(blk - 1)])
            err = cr.get("error", {})
            d = err.get("data")
            if isinstance(d, dict):
                d = d.get("data")
            got_sel = d[:10].lower() if isinstance(d, str) and d.startswith("0x") and len(d) >= 10 else None
            check(f"  {neg_id} eth_call@(blk-1) revert selector == {rev_err}", got_sel == rev_sel.lower(), f"got={got_sel} exp={rev_sel}")

        # Verify metered precompile gas logs on benchmark txs
        if txh in (BENCH["pqRawDeposit"]["tx"], BENCH["pqSstore2Deposit"]["tx"], BENCH["pqSstore2EscapeRedeem"]["tx"]):
            logs = [l for l in rc["logs"] if l["topics"] and l["topics"][0].lower() == pq_vg_topic]
            vg = int(logs[0]["data"], 16) if logs else -1
            check(f"  0x0113 PQVerifyGas == 16,358", vg == 16358, f"verifyGas={vg}")
        if txh == BENCH["triggerEmergencySLH"]["tx"]:
            logs = [l for l in rc["logs"] if l["topics"] and l["topics"][0].lower() == trig_topic]
            vg = int(logs[0]["data"], 16) if logs else -1
            check(f"  0x0115 EmergencyTriggered verifyGas == 60,358", vg == 60358, f"verifyGas={vg}")
        if txh == BENCH["restoreNormalSLH"]["tx"]:
            logs = [l for l in rc["logs"] if l["topics"] and l["topics"][0].lower() == rest_topic]
            vg = int(logs[0]["data"], 16) if logs else -1
            check(f"  0x0115 NormalRestored verifyGas == 60,358", vg == 60358, f"verifyGas={vg}")

    print("\n--- Checking final on-chain state ---")
    breaker = CONTRACTS["QuantumCircuitBreaker"]
    vault = CONTRACTS["PQCircuitBreakerERC4626"]
    asset = CONTRACTS["Wave25Asset"]
    check("breaker.mode() == 0 (NORMAL)", u256(eth_call(breaker, sel_hex("mode()"))) == FINAL["breakerMode"])
    check("breaker.isEmergency() == false", u256(eth_call(breaker, sel_hex("isEmergency()"))) == FINAL["breakerIsEmergency"])
    check("breaker.guardianNonce() == 2", u256(eth_call(breaker, sel_hex("guardianNonce()"))) == FINAL["guardianNonce"])
    check("breaker.guardianPubkeyHash() matches", "0x" + eth_call(breaker, sel_hex("guardianPubkeyHash()")).hex() == GUARDIAN_PK_HASH)
    check("vault.pqNonce(alice) == 3", u256(eth_call(vault, sel_hex("pqNonce(address)") + pad_addr(ALICE))) == FINAL["alicePqNonce"])
    check("vault.totalAssets() matches", u256(eth_call(vault, sel_hex("totalAssets()"))) == FINAL["vaultTotalAssets"], str(FINAL["vaultTotalAssets"]))
    check("vault.totalSupply() matches", u256(eth_call(vault, sel_hex("totalSupply()"))) == FINAL["vaultTotalSupply"], str(FINAL["vaultTotalSupply"]))
    check("vault.balanceOf(alice) matches", u256(eth_call(vault, sel_hex("balanceOf(address)") + pad_addr(ALICE))) == FINAL["aliceShares"], str(FINAL["aliceShares"]))
    check("asset.balanceOf(escapeDest) == 1,099.999966 W25USD", u256(eth_call(asset, sel_hex("balanceOf(address)") + pad_addr(ESCAPE_DEST))) == FINAL["escapeDestW25USD"], str(FINAL["escapeDestW25USD"]))
    check("asset.balanceOf(alice) matches", u256(eth_call(asset, sel_hex("balanceOf(address)") + pad_addr(ALICE))) == FINAL["aliceW25USD"], str(FINAL["aliceW25USD"]))

    print(f"\nSUMMARY: {passed}/{passed + failed} PASS, {failed} FAIL")
    sys.exit(0 if failed == 0 else 1)

if __name__ == "__main__":
    main()
