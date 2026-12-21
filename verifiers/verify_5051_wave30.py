#!/usr/bin/env python3
"""Zero-dependency Python 3 standalone verifier for Wave 30 on https://rpc.xone.sh/5051 (verified 2026-12-21).

Wave 30: Post-Quantum Stealth Addresses
- ERC-6538-style PQStealthMetaRegistry (keccak256 meta-address storage + SLH-DSA-128s 0x0115 break-glass revocation)
- ERC-5564-style PQStealthAnnouncer (33 B vs 1,088 B ML-KEM-768 payload + 1 B view tag + live eth_getLogs scanner)
- Counterfactual CREATE2 PQStealthVaultFactory & PQStealthVault (ML-DSA-65 0x0113 ERC-20 & Native + Cold SLH-DSA-128s 0x0115)
- 10/10 on-chain negative tests with exact eth_call@(blk-1) custom error verification

Usage: python3 verify_5051_wave30.py [RPC_URL]
"""
import json
import sys
import urllib.request

RPC = sys.argv[1] if len(sys.argv) > 1 else "https://rpc.xone.sh/5051"
UA = "xone-wave30-verifier/1.0"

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
    return b"".join(st[i % 5][i // 5].to_bytes(8, "little") for i in range(4))[:32]

def sel(sig):
    return keccak256(sig.encode())[:4].hex()

def pad_addr(a):
    return a.lower().replace("0x", "").rjust(64, "0")

def pad_u256(v):
    return hex(v)[2:].rjust(64, "0")

def pad_b32(h):
    return h.lower().replace("0x", "").rjust(64, "0")

CONTRACTS = {'PQStealthAnnouncer': '0x878eFc98447d16F687c81E424E43E3C5AB2517f7',
 'PQStealthMetaRegistry': '0x153C61640d5a8Ef7e7525Fd10d1409864543485d',
 'PQStealthVaultFactory': '0x7949C0867B13F287B1ceb4e7f96cC31C7D98D1fA',
 'W30USD': '0x2fe6aF5c672376C3569fC1ad2d00c42E21A7Ed30'}
META = {'chainId': 5051,
 'clientVersion': 'xone/v05-rpc-0/v0.2.21-e43e5b7b-20122026/linux-x86_64/rustc1.100.1',
 'date': '2026-12-21',
 'deployer': '0x5620666682EeE6d06d5026C54fb640ABc5063fC6',
 'endBlock': 19095,
 'guardianSlhPubkeyHash': '0x37ee4228eb9373bd8fff8b84ff7f84912fc512ccb9aa05448ccecb4704b639f4',
 'recipientDest': '0x76f41437F860e8037415eAd5B3F29a7CdC7AE4ac',
 'recipientOwner': '0xE1aD1DcfE1a6f73638B691Ab8422f42fE6DD9d24',
 'relayer': '0x051B61b2ef891733EA4a5615046AeB70712ECAb5',
 'sender': '0xDa140740Dd5FdDa11766e77A8296D748179dA021',
 'startBlock': 19038}
VAULTS = {'vault1_mldsa_erc20': {'address': '0xCeE321d7F94Fd1F17412AE313dce6371b4Dd2Cbd',
                        'pubkeyHash': '0x450b2c5e059dfbc9e9afda1d9e90f1913d858d9bebd9e8c1c8b2a586d0032dc6',
                        'salt': '0x0312609cb2ae2abece33d98d5e68480629636e117872314a705f255d91c13956',
                        'schemeId': 275},
 'vault2_mldsa_native': {'address': '0x3D2096351A9d054F931f14467c2D0d721c440591',
                         'pubkeyHash': '0x263dd3df8a9f090264c16f0fc024f112525c01ea50635f70ab3441a672c3b534',
                         'salt': '0xe0a682305d5d0c659299cec70e36c8bf8513e9eca0a6c5eb5502ee7d3e878da3',
                         'schemeId': 275},
 'vault3_slh_erc20': {'address': '0x5779A39AeB8744FA6551A049448CD35ad3B84D12',
                      'pubkeyHash': '0x5aa96532a42e87e9862c60487594e13bc1ceccea349818652e806e1b3f00c927',
                      'salt': '0xe843f72c636340479b8837da60b438f165fadc48e9a8342cfe07c2c85eaa1a1f',
                      'schemeId': 277}}
CREATES = [{'address': '0x2fe6aF5c672376C3569fC1ad2d00c42E21A7Ed30',
  'block': 19045,
  'name': 'W30USD',
  'runtimeBytes': 1426},
 {'address': '0x153C61640d5a8Ef7e7525Fd10d1409864543485d',
  'block': 19046,
  'name': 'PQStealthMetaRegistry',
  'runtimeBytes': 2173},
 {'address': '0x878eFc98447d16F687c81E424E43E3C5AB2517f7',
  'block': 19047,
  'name': 'PQStealthAnnouncer',
  'runtimeBytes': 1224},
 {'address': '0x7949C0867B13F287B1ceb4e7f96cC31C7D98D1fA',
  'block': 19049,
  'name': 'PQStealthVaultFactory',
  'runtimeBytes': 4338},
 {'address': '0xCeE321d7F94Fd1F17412AE313dce6371b4Dd2Cbd',
  'block': 19074,
  'name': 'PQStealthVault(vault1_MLDSA_ERC20)',
  'runtimeBytes': 2771},
 {'address': '0x3D2096351A9d054F931f14467c2D0d721c440591',
  'block': 19086,
  'name': 'PQStealthVault(vault2_MLDSA_Native)',
  'runtimeBytes': 2771},
 {'address': '0x5779A39AeB8744FA6551A049448CD35ad3B84D12',
  'block': 19090,
  'name': 'PQStealthVault(vault3_SLH_ERC20)',
  'runtimeBytes': 2771}]
SCANNER = {'fromBlock': 19061,
 'matchedCount': 2,
 'rejectedCount': 3,
 'targetViewTag': '0x42',
 'toBlock': 19069,
 'totalAnnouncements': 5}
FINAL_STATE = {'announcementCount': 5,
 'balancesW30USD': {'recipientDest': 15060000000,
                    'relayer': 40000000,
                    'sender': 4900000000,
                    'vault1': 0,
                    'vault3': 0},
 'nativeBalancesWei': {'recipientDest': '490000000000000000', 'vault2': '0'},
 'registry': {'mldsaActive': False,
              'mldsaMetaHash': '0x0000000000000000000000000000000000000000000000000000000000000000',
              'mldsaVersion': 1,
              'slhActive': True,
              'slhMetaHash': '0x8cd739d487c08d2ae332ae32605c75d2e8cde2a3727e386fc1bac601d53545c2',
              'slhRevokeNonce': 1,
              'slhVersion': 1},
 'totalSupplyW30USD': 20000000000,
 'vaultNonces': {'vault1': 2, 'vault2': 1, 'vault3': 1}}
TX_CHECKS = [{'block': 19040,
  'calldataBytes': 0,
  'expectedRevertError': None,
  'expectedRevertSelector': None,
  'gasUsed': 204600,
  'label': 'fund sender',
  'negId': None,
  'pqVerifyGas': None,
  'status': 1,
  'track': 'setup',
  'tx': '0x42585724bb0894e5a61f077555facac2f7aebb358c354db8d613343d3f436ecb'},
 {'block': 19042,
  'calldataBytes': 0,
  'expectedRevertError': None,
  'expectedRevertSelector': None,
  'gasUsed': 204600,
  'label': 'fund recipientOwner',
  'negId': None,
  'pqVerifyGas': None,
  'status': 1,
  'track': 'setup',
  'tx': '0x1f085cfe4446292e93393c36ad40123e5ea361572508940467c25fb9f74af9a4'},
 {'block': 19044,
  'calldataBytes': 0,
  'expectedRevertError': None,
  'expectedRevertSelector': None,
  'gasUsed': 204600,
  'label': 'fund relayer',
  'negId': None,
  'pqVerifyGas': None,
  'status': 1,
  'track': 'setup',
  'tx': '0x717214ba0f650a3ee8149e4b65641fc143c27fe990470f07b4508a21c773dbe8'},
 {'block': 19045,
  'calldataBytes': 1472,
  'expectedRevertError': None,
  'expectedRevertSelector': None,
  'gasUsed': 2412505,
  'label': 'deploy W30USD',
  'negId': None,
  'pqVerifyGas': None,
  'status': 1,
  'track': 'deploy',
  'tx': '0x3ffe02e38975b66c39463256285542bedad13bc154b03c4fa3a7b4e4e720cb6c'},
 {'block': 19046,
  'calldataBytes': 2199,
  'expectedRevertError': None,
  'expectedRevertSelector': None,
  'gasUsed': 3568123,
  'label': 'deploy PQStealthMetaRegistry',
  'negId': None,
  'pqVerifyGas': None,
  'status': 1,
  'track': 'deploy',
  'tx': '0xc5bb089ce89aade6c1cd3021fc9ad117a149de37ae37d833244aae36cbae7ded'},
 {'block': 19047,
  'calldataBytes': 1250,
  'expectedRevertError': None,
  'expectedRevertSelector': None,
  'gasUsed': 2100556,
  'label': 'deploy PQStealthAnnouncer',
  'negId': None,
  'pqVerifyGas': None,
  'status': 1,
  'track': 'deploy',
  'tx': '0x5e85609572662f77f4c74bf16d68a908550ca245592698504f3552d64a8f6581'},
 {'block': 19049,
  'calldataBytes': 4364,
  'expectedRevertError': None,
  'expectedRevertSelector': None,
  'gasUsed': 6912941,
  'label': 'deploy PQStealthVaultFactory',
  'negId': None,
  'pqVerifyGas': None,
  'status': 1,
  'track': 'deploy',
  'tx': '0xfd09ee9d89e6735b51ca55e6969c63a48ea9732087bc1dcdf3ef04903c0f3025'},
 {'block': 19051,
  'calldataBytes': 68,
  'expectedRevertError': None,
  'expectedRevertSelector': None,
  'gasUsed': 238210,
  'label': 'mint 20,000 W30USD to sender',
  'negId': None,
  'pqVerifyGas': None,
  'status': 1,
  'track': 'token',
  'tx': '0x076e1e8d00275678eceb4990823be4ed87fc44b8e810a04e85d4312a8f908a34'},
 {'block': 19053,
  'calldataBytes': 68,
  'expectedRevertError': None,
  'expectedRevertSelector': None,
  'gasUsed': 140435,
  'label': 'classical W30USD.transfer baseline (100 W30USD)',
  'negId': None,
  'pqVerifyGas': None,
  'status': 1,
  'track': 'baseline',
  'tx': '0x13deccfa0c837a9713186d77b7ce909cdbb2238360e30421017cf47d4e82aea7'},
 {'block': 19054,
  'calldataBytes': 68,
  'expectedRevertError': None,
  'expectedRevertSelector': None,
  'gasUsed': 127833,
  'label': 'sender approve PQStealthAnnouncer',
  'negId': None,
  'pqVerifyGas': None,
  'status': 1,
  'track': 'setup',
  'tx': '0x10b3d14e6f52819fda65784d03192173dfb1df08dcd63d2dd79ccc19f8f654c3'},
 {'block': 19056,
  'calldataBytes': 3236,
  'expectedRevertError': None,
  'expectedRevertSelector': None,
  'gasUsed': 316062,
  'label': 'registerKeys ML-DSA-65 (3,136 B meta-address, hash-only storage)',
  'negId': None,
  'pqVerifyGas': None,
  'status': 1,
  'track': 'registry',
  'tx': '0xee4c0d60e1f73e31fd09dbfe3af4a7adae46a865cadbf58c7fc6051af3f723da'},
 {'block': 19058,
  'calldataBytes': 1316,
  'expectedRevertError': None,
  'expectedRevertSelector': None,
  'gasUsed': 268992,
  'label': 'registerKeys SLH-DSA-128s (1,216 B meta-address, hash-only '
           'storage)',
  'negId': None,
  'pqVerifyGas': None,
  'status': 1,
  'track': 'registry',
  'tx': '0xd88f1957d49105c6f36ce599a32eff5764eb85feb6cfd13ceabd233676952ad9'},
 {'block': 19060,
  'calldataBytes': 36,
  'expectedRevertError': None,
  'expectedRevertSelector': None,
  'gasUsed': 127441,
  'label': 'setSlhGuardian (keccak256 of 32 B SLH-DSA-128s pubkey)',
  'negId': None,
  'pqVerifyGas': None,
  'status': 1,
  'track': 'registry',
  'tx': '0x3cd9b0c3c1de328c0452b47f7f727e42e3feb087d82ce61d4f25e108f0dd9c06'},
 {'block': 19062,
  'calldataBytes': 292,
  'expectedRevertError': None,
  'expectedRevertSelector': None,
  'gasUsed': 131784,
  'label': 'announce 33 B classical-sized payload (viewTag=0xaa)',
  'negId': None,
  'pqVerifyGas': None,
  'status': 1,
  'track': 'announcer',
  'tx': '0x8dfc421fd19abf47e348dc18d05ae4538b11af20d8aa768c13580b10849814e7'},
 {'block': 19063,
  'calldataBytes': 1316,
  'expectedRevertError': None,
  'expectedRevertSelector': None,
  'gasUsed': 99224,
  'label': 'announce 1,088 B ML-KEM-768 payload (viewTag=0xbb)',
  'negId': None,
  'pqVerifyGas': None,
  'status': 1,
  'track': 'announcer',
  'tx': '0xf53972c9422d9ea94308c04b4c88a6f5ad8f1058b6a3711c967352ca4e75ba1f'},
 {'block': 19065,
  'calldataBytes': 1380,
  'expectedRevertError': None,
  'expectedRevertSelector': None,
  'gasUsed': 200341,
  'label': 'sendERC20AndAnnounce 5,000 W30USD -> counterfactual vault1 '
           '(viewTag=0x42)',
  'negId': None,
  'pqVerifyGas': None,
  'status': 1,
  'track': 'announcer',
  'tx': '0xe6938ad3035f46825a2f943edfd3afb526b1277ac5398072c513426873fac3bf'},
 {'block': 19067,
  'calldataBytes': 1316,
  'expectedRevertError': None,
  'expectedRevertSelector': None,
  'gasUsed': 260635,
  'label': 'sendNativeAndAnnounce 0.50 XDC -> counterfactual vault2 '
           '(viewTag=0x42)',
  'negId': None,
  'pqVerifyGas': None,
  'status': 1,
  'track': 'announcer',
  'tx': '0xab89da9b8e2cc5c9ee12c3d0d6e79e3b52c80179958f895501743ce47d198166'},
 {'block': 19068,
  'calldataBytes': 1380,
  'expectedRevertError': None,
  'expectedRevertSelector': None,
  'gasUsed': 200257,
  'label': 'sendERC20AndAnnounce 10,000 W30USD -> counterfactual vault3 SLH '
           '(viewTag=0x7f)',
  'negId': None,
  'pqVerifyGas': None,
  'status': 1,
  'track': 'announcer',
  'tx': '0x31ba7ec55466c8129ace613f05d2e2d6246f91ff595c2818a8619d35c8c58233'},
 {'block': 19071,
  'calldataBytes': 5668,
  'expectedRevertError': 'InvalidPQSignature()',
  'expectedRevertSelector': '0x7fd2fae9',
  'gasUsed': 1593094,
  'label': 'NEG1 corrupted ML-DSA-65 sig on deployAndSweepERC20',
  'negId': 'NEG1',
  'pqVerifyGas': None,
  'status': 0,
  'track': 'negative',
  'tx': '0x125ba3e6ccfe1cdadec3e80626078a3f58d331017dd7ab82f98a91d32bef3d78'},
 {'block': 19072,
  'calldataBytes': 5668,
  'expectedRevertError': 'InvalidPubkey()',
  'expectedRevertSelector': '0x422cc3b7',
  'gasUsed': 1593094,
  'label': 'NEG2 wrong pubkey mismatch on deployAndSweepERC20',
  'negId': 'NEG2',
  'pqVerifyGas': None,
  'status': 0,
  'track': 'negative',
  'tx': '0x3aa1eff1fec2b95cf782dff9ac4ac7f168ae88a6fee477d6b5437efc6dbd673f'},
 {'block': 19074,
  'calldataBytes': 5668,
  'expectedRevertError': None,
  'expectedRevertSelector': None,
  'gasUsed': 4829037,
  'label': 'deployAndSweepERC20 vault1 ML-DSA-65 (3,000 + 10 fee)',
  'negId': None,
  'pqVerifyGas': [{'gas': 16119, 'tag': 'STEALTH_SWEEP_MLDSA'}],
  'status': 1,
  'track': 'sweep',
  'tx': '0xe9502d23d19d76f5f1276c252158556232c93ce558eb7d974c9df50828d70d29'},
 {'block': 19075,
  'calldataBytes': 5604,
  'expectedRevertError': 'InvalidPQSignature()',
  'expectedRevertSelector': '0x7fd2fae9',
  'gasUsed': 373656,
  'label': 'NEG3 replay of used nonce=0 on deployed vault1',
  'negId': 'NEG3',
  'pqVerifyGas': None,
  'status': 0,
  'track': 'negative',
  'tx': '0xbdb075e4e2927ebf5c634098678a601f1d9589042099690985af9815aa1e1f2e'},
 {'block': 19077,
  'calldataBytes': 5604,
  'expectedRevertError': 'DeadlineExpired()',
  'expectedRevertSelector': '0x1ab7da6b',
  'gasUsed': 373656,
  'label': 'NEG4 expired deadline on vault1.sweepERC20',
  'negId': 'NEG4',
  'pqVerifyGas': None,
  'status': 0,
  'track': 'negative',
  'tx': '0xb6f51a8edd5f4b4992685674de621e36c17075ed9a07f8f06ac90830dece29fe'},
 {'block': 19079,
  'calldataBytes': 5604,
  'expectedRevertError': 'InvalidPQSignature()',
  'expectedRevertSelector': '0x7fd2fae9',
  'gasUsed': 373656,
  'label': 'NEG5 tampered relayerFee (signed 10, submitted 50)',
  'negId': 'NEG5',
  'pqVerifyGas': None,
  'status': 0,
  'track': 'negative',
  'tx': '0x6b8278a2d9a22de630cf69bdb524d2a9d950b7f1a66a604b905a1950c23576af'},
 {'block': 19081,
  'calldataBytes': 5604,
  'expectedRevertError': 'InvalidPQSignature()',
  'expectedRevertSelector': '0x7fd2fae9',
  'gasUsed': 373656,
  'label': 'NEG6 direct unauthorized sweepERC20 without valid PQ sig',
  'negId': 'NEG6',
  'pqVerifyGas': None,
  'status': 0,
  'track': 'negative',
  'tx': '0xb072b2ffeee3fd6a260c9076301cf9d3f51eed6642ccc9fc168a48c3233dc75e'},
 {'block': 19083,
  'calldataBytes': 420,
  'expectedRevertError': 'EmptyPubkey()',
  'expectedRevertSelector': '0x4f2d5271',
  'gasUsed': 41880,
  'label': 'NEG10 zero-length pubkey / classical 65 B ECDSA sig rejection',
  'negId': 'NEG10',
  'pqVerifyGas': None,
  'status': 0,
  'track': 'negative',
  'tx': '0x90438b8cfea1c4565efd12922ba6c8d3d067260d3e236a93edee00010c21acaf'},
 {'block': 19084,
  'calldataBytes': 5604,
  'expectedRevertError': None,
  'expectedRevertSelector': None,
  'gasUsed': 373656,
  'label': 'subsequent sweepERC20 vault1 ML-DSA-65 (1,980 + 10 fee)',
  'negId': None,
  'pqVerifyGas': [{'gas': 16119, 'tag': 'STEALTH_SWEEP_MLDSA'}],
  'status': 1,
  'track': 'sweep',
  'tx': '0xd28ef2a1db626fb918cbe92d263bdca332279a95837bfa8b8595a9d59dc6ab17'},
 {'block': 19086,
  'calldataBytes': 5636,
  'expectedRevertError': None,
  'expectedRevertSelector': None,
  'gasUsed': 4705521,
  'label': 'deployAndSweepNative vault2 ML-DSA-65 (0.49 XDC + 0.01 fee)',
  'negId': None,
  'pqVerifyGas': [{'gas': 16119, 'tag': 'STEALTH_NATIVE_MLDSA'}],
  'status': 1,
  'track': 'sweep',
  'tx': '0xb77949df4b1897235702a462d4835da644e7943807905c1b95d0bf8af2fa35f5'},
 {'block': 19088,
  'calldataBytes': 8292,
  'expectedRevertError': 'InvalidPQSignature()',
  'expectedRevertSelector': '0x7fd2fae9',
  'gasUsed': 1593751,
  'label': 'NEG7 corrupted SLH-DSA-128s sig on cold stealth vault3',
  'negId': 'NEG7',
  'pqVerifyGas': None,
  'status': 0,
  'track': 'negative',
  'tx': '0x4969bcddc839a793671bb55ad0e44b5e4df1c0a1f80e0614078a5248f8856c26'},
 {'block': 19090,
  'calldataBytes': 8292,
  'expectedRevertError': None,
  'expectedRevertSelector': None,
  'gasUsed': 4806034,
  'label': 'deployAndSweepERC20 vault3 Cold SLH-DSA-128s (9,980 + 20 fee)',
  'negId': None,
  'pqVerifyGas': [{'gas': 60119, 'tag': 'STEALTH_SWEEP_SLH'}],
  'status': 1,
  'track': 'sweep',
  'tx': '0x20f2e9dd3dedf899af27c5b734789111149cecf5e312bdc769e9da656be5b519'},
 {'block': 19092,
  'calldataBytes': 8196,
  'expectedRevertError': 'InvalidSlhSignature()',
  'expectedRevertSelector': '0x5b74be88',
  'gasUsed': 539544,
  'label': 'NEG8 corrupted SLH-DSA-128s sig on revokeMetaAddressWithSLH',
  'negId': 'NEG8',
  'pqVerifyGas': None,
  'status': 0,
  'track': 'negative',
  'tx': '0x3bbc4478f0d23bf15e07a8bf9a0a66802ba5e69c86b93f9c59b2de72ffe17641'},
 {'block': 19093,
  'calldataBytes': 8196,
  'expectedRevertError': None,
  'expectedRevertSelector': None,
  'gasUsed': 539544,
  'label': 'revokeMetaAddressWithSLH (0x0115 break-glass freeze of 0x0113 '
           'meta)',
  'negId': None,
  'pqVerifyGas': [{'gas': 60119, 'tag': 'REVOKE_META_SLH'}],
  'status': 1,
  'track': 'registry',
  'tx': '0x7c41cd613b9a6fc938b6556856984b40058f9b294dcb935c8a182212a9b5da80'},
 {'block': 19095,
  'calldataBytes': 8196,
  'expectedRevertError': 'InvalidSlhNonce()',
  'expectedRevertSelector': '0xeccbf77f',
  'gasUsed': 539544,
  'label': 'NEG9 replay of SLH-DSA-128s revocation nonce=0',
  'negId': 'NEG9',
  'pqVerifyGas': None,
  'status': 0,
  'track': 'negative',
  'tx': '0x7df9a530ac4a1b5e861fe809c6602e5ccf54fc587a22314f90fa0d4e21b97853'}]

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

def eth_call_bytes(to, data_hex, block="latest"):
    res = rpc("eth_call", [{"to": to, "data": "0x" + data_hex}, block])
    return bytes.fromhex(res[2:])

def main():
    passed = 0
    failed = 0

    def check(name, cond, detail=""):
        nonlocal passed, failed
        if cond:
            passed += 1
            print(f"[PASS] {name}" + (f" ({detail})" if detail else ""))
        else:
            failed += 1
            print(f"[FAIL] {name}" + (f" ({detail})" if detail else ""))

    # 1. Chain & PQ precompiles
    cid = int(rpc("eth_chainId"), 16)
    check("chainId == 5051", cid == META["chainId"], f"got {cid}")
    pq_pre = rpc("eth_getPqPrecompiles")
    addrs = {(p.get("address") or "").lower() for p in (pq_pre if isinstance(pq_pre, list) else pq_pre.get("precompiles", []))}
    check("PQ precompiles 0x0113 & 0x0115 advertised",
          any("0113" in a for a in addrs) and any("0115" in a for a in addrs),
          f"count={len(addrs)}")

    # 2. All 7 deployed contracts & CREATE2 vaults have expected runtime bytecode length
    for c in CREATES:
        code = bytes.fromhex(rpc("eth_getCode", [c["address"], "latest"])[2:])
        check(f"code {c['name']} @ {c['address']}", len(code) == c["runtimeBytes"], f"{len(code)} B")

    # 3. Deterministic CREATE2 address verification on factory
    for k, v in VAULTS.items():
        data = sel("computeStealthAddress(uint256,bytes32,bytes32)") + pad_u256(v["schemeId"]) + pad_b32(v["pubkeyHash"]) + pad_b32(v["salt"])
        got = "0x" + eth_call_bytes(CONTRACTS["PQStealthVaultFactory"], data)[12:32].hex()
        check(f"CREATE2 address match {k}", got.lower() == v["address"].lower(), got)

    # 4. All 33 live receipts (status, block, gasUsed, PQVerifyGas logs, and eth_call@(blk-1) revert selector for NEG1-NEG10)
    pq_vg_topic = "0x" + keccak256(b"PQVerifyGas(bytes32,uint256)").hex()
    for t in TX_CHECKS:
        rc = rpc("eth_getTransactionReceipt", [t["tx"]])
        ok_rc = (
            rc is not None
            and int(rc["status"], 16) == t["status"]
            and int(rc["blockNumber"], 16) == t["block"]
            and int(rc["gasUsed"], 16) == t["gasUsed"]
        )
        if t["status"] == 0 and t["expectedRevertSelector"]:
            txo = rpc("eth_getTransactionByHash", [t["tx"]])
            call_obj = {"from": txo["from"], "to": txo["to"], "data": txo["input"]}
            cr = rpc_raw("eth_call", [call_obj, hex(t["block"] - 1)])
            err = cr.get("error", {})
            edata = err.get("data")
            if isinstance(edata, dict):
                edata = edata.get("data")
            sel_ok = isinstance(edata, str) and edata.lower().startswith(t["expectedRevertSelector"].lower())
            check(f"{t['negId']} {t['label']}", ok_rc and sel_ok, f"blk={t['block']} gas={t['gasUsed']} sel={t['expectedRevertSelector']} {t['expectedRevertError']}")
        else:
            vg_ok = True
            if t["pqVerifyGas"]:
                found = []
                for l in rc.get("logs", []):
                    if l["topics"] and l["topics"][0].lower() == pq_vg_topic:
                        found.append(int(l["data"], 16))
                vg_ok = found == [x["gas"] for x in t["pqVerifyGas"]]
            check(f"tx {t['label']}", ok_rc and vg_ok, f"blk={t['block']} gas={t['gasUsed']}")

    # 5. Live ERC-5564 eth_getLogs view-tag scanner check
    ann_topic = "0x" + keccak256(b"Announcement(uint256,address,address,bytes,bytes)").hex()
    logs = rpc("eth_getLogs", [{
        "address": CONTRACTS["PQStealthAnnouncer"],
        "fromBlock": hex(SCANNER["fromBlock"]),
        "toBlock": hex(SCANNER["toBlock"]),
        "topics": [ann_topic],
    }])
    matched = 0
    rejected = 0
    for l in logs:
        raw = bytes.fromhex(l["data"][2:])
        off_meta = int.from_bytes(raw[32:64], "big")
        len_meta = int.from_bytes(raw[off_meta:off_meta + 32], "big")
        meta_bytes = raw[off_meta + 32:off_meta + 32 + len_meta]
        if len(meta_bytes) >= 1 and f"0x{meta_bytes[0]:02x}" == SCANNER["targetViewTag"]:
            matched += 1
        else:
            rejected += 1
    check("eth_getLogs view-tag scanner (0x42)",
          len(logs) == SCANNER["totalAnnouncements"] and matched == SCANNER["matchedCount"] and rejected == SCANNER["rejectedCount"],
          f"total={len(logs)} matched={matched} rejected={rejected}")

    # 6. Final W30USD supply & exact balance conservation
    ts = int.from_bytes(eth_call_bytes(CONTRACTS["W30USD"], sel("totalSupply()"))[:32], "big")
    check("W30USD totalSupply == 20,000", ts == FINAL_STATE["totalSupplyW30USD"], str(ts))
    for nm, addr, exp in [
        ("sender", META["sender"], FINAL_STATE["balancesW30USD"]["sender"]),
        ("recipientDest", META["recipientDest"], FINAL_STATE["balancesW30USD"]["recipientDest"]),
        ("relayer", META["relayer"], FINAL_STATE["balancesW30USD"]["relayer"]),
        ("vault1", VAULTS["vault1_mldsa_erc20"]["address"], 0),
        ("vault3", VAULTS["vault3_slh_erc20"]["address"], 0),
    ]:
        b = int.from_bytes(eth_call_bytes(CONTRACTS["W30USD"], sel("balanceOf(address)") + pad_addr(addr))[:32], "big")
        check(f"W30USD balanceOf({nm})", b == exp, str(b))

    # 7. Native XDC conservation on vault2 & recipientDest
    b_v2 = int(rpc("eth_getBalance", [VAULTS["vault2_mldsa_native"]["address"], "latest"]), 16)
    b_dest_xdc = int(rpc("eth_getBalance", [META["recipientDest"], "latest"]), 16)
    check("vault2 native XDC drained to 0", b_v2 == 0, str(b_v2))
    check("recipientDest native XDC == 0.49 XDC", b_dest_xdc == int(FINAL_STATE["nativeBalancesWei"]["recipientDest"]), str(b_dest_xdc))

    # 8. Vault nonces, announcementCount & ERC-6538 registry state after SLH-DSA break-glass revocation
    ann_c = int.from_bytes(eth_call_bytes(CONTRACTS["PQStealthAnnouncer"], sel("announcementCount()"))[:32], "big")
    check("announcementCount == 5", ann_c == FINAL_STATE["announcementCount"], str(ann_c))
    for vn, addr, exp in [
        ("vault1", VAULTS["vault1_mldsa_erc20"]["address"], FINAL_STATE["vaultNonces"]["vault1"]),
        ("vault2", VAULTS["vault2_mldsa_native"]["address"], FINAL_STATE["vaultNonces"]["vault2"]),
        ("vault3", VAULTS["vault3_slh_erc20"]["address"], FINAL_STATE["vaultNonces"]["vault3"]),
    ]:
        nv = int.from_bytes(eth_call_bytes(addr, sel("nonce()"))[:32], "big")
        check(f"{vn}.nonce() == {exp}", nv == exp, str(nv))

    rev_n = int.from_bytes(
        eth_call_bytes(CONTRACTS["PQStealthMetaRegistry"], sel("slhRevokeNonce(address)") + pad_addr(META["recipientOwner"]))[:32],
        "big",
    )
    check("registry slhRevokeNonce == 1", rev_n == 1, str(rev_n))

    rec_mldsa = eth_call_bytes(
        CONTRACTS["PQStealthMetaRegistry"],
        sel("records(address,uint256)") + pad_addr(META["recipientOwner"]) + pad_u256(0x0113),
    )
    m_hash = "0x" + rec_mldsa[:32].hex()
    m_active = int.from_bytes(rec_mldsa[64:96], "big") != 0
    check("registry 0x0113 meta revoked (active=false, hash=0)", m_hash == "0x" + "00" * 32 and not m_active, f"active={m_active}")

    rec_slh = eth_call_bytes(
        CONTRACTS["PQStealthMetaRegistry"],
        sel("records(address,uint256)") + pad_addr(META["recipientOwner"]) + pad_u256(0x0115),
    )
    s_hash = "0x" + rec_slh[:32].hex()
    s_active = int.from_bytes(rec_slh[64:96], "big") != 0
    check("registry 0x0115 meta still active", s_hash == FINAL_STATE["registry"]["slhMetaHash"] and s_active, f"active={s_active}")

    total = passed + failed
    print(f"\nSUMMARY: {passed}/{total} PASS ({failed} FAIL)")
    sys.exit(0 if failed == 0 else 1)

if __name__ == "__main__":
    main()
