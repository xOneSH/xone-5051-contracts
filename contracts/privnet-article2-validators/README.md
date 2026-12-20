# Article 2: Legacy (0x0088) and Post-Quantum (0x009b) Validators on an xOneRS Private Network

Sources, manifest and a read-only verifier for Article 2 of the xOne post-quantum private network series:
[Proposing Legacy and Post-Quantum Validators on an xOneRS Private Network](https://xone.sh/blog/proposing-legacy-and-pq-validators-on-xoners-private-network/).
Article 1, the network setup, is [here](https://xone.sh/blog/pq-ready-private-xdpos-network-setup/).

## Contents

| Path | Purpose |
| --- | --- |
| `contracts/privnet-article2-validators/XDCValidator.sol` | Legacy validator contract predeployed at `0x0088` (solc 0.4.21), with `libs/SafeMath.sol` |
| `contracts/privnet-article2-validators/PQRegistry.sol` | `PQRegistry` v2 source for the predeploy at `0x009b` |
| `contracts/privnet-article2-validators/PQRegistry.bin-runtime` | Pinned `0x009b` runtime (19,102 bytes), matching the code read from the private network |
| `contracts/privnet-article2-validators/PQOwnerVault.sol` | Owner vault deployed by `onboardPQNewcomer` after the registry freeze, with its pinned runtime |
| `contracts/privnet-article2-validators/IPQValidatorContracts.sol` | Interfaces for the legacy and post-quantum validator calls used in the article |
| `deployments/privnet-article2-validators.json` | Networks, actors, recorded transactions, PQ replay calldata, key hashes and observed limits |
| `verifiers/verify_privnet_article2_validators.py` | Read-only verifier (Python standard library plus `cast` for calldata encoding) |

## Networks

The measurements were taken on December 20, 2026 with client `xone/v0.2.21-6bbf2879-20122026` on local private XDPoS networks (chain id `5151`, 4 genesis masternodes, 2 second blocks).

| Network | Genesis hash | Used for |
| --- | --- | --- |
| `default` | `0xfb796de01b2270397ba4861e7d150db7dd3f8baf9e72bc09aa97f302e4f064c5` | Article 1 generator output; legacy `0x0088` lifecycle and transaction types `0x00`, `0x01`, `0x02` |
| `pq-rehearsal` | `0xc8e6403c98080b54052a9c16db71eacc2108b400a623e5968d5a8816d3059e7f` | Same output with `pqBlock` and `pqVerifyBlock` at 601; `0x009b` registration and rotation |

The canonical WP v0.5 PQ-ready default configuration is tracked in `xOneSH/xOneRS` #6423.

## Verify

These networks are private, so start a node from your own copy of the chain data and point the verifier at its RPC:

```bash
python3 verifiers/verify_privnet_article2_validators.py live   http://127.0.0.1:32403
python3 verifiers/verify_privnet_article2_validators.py replay http://127.0.0.1:34403
```

`live` identifies the network by its genesis hash, checks the chain id, the `0x0088` and `0x009b` code sizes, the `0x0088` stake minimums and withdraw delays, the `0x009b` slot-0 epoch and gap lengths, and every recorded receipt that belongs to that network (block, gas used, status and transaction type). Receipts from the other network are printed as `RECORDED`.

`replay` needs an archive node of the `pq-rehearsal` network. For each recorded `0x009b` call it runs `eth_call` at the block before inclusion, expecting success for status `0x1` calls and a revert for status `0x0` calls, then repeats each successful call with one signature byte flipped and expects a revert.

Results on December 20, 2026: `25/25` on the default network and `38/38` on the PQ rehearsal network.

## Observed limits

- Type `0x04` was rejected with "authorizationList is not supported under XDC rules before Prague and Bogota", including at block 1672, because Bogota is not scheduled on the default network. Type `0x06` was not tested.
- `PQOwnerVault` is only created by `onboardPQNewcomer` after the registry freeze. The freeze was not reached, so the vault was not exercised; `onboardPQNewcomer` before the freeze reverted with `NotFrozenYet()` and mined with status `0x0`.
- Withdrawals unlock 1,296,000 blocks after a candidate resigns and 432,000 blocks after a voter unvotes. Neither delay elapsed, so only the early-withdraw rejections were measured.
