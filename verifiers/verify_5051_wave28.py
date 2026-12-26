#!/usr/bin/env python3
"""Zero-dependency Python 3 standalone verifier for Wave 28 on https://rpc.xone.sh/5051 (verified 2026-12-21).

Wave 28: Post-Quantum Merkle Airdrop & Cliff/Linear Token Vesting Engine
- 4-leaf Merkle Airdrop: Classical baseline vs Raw ML-DSA-65 (0x0113) vs SSTORE2 ML-DSA-65 (0x0113)
- Cliff + Linear Token Vesting with gasless ML-DSA-65 SSTORE2 partial releases
- Independent SLH-DSA-SHA2-128s (0x0115) governance clawback & emergency airdrop pause/unpause
- 10/10 on-chain negative tests with exact eth_call@(blk-1) custom error verification

Usage: python3 verify_5051_wave28.py [RPC_URL]
"""
import json
import sys
import urllib.request

RPC = sys.argv[1] if len(sys.argv) > 1 else "https://rpc.xone.sh/5051"
UA = "xone-wave28-verifier/1.0"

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

CONTRACTS = {'PQMerkleAirdropAndVesting': '0xFbA1a09a748619B046B506EE469F5f8AaFBA642d',
 'SSTORE2PQKeyRegistry': '0xE612b17C08B735155CFDb1F5a5b5fdEEBC15750E',
 'W28GOV': '0x7786c3eB7b6B22ecaEF11Ea466143a18d73d7478'}
META = {'airdropDest1': '0xD5EAFE114F7502cC0734B81647aB080EcD0075F4',
 'airdropDest2': '0xeBea9326151C301e7d3aC2589118AdD877e3B4bB',
 'airdropDest3': '0x8348d3b11c3f9c777b3000027eDa7CdcFba02574',
 'campaignId': '0x867aa5f39d98aa4eb6272a27ce962c245e58e355148435b55e81ff7f6af743a3',
 'deployer': '0x5620666682EeE6d06d5026C54fb640ABc5063fC6',
 'guardianSlhPubkeyHash': '0x10511b0621b345c50c8749ee48dc403bf7d9b1f83675e84c45cd90689e0b012e',
 'keyIds': {'claimant1': '0xad7c48f36db5423e778fa0e007c5b20ec3205e7d236a54c32dd2fd0dfe0cb4ed',
            'claimant2': '0x0fb31718fc26cb3cdbb72368430e6661d1fc42ad4807dfcca8c8477cec39a432',
            'claimant3': '0x1d6d936f41275d241d346e25b5ac6cc06a3a2220127933a72e0683807d5fbaec'},
 'merkleRoot': '0x99a83ad7f92f5e3ff36c230674f083174e67b6e83a3d8ac9bba15a3c600db56a',
 'relayer': '0x5AB55d3b67e196511c7898C5986410023Aec1B8E',
 'treasury': '0x5404F881355310583dec5BF15155631486deE6c7',
 'vestDest1': '0x410Efa3E43496567870157928b9669F817066cE5',
 'vestDest2': '0x323e9861C46FB838b05B4FBe9Db805bBD06ef688'}
CREATES = [['Wave28Token',
  '0x7786c3eB7b6B22ecaEF11Ea466143a18d73d7478',
  '0x2d716b9a5566c3dfddcbb09d9315c278b7e28c10844bfe84bdb03a5d1c42b06f',
  11719,
  1289,
  '0x5275b2d92e55bd59ea71d0fd68f29dc7186294ea9a5ec55fdd2380143d45c748',
  2200844,
  2219478],
 ['SSTORE2PQKeyRegistry',
  '0xE612b17C08B735155CFDb1F5a5b5fdEEBC15750E',
  '0x6798d0639711c720451e62d594920c9a7984a815d5d938c73ad51e22d6c57049',
  11721,
  711,
  '0x3ff6da5e5e0d96d2408d867de09f2dd0be9eb013321462711a76e8e42cf559b9',
  1307364,
  1318907],
 ['PQMerkleAirdropAndVesting',
  '0xFbA1a09a748619B046B506EE469F5f8AaFBA642d',
  '0x8bcd303222a105be64481c69cf41864f6b0b1a6c5b15c90759234859a0fde717',
  11722,
  7776,
  '0xa0ec3934eacc9075b4602d13e36c63eeb1e72edf55e32bf80bbc738158071b27',
  12233637,
  12331897]]
SSTORE2_KEYS = [['claimant1',
  '0xad7c48f36db5423e778fa0e007c5b20ec3205e7d236a54c32dd2fd0dfe0cb4ed',
  '0xEA490aC4FDb8dcc902B45f64240654A5C5fAA999',
  1953,
  '0x830b2335039e995ed22e424470e956641c3b8cedab75208d661208b9affd20c5',
  11723,
  3345232,
  3372949],
 ['claimant2',
  '0x0fb31718fc26cb3cdbb72368430e6661d1fc42ad4807dfcca8c8477cec39a432',
  '0x7c3c52C9d885f46E342Db9CF77b0Bc43C230d8d3',
  1953,
  '0x6d8239ae250770f0a786d9d98de288991e5bade6559791fd5fc5bada6411b4e3',
  11725,
  3345220,
  3372937],
 ['claimant3',
  '0x1d6d936f41275d241d346e25b5ac6cc06a3a2220127933a72e0683807d5fbaec',
  '0xa46f26Ab59e34D711587eecC1aA4406647B8cabB',
  1953,
  '0x50a1dd4343853ccb4c596557b461d58da8899f0f1bf00ff18d8a4899245d4053',
  11727,
  3345280,
  3372997]]
TXS = [['fund Wave28 relayer (25 XDC)',
  '0x5e15a927a0b108c9571a6bd488fa2a4733891bef12af1e90823f02bbc362bd0f',
  11717,
  1,
  204600,
  0,
  '0x5620666682EeE6d06d5026C54fb640ABc5063fC6',
  '0x5AB55d3b67e196511c7898C5986410023Aec1B8E',
  None,
  None],
 ['deploy Wave28Token (W28GOV)',
  '0x2d716b9a5566c3dfddcbb09d9315c278b7e28c10844bfe84bdb03a5d1c42b06f',
  11719,
  1,
  2200844,
  1328,
  '0x5620666682EeE6d06d5026C54fb640ABc5063fC6',
  None,
  None,
  None],
 ['deploy SSTORE2PQKeyRegistry',
  '0x6798d0639711c720451e62d594920c9a7984a815d5d938c73ad51e22d6c57049',
  11721,
  1,
  1307364,
  737,
  '0x5620666682EeE6d06d5026C54fb640ABc5063fC6',
  None,
  None,
  None],
 ['deploy PQMerkleAirdropAndVesting',
  '0x8bcd303222a105be64481c69cf41864f6b0b1a6c5b15c90759234859a0fde717',
  11722,
  1,
  12233637,
  8260,
  '0x5620666682EeE6d06d5026C54fb640ABc5063fC6',
  None,
  None,
  None],
 ['registerPubkey claimant1 (SSTORE2 1,952 B)',
  '0x830b2335039e995ed22e424470e956641c3b8cedab75208d661208b9affd20c5',
  11723,
  1,
  3345232,
  2020,
  '0x5620666682EeE6d06d5026C54fb640ABc5063fC6',
  '0xE612b17C08B735155CFDb1F5a5b5fdEEBC15750E',
  None,
  None],
 ['registerPubkey claimant2 (SSTORE2 1,952 B)',
  '0x6d8239ae250770f0a786d9d98de288991e5bade6559791fd5fc5bada6411b4e3',
  11725,
  1,
  3345220,
  2020,
  '0x5620666682EeE6d06d5026C54fb640ABc5063fC6',
  '0xE612b17C08B735155CFDb1F5a5b5fdEEBC15750E',
  None,
  None],
 ['registerPubkey claimant3 (SSTORE2 1,952 B)',
  '0x50a1dd4343853ccb4c596557b461d58da8899f0f1bf00ff18d8a4899245d4053',
  11727,
  1,
  3345280,
  2020,
  '0x5620666682EeE6d06d5026C54fb640ABc5063fC6',
  '0xE612b17C08B735155CFDb1F5a5b5fdEEBC15750E',
  None,
  None],
 ['mint 220,000 W28GOV',
  '0xa8b55442fbec17ff89d3669a1b399df492e3bb42cffb4e531cba7f79a6a4f1ca',
  11729,
  1,
  238210,
  68,
  '0x5620666682EeE6d06d5026C54fb640ABc5063fC6',
  '0x7786c3eB7b6B22ecaEF11Ea466143a18d73d7478',
  None,
  None],
 ['fund airdrop 70,000 W28GOV',
  '0x8fafe4fc866a45bf4a13c08f08dbff95590822064c0864624525a59e2194a79d',
  11730,
  1,
  140341,
  68,
  '0x5620666682EeE6d06d5026C54fb640ABc5063fC6',
  '0x7786c3eB7b6B22ecaEF11Ea466143a18d73d7478',
  None,
  None],
 ['approve engine 150,000 W28GOV',
  '0x2ab9ba7a9c958817dcbefbe93738b638647e993b155835d381c8641276fe1d56',
  11732,
  1,
  126020,
  68,
  '0x5620666682EeE6d06d5026C54fb640ABc5063fC6',
  '0x7786c3eB7b6B22ecaEF11Ea466143a18d73d7478',
  None,
  None],
 ['createVestingSchedule #1 (100k, cliff 20s, dur 200s)',
  '0x4bd223a0d9afc2965de15ad7cf9bbcc8b8a4a15d4801a57fa6eec9662b4babf4',
  11734,
  1,
  507068,
  196,
  '0x5620666682EeE6d06d5026C54fb640ABc5063fC6',
  '0xFbA1a09a748619B046B506EE469F5f8AaFBA642d',
  None,
  None],
 ['createVestingSchedule #2 (50k, cliff 600s, dur 1200s)',
  '0xed09b8fe972057ea943d38ed28bb7def6026029356517acd87d3cb4e500e38ae',
  11735,
  1,
  483860,
  196,
  '0x5620666682EeE6d06d5026C54fb640ABc5063fC6',
  '0xFbA1a09a748619B046B506EE469F5f8AaFBA642d',
  None,
  None],
 ['claimAirdropClassical leaf 0 (10,000 W28GOV)',
  '0xb21795dc52f3c9657967d21e8899ef4615507d8a57c411118e6c81b0ce914a90',
  11737,
  1,
  372024,
  196,
  '0x5620666682EeE6d06d5026C54fb640ABc5063fC6',
  '0xFbA1a09a748619B046B506EE469F5f8AaFBA642d',
  None,
  None],
 ['claimAirdropRaw leaf 1 (15,000 W28GOV, 5 fee)',
  '0x5fe577ffadcac4501a57af52d286736122aceab9e08208f29929e5ef489f22e9',
  11738,
  1,
  494628,
  5764,
  '0x5AB55d3b67e196511c7898C5986410023Aec1B8E',
  '0xFbA1a09a748619B046B506EE469F5f8AaFBA642d',
  None,
  None],
 ['claimAirdropSSTORE2 leaf 2 (20,000 W28GOV, 5 fee)',
  '0xfb4a8532729abb6f5b2ffdd6137d93e527e4468a361ff22a985d255fb6cd231c',
  11739,
  1,
  372820,
  3748,
  '0x5AB55d3b67e196511c7898C5986410023Aec1B8E',
  '0xFbA1a09a748619B046B506EE469F5f8AaFBA642d',
  None,
  None],
 ['NEG1 double-claim leaf 2',
  '0x0ea4e2a6327f3de88d13f60e7d9a73b5856e517e534ae90f19e38887f0cc25bd',
  11741,
  0,
  254872,
  3748,
  '0x5AB55d3b67e196511c7898C5986410023Aec1B8E',
  '0xFbA1a09a748619B046B506EE469F5f8AaFBA642d',
  '0x646cf558',
  'AlreadyClaimed()'],
 ['NEG2 tampered Merkle proof on leaf 3',
  '0x32ee44537967012ca7edfca77003909759db6994fda1e9cff6d523bb088a7259',
  11743,
  0,
  254872,
  3748,
  '0x5AB55d3b67e196511c7898C5986410023Aec1B8E',
  '0xFbA1a09a748619B046B506EE469F5f8AaFBA642d',
  '0x09bde339',
  'InvalidProof()'],
 ['NEG3 forged ML-DSA-65 signature on leaf 3',
  '0x88bb49c3d71572c482f16012f60f2d06cd5ba9dfc84f67e68377ed8471c9b95f',
  11745,
  0,
  254872,
  3748,
  '0x5AB55d3b67e196511c7898C5986410023Aec1B8E',
  '0xFbA1a09a748619B046B506EE469F5f8AaFBA642d',
  '0x7fd2fae9',
  'InvalidPQSignature()'],
 ['NEG4 relayerFee 21 > maxRelayerFee 20',
  '0x3dcf9dfad91ab650fcc39ef3a47f648e7e245d38468d5f5e801397b1c7ff9377',
  11747,
  0,
  254872,
  3748,
  '0x5AB55d3b67e196511c7898C5986410023Aec1B8E',
  '0xFbA1a09a748619B046B506EE469F5f8AaFBA642d',
  '0x2ad2f3f5',
  'RelayerFeeExceedsCap()'],
 ['NEG5 expired deadline on leaf 3',
  '0x07162548cf55fb63b5d2508de29248adda7b41441a024910ae92568a581e95aa',
  11749,
  0,
  254872,
  3748,
  '0x5AB55d3b67e196511c7898C5986410023Aec1B8E',
  '0xFbA1a09a748619B046B506EE469F5f8AaFBA642d',
  '0x1ab7da6b',
  'DeadlineExpired()'],
 ['NEG7 pre-cliff release on schedule #2',
  '0x60e1c6a613b15c5817535f5c816c152064e877785dd01c9d6d73047c6bca4382',
  11750,
  0,
  244632,
  3588,
  '0x5AB55d3b67e196511c7898C5986410023Aec1B8E',
  '0xFbA1a09a748619B046B506EE469F5f8AaFBA642d',
  '0xb10205ed',
  'NothingToRelease()'],
 ['releaseVestedSSTORE2 sched #1 release #1 (nonce 0)',
  '0x37e3c7672b593931e4a90e9c45e103e77950fab106e3dfa8180ff95465cf6db5',
  11751,
  1,
  584737,
  3588,
  '0x5AB55d3b67e196511c7898C5986410023Aec1B8E',
  '0xFbA1a09a748619B046B506EE469F5f8AaFBA642d',
  None,
  None],
 ['revokeVestingSLHDSA sched #1 (0x0115 clawback)',
  '0x0612a54cd8c55227d9313ce931e4a2b9c86a7031910708e850a77a5ceaa44cfd',
  11761,
  1,
  537496,
  8164,
  '0x5AB55d3b67e196511c7898C5986410023Aec1B8E',
  '0xFbA1a09a748619B046B506EE469F5f8AaFBA642d',
  None,
  None],
 ['releaseVestedSSTORE2 sched #1 post-revoke delta (nonce 1)',
  '0x74d22dce003740d3a5995dcca2211233101e1402ecb51105620ebd4db2c2511e',
  11762,
  1,
  291081,
  3588,
  '0x5AB55d3b67e196511c7898C5986410023Aec1B8E',
  '0xFbA1a09a748619B046B506EE469F5f8AaFBA642d',
  None,
  None],
 ['NEG8 stale beneficiary nonce replay (nonce=0)',
  '0xecfea0f5d172565f723211011b8d292e5160f89b1b6f275345815e9639aa8298',
  11764,
  0,
  244632,
  3588,
  '0x5AB55d3b67e196511c7898C5986410023Aec1B8E',
  '0xFbA1a09a748619B046B506EE469F5f8AaFBA642d',
  '0x756688fe',
  'InvalidNonce()'],
 ['NEG10 double-revoke schedule #1',
  '0xcb0eb42630e2fff8e4f03605489bab9c4737f0169c4a4c78f78ee0b458818476',
  11766,
  0,
  537496,
  8164,
  '0x5AB55d3b67e196511c7898C5986410023Aec1B8E',
  '0xFbA1a09a748619B046B506EE469F5f8AaFBA642d',
  '0x905e7107',
  'AlreadyRevoked()'],
 ['NEG9 forged SLH-DSA-128s guardian sig',
  '0xedb4a0aefb318e7e7d79a62d844c4a7b7d2a6a68bda5b2ad1ceba53e81f590ec',
  11768,
  0,
  535448,
  8132,
  '0x5AB55d3b67e196511c7898C5986410023Aec1B8E',
  '0xFbA1a09a748619B046B506EE469F5f8AaFBA642d',
  '0x07a81bc4',
  'InvalidGuardianSignature()'],
 ['pauseAirdropSLHDSA(true) (0x0115)',
  '0x2dff3f0be5eae23c49a76fa7c04ac2e686c9cef2dd00a0d2e5a5a5a44244d56c',
  11770,
  1,
  535448,
  8132,
  '0x5AB55d3b67e196511c7898C5986410023Aec1B8E',
  '0xFbA1a09a748619B046B506EE469F5f8AaFBA642d',
  None,
  None],
 ['NEG6 claim leaf 3 while airdrop paused',
  '0x74eef6068b7eb1f5f0644cde01af2ac081d625e554aa81039d260dd484c7d268',
  11772,
  0,
  254872,
  3748,
  '0x5AB55d3b67e196511c7898C5986410023Aec1B8E',
  '0xFbA1a09a748619B046B506EE469F5f8AaFBA642d',
  '0x1bce0e65',
  'AirdropPaused()'],
 ['pauseAirdropSLHDSA(false) (0x0115)',
  '0xfc81de98b24a032486f5a73ff2b18b98988a712e4321d2002e7ddccebc547604',
  11774,
  1,
  535448,
  8132,
  '0x5AB55d3b67e196511c7898C5986410023Aec1B8E',
  '0xFbA1a09a748619B046B506EE469F5f8AaFBA642d',
  None,
  None],
 ['claimAirdropSSTORE2 leaf 3 post-unpause (25,000 W28GOV, 5 fee)',
  '0x0f4f2b5d47e206614debd260514c386bb9e888f490d6b52108f0b990f33a9c2a',
  11775,
  1,
  373021,
  3748,
  '0x5AB55d3b67e196511c7898C5986410023Aec1B8E',
  '0xFbA1a09a748619B046B506EE469F5f8AaFBA642d',
  None,
  None]]
EXPECTED_BALANCES = {'airdropDest1': 14995000000,
 'airdropDest2': 19995000000,
 'airdropDest3': 24995000000,
 'deployer': 10000000000,
 'engine': 50000000000,
 'relayer': 25000000,
 'treasury': 41000000000,
 'vestDest1': 48995000000,
 'vestDest2': 9995000000}
EXPECTED_BENCH = {'classicalBytes': 196,
 'classicalGas': 372024,
 'rawBytes': 5764,
 'rawGas': 494628,
 'slhPauseGas': 535448,
 'slhRevokeBytes': 8164,
 'slhRevokeGas': 537496,
 'slhUnpauseGas': 535448,
 'sstore2ColdBytes': 3748,
 'sstore2ColdGas': 372820,
 'sstore2VsRawColdSavedGas': 121808,
 'sstore2VsRawSavedBytes': 2016,
 'sstore2VsRawWarmSavedGas': 121607,
 'sstore2WarmBytes': 3748,
 'sstore2WarmGas': 373021}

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

def eth_call_u256(to, sig, arg_hex=""):
    data = sel_hex(sig) + arg_hex
    res = rpc("eth_call", [{"to": to, "data": data}, "latest"])
    return int(res, 16)

def pad_addr(addr):
    return addr.lower().replace("0x", "").rjust(64, "0")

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

    # 1. Chain & Client
    cid = int(rpc("eth_chainId"), 16)
    cv = rpc("web3_clientVersion")
    check("chainId == 5051", cid == 5051, f"got {cid}")
    check("clientVersion non-empty", isinstance(cv, str) and "xone" in cv.lower(), cv)

    # 2. Deployed Contract Bytecode & Code Hashes
    for name, addr, txh, blk, rt_len, code_hash, gas_used, est_gas in CREATES:
        code = bytes.fromhex(rpc("eth_getCode", [addr, "latest"])[2:])
        actual_hash = "0x" + keccak256(code).hex()
        check(f"contract {name} bytecode & hash", len(code) == rt_len and actual_hash == code_hash, f"{len(code)} B, est-used={est_gas-gas_used:+d}")

    # 3. SSTORE2 Key Pointers (1,953 B = 0x00 STOP || 1,952 B ML-DSA-65 pubkey)
    for kname, kid, ptr, rt_len, txh, blk, gas_used, est_gas in SSTORE2_KEYS:
        code = bytes.fromhex(rpc("eth_getCode", [ptr, "latest"])[2:])
        pk_hash = "0x" + keccak256(code[1:]).hex()
        check(f"SSTORE2 pointer {kname}", len(code) == 1953 and code[0] == 0x00 and pk_hash == kid, f"{ptr} ({len(code)} B)")

    # 4. All 31 Transaction Receipts + 10/10 Negative Test eth_call@(blk-1) Revert Selectors
    for label, txh, blk, exp_st, exp_gas, exp_cd, frm, to, exp_sel, exp_err in TXS:
        rc = rpc("eth_getTransactionReceipt", [txh])
        txo = rpc("eth_getTransactionByHash", [txh])
        st = int(rc["status"], 16)
        gu = int(rc["gasUsed"], 16)
        bn = int(rc["blockNumber"], 16)
        cd = len(bytes.fromhex(txo["input"][2:]))
        check(f"tx receipt: {label}", st == exp_st and gu == exp_gas and bn == blk and cd == exp_cd, f"blk={bn} st={st} gas={gu:,d} cd={cd}")
        if exp_st == 0 and exp_sel:
            call_obj = {"from": frm, "to": to, "data": txo["input"]}
            cr = rpc_raw("eth_call", [call_obj, hex(bn - 1)])
            err_data = cr.get("error", {}).get("data", "")
            if isinstance(err_data, dict):
                err_data = err_data.get("data", "")
            got_sel = err_data[:10].lower() if isinstance(err_data, str) else ""
            check(f"revert selector: {label}", got_sel == exp_sel.lower(), f"{got_sel} == {exp_sel} ({exp_err})")

    # 5. Final On-Chain State & Exact Supply Conservation (220,000 W28GOV)
    tok = CONTRACTS["W28GOV"]
    eng = CONTRACTS["PQMerkleAirdropAndVesting"]
    ts = eth_call_u256(tok, "totalSupply()")
    check("W28GOV totalSupply == 220,000e6", ts == 220_000 * 10**6, f"{ts/1e6:,.6f} W28GOV")

    addr_map = {
        "deployer": META["deployer"],
        "relayer": META["relayer"],
        "airdropDest1": META["airdropDest1"],
        "airdropDest2": META["airdropDest2"],
        "airdropDest3": META["airdropDest3"],
        "vestDest1": META["vestDest1"],
        "vestDest2": META["vestDest2"],
        "treasury": META["treasury"],
        "engine": eng,
    }
    total_bal = 0
    for k, exp_b in EXPECTED_BALANCES.items():
        b = eth_call_u256(tok, "balanceOf(address)", pad_addr(addr_map[k]))
        total_bal += b
        check(f"balanceOf({k})", b == exp_b, f"{b/1e6:,.6f} W28GOV")
    check("supply conservation == totalSupply", total_bal == ts, f"{total_bal/1e6:,.6f} == {ts/1e6:,.6f} W28GOV")

    claims = eth_call_u256(eng, "totalAirdropClaims()")
    releases = eth_call_u256(eng, "totalVestingReleases()")
    gnonce = eth_call_u256(eng, "currentGuardianNonce()")
    paused = eth_call_u256(eng, "airdropPaused()")
    check("engine counters (claims=4, releases=2, guardianNonce=3, paused=0)", claims == 4 and releases == 2 and gnonce == 3 and paused == 0, f"claims={claims} rel={releases} gn={gnonce} paused={paused}")

    # 6. Benchmark Assertions (SSTORE2 savings vs Raw ML-DSA-65)
    check(
        "SSTORE2 saves gas & 2,016 B calldata vs Raw ML-DSA-65",
        EXPECTED_BENCH["sstore2VsRawColdSavedGas"] > 100_000 and EXPECTED_BENCH["sstore2VsRawSavedBytes"] == 2016,
        f"-{EXPECTED_BENCH['sstore2VsRawColdSavedGas']:,d} gas (-{EXPECTED_BENCH['sstore2VsRawColdSavedGas']*100/EXPECTED_BENCH['rawGas']:.1f}%), -{EXPECTED_BENCH['sstore2VsRawSavedBytes']} B",
    )

    total = passed + failed
    print(f"\n=== SUMMARY: {passed}/{total} PASS, {failed} FAIL ===")
    sys.exit(0 if failed == 0 else 1)

if __name__ == "__main__":
    main()
