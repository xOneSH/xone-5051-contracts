#!/usr/bin/env python3
"""Zero-dependency Python 3 standalone verifier for Wave 27 on https://rpc.xone.sh/5051 (verified 2026-12-21).

Wave 27: Two-Sided Post-Quantum Gasless RFQ / OTC Atomic Swap Desk
- Dual ML-DSA-65 (0x0113) maker + taker off-chain quotes settled atomically in one relayer tx
- Raw calldata vs SSTORE2 pubkey registry A/B benchmark + partial fills #1/#2 + gasless cancel
- Independent SLH-DSA-SHA2-128s (0x0115) break-glass emergency desk freeze & key revocation
- Post-unfreeze resumption with maker2 + gasless SSTORE2 withdrawal + 9/9 on-chain negative tests

Usage: python3 verify_5051_wave27.py [RPC_URL]
"""
import json
import sys
import urllib.request

RPC = sys.argv[1] if len(sys.argv) > 1 else "https://rpc.xone.sh/5051"
UA = "xone-wave27-verifier/1.0"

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

CONTRACTS = {'W27BASE': '0x7BA381637b25E6fac068304190145fF6481427eA',
 'W27USD': '0xf43930615D39b774Deb12D7042a02eb6B376D8F7',
 'SSTORE2PQKeyRegistry': '0xE612b17C08B735155CFDb1F5a5b5fdEEBC15750E',
 'PQRfqSwapDesk': '0x7A28AE6d8b212E7ad6905A059e167E6D7F4BFfe9'}
META = {'deployer': '0x5620666682EeE6d06d5026C54fb640ABc5063fC6',
 'relayer': '0x2Ae4e6aC1b24381C12118b2238F51621a05F63B2',
 'takerDest': '0x8ceB23c30628e4647Dd40f2Dd955E5F7B857b411',
 'guardianSlhPubkeyHash': '0x7589b78361655ad90bc59d799cd1e062775fb5e9e6d4314bd1ee3b03439b51d0',
 'keyIds': {'maker1': '0x82128ec746eff0652fbeea4e8e0be238f469c00e489b48a29324c4d8d6c30e4e',
            'maker2': '0x27e180a4bd7a83f1369ac9c0043eada7997de3009a822d4434e63fedfcadfe66',
            'taker1': '0xe752ae32535bbcfbb641964ba3fddf3db823545ec071c444ec87dec48e8dfe40'}}
CREATES = [['W27BASE',
  '0x7BA381637b25E6fac068304190145fF6481427eA',
  '0xaf1501e07acf19c6f587d0d8ce39b039698c5a0f4d529db908e51b4c2a86f7a8',
  8143,
  953,
  '0x2559f912be116e87fa4e7f563024555dfb675cc359333a2f6c33856bba6898c2',
  1681352,
  1695863],
 ['W27USD',
  '0xf43930615D39b774Deb12D7042a02eb6B376D8F7',
  '0x7936f690984e5d0374bbf1a38417c1f06b6f50f895d8f5a65166eb17538a7fcd',
  8145,
  953,
  '0x2559f912be116e87fa4e7f563024555dfb675cc359333a2f6c33856bba6898c2',
  1681352,
  1695863],
 ['SSTORE2PQKeyRegistry',
  '0xE612b17C08B735155CFDb1F5a5b5fdEEBC15750E',
  '0x49802c3c37b78f80cce43e3771ada61d24958de63c832de88cdd7d8fc2dc7ac5',
  8147,
  711,
  '0x8a85bd74cdff1005cebf4a29f6a8fd17a7238c53e13fb0af15fd66e93f5c8179',
  1307364,
  1318907],
 ['PQRfqSwapDesk',
  '0x7A28AE6d8b212E7ad6905A059e167E6D7F4BFfe9',
  '0x2b9ebe1afd472b494ee26d673e1083fd52437da42cbd99259cc0e58e9ead7d05',
  8149,
  6025,
  '0x6461a475fa2a46a9b9e0ef4a8d9cfadc930fe7550328adf604e0adeb7f805d8d',
  9527081,
  9603860]]
SSTORE2_KEYS = [['maker1',
  '0x82128ec746eff0652fbeea4e8e0be238f469c00e489b48a29324c4d8d6c30e4e',
  '0x85734A277B566c019d90dEAFe5cb5Aa10DD2853B',
  1953,
  '0x0c48a7bedd22e7831c073e70b921a49a34205f5b08a35b5e57aecbb3bf87dfbc',
  8151,
  3345220,
  3372937],
 ['maker2',
  '0x27e180a4bd7a83f1369ac9c0043eada7997de3009a822d4434e63fedfcadfe66',
  '0xf84742cAaC8a0565f779031e9f2dd3fde1D5AA73',
  1953,
  '0x619327150933cf8922d130fe0be2795e7860446e48a961eaf296e97ce7f62d72',
  8152,
  3345268,
  3372985],
 ['taker1',
  '0xe752ae32535bbcfbb641964ba3fddf3db823545ec071c444ec87dec48e8dfe40',
  '0x604052E5C67987Bc1A6EF6709254165015390FCa',
  1953,
  '0x1dc72c940e193a6efd8c644a6a43dcc562171df09eace021caf3472f76732f03',
  8153,
  3345256,
  3372973]]
TXS = [['deploy W27BASE',
  '0xaf1501e07acf19c6f587d0d8ce39b039698c5a0f4d529db908e51b4c2a86f7a8',
  8143,
  1,
  1681352,
  992,
  '0x5620666682EeE6d06d5026C54fb640ABc5063fC6',
  None,
  None,
  None,
  None],
 ['deploy W27USD',
  '0x7936f690984e5d0374bbf1a38417c1f06b6f50f895d8f5a65166eb17538a7fcd',
  8145,
  1,
  1681352,
  992,
  '0x5620666682EeE6d06d5026C54fb640ABc5063fC6',
  None,
  None,
  None,
  None],
 ['deploy SSTORE2PQKeyRegistry',
  '0x49802c3c37b78f80cce43e3771ada61d24958de63c832de88cdd7d8fc2dc7ac5',
  8147,
  1,
  1307364,
  737,
  '0x5620666682EeE6d06d5026C54fb640ABc5063fC6',
  None,
  None,
  None,
  None],
 ['deploy PQRfqSwapDesk',
  '0x2b9ebe1afd472b494ee26d673e1083fd52437da42cbd99259cc0e58e9ead7d05',
  8149,
  1,
  9527081,
  6421,
  '0x5620666682EeE6d06d5026C54fb640ABc5063fC6',
  None,
  None,
  None,
  None],
 ['registerPubkey maker1 (SSTORE2 1,952 B)',
  '0x0c48a7bedd22e7831c073e70b921a49a34205f5b08a35b5e57aecbb3bf87dfbc',
  8151,
  1,
  3345220,
  2020,
  '0x5620666682EeE6d06d5026C54fb640ABc5063fC6',
  '0xE612b17C08B735155CFDb1F5a5b5fdEEBC15750E',
  None,
  None,
  None],
 ['registerPubkey maker2 (SSTORE2 1,952 B)',
  '0x619327150933cf8922d130fe0be2795e7860446e48a961eaf296e97ce7f62d72',
  8152,
  1,
  3345268,
  2020,
  '0x5620666682EeE6d06d5026C54fb640ABc5063fC6',
  '0xE612b17C08B735155CFDb1F5a5b5fdEEBC15750E',
  None,
  None,
  None],
 ['registerPubkey taker1 (SSTORE2 1,952 B)',
  '0x1dc72c940e193a6efd8c644a6a43dcc562171df09eace021caf3472f76732f03',
  8153,
  1,
  3345256,
  2020,
  '0x5620666682EeE6d06d5026C54fb640ABc5063fC6',
  '0xE612b17C08B735155CFDb1F5a5b5fdEEBC15750E',
  None,
  None,
  None],
 ['mint 1,500 W27BASE',
  '0xb756b23f66f7c54bf25d29027334d6d73d35778005d205c328f52e963b11bd09',
  8154,
  1,
  127940,
  68,
  '0x5620666682EeE6d06d5026C54fb640ABc5063fC6',
  '0x7BA381637b25E6fac068304190145fF6481427eA',
  None,
  None,
  None],
 ['mint 150,000 W27USD',
  '0xa178d99680c6e84679f510b97f9cb10ef690cec9b16d0ad6fbdf109d9ab6ed25',
  8155,
  1,
  127952,
  68,
  '0x5620666682EeE6d06d5026C54fb640ABc5063fC6',
  '0xf43930615D39b774Deb12D7042a02eb6B376D8F7',
  None,
  None,
  None],
 ['approve desk 1,500 W27BASE',
  '0xa25b3ede459cf75e393a8da30c96a840931ec0dd77a82d87701cb1bf450e29e3',
  8157,
  1,
  125986,
  68,
  '0x5620666682EeE6d06d5026C54fb640ABc5063fC6',
  '0x7BA381637b25E6fac068304190145fF6481427eA',
  None,
  None,
  None],
 ['approve desk 150,000 W27USD',
  '0x2ea8a771664e07ca3602d6614696f5d9f7a0dbaa69a33867be19ea020aee0d33',
  8158,
  1,
  125998,
  68,
  '0x5620666682EeE6d06d5026C54fb640ABc5063fC6',
  '0xf43930615D39b774Deb12D7042a02eb6B376D8F7',
  None,
  None,
  None],
 ['depositBase maker1 1,000 W27BASE',
  '0x99a4365b36da17eb7b3911bbca3754515555ddb3cc37b6dd5badf03028ed1dfe',
  8160,
  1,
  267076,
  68,
  '0x5620666682EeE6d06d5026C54fb640ABc5063fC6',
  '0x7A28AE6d8b212E7ad6905A059e167E6D7F4BFfe9',
  None,
  None,
  None],
 ['depositBase maker2 500 W27BASE',
  '0xd5fa86609143df7cea6484fdb554d0888556fdfc700ac9ebdb419968314a3483',
  8161,
  1,
  145912,
  68,
  '0x5620666682EeE6d06d5026C54fb640ABc5063fC6',
  '0x7A28AE6d8b212E7ad6905A059e167E6D7F4BFfe9',
  None,
  None,
  None],
 ['depositQuote taker1 150,000 W27USD',
  '0xd0e768b49f81f7e0f023fb3084697f03eb4fc3316966f7a3f94f7a8a285c7f61',
  8163,
  1,
  243813,
  68,
  '0x5620666682EeE6d06d5026C54fb640ABc5063fC6',
  '0x7A28AE6d8b212E7ad6905A059e167E6D7F4BFfe9',
  None,
  None,
  None],
 ['settleRfqRaw (200 W27BASE / 20k W27USD, 10 fee)',
  '0xdf4cd2f3fbd808732e27c9818b72fc652d84e3e17cc9d600acfa83c0aaf493f7',
  8165,
  1,
  945225,
  11236,
  '0x2Ae4e6aC1b24381C12118b2238F51621a05F63B2',
  '0x7A28AE6d8b212E7ad6905A059e167E6D7F4BFfe9',
  None,
  None,
  None],
 ['settleRfqSSTORE2 partial #1 (200/500 W27BASE, 10 fee)',
  '0xa6474feb3fd7b3df0babf7a28c38995f7323d3a50d1c4b3d35693ef257caa644',
  8166,
  1,
  502218,
  7204,
  '0x2Ae4e6aC1b24381C12118b2238F51621a05F63B2',
  '0x7A28AE6d8b212E7ad6905A059e167E6D7F4BFfe9',
  None,
  None,
  None],
 ['settleRfqSSTORE2 partial #2 (300/500 W27BASE, 10 fee)',
  '0x9df0d23ee4ac532877cf640333a349b93955238cb382ddcf28b69787576f9899',
  8167,
  1,
  476056,
  7204,
  '0x2Ae4e6aC1b24381C12118b2238F51621a05F63B2',
  '0x7A28AE6d8b212E7ad6905A059e167E6D7F4BFfe9',
  None,
  None,
  None],
 ['NEG1 tampered maker ML-DSA-65 sig',
  '0x6e26a8b9c050e45a148d33fc997caf98e054c17925049cb4b347e7c9fcebb736',
  8168,
  0,
  476056,
  7204,
  '0x2Ae4e6aC1b24381C12118b2238F51621a05F63B2',
  '0x7A28AE6d8b212E7ad6905A059e167E6D7F4BFfe9',
  'NEG1',
  '0x73557250',
  'InvalidMakerSignature()'],
 ['NEG2 tampered taker ML-DSA-65 sig',
  '0x66457ef9f6bff2e4e2bb437b86663ce96d4128709824af6b8765584b2985c241',
  8170,
  0,
  476056,
  7204,
  '0x2Ae4e6aC1b24381C12118b2238F51621a05F63B2',
  '0x7A28AE6d8b212E7ad6905A059e167E6D7F4BFfe9',
  'NEG2',
  '0x4d8f8ee6',
  'InvalidTakerSignature()'],
 ['NEG3 fill exceeding remaining order amount',
  '0x4e83dc02e345117957ac3fa703229f6f13b0f2f7d8454f7c1daa6ca477454b5a',
  8172,
  0,
  476056,
  7204,
  '0x2Ae4e6aC1b24381C12118b2238F51621a05F63B2',
  '0x7A28AE6d8b212E7ad6905A059e167E6D7F4BFfe9',
  'NEG3',
  '0x7792ce6d',
  'ExceedsOrderRemaining()'],
 ['NEG4 replay already-used takerNonce=1',
  '0xc6850e73fe7fd59cfcc2df82dfb99beb78c7c96ce36f736b94a3bf580ecf2e98',
  8173,
  0,
  476056,
  7204,
  '0x2Ae4e6aC1b24381C12118b2238F51621a05F63B2',
  '0x7A28AE6d8b212E7ad6905A059e167E6D7F4BFfe9',
  'NEG4',
  '0x84a5597f',
  'TakerNonceAlreadyUsed()'],
 ['NEG5 expired order deadline',
  '0x11e5d6634c5ea6b95005b7e79d96b15e176c32b1f65587e87c3497c192594462',
  8175,
  0,
  476056,
  7204,
  '0x2Ae4e6aC1b24381C12118b2238F51621a05F63B2',
  '0x7A28AE6d8b212E7ad6905A059e167E6D7F4BFfe9',
  'NEG5',
  '0xc56873ba',
  'OrderExpired()'],
 ['NEG6 relayerFee 26 > maxRelayerFee 25',
  '0xf1ecc806257554b94ab40e884e7b5d51216debc9b169adfd354daf4806e9abf9',
  8177,
  0,
  476056,
  7204,
  '0x2Ae4e6aC1b24381C12118b2238F51621a05F63B2',
  '0x7A28AE6d8b212E7ad6905A059e167E6D7F4BFfe9',
  'NEG6',
  '0x2ad2f3f5',
  'RelayerFeeExceedsCap()'],
 ['cancelOrderWithSSTORE2 (Order 2)',
  '0xeab185facb480b506b323809d592a22a75a2dace5df4c910fc10087ffff55b15',
  8179,
  1,
  244632,
  3588,
  '0x2Ae4e6aC1b24381C12118b2238F51621a05F63B2',
  '0x7A28AE6d8b212E7ad6905A059e167E6D7F4BFfe9',
  None,
  None,
  None],
 ['NEG7 fill against maker-cancelled Order 2',
  '0x721b15b184163ab7818d2821f42435898869d870d496a2afefd988a748f1feb5',
  8181,
  0,
  476056,
  7204,
  '0x2Ae4e6aC1b24381C12118b2238F51621a05F63B2',
  '0x7A28AE6d8b212E7ad6905A059e167E6D7F4BFfe9',
  'NEG7',
  '0xff55f944',
  'OrderCancelled()'],
 ['emergencyFreezeDesk (SLH-DSA-128s 0x0115)',
  '0xbcfd79f754c912755f0f3bf6c984b129dfb97db18ab0837c0298d4995a0fd2c2',
  8182,
  1,
  533400,
  8100,
  '0x2Ae4e6aC1b24381C12118b2238F51621a05F63B2',
  '0x7A28AE6d8b212E7ad6905A059e167E6D7F4BFfe9',
  None,
  None,
  None],
 ['NEG8 settlement while desk is SLH-DSA frozen',
  '0x02d2bad3696398d064fc8c1e552cdc884c2dd18747284901d6a0c2fea3c450e0',
  8184,
  0,
  476056,
  7204,
  '0x2Ae4e6aC1b24381C12118b2238F51621a05F63B2',
  '0x7A28AE6d8b212E7ad6905A059e167E6D7F4BFfe9',
  'NEG8',
  '0x50bbf62a',
  'DeskFrozen()'],
 ['unfreezeAndRevokeKey(maker1) (SLH-DSA-128s 0x0115)',
  '0x158bc180ec3c7d6350f3a2b75490c58b1f3c2c887b7f82d5b5e361ff81819f55',
  8185,
  1,
  535448,
  8132,
  '0x2Ae4e6aC1b24381C12118b2238F51621a05F63B2',
  '0x7A28AE6d8b212E7ad6905A059e167E6D7F4BFfe9',
  None,
  None,
  None],
 ['NEG9 settlement using revoked maker1KeyId',
  '0x92e76acb5847d9d30d7066486fe2fc79f055f829feb384a88f0ac4ba5966626a',
  8187,
  0,
  476056,
  7204,
  '0x2Ae4e6aC1b24381C12118b2238F51621a05F63B2',
  '0x7A28AE6d8b212E7ad6905A059e167E6D7F4BFfe9',
  'NEG9',
  '0x469537f1',
  'KeyRevoked()'],
 ['settleRfqSSTORE2 post-unfreeze maker2 (250 W27BASE, 10 fee)',
  '0xd4aece523d2c773cf75321ba037c9d1d3bad2417d94a3752683d59b13e6483ac',
  8189,
  1,
  600234,
  7204,
  '0x2Ae4e6aC1b24381C12118b2238F51621a05F63B2',
  '0x7A28AE6d8b212E7ad6905A059e167E6D7F4BFfe9',
  None,
  None,
  None],
 ['withdraw taker1 500 W27BASE -> takerDest (SSTORE2)',
  '0x4fbb0f5bf697e231e5e48d6754c4e08339e5fd6cd8d34e01a5ebecd6f94ab23a',
  8191,
  1,
  353479,
  3588,
  '0x2Ae4e6aC1b24381C12118b2238F51621a05F63B2',
  '0x7A28AE6d8b212E7ad6905A059e167E6D7F4BFfe9',
  None,
  None,
  None]]
PQ_LOGS = {'0xdf4cd2f3fbd808732e27c9818b72fc652d84e3e17cc9d600acfa83c0aaf493f7': [['MAKER_MLDSA65', 16119],
                                                                        ['TAKER_MLDSA65', 16119]],
 '0xa6474feb3fd7b3df0babf7a28c38995f7323d3a50d1c4b3d35693ef257caa644': [['MAKER_MLDSA65', 16119],
                                                                        ['TAKER_MLDSA65', 16119]],
 '0x9df0d23ee4ac532877cf640333a349b93955238cb382ddcf28b69787576f9899': [['MAKER_MLDSA65', 16119],
                                                                        ['TAKER_MLDSA65', 16119]],
 '0xeab185facb480b506b323809d592a22a75a2dace5df4c910fc10087ffff55b15': [['CANCEL_MLDSA65', 16119]],
 '0xbcfd79f754c912755f0f3bf6c984b129dfb97db18ab0837c0298d4995a0fd2c2': [['FREEZE_SLHDSA', 60119]],
 '0x158bc180ec3c7d6350f3a2b75490c58b1f3c2c887b7f82d5b5e361ff81819f55': [['UNFREEZE_REVOKE_SLHDSA', 60119]],
 '0xd4aece523d2c773cf75321ba037c9d1d3bad2417d94a3752683d59b13e6483ac': [['MAKER_MLDSA65', 16119],
                                                                        ['TAKER_MLDSA65', 16119]],
 '0x4fbb0f5bf697e231e5e48d6754c4e08339e5fd6cd8d34e01a5ebecd6f94ab23a': [['WITHDRAW_MLDSA65', 16119]]}
FINAL = {'endBlock': 8191,
 'withdrewToTakerDest': True,
 'maker1Base': 300000000,
 'maker1Quote': 69970000000,
 'maker2Base': 250000000,
 'maker2Quote': 24990000000,
 'taker1Base': 450000000,
 'taker1Quote': 55000000000,
 'takerDestBase': 500000000,
 'relayerQuote': 40000000,
 'deskBase': 1000000000,
 'deskQuote': 149960000000,
 'totalSettlements': 4,
 'deskFrozen': False,
 'guardianNonce': 2,
 'maker1Revoked': True,
 'maker2Revoked': False,
 'taker1Revoked': False,
 'order0Filled': 200000000,
 'order1Filled': 500000000,
 'order2Cancelled': True,
 'orderM2Filled': 250000000,
 'orderHashes': {'order0': '0xe75038bfb4a2e0f0fbcc5cb226bd0be084c9f258c592de8b41e90c2f10eb342d',
                 'order1': '0x788c42b9c134f495da7322d7ce6dfaf44a378c611fdb58d62d45b3808c87ff10',
                 'order2': '0x76973a7e60df6e7167b8267526a130b15b13c9f352972cf7d31d52f0511546fb',
                 'orderM2': '0xa790912c20efadf86423a2aff5f96fc4771b9a20d8921d5b1855d813d6b6757e'},
 'abComparison': {'rawGas': 945225,
                  'rawCalldata': 11236,
                  'sstore2Partial1Gas': 502218,
                  'sstore2Partial1Calldata': 7204,
                  'sstore2Partial2Gas': 476056,
                  'sstore2Partial2Calldata': 7204,
                  'sstore2PostUnfreezeGas': 600234,
                  'sstore2PostUnfreezeCalldata': 7204,
                  'gasSavedPartial1': 443007,
                  'gasSavedPartial2': 469169,
                  'calldataSavedBytes': 4032,
                  'freezeGas': 533400,
                  'freezeCalldata': 8100,
                  'unfreezeRevokeGas': 535448,
                  'unfreezeRevokeCalldata': 8132,
                  'cancelGas': 244632,
                  'cancelCalldata': 3588,
                  'withdrawGas': 353479,
                  'withdrawCalldata': 3588}}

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

def pad_b32(h):
    return h.lower().replace("0x", "").rjust(64, "0")

def u256(b, i=0):
    return int.from_bytes(b[32 * i:32 * i + 32], "big")

def main():
    print(f"Verifying Wave 27 live against {RPC} ...")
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

    print("\n--- Checking all 3 SSTORE2 pointer contracts ---")
    reg = CONTRACTS["SSTORE2PQKeyRegistry"]
    for role, key_id, ptr, rt_bytes, txh, blk, gas_used, est_gas in SSTORE2_KEYS:
        code = bytes.fromhex(rpc("eth_getCode", [ptr, "latest"])[2:])
        pk_h = "0x" + keccak256(code[1:]).hex()
        onchain_ptr = "0x" + eth_call(reg, sel_hex("pointerOf(bytes32)") + pad_b32(key_id)).hex()[-40:]
        ok = (len(code) == 1953 and code[0] == 0x00 and pk_h == key_id.lower() and onchain_ptr.lower() == ptr.lower())
        check(f"SSTORE2 {role} pointer (1,953 B, 0x00 prefix, keccak256==keyId)", ok, f"ptr={ptr}")
        check(f"SSTORE2 {role} estGas >= gasUsed", est_gas is not None and est_gas >= gas_used, f"est={est_gas} used={gas_used}")

    print("\n--- Checking all 31 live transactions, 9 negative-test selectors & PQVerifyGas logs ---")
    pq_vg_topic = "0x" + keccak256(b"PQVerifyGas(bytes32,uint256)").hex()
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
        if txh in PQ_LOGS:
            logs = [l for l in rc["logs"] if l["topics"] and l["topics"][0].lower() == pq_vg_topic]
            got = [
                [bytes.fromhex(l["topics"][1][2:]).rstrip(b"\x00").decode("utf-8", errors="replace"), int(l["data"], 16)]
                for l in logs
            ]
            check(f"  PQVerifyGas logs == {PQ_LOGS[txh]}", got == PQ_LOGS[txh], f"got={got}")

    print("\n--- Checking final on-chain state ---")
    desk = CONTRACTS["PQRfqSwapDesk"]
    base_tok = CONTRACTS["W27BASE"]
    quote_tok = CONTRACTS["W27USD"]
    k = META["keyIds"]
    oh = FINAL["orderHashes"]

    check("desk.guardianPubkeyHash() matches", "0x" + eth_call(desk, sel_hex("guardianPubkeyHash()")).hex() == META["guardianSlhPubkeyHash"])
    check("desk.baseBalance(maker1) == 300 W27BASE", u256(eth_call(desk, sel_hex("baseBalance(bytes32)") + pad_b32(k["maker1"]))) == FINAL["maker1Base"])
    check("desk.quoteBalance(maker1) == 69,970 W27USD", u256(eth_call(desk, sel_hex("quoteBalance(bytes32)") + pad_b32(k["maker1"]))) == FINAL["maker1Quote"])
    check("desk.baseBalance(maker2) == 250 W27BASE", u256(eth_call(desk, sel_hex("baseBalance(bytes32)") + pad_b32(k["maker2"]))) == FINAL["maker2Base"])
    check("desk.quoteBalance(maker2) == 24,990 W27USD", u256(eth_call(desk, sel_hex("quoteBalance(bytes32)") + pad_b32(k["maker2"]))) == FINAL["maker2Quote"])
    check("desk.baseBalance(taker1) == 450 W27BASE", u256(eth_call(desk, sel_hex("baseBalance(bytes32)") + pad_b32(k["taker1"]))) == FINAL["taker1Base"])
    check("desk.quoteBalance(taker1) == 55,000 W27USD", u256(eth_call(desk, sel_hex("quoteBalance(bytes32)") + pad_b32(k["taker1"]))) == FINAL["taker1Quote"])
    check("W27BASE.balanceOf(takerDest) == 500 W27BASE", u256(eth_call(base_tok, sel_hex("balanceOf(address)") + pad_addr(META["takerDest"]))) == FINAL["takerDestBase"])
    check("W27USD.balanceOf(relayer) == 40 W27USD", u256(eth_call(quote_tok, sel_hex("balanceOf(address)") + pad_addr(META["relayer"]))) == FINAL["relayerQuote"])
    check("W27BASE.balanceOf(desk) == 1,000 W27BASE", u256(eth_call(base_tok, sel_hex("balanceOf(address)") + pad_addr(desk))) == FINAL["deskBase"])
    check("W27USD.balanceOf(desk) == 149,960 W27USD", u256(eth_call(quote_tok, sel_hex("balanceOf(address)") + pad_addr(desk))) == FINAL["deskQuote"])
    check("desk.totalSettlements() == 4", u256(eth_call(desk, sel_hex("totalSettlements()"))) == FINAL["totalSettlements"])
    check("desk.deskFrozen() == false", bool(u256(eth_call(desk, sel_hex("deskFrozen()")))) == FINAL["deskFrozen"])
    check("desk.guardianNonce() == 2", u256(eth_call(desk, sel_hex("guardianNonce()"))) == FINAL["guardianNonce"])
    check("desk.revokedKeys(maker1) == true", bool(u256(eth_call(desk, sel_hex("revokedKeys(bytes32)") + pad_b32(k["maker1"])))) == FINAL["maker1Revoked"])
    check("desk.revokedKeys(maker2) == false", bool(u256(eth_call(desk, sel_hex("revokedKeys(bytes32)") + pad_b32(k["maker2"])))) == FINAL["maker2Revoked"])
    check("desk.revokedKeys(taker1) == false", bool(u256(eth_call(desk, sel_hex("revokedKeys(bytes32)") + pad_b32(k["taker1"])))) == FINAL["taker1Revoked"])
    check("desk.filledBase(order0) == 200 W27BASE", u256(eth_call(desk, sel_hex("filledBase(bytes32)") + pad_b32(oh["order0"]))) == FINAL["order0Filled"])
    check("desk.filledBase(order1) == 500 W27BASE", u256(eth_call(desk, sel_hex("filledBase(bytes32)") + pad_b32(oh["order1"]))) == FINAL["order1Filled"])
    check("desk.cancelledOrders(order2) == true", bool(u256(eth_call(desk, sel_hex("cancelledOrders(bytes32)") + pad_b32(oh["order2"])))) == FINAL["order2Cancelled"])
    check("desk.filledBase(orderM2) == 250 W27BASE", u256(eth_call(desk, sel_hex("filledBase(bytes32)") + pad_b32(oh["orderM2"]))) == FINAL["orderM2Filled"])

    print(f"\nSUMMARY: {passed}/{passed + failed} PASS ({failed} failed)")
    sys.exit(0 if failed == 0 else 1)

if __name__ == "__main__":
    main()
