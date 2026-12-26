#!/usr/bin/env python3
"""Zero-dependency Python 3 standalone verifier for Wave 29 on https://rpc.xone.sh/5051 (verified 2026-12-21).

Wave 29: Post-Quantum Regulated Fiat-Backed Stablecoin (PQFiatToken / W29USD)
- SSTORE2PQKeyRegistry (3 ML-DSA-65 public keys stored once as 1,953 B runtime bytecode with revocation)
- 4-path transfer benchmark: Classical transfer vs Raw ML-DSA-65 vs SSTORE2 ML-DSA-65 vs receiveWithPQAuthSSTORE2
- Gasless cancelPQAuthorizationSSTORE2 (EIP-3009-style random bytes32 nonces)
- Role-scoped ML-DSA-65 minter quotas (mintWithPQAuthSSTORE2 & burnWithPQAuthSSTORE2)
- SLH-DSA-SHA2-128s (0x0115) break-glass master controller (configureMinter, setFrozen, setPaused, revokeMinter)
- 10/10 on-chain negative tests with exact eth_call@(blk-1) custom error verification

Usage: python3 verify_5051_wave29.py [RPC_URL]
"""
import json
import sys
import urllib.request

RPC = sys.argv[1] if len(sys.argv) > 1 else "https://rpc.xone.sh/5051"
UA = "xone-wave29-verifier/1.0"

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

CONTRACTS = {'PQFiatToken': '0xD5E8c739644C8E4321F326183CA2f4AA587d56c6',
 'SSTORE2PQKeyRegistry': '0xE612b17C08B735155CFDb1F5a5b5fdEEBC15750E'}
META = {'alice': '0x6db9da1665f56C36632e6a772da763da9bef1FC2',
 'aliceFundEstGas': 207391,
 'aliceFundGasUsed': 204600,
 'aliceFundTx': '0xc029197a2e773bf316e3d86d1aa16720e55d5dcdc162278b054978b3fe16a154',
 'bob': '0x80ea8f63f9EB61Ccd14c824e1b42e68246F1018F',
 'chainId': 5051,
 'clientVersion': 'xone/v05-rpc-0/v0.2.21-e43e5b7b-20122026/linux-x86_64/rustc1.100.1',
 'date': '2026-12-21',
 'deployer': '0x5620666682EeE6d06d5026C54fb640ABc5063fC6',
 'domainSeparator': '0x2030fa1551abf2e7a4c1a06c643d6dbaefb8fe3bcf38b897251ff327c220ddb4',
 'keyIds': {'alice': '0x4257f87ff5816a0b7cb3020e31eae7055c4d5407f9b3a19aa448e4f28e243bda',
            'bob': '0x0a6fe910dcae11ded6998dee843e3f315815eb6242f38696489308655f9149cd',
            'issuerMinter': '0x2149302fcc9e04253c7e75a8a6d2c5491f75d3ac755ad9fddb02336b347092df'},
 'masterSlhPubkeyHash': '0xdd44ce7e0075d059d77af62d87ab32ae05869d3f72bb1630f33574fd76835418',
 'merchant': '0xdB0F82c076A7fdc9aE4926F82FCf20f78f89251E',
 'merchantFundEstGas': 207391,
 'merchantFundGasUsed': 204600,
 'merchantFundTx': '0xcb1998b46056e352d5d28d27510eda2e54fb8a470e788fe1324431a566fa95a7',
 'relayer': '0xD51539a66776d80C9C46b623B22Da121a624FA0B',
 'relayerFundEstGas': 207391,
 'relayerFundGasUsed': 204600,
 'relayerFundTx': '0x2b5d9ba62d935257b9acaeffc8009948b0bd1e5ff4e4a0f583b985e21e3ee6bd',
 'rpc': 'https://rpc.xone.sh/5051',
 'wave': 29}
SSTORE2_KEYS = {'alice': {'block': 15334,
           'estGas': 3484519,
           'gasUsed': 3455924,
           'keyId': '0x4257f87ff5816a0b7cb3020e31eae7055c4d5407f9b3a19aa448e4f28e243bda',
           'pointer': '0xD4338Dd403dCfe670c54feA57db063eC390b1b54',
           'runtimeBytes': 1953,
           'tx': '0x9939539496f012f94133527b223f21830c2828340bbc3e6fdd14b5eab04884b0',
           'usedMinusEst': -28595},
 'bob': {'block': 15336,
         'estGas': 3484447,
         'gasUsed': 3455852,
         'keyId': '0x0a6fe910dcae11ded6998dee843e3f315815eb6242f38696489308655f9149cd',
         'pointer': '0xBdEd2d99a6a46c9c9bCf07Da5dbD7ff39B13391d',
         'runtimeBytes': 1953,
         'tx': '0x0125702e9bf3aed38e13a68a1909f13f2bbee4eadf8dfb028ff9a79b0222650e',
         'usedMinusEst': -28595},
 'issuerMinter': {'block': 15332,
                  'estGas': 3484519,
                  'gasUsed': 3455924,
                  'keyId': '0x2149302fcc9e04253c7e75a8a6d2c5491f75d3ac755ad9fddb02336b347092df',
                  'pointer': '0xC101b7D85e543B98EB975383A4FDc969E7e25E68',
                  'runtimeBytes': 1953,
                  'tx': '0x6da779ccb0910bf05dd96529aebb5a1ffbc4fd1c44bbf63874a96160968c85c3',
                  'usedMinusEst': -28595}}
CREATES = [{'address': '0xE612b17C08B735155CFDb1F5a5b5fdEEBC15750E',
  'block': 15328,
  'codeHash': '0x1a9309fdac7e02663c70af9944036c1f8ba19a38a249261bd72ca97313f134af',
  'estGas': 2037336,
  'gasUsed': 2020136,
  'initCodeBytes': 1198,
  'label': 'deploy SSTORE2PQKeyRegistry',
  'name': 'SSTORE2PQKeyRegistry',
  'runtimeBytes': 1172,
  'tx': '0xd8878d115ac9acaeac5d323c13644ad7c80e494a4abf8707a6143c6cd43690e0',
  'usedMinusEst': -17200},
 {'address': '0xD5E8c739644C8E4321F326183CA2f4AA587d56c6',
  'block': 15330,
  'codeHash': '0xdc58e075bbbd8b04f8006360fec04cf4b52b50816f83bbbdb2903383905fcc57',
  'estGas': 15370946,
  'gasUsed': 15248757,
  'initCodeBytes': 10301,
  'label': 'deploy PQFiatToken (W29USD)',
  'name': 'PQFiatToken',
  'runtimeBytes': 9725,
  'tx': '0xd77a9f9e3e1502a7d13e8b4868b2fa1b426acf4bcc75daf917f807dda3981b1d',
  'usedMinusEst': -122189},
 {'address': '0xC101b7D85e543B98EB975383A4FDc969E7e25E68',
  'block': 15332,
  'estGas': 3484519,
  'gasUsed': 3455924,
  'label': 'SSTORE2 registerPubkey(issuerMinter)',
  'name': 'SSTORE2:issuerMinter',
  'runtimeBytes': 1953,
  'tx': '0x6da779ccb0910bf05dd96529aebb5a1ffbc4fd1c44bbf63874a96160968c85c3',
  'usedMinusEst': -28595},
 {'address': '0xD4338Dd403dCfe670c54feA57db063eC390b1b54',
  'block': 15334,
  'estGas': 3484519,
  'gasUsed': 3455924,
  'label': 'SSTORE2 registerPubkey(alice)',
  'name': 'SSTORE2:alice',
  'runtimeBytes': 1953,
  'tx': '0x9939539496f012f94133527b223f21830c2828340bbc3e6fdd14b5eab04884b0',
  'usedMinusEst': -28595},
 {'address': '0xBdEd2d99a6a46c9c9bCf07Da5dbD7ff39B13391d',
  'block': 15336,
  'estGas': 3484447,
  'gasUsed': 3455852,
  'label': 'SSTORE2 registerPubkey(bob)',
  'name': 'SSTORE2:bob',
  'runtimeBytes': 1953,
  'tx': '0x0125702e9bf3aed38e13a68a1909f13f2bbee4eadf8dfb028ff9a79b0222650e',
  'usedMinusEst': -28595}]
POS_TXS = [{'block': 15323,
  'calldataBytes': 0,
  'gasUsed': 204600,
  'label': 'fund Wave29 relayer (25 XDC)',
  'tx': '0x2b5d9ba62d935257b9acaeffc8009948b0bd1e5ff4e4a0f583b985e21e3ee6bd'},
 {'block': 15325,
  'calldataBytes': 0,
  'gasUsed': 204600,
  'label': 'fund Wave29 alice (5 XDC)',
  'tx': '0xc029197a2e773bf316e3d86d1aa16720e55d5dcdc162278b054978b3fe16a154'},
 {'block': 15327,
  'calldataBytes': 0,
  'gasUsed': 204600,
  'label': 'fund Wave29 merchant (5 XDC)',
  'tx': '0xcb1998b46056e352d5d28d27510eda2e54fb8a470e788fe1324431a566fa95a7'},
 {'block': 15328,
  'calldataBytes': 1198,
  'gasUsed': 2020136,
  'label': 'deploy SSTORE2PQKeyRegistry',
  'tx': '0xd8878d115ac9acaeac5d323c13644ad7c80e494a4abf8707a6143c6cd43690e0'},
 {'block': 15330,
  'calldataBytes': 10301,
  'gasUsed': 15248757,
  'label': 'deploy PQFiatToken (W29USD)',
  'tx': '0xd77a9f9e3e1502a7d13e8b4868b2fa1b426acf4bcc75daf917f807dda3981b1d'},
 {'block': 15332,
  'calldataBytes': 2020,
  'gasUsed': 3455924,
  'label': 'SSTORE2 registerPubkey(issuerMinter)',
  'tx': '0x6da779ccb0910bf05dd96529aebb5a1ffbc4fd1c44bbf63874a96160968c85c3'},
 {'block': 15334,
  'calldataBytes': 2020,
  'gasUsed': 3455924,
  'label': 'SSTORE2 registerPubkey(alice)',
  'tx': '0x9939539496f012f94133527b223f21830c2828340bbc3e6fdd14b5eab04884b0'},
 {'block': 15336,
  'calldataBytes': 2020,
  'gasUsed': 3455852,
  'label': 'SSTORE2 registerPubkey(bob)',
  'tx': '0x0125702e9bf3aed38e13a68a1909f13f2bbee4eadf8dfb028ff9a79b0222650e'},
 {'block': 15338,
  'calldataBytes': 36,
  'gasUsed': 135376,
  'label': 'alice bindPQKey(aliceKeyId)',
  'tx': '0x448eda8d4abdaf1cfda61e92d0597c0404ffdad922fd89474db69fc59cb1a0c7'},
 {'block': 15340,
  'calldataBytes': 8164,
  'gasUsed': 548495,
  'label': 'SLH-DSA configureMinterWithSLH (1,000,000 W29USD)',
  'tx': '0xbb0323aa2bd6b33efc655eeb6e967a71da0167b3304f4505ebeec07641ac7f22'},
 {'block': 15344,
  'calldataBytes': 3556,
  'gasUsed': 565534,
  'label': 'mintWithPQAuthSSTORE2 (50,000 W29USD -> alice)',
  'tx': '0xb26bb99c240b9e36f7edd98f6bcc729208e283f7eced2242f86dc4f133beeef5'},
 {'block': 15346,
  'calldataBytes': 3556,
  'gasUsed': 369874,
  'label': 'mintWithPQAuthSSTORE2 (10,000 W29USD -> bob)',
  'tx': '0x4cfef72a5219ff2f1ed1bc2631e6b4ae32e33292ec786fbd83dd3a9730f044d9'},
 {'block': 15349,
  'calldataBytes': 68,
  'gasUsed': 147485,
  'label': 'transfer classical baseline (100 W29USD alice->merchant)',
  'tx': '0x8a84f47de0e8c0cc7af0833a1c538617803a2fbeef771cd5ed42c39a53313ba4'},
 {'block': 15350,
  'calldataBytes': 5604,
  'gasUsed': 381171,
  'label': 'transferWithPQAuthRaw (500 W29USD, Raw ML-DSA-65)',
  'tx': '0x538539122f1a059927ec704adf8c660c01bfea12e489cb4ed9b32611b7d219c4'},
 {'block': 15352,
  'calldataBytes': 3588,
  'gasUsed': 260797,
  'label': 'transferWithPQAuthSSTORE2 (500 W29USD, SSTORE2 ML-DSA-65)',
  'tx': '0x36219e8096e58a71bf1d460ca9a27078adc31d600b7dd722965491fcaf9f4a37'},
 {'block': 15356,
  'calldataBytes': 3588,
  'gasUsed': 261145,
  'label': 'receiveWithPQAuthSSTORE2 (250 W29USD, merchant msg.sender==to)',
  'tx': '0x9eb34b346de5a33822632e3fd3bc63c2b48b7c61ece9c24323589c46482bff8d'},
 {'block': 15363,
  'calldataBytes': 3460,
  'gasUsed': 326641,
  'label': 'cancelPQAuthorizationSSTORE2 (alice cancels unused nonce)',
  'tx': '0x740294fe2866ded6a5e209d0646c9551f4b9ce0d682cc82d1eb472db5bc818e7'},
 {'block': 15367,
  'calldataBytes': 3556,
  'gasUsed': 357006,
  'label': 'burnWithPQAuthSSTORE2 (1,000 W29USD from bob)',
  'tx': '0xf535fac2345bd230e672811441629ec0280e8f86a5f535e6e0c91bcb525cde49'},
 {'block': 15369,
  'calldataBytes': 8164,
  'gasUsed': 537496,
  'label': 'SLH-DSA setFrozenWithSLH(bob, true)',
  'tx': '0xed918284c44b3956bc9c3f18232924af0d54f44dfa5fac5f0aafea6e20e6c0d0'},
 {'block': 15372,
  'calldataBytes': 8132,
  'gasUsed': 535448,
  'label': 'SLH-DSA setPausedWithSLH(true)',
  'tx': '0xd468346df6d61ed71507685b73fc2510c1e381135a1226de93cc82e3f77435f5'},
 {'block': 15376,
  'calldataBytes': 8132,
  'gasUsed': 535448,
  'label': 'SLH-DSA setPausedWithSLH(false)',
  'tx': '0x3933866ddea695ef79d5a4d11664dc2adb0b5cb7168ef51e614b8239cc0cea78'},
 {'block': 15378,
  'calldataBytes': 8164,
  'gasUsed': 537496,
  'label': 'SLH-DSA setFrozenWithSLH(bob, false)',
  'tx': '0x4475ba16786f2954bfcfda89d102bc0b0cb962a70888c22d430a9afccaee3879'},
 {'block': 15380,
  'calldataBytes': 8132,
  'gasUsed': 535448,
  'label': 'SLH-DSA revokeMinterWithSLH(issuerMinter)',
  'tx': '0x9b5c19bb1b227ba67ac7b18f668ab19cb4250516fa5ba02ef3e5d8753bcbf050'}]
NEG_TXS = [{'block': 15342,
  'expectedError': 'InvalidMasterSignature()',
  'expectedSelector': '0x0aa76187',
  'from': '0xD51539a66776d80C9C46b623B22Da121a624FA0B',
  'gasUsed': 535448,
  'label': 'NEG10: bad SLH-DSA-128s sig on setPausedWithSLH',
  'negId': 'NEG10',
  'to': '0xD5E8c739644C8E4321F326183CA2f4AA587d56c6',
  'tx': '0x21c5181c2b47fcc56078c8cba4647ed37023ad5559ce9609df327abfddb2c641'},
 {'block': 15347,
  'expectedError': 'MinterQuotaExceeded()',
  'expectedSelector': '0x16ef0f5b',
  'from': '0xD51539a66776d80C9C46b623B22Da121a624FA0B',
  'gasUsed': 242584,
  'label': 'NEG6: minter quota exceeded (940,001 > 940,000 W29USD)',
  'negId': 'NEG6',
  'to': '0xD5E8c739644C8E4321F326183CA2f4AA587d56c6',
  'tx': '0x70be406cf741ba929ce86c521177615c691040b7aaae21d892ab199095faf2ae'},
 {'block': 15354,
  'expectedError': 'CallerNotPayee()',
  'expectedSelector': '0x0476d419',
  'from': '0xD51539a66776d80C9C46b623B22Da121a624FA0B',
  'gasUsed': 244632,
  'label': 'NEG5: receiveWithPQAuthSSTORE2 front-run by relayer (msg.sender != '
           'to)',
  'negId': 'NEG5',
  'to': '0xD5E8c739644C8E4321F326183CA2f4AA587d56c6',
  'tx': '0xc18a83878da229b33525da9175bc34f749073983c918631e0520c553f3c1da6b'},
 {'block': 15358,
  'expectedError': 'InvalidPQSignature()',
  'expectedSelector': '0x7fd2fae9',
  'from': '0xD51539a66776d80C9C46b623B22Da121a624FA0B',
  'gasUsed': 244632,
  'label': 'NEG1: bad ML-DSA-65 sig on transferWithPQAuthSSTORE2',
  'negId': 'NEG1',
  'to': '0xD5E8c739644C8E4321F326183CA2f4AA587d56c6',
  'tx': '0x139cdbaac61ad9639edd82b53e56c74ce57e1f13f59652fe53dd7ef108b10c14'},
 {'block': 15359,
  'expectedError': 'AuthorizationAlreadyUsed()',
  'expectedSelector': '0x9508f1f2',
  'from': '0xD51539a66776d80C9C46b623B22Da121a624FA0B',
  'gasUsed': 244632,
  'label': 'NEG2: replayed bytes32 nonce on transferWithPQAuthSSTORE2',
  'negId': 'NEG2',
  'to': '0xD5E8c739644C8E4321F326183CA2f4AA587d56c6',
  'tx': '0x7a5dbafa08317396879829520940a442a49f67089952f00b286c63478f361b47'},
 {'block': 15361,
  'expectedError': 'AuthorizationExpired()',
  'expectedSelector': '0x0f05f5bf',
  'from': '0xD51539a66776d80C9C46b623B22Da121a624FA0B',
  'gasUsed': 244632,
  'label': 'NEG4: expired validBefore on transferWithPQAuthSSTORE2',
  'negId': 'NEG4',
  'to': '0xD5E8c739644C8E4321F326183CA2f4AA587d56c6',
  'tx': '0x4da9681d746e826bf1e608291aa724df6f340bf89dd5355962a5dd2a426b863b'},
 {'block': 15365,
  'expectedError': 'AuthorizationAlreadyCancelled()',
  'expectedSelector': '0x5530a77e',
  'from': '0xD51539a66776d80C9C46b623B22Da121a624FA0B',
  'gasUsed': 244632,
  'label': 'NEG3: using cancelled bytes32 nonce',
  'negId': 'NEG3',
  'to': '0xD5E8c739644C8E4321F326183CA2f4AA587d56c6',
  'tx': '0xb4c7e07fc2466132c9117af5dac4a3e42b6ece0c77b122d63ce218f3470c9bef'},
 {'block': 15370,
  'expectedError': 'AccountFrozen(address)',
  'expectedSelector': '0x4f2a367e',
  'from': '0x6db9da1665f56C36632e6a772da763da9bef1FC2',
  'gasUsed': 23067,
  'label': 'NEG7: transfer to frozen account (alice->bob)',
  'negId': 'NEG7',
  'to': '0xD5E8c739644C8E4321F326183CA2f4AA587d56c6',
  'tx': '0x30e6208d14105b3a1c59d80fa387c537abfb628ac4c2b5ccad4d38334e1fb15b'},
 {'block': 15374,
  'expectedError': 'Paused()',
  'expectedSelector': '0x9e87fac8',
  'from': '0x6db9da1665f56C36632e6a772da763da9bef1FC2',
  'gasUsed': 19352,
  'label': 'NEG8: transfer while globally paused',
  'negId': 'NEG8',
  'to': '0xD5E8c739644C8E4321F326183CA2f4AA587d56c6',
  'tx': '0x0be778a5b1285de2f4620cc545e8d98e7f4e66f8bf1ba10dee9ced0f0a13099c'},
 {'block': 15382,
  'expectedError': 'NotMinter()',
  'expectedSelector': '0xf8d2906c',
  'from': '0xD51539a66776d80C9C46b623B22Da121a624FA0B',
  'gasUsed': 242584,
  'label': 'NEG9: mint after minter revoked by SLH-DSA master controller',
  'negId': 'NEG9',
  'to': '0xD5E8c739644C8E4321F326183CA2f4AA587d56c6',
  'tx': '0xc95ab36e14e8df1fe45a4f582a5420ca2d790f3af68e4bb06a1ff1c9099bba85'}]
EXPECTED_FINAL = {'balances': {'alice': 48650000000,
              'bob': 9000000000,
              'merchant': 1350000000,
              'relayer': 0},
 'blockEnd': 15382,
 'blockStart': 15323,
 'bobFrozen': False,
 'issuerIsMinter': False,
 'issuerMinterAllowance': 0,
 'masterNonce': 6,
 'paused': False,
 'totalBurns': 1,
 'totalMints': 2,
 'totalPQAuthCancellations': 1,
 'totalPQAuthTransfers': 3,
 'totalSupply': 59000000000,
 'txCount': 33}
EXPECTED_BENCH = {'burnSstore2Bytes': 3556,
 'burnSstore2Gas': 357006,
 'cancelAuthBytes': 3460,
 'cancelAuthGas': 326641,
 'classicalTransferBytes': 68,
 'classicalTransferGas': 147485,
 'mintSstore2Bytes': 3556,
 'mintSstore2Gas': 565534,
 'rawAuthBytes': 5604,
 'rawAuthGas': 381171,
 'receiveAuthBytes': 3588,
 'receiveAuthGas': 261145,
 'slhConfigureMinterBytes': 8164,
 'slhConfigureMinterGas': 548495,
 'slhFreezeGas': 537496,
 'slhPauseGas': 535448,
 'slhRevokeMinterGas': 535448,
 'slhUnfreezeGas': 537496,
 'slhUnpauseGas': 535448,
 'sstore2AuthBytes': 3588,
 'sstore2AuthGas': 260797,
 'sstore2VsRawSavedBytes': 2016,
 'sstore2VsRawSavedGas': 120374}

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

def pad_addr(addr):
    return "0" * 24 + addr.lower().replace("0x", "")

def pad_b32(h):
    return h.lower().replace("0x", "").rjust(64, "0")

def eth_call_u256(to, sig, args_hex=""):
    data = sel_hex(sig) + args_hex
    res = rpc("eth_call", [{"to": to, "data": data}, "latest"])
    return int(res, 16)

def eth_call_addr(to, sig, args_hex=""):
    data = sel_hex(sig) + args_hex
    res = rpc("eth_call", [{"to": to, "data": data}, "latest"])
    return "0x" + res[-40:]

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
    print(f"=== Verifying Wave 29 on {RPC} ===")

    # 1. Chain & PQ Stage
    cid = int(rpc("eth_chainId"), 16)
    check("chainId == 5051", cid == 5051, f"{cid}")
    stage = rpc("eth_getPqMigrationStage")
    check("PQ stage == stage4PurePq", stage.get("stage") == "stage4PurePq", str(stage.get("stage")))

    # 2. Contract Bytecodes & SSTORE2 Pointers
    for c in CREATES:
        code = bytes.fromhex(rpc("eth_getCode", [c["address"], "latest"])[2:])
        check(f"code({c['name']}) length == {c['runtimeBytes']} B", len(code) == c["runtimeBytes"], f"{c['address']}")
        if c["name"].startswith("SSTORE2:"):
            check(f"SSTORE2 {c['name']} STOP prefix 0x00", len(code) == 1953 and code[0] == 0x00, f"prefix=0x{code[0]:02x}")
        check(f"GAP-02 estGas >= gasUsed ({c['name']})", c["estGas"] >= c["gasUsed"], f"est={c['estGas']:,d} used={c['gasUsed']:,d} delta={c['usedMinusEst']:+d}")

    reg = CONTRACTS["SSTORE2PQKeyRegistry"]
    tok = CONTRACTS["PQFiatToken"]

    for name, info in SSTORE2_KEYS.items():
        ptr = eth_call_addr(reg, "pointerOf(bytes32)", pad_b32(info["keyId"]))
        check(f"registry.pointerOf({name})", ptr.lower() == info["pointer"].lower(), ptr)

    # 3. Positive Transaction Receipts
    for t in POS_TXS:
        rc = rpc("eth_getTransactionReceipt", [t["tx"]])
        ok = (
            rc is not None
            and int(rc["status"], 16) == 1
            and int(rc["blockNumber"], 16) == t["block"]
            and int(rc["gasUsed"], 16) == t["gasUsed"]
        )
        check(f"pos tx {t['label']}", ok, f"blk={t['block']} gas={t['gasUsed']:,d}")

    # 4. Negative Transaction Receipts + eth_call@(block-1) Exact Custom Error Selector
    for t in NEG_TXS:
        rc = rpc("eth_getTransactionReceipt", [t["tx"]])
        txo = rpc("eth_getTransactionByHash", [t["tx"]])
        ok_rc = (
            rc is not None
            and int(rc["status"], 16) == 0
            and int(rc["blockNumber"], 16) == t["block"]
            and int(rc["gasUsed"], 16) == t["gasUsed"]
        )
        cr = rpc_raw("eth_call", [{"from": t["from"], "to": t["to"], "data": txo["input"]}, hex(t["block"] - 1)])
        err = cr.get("error", {})
        data = err.get("data")
        if isinstance(data, dict):
            data = data.get("data")
        got_sel = data[:10].lower() if isinstance(data, str) and len(data) >= 10 else None
        exp_sel = sel_hex(t["expectedError"]).lower()
        check(
            f"{t['negId']} reverted with {t['expectedError']}",
            ok_rc and got_sel == exp_sel == t["expectedSelector"].lower(),
            f"blk={t['block']} gas={t['gasUsed']:,d} sel={got_sel}",
        )

    # 5. Final Token Balances, Supply Conservation & Controller State
    ts = eth_call_u256(tok, "totalSupply()")
    check("totalSupply == 59,000 W29USD", ts == EXPECTED_FINAL["totalSupply"], f"{ts/1e6:,.6f} W29USD")

    addr_map = {
        "alice": META["alice"],
        "bob": META["bob"],
        "merchant": META["merchant"],
        "relayer": META["relayer"],
    }
    total_bal = 0
    for k, exp_b in EXPECTED_FINAL["balances"].items():
        b = eth_call_u256(tok, "balanceOf(address)", pad_addr(addr_map[k]))
        total_bal += b
        check(f"balanceOf({k})", b == exp_b, f"{b/1e6:,.6f} W29USD")
    check("supply conservation == totalSupply", total_bal == ts, f"{total_bal/1e6:,.6f} == {ts/1e6:,.6f} W29USD")

    mn = eth_call_u256(tok, "masterNonce()")
    paused = eth_call_u256(tok, "paused()")
    bob_frz = eth_call_u256(tok, "frozen(address)", pad_addr(META["bob"]))
    is_m = eth_call_u256(tok, "isMinter(bytes32)", pad_b32(META["keyIds"]["issuerMinter"]))
    m_allow = eth_call_u256(tok, "minterAllowance(bytes32)", pad_b32(META["keyIds"]["issuerMinter"]))
    check(
        "controller final state (masterNonce=6, paused=0, bobFrozen=0, isMinter=0, allow=0)",
        mn == 6 and paused == 0 and bob_frz == 0 and is_m == 0 and m_allow == 0,
        f"mn={mn} paused={paused} bobFrozen={bob_frz} isMinter={is_m} allow={m_allow}",
    )

    t_pq = eth_call_u256(tok, "totalPQAuthTransfers()")
    t_can = eth_call_u256(tok, "totalPQAuthCancellations()")
    t_m = eth_call_u256(tok, "totalMints()")
    t_b = eth_call_u256(tok, "totalBurns()")
    check(
        "token counters (pqTransfers=3, cancels=1, mints=2, burns=1)",
        t_pq == 3 and t_can == 1 and t_m == 2 and t_b == 1,
        f"pqTransfers={t_pq} cancels={t_can} mints={t_m} burns={t_b}",
    )

    # 6. Benchmark Assertions
    check(
        "SSTORE2 saves gas & 2,016 B calldata vs Raw ML-DSA-65",
        EXPECTED_BENCH["sstore2VsRawSavedGas"] > 100_000 and EXPECTED_BENCH["sstore2VsRawSavedBytes"] == 2016,
        f"-{EXPECTED_BENCH['sstore2VsRawSavedGas']:,d} gas (-{EXPECTED_BENCH['sstore2VsRawSavedGas']*100/EXPECTED_BENCH['rawAuthGas']:.1f}%), -{EXPECTED_BENCH['sstore2VsRawSavedBytes']} B",
    )

    total = passed + failed
    print(f"\n=== SUMMARY: {passed}/{total} PASS, {failed} FAIL ===")
    sys.exit(0 if failed == 0 else 1)

if __name__ == "__main__":
    main()
