# Article 6: WP v0.5 Stage 4 Full Validation on an xOneRS Private Network

Contracts, deployment manifest and a read-only verifier for Article 6 of the xOne post-quantum private network series.
Article 1 (network setup): [PQ-ready private XDPoS network setup](https://xone.sh/blog/pq-ready-private-xdpos-network-setup/).
Article 2 (validators): [Proposing legacy and post-quantum validators](https://xone.sh/blog/proposing-legacy-and-pq-validators-on-xoners-private-network/).

## Contents

| Path | Purpose |
| --- | --- |
| `contracts/privnet-article6-stage4/Stage4Suite.sol` | ERC-20, ERC-721, ERC-721 receiver, UUPS logic V1/V2, ERC-1967 proxy, escrow, PQ smart account and PQ 2-of-3 multisig, with the corrected SSTORE2 creation code |
| `contracts/privnet-article6-stage4/Stage4Suite.first-build.sol` | First build, kept for comparison: its SSTORE2 creation code began with `STOP`, so the key pointer stored no code |
| `contracts/privnet-article6-stage4/compiled.fixed.json` | solc 0.8.28 output for the corrected source |
| `contracts/privnet-article6-stage4/compiled.first-build.json` | solc 0.8.28 output for the first build |
| `deployments/privnet-article6-stage4.json` | Network, contracts, every check (including superseded attempts with the reason), transactions and observed limits |
| `verifiers/verify_privnet_article6_stage4.py` | Read-only verifier (Python standard library) |

## Network

Measured on December 20, 2026 with `xone/v0.2.21-6bbf2879-20122026` on a local 4-node private XDPoS network, chain id `29551`, genesis hash `0x2a5e071c3f61dacd51fa74aed1903d2e18f530732d99237e457dff42fbeed86f`, block gas limit 60,000,000. Stage blocks: Stage 1 at 10, Stage 2 at 20, Stage 3 at 30, Stage 4 (`stage4PurePq`) at 40.

## Verify

```bash
python3 verifiers/verify_privnet_article6_stage4.py recorded
python3 verifiers/verify_privnet_article6_stage4.py live http://127.0.0.1:29545
```

`recorded` checks the manifest and sources in this repository. `live` needs an archive node holding the recorded chain and re-reads every recorded receipt, the `0x0088` and `0x009b` code sizes, the SSTORE2 key pointer and the EIP-7702 delegation.

Results on December 20, 2026: `recorded` 46/46, `all` (recorded plus live) 153/153. Of the 81 final recorded validation checks, 79 passed; the two that did not are the `0x0088` vote and unvote, disclosed under observed limits in the manifest.

## Observed limits

- `PQOwnerVault` is created only by `onboardPQNewcomer` after the registry freeze. `freezeBlock` is 0 on this network, so only the `NotFrozenYet()` guard was exercised.
- `0x0088` `vote()` on the genesis validators reverted: their stored record has `isCandidate` false in this genesis. Proposing a new candidate needs 10,000,000 XDC, more than the funded test accounts held.
- Stages 1 to 3 were observed through `eth_getPqMigrationStage` at blocks 10, 20 and 30. All transactions in this manifest were sent in Stage 4.
