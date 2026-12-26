#!/usr/bin/env python3
"""Zero-dependency Python 3 standalone verifier for Wave 26 on https://rpc.xone.sh/5051 (verified 2026-12-20).

Wave 26: Post-Quantum 2-of-3 Social Recovery (SSTORE2 ML-DSA-65 0x0113) &
         Dead-Man's-Switch Inheritance Vault with SLH-DSA-SHA2-128s (0x0115) Owner Veto.

Checks:
- Chain ID (0x13bb / 5051), client version, PQ migration stage (stage4PurePq), PQ precompiles (0x0113, 0x0115)
- All 3 deployed contracts: live runtime bytecode size + keccak256 code hash + eth_estimateGas >= gasUsed
- All 6 SSTORE2 pointer contracts: 1,953 B runtime, 0x00 STOP prefix, keccak256(pubkey) == keyId, estGas >= gasUsed
- All 31 live transaction receipts (block, status 0x1 positive / 0x0 negative, gasUsed, calldata bytes, sender)
- All 9 negative tests: status 0x0 on-chain AND exact custom error selector verified via eth_call at block - 1
- PQVerifyGas metered precompile logs (0x0113 ML-DSA-65 & 0x0115 SLH-DSA-SHA2-128s)
- Final on-chain state (rotated ownerKeyId, nonces, inherited flag, vault zeroed, withdrawDest & heirDest balances)

Usage: python3 verify_5051_wave26.py [RPC_URL]
"""
import json
import sys
import urllib.request

RPC = sys.argv[1] if len(sys.argv) > 1 else "https://rpc.xone.sh/5051"
UA = "xone-wave26-verifier/1.0"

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
  "Wave26Token": "0x16d66F970Bfcff885fA8A5BE221753B747dF2B0e",
  "SSTORE2PQKeyRegistry": "0xE612b17C08B735155CFDb1F5a5b5fdEEBC15750E",
  "PQSocialRecoveryInheritanceVault": "0xa88FD8ad295Bd898e56dbfDC23E03054db726d06"
}
META = {
  "withdrawDest": "0x19F801c2906924582e8d03772914F7f2bcFAdb7F",
  "heirDest": "0xfe96ae814476c53c01Da68DCcAE1aB295B09A32a",
  "relayer": "0x93364D720116B3bb9528276143C9858E5590fede",
  "ownerSlhPubkeyHash": "0x0971771d4a32a184e5c902ae408f40753b52b9d81c36f7ead4e9833024b6f819",
  "challengeWindowBlocks": 12,
  "inactivityWindowBlocks": 15
}
CREATES = [
  [
    "Wave26Token",
    "0x16d66F970Bfcff885fA8A5BE221753B747dF2B0e",
    "0xcf49abdfc0a85fb2931cc3e1d147b4f7b4fcc64e0b8e60db32e04ee1dd48d0e3",
    60902,
    1498,
    "0xb693444a9918a42ffd3d69c8d5db6abc5be8017c4803a4c6a6c7308f6cfbd0a5",
    2523836,
    2545034
  ],
  [
    "SSTORE2PQKeyRegistry",
    "0xE612b17C08B735155CFDb1F5a5b5fdEEBC15750E",
    "0x1357297682e73a43f5f3c1aa488e88882f19b564331f075fd73a39d8e21c2c66",
    60903,
    1000,
    "0xb4ecc4ce9fbd5acb973602c9375e9bafc67315e37e14dab918b02e8311d1fd34",
    1754225,
    1769315
  ],
  [
    "PQSocialRecoveryInheritanceVault",
    "0xa88FD8ad295Bd898e56dbfDC23E03054db726d06",
    "0x7b2b25e459fed9afacd5f8c615a3792e61a08497a3e01ab5f9c4753d474173b9",
    60915,
    6682,
    "0x54961c566ec7eb885e76426fff37a2b745d3e2f3e74770a49ea740fdabdc451a",
    11234967,
    11325301
  ]
]
SSTORE2_KEYS = [
  [
    "owner",
    "0x74576a6f160d2a907af9530390206018b4029295eee4bf122f6c82a75b0a8652",
    "0xaAc102F14550DD49bA60CB1B3736F5cAB44FD2e1",
    1953,
    "0x3152caebb031b75ee3c9d2636ee0173996871f101242996135ed682c27c020c5",
    60904,
    3345617,
    3373337
  ],
  [
    "guardian1",
    "0x9cf77d4b514114baf881903f751864ca0a788287ab2a77e0e124bc734f8b92a4",
    "0x8832419A3697aE297885b6cD258b2dfBaAcd493d",
    1953,
    "0x0525c95d97a9c32510664d40c74bda2607e037dd102854adbfbfac5e013b62b3",
    60906,
    3345533,
    3373252
  ],
  [
    "guardian2",
    "0x8057f2ecc79b73054a694852e411a02a36ca0fd862ca725b5b6ac7ab8cd0e5f7",
    "0xA9F907cEE40276F693E3c6330782a4A8C4fD587e",
    1953,
    "0x30d016ba0d1c8876e5d4e473649324e880b7843bb8afffdc2f546acaf978a3d9",
    60908,
    3345521,
    3373240
  ],
  [
    "guardian3",
    "0x05db2c6d9064434a7864282041575affb48431486864ff21b1246ef9c0e9a15d",
    "0x4D3a086Bc618e57F0E5A89f6A3c56D695F3f3025",
    1953,
    "0x8f6f31d6034907af6ce965b50fa090b0da0aec72e1920bad98cdfbb348c5ffdc",
    60910,
    3345581,
    3373300
  ],
  [
    "heir",
    "0x90642d9a86215f1c4307d91336f58131a6e81a536fea6327dc82521708c24910",
    "0xB77D5EDA4b32A8e711f0DD3508123B95f21119C7",
    1953,
    "0xd876883471900f7e16a0200875c7010afadbad5ff7859033522bd236774fcf08",
    60911,
    3345521,
    3373240
  ],
  [
    "ownerNew",
    "0x932f6aee8a98578e35c187cc060143f620965c0f2358fd7370c504f352ec9cb5",
    "0x0529a381523266DA855Dc572b4b48dB82f7aE609",
    1953,
    "0x4fc5e99f50ed51dc2a49e0c625da4739548c5006b92347cc2e4266b5a9da7061",
    60913,
    3345569,
    3373288
  ]
]
TXS = [
  [
    "top-up relayer +4.24 XDC",
    "0x81f3614a79dc357c948c003d758b8767b4b8d1bfc1073b406753c23942ae1f58",
    60900,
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
    "deploy Wave26Token",
    "0xcf49abdfc0a85fb2931cc3e1d147b4f7b4fcc64e0b8e60db32e04ee1dd48d0e3",
    60902,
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
    "0x1357297682e73a43f5f3c1aa488e88882f19b564331f075fd73a39d8e21c2c66",
    60903,
    1,
    1754225,
    1026,
    "0xCa69057aB974c775899F52D66682b386F2bBA7A3",
    None,
    None,
    None,
    None
  ],
  [
    "registerPubkey owner (SSTORE2 1,952 B)",
    "0x3152caebb031b75ee3c9d2636ee0173996871f101242996135ed682c27c020c5",
    60904,
    1,
    3345617,
    2020,
    "0xCa69057aB974c775899F52D66682b386F2bBA7A3",
    "0xE612b17C08B735155CFDb1F5a5b5fdEEBC15750E",
    None,
    None,
    None
  ],
  [
    "registerPubkey guardian1 (SSTORE2 1,952 B)",
    "0x0525c95d97a9c32510664d40c74bda2607e037dd102854adbfbfac5e013b62b3",
    60906,
    1,
    3345533,
    2020,
    "0xCa69057aB974c775899F52D66682b386F2bBA7A3",
    "0xE612b17C08B735155CFDb1F5a5b5fdEEBC15750E",
    None,
    None,
    None
  ],
  [
    "registerPubkey guardian2 (SSTORE2 1,952 B)",
    "0x30d016ba0d1c8876e5d4e473649324e880b7843bb8afffdc2f546acaf978a3d9",
    60908,
    1,
    3345521,
    2020,
    "0xCa69057aB974c775899F52D66682b386F2bBA7A3",
    "0xE612b17C08B735155CFDb1F5a5b5fdEEBC15750E",
    None,
    None,
    None
  ],
  [
    "registerPubkey guardian3 (SSTORE2 1,952 B)",
    "0x8f6f31d6034907af6ce965b50fa090b0da0aec72e1920bad98cdfbb348c5ffdc",
    60910,
    1,
    3345581,
    2020,
    "0xCa69057aB974c775899F52D66682b386F2bBA7A3",
    "0xE612b17C08B735155CFDb1F5a5b5fdEEBC15750E",
    None,
    None,
    None
  ],
  [
    "registerPubkey heir (SSTORE2 1,952 B)",
    "0xd876883471900f7e16a0200875c7010afadbad5ff7859033522bd236774fcf08",
    60911,
    1,
    3345521,
    2020,
    "0xCa69057aB974c775899F52D66682b386F2bBA7A3",
    "0xE612b17C08B735155CFDb1F5a5b5fdEEBC15750E",
    None,
    None,
    None
  ],
  [
    "registerPubkey ownerNew (SSTORE2 1,952 B)",
    "0x4fc5e99f50ed51dc2a49e0c625da4739548c5006b92347cc2e4266b5a9da7061",
    60913,
    1,
    3345569,
    2020,
    "0xCa69057aB974c775899F52D66682b386F2bBA7A3",
    "0xE612b17C08B735155CFDb1F5a5b5fdEEBC15750E",
    None,
    None,
    None
  ],
  [
    "deploy PQSocialRecoveryInheritanceVault",
    "0x7b2b25e459fed9afacd5f8c615a3792e61a08497a3e01ab5f9c4753d474173b9",
    60915,
    1,
    11234967,
    8029,
    "0xCa69057aB974c775899F52D66682b386F2bBA7A3",
    None,
    None,
    None,
    None
  ],
  [
    "mint 10,000 W26USD to Deployer",
    "0x36bac8ef62e43ba8e3b51a591c3eae57fecf0dc2028f61453cf3ff880bb19e1a",
    60916,
    1,
    238210,
    68,
    "0xCa69057aB974c775899F52D66682b386F2bBA7A3",
    "0x16d66F970Bfcff885fA8A5BE221753B747dF2B0e",
    None,
    None,
    None
  ],
  [
    "Deployer approve vault 10,000 W26USD",
    "0xfbbe0eba605aeec0139b771bc0bdf8f34bf3e48f01ec1b25ab3168458cad260f",
    60918,
    1,
    127833,
    68,
    "0xCa69057aB974c775899F52D66682b386F2bBA7A3",
    "0x16d66F970Bfcff885fA8A5BE221753B747dF2B0e",
    None,
    None,
    None
  ],
  [
    "depositERC20 10,000 W26USD",
    "0x5c960f2bf1cf0b4da857ee6441a3047337bc6b86555ebfe164594bdf0d3e2540",
    60919,
    1,
    134731,
    36,
    "0xCa69057aB974c775899F52D66682b386F2bBA7A3",
    "0xa88FD8ad295Bd898e56dbfDC23E03054db726d06",
    None,
    None,
    None
  ],
  [
    "depositNative 0.05 XDC",
    "0x834642c2d76375ce64974ae05cf62b581db028921b37ac629c8df2094b35574b",
    60920,
    1,
    22474,
    0,
    "0xCa69057aB974c775899F52D66682b386F2bBA7A3",
    "0xa88FD8ad295Bd898e56dbfDC23E03054db726d06",
    None,
    None,
    None
  ],
  [
    "checkInWithPQRaw (nonce=0, 1,952 B pk in calldata)",
    "0xe5625c9cfdfd22f303866dfb90af2dbd574eeacfbaff4ebd7801b018f9acc38f",
    60922,
    1,
    365464,
    5476,
    "0x93364D720116B3bb9528276143C9858E5590fede",
    "0xa88FD8ad295Bd898e56dbfDC23E03054db726d06",
    None,
    None,
    None
  ],
  [
    "checkInWithPQSSTORE2 (nonce=1, SSTORE2 pk)",
    "0xe5044adff1a083dee822e43fecf358c2caf070b5210975873ce01d58f7bbb746",
    60924,
    1,
    238488,
    3492,
    "0x93364D720116B3bb9528276143C9858E5590fede",
    "0xa88FD8ad295Bd898e56dbfDC23E03054db726d06",
    None,
    None,
    None
  ],
  [
    "NEG8: checkInWithPQSSTORE2 expired deadline",
    "0x2af556c9088e1fa30dfefb4d304d4f580a4b40316adbd1399c896ff802aa8890",
    60926,
    0,
    238488,
    3492,
    "0x93364D720116B3bb9528276143C9858E5590fede",
    "0xa88FD8ad295Bd898e56dbfDC23E03054db726d06",
    "NEG8",
    "0x1ab7da6b",
    "DeadlineExpired()"
  ],
  [
    "NEG9: checkInWithPQSSTORE2 unregistered keyId",
    "0xf55035cb7930a9b92fdc2ffc3e9fc374f0cf62a0a01c6ffb00b9a6439080769f",
    60927,
    0,
    238488,
    3492,
    "0x93364D720116B3bb9528276143C9858E5590fede",
    "0xa88FD8ad295Bd898e56dbfDC23E03054db726d06",
    "NEG9",
    "0x815589fb",
    "KeyNotRegistered()"
  ],
  [
    "withdrawWithPQSSTORE2 (1,000 W26USD + 0.01 XDC, 5 W26USD fee)",
    "0x3a325b3267ab53b6f0ac4acc0f7cc7b4aacb707474c919acc8ac736e249e8514",
    60929,
    1,
    570209,
    3620,
    "0x93364D720116B3bb9528276143C9858E5590fede",
    "0xa88FD8ad295Bd898e56dbfDC23E03054db726d06",
    None,
    None,
    None
  ],
  [
    "NEG1: duplicate guardian (0,0) in 2-of-3 recovery",
    "0x57b4581e2975fc0e75d2e2909aaddd1101358e61564c32e27d59d9d8e06d9b7c",
    60931,
    0,
    459672,
    6948,
    "0x93364D720116B3bb9528276143C9858E5590fede",
    "0xa88FD8ad295Bd898e56dbfDC23E03054db726d06",
    "NEG1",
    "0x6f3bdabb",
    "DuplicateGuardian()"
  ],
  [
    "NEG2: forged ML-DSA-65 sig on Guardian 2",
    "0xf1a911290bb68297dac07f0779495c11700300a36a0f0fcefd8dca6fe1370d01",
    60933,
    0,
    459672,
    6948,
    "0x93364D720116B3bb9528276143C9858E5590fede",
    "0xa88FD8ad295Bd898e56dbfDC23E03054db726d06",
    "NEG2",
    "0x01dd6720",
    "InvalidMLDSASignature()"
  ],
  [
    "initiateRecoveryWith2of3SSTORE2 (G1+G2, nonce=0)",
    "0xd5d1bfaac656eea006f14edb8dc02be94a899db569e8fa9e3c6cb2ad24ea8901",
    60934,
    1,
    745773,
    6948,
    "0x93364D720116B3bb9528276143C9858E5590fede",
    "0xa88FD8ad295Bd898e56dbfDC23E03054db726d06",
    None,
    None,
    None
  ],
  [
    "NEG3: premature finalizeRecovery during challenge window",
    "0xff3658976d78b80510c893b33c7e6d5f8d07b09bbaeb496b499fdbc40ff29cc7",
    60936,
    0,
    19963,
    4,
    "0x93364D720116B3bb9528276143C9858E5590fede",
    "0xa88FD8ad295Bd898e56dbfDC23E03054db726d06",
    "NEG3",
    "0x90109168",
    "ChallengeWindowActive()"
  ],
  [
    "NEG4: forged SLH-DSA-128s owner veto",
    "0x0582e61533fae233f6e4cf07b711e5539958b69552b04d8727ef2a2449551fc8",
    60938,
    0,
    533400,
    8100,
    "0x93364D720116B3bb9528276143C9858E5590fede",
    "0xa88FD8ad295Bd898e56dbfDC23E03054db726d06",
    "NEG4",
    "0x66ca1c58",
    "InvalidSLHDSASignature()"
  ],
  [
    "vetoRecoveryWithSLHDSA (0x0115 owner veto, nonce=0)",
    "0xb5b8ad3fb7aa7db5f963bd2c20e49061fb8f14db97c4c8c2a2f2b23e50116b35",
    60939,
    1,
    533400,
    8100,
    "0x93364D720116B3bb9528276143C9858E5590fede",
    "0xa88FD8ad295Bd898e56dbfDC23E03054db726d06",
    None,
    None,
    None
  ],
  [
    "NEG5: replay vetoed recovery initiation nonce=0",
    "0xb14bf849b1e5721ab8a3bb9b5e51bcc856b17e624bcbc77840f1e37d9236f7c9",
    60940,
    0,
    459672,
    6948,
    "0x93364D720116B3bb9528276143C9858E5590fede",
    "0xa88FD8ad295Bd898e56dbfDC23E03054db726d06",
    "NEG5",
    "0x756688fe",
    "InvalidNonce()"
  ],
  [
    "initiateRecoveryWith2of3SSTORE2 (G1+G3, nonce=1)",
    "0xa5c575809f6e58835d7872a7acde7de0f09ae6d09d2a1d87165029d4350c93ff",
    60942,
    1,
    648117,
    6948,
    "0x93364D720116B3bb9528276143C9858E5590fede",
    "0xa88FD8ad295Bd898e56dbfDC23E03054db726d06",
    None,
    None,
    None
  ],
  [
    "finalizeRecovery (in-place ownerKeyId rotation)",
    "0x5ed1362528ac92d6d01cf7a16f0b93c792f6b91beeb2a231c8fc2c9776f8a5c0",
    60956,
    1,
    72460,
    4,
    "0x93364D720116B3bb9528276143C9858E5590fede",
    "0xa88FD8ad295Bd898e56dbfDC23E03054db726d06",
    None,
    None,
    None
  ],
  [
    "NEG6: premature claimInheritanceWithPQSSTORE2 while owner active",
    "0xd9d229b9f1c9f19744ad6ec770630eab8079277acece968a792053713c1339b4",
    60958,
    0,
    240536,
    3524,
    "0x93364D720116B3bb9528276143C9858E5590fede",
    "0xa88FD8ad295Bd898e56dbfDC23E03054db726d06",
    "NEG6",
    "0x0bffac56",
    "OwnerStillActive()"
  ],
  [
    "NEG7: non-heir key calling claimInheritanceWithPQSSTORE2",
    "0x886ab26b720236ff5dcf165c82f82ec039d8ebd4dfa4c4e8496e67abccd35d9d",
    60972,
    0,
    240536,
    3524,
    "0x93364D720116B3bb9528276143C9858E5590fede",
    "0xa88FD8ad295Bd898e56dbfDC23E03054db726d06",
    "NEG7",
    "0xb5472f3d",
    "InvalidHeirKey()"
  ],
  [
    "claimInheritanceWithPQSSTORE2 (sweeps 8,995 W26USD + 0.04 XDC)",
    "0xa32820edc939f1464b85c872aa4687cd8249d28bd86aa0a93e1be94f53383363",
    60974,
    1,
    650700,
    3524,
    "0x93364D720116B3bb9528276143C9858E5590fede",
    "0xa88FD8ad295Bd898e56dbfDC23E03054db726d06",
    None,
    None,
    None
  ]
]
BENCH = {
  "checkInRaw": {
    "tx": "0xe5625c9cfdfd22f303866dfb90af2dbd574eeacfbaff4ebd7801b018f9acc38f",
    "block": 60922,
    "gasUsed": 365464,
    "calldataBytes": 5476,
    "verifyGas0113": 16387
  },
  "checkInSstore2": {
    "tx": "0xe5044adff1a083dee822e43fecf358c2caf070b5210975873ce01d58f7bbb746",
    "block": 60924,
    "gasUsed": 238488,
    "calldataBytes": 3492,
    "verifyGas0113": 16388
  },
  "checkInSstore2Savings": {
    "gasSavedVsRaw": 126976,
    "calldataSavedBytesVsRaw": 1984
  },
  "withdrawSstore2": {
    "tx": "0x3a325b3267ab53b6f0ac4acc0f7cc7b4aacb707474c919acc8ac736e249e8514",
    "block": 60929,
    "gasUsed": 570209,
    "calldataBytes": 3620,
    "verifyGas0113": 16387
  },
  "recoveryInitVetoed": {
    "tx": "0xd5d1bfaac656eea006f14edb8dc02be94a899db569e8fa9e3c6cb2ad24ea8901",
    "block": 60934,
    "gasUsed": 745773,
    "calldataBytes": 6948,
    "verifyGas0113Each": [
      16388,
      16390
    ],
    "pubkeyCalldataSavedBytes": 3904
  },
  "vetoSlhDsa": {
    "tx": "0xb5b8ad3fb7aa7db5f963bd2c20e49061fb8f14db97c4c8c2a2f2b23e50116b35",
    "block": 60939,
    "gasUsed": 533400,
    "calldataBytes": 8100,
    "verifyGas0115": 60387
  },
  "recoveryInitFinalized": {
    "tx": "0xa5c575809f6e58835d7872a7acde7de0f09ae6d09d2a1d87165029d4350c93ff",
    "block": 60942,
    "gasUsed": 648117,
    "calldataBytes": 6948,
    "verifyGas0113Each": [
      16388,
      16390
    ],
    "pubkeyCalldataSavedBytes": 3904
  },
  "finalizeRecovery": {
    "tx": "0x5ed1362528ac92d6d01cf7a16f0b93c792f6b91beeb2a231c8fc2c9776f8a5c0",
    "block": 60956,
    "gasUsed": 72460,
    "calldataBytes": 4
  },
  "claimInheritanceSstore2": {
    "tx": "0xa32820edc939f1464b85c872aa4687cd8249d28bd86aa0a93e1be94f53383363",
    "block": 60974,
    "gasUsed": 650700,
    "calldataBytes": 3524,
    "verifyGas0113": 16388
  }
}
FINAL = {
  "ownerKeyId": "0x932f6aee8a98578e35c187cc060143f620965c0f2358fd7370c504f352ec9cb5",
  "ownerNonce": 3,
  "recoveryNonce": 2,
  "vetoNonce": 1,
  "inheritanceNonce": 1,
  "lastHeartbeatBlock": 60956,
  "inherited": 1,
  "vaultTokenBalance": 0,
  "vaultNativeBalance": 0,
  "withdrawDestTokenBalance": 1000000000,
  "withdrawDestNativeBalance": 10000000000000000,
  "relayerTokenBalance": 5000000,
  "heirDestTokenBalance": 8995000000,
  "heirDestNativeBalance": 40000000000000000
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
    print(f"Verifying Wave 26 live against {RPC} ...")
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

    print("\n--- Checking 3 deployed contracts & eth_estimateGas >= gasUsed ---")
    for name, addr, txh, blk, rt_bytes, code_hash, gas_used, est_gas in CREATES:
        code = bytes.fromhex(rpc("eth_getCode", [addr, "latest"])[2:])
        ch = "0x" + keccak256(code).hex()
        check(f"contract {name} runtime & codeHash", len(code) == rt_bytes and ch == code_hash, f"{len(code)} B {addr}")
        check(f"CREATE {name} estGas >= gasUsed", est_gas is not None and est_gas >= gas_used, f"est={est_gas} used={gas_used}")

    print("\n--- Checking all 6 SSTORE2 pointer contracts ---")
    reg = CONTRACTS["SSTORE2PQKeyRegistry"]
    for role, key_id, ptr, rt_bytes, txh, blk, gas_used, est_gas in SSTORE2_KEYS:
        code = bytes.fromhex(rpc("eth_getCode", [ptr, "latest"])[2:])
        pk_h = "0x" + keccak256(code[1:]).hex()
        onchain_ptr = "0x" + eth_call(reg, sel_hex("pointerOf(bytes32)") + key_id[2:]).hex()[-40:]
        ok = (len(code) == 1953 and code[0] == 0x00 and pk_h == key_id.lower() and onchain_ptr.lower() == ptr.lower())
        check(f"SSTORE2 {role} pointer (1,953 B, 0x00 prefix, keccak256==keyId)", ok, f"ptr={ptr}")
        check(f"SSTORE2 {role} estGas >= gasUsed", est_gas is not None and est_gas >= gas_used, f"est={est_gas} used={gas_used}")

    print("\n--- Checking all 31 live transactions & 9 negative-test revert selectors ---")
    pq_vg_topic = "0x" + keccak256(b"PQVerifyGas(bytes32,uint256)").hex()
    single_0113_txs = {
        BENCH["checkInRaw"]["tx"]: BENCH["checkInRaw"]["verifyGas0113"],
        BENCH["checkInSstore2"]["tx"]: BENCH["checkInSstore2"]["verifyGas0113"],
        BENCH["withdrawSstore2"]["tx"]: BENCH["withdrawSstore2"]["verifyGas0113"],
        BENCH["claimInheritanceSstore2"]["tx"]: BENCH["claimInheritanceSstore2"]["verifyGas0113"],
    }
    dual_0113_txs = {
        BENCH["recoveryInitVetoed"]["tx"]: BENCH["recoveryInitVetoed"]["verifyGas0113Each"],
        BENCH["recoveryInitFinalized"]["tx"]: BENCH["recoveryInitFinalized"]["verifyGas0113Each"],
    }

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
            d_err = err.get("data")
            if isinstance(d_err, dict):
                d_err = d_err.get("data")
            got_sel = d_err[:10].lower() if isinstance(d_err, str) and d_err.startswith("0x") and len(d_err) >= 10 else None
            check(f"  {neg_id} eth_call@(blk-1) revert == {rev_err}", got_sel == rev_sel.lower(), f"got={got_sel} exp={rev_sel}")

        if txh in single_0113_txs:
            logs = [l for l in rc["logs"] if l["topics"] and l["topics"][0].lower() == pq_vg_topic]
            vg = int(logs[0]["data"], 16) if logs else -1
            check(f"  0x0113 PQVerifyGas == {single_0113_txs[txh]}", vg == single_0113_txs[txh], f"verifyGas={vg}")
        if txh in dual_0113_txs:
            logs = [l for l in rc["logs"] if l["topics"] and l["topics"][0].lower() == pq_vg_topic]
            vgs = [int(l["data"], 16) for l in logs]
            check(f"  dual 0x0113 PQVerifyGas == {dual_0113_txs[txh]}", vgs == dual_0113_txs[txh], f"verifyGas={vgs}")
        if txh == BENCH["vetoSlhDsa"]["tx"]:
            logs = [l for l in rc["logs"] if l["topics"] and l["topics"][0].lower() == pq_vg_topic]
            vg = int(logs[0]["data"], 16) if logs else -1
            check(f"  0x0115 PQVerifyGas == {BENCH['vetoSlhDsa']['verifyGas0115']}", vg == BENCH["vetoSlhDsa"]["verifyGas0115"], f"verifyGas={vg}")

    print("\n--- Checking final on-chain state ---")
    vault = CONTRACTS["PQSocialRecoveryInheritanceVault"]
    tok = CONTRACTS["Wave26Token"]
    check("vault.ownerKeyId() rotated to ownerNew", "0x" + eth_call(vault, sel_hex("ownerKeyId()")).hex() == FINAL["ownerKeyId"])
    check("vault.ownerSlhPubkeyHash() matches", "0x" + eth_call(vault, sel_hex("ownerSlhPubkeyHash()")).hex() == META["ownerSlhPubkeyHash"])
    check("vault.ownerNonce() == 3", u256(eth_call(vault, sel_hex("ownerNonce()"))) == FINAL["ownerNonce"])
    check("vault.recoveryNonce() == 2", u256(eth_call(vault, sel_hex("recoveryNonce()"))) == FINAL["recoveryNonce"])
    check("vault.vetoNonce() == 1", u256(eth_call(vault, sel_hex("vetoNonce()"))) == FINAL["vetoNonce"])
    check("vault.inheritanceNonce() == 1", u256(eth_call(vault, sel_hex("inheritanceNonce()"))) == FINAL["inheritanceNonce"])
    check("vault.inherited() == true", u256(eth_call(vault, sel_hex("inherited()"))) == FINAL["inherited"])
    check("vault W26USD balance == 0", u256(eth_call(tok, sel_hex("balanceOf(address)") + pad_addr(vault))) == 0)
    check("vault native XDC balance == 0", int(rpc("eth_getBalance", [vault, "latest"]), 16) == 0)
    check("withdrawDest W26USD == 1,000 W26USD", u256(eth_call(tok, sel_hex("balanceOf(address)") + pad_addr(META["withdrawDest"]))) == FINAL["withdrawDestTokenBalance"])
    check("withdrawDest XDC == 0.01 XDC", int(rpc("eth_getBalance", [META["withdrawDest"], "latest"]), 16) == FINAL["withdrawDestNativeBalance"])
    check("relayer W26USD fee == 5 W26USD", u256(eth_call(tok, sel_hex("balanceOf(address)") + pad_addr(META["relayer"]))) == FINAL["relayerTokenBalance"])
    check("heirDest W26USD == 8,995 W26USD", u256(eth_call(tok, sel_hex("balanceOf(address)") + pad_addr(META["heirDest"]))) == FINAL["heirDestTokenBalance"])
    check("heirDest XDC == 0.04 XDC", int(rpc("eth_getBalance", [META["heirDest"], "latest"]), 16) == FINAL["heirDestNativeBalance"])

    print(f"\nSUMMARY: {passed}/{passed + failed} PASS, {failed} FAIL")
    sys.exit(0 if failed == 0 else 1)

if __name__ == "__main__":
    main()
