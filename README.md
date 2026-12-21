# xOne 5051 Contracts

Live smart contract deployments, post-quantum verification suites, and reproducible receipts on the **xOne 5051 devnet** (chain ID `5051`).

Every contract listed here was deployed and exercised end to end on the live public RPC on December 19, 2026. The repository ships the Solidity sources, sanitized deployment and receipt manifests, and standalone **read-only** verifiers that re-check the recorded results against the live chain. The verifiers never send transactions and need no keys.

## Live after the 5051 reset (2026-12-21)

The 5051 devnet was reset on 2026-12-20 (new genesis `0x71de95836cf737a797ee11a96001a81140b74b4956ea12ce563c10505117fe8a`). Every contract below was redeployed and exercised live on 2026-12-21 (blocks 9223 to 11459, proof-pass head 11462). **The addresses and deploy transaction hashes in the sections further down this file, and the addresses pinned in `verifiers/`, are the pre-reset deployment and no longer exist on 5051.** They are kept as the historical record and are not linked to the explorer. Source: [`deployments/reset-20261221-manifest.json`](deployments/reset-20261221-manifest.json) (sanitized campaign manifest).

### Campaign totals

- Contracts deployed and verified: **225/225** (runtime code match: 93 exact, 127 with masked immutables, 5 raw init-code replay).
- Transaction records proven against the RPC: **1413/1413**, 0 mismatches.

| Tx type | Succeeded | Reverted (expected) |
| --- | ---: | ---: |
| `0x0` | 263 | 161 |
| `0x1` | 226 | 146 |
| `0x2` | 419 | 191 |
| `0x4` | 6 | 0 |
| `0x6` | 1 | 0 |

Precompile matrix (eth_call vectors and on-chain transactions, valid and tampered):

| Precompile | Schemes | eth_call pass | On-chain pass | Gas used range |
| --- | --- | ---: | ---: | --- |
| `0x0101` | falcon1024, falcon512, mldsa44, mldsa65, mldsa87, slh128s, slh192s | 13/13 | 14/14 | 142,232 to 1,080,216 |
| `0x0113` | mldsa65 | 3/3 | 2/2 | 361,368 to 361,368 |
| `0x0114` | mldsa44 | 2/2 | 2/2 | 263,064 to 424,302 |
| `0x0115` | slh128s | 3/3 | 2/2 | 529,304 to 529,304 |
| `0x0026` | mldsa87 | 2/2 | 2/2 | 486,296 to 486,296 |

### Verifiers still pin the pre-reset addresses

The verifiers in `verifiers/` were run unchanged against the reset chain (round 1): `verify_all.py` passed 144 of 888 checks across 27 verifiers (exit code 1). Every failure comes from the reset: the verifiers read old addresses and transaction hashes, or old configuration pins. No real failure was found. Until the verifiers are re-pinned to the addresses below, expect them to fail on 5051.

Per-wave and per-folder addresses and deploy transactions, with explorer links, are in [`DEPLOYMENTS.md`](DEPLOYMENTS.md#live-after-the-5051-reset-2026-12-21).

## Network parameters

| Parameter | Value |
| --- | --- |
| RPC (HTTP JSON-RPC, `POST application/json`) | `https://rpc.xone.sh/5051` |
| Chain ID | `5051` (`0x13bb`) |
| PQ migration stage | `stage4PurePq` (`eth_getPqMigrationStage`) |
| ML-DSA-65 verify precompile | `0x0113` (public key 1,952 B, signature 3,309 B) |
| SLH-DSA-SHA2-128s verify precompile | `0x0115` (public key 32 B, signature 7,856 B) |
| leanSPHINCS (EIP-8141 frame verifier) | explicit verifier at `0x81a3` (live in Type `0x06` frame transactions) |
| EIP-8141 frame transactions | Type `0x06` |
| EIP-7702 set-code transactions | Type `0x04` |
| Compiler used for deployments | `solc 0.8.28 --optimize --optimize-runs 200 --via-ir --evm-version cancun` |

## Quickstart: verify everything against the live chain

Requirements: Python 3.8+ and network access. Standard library only, no packages to install.

```bash
git clone https://github.com/xOneSH/xone-5051-contracts.git
cd xone-5051-contracts
python3 verifiers/verify_all.py
```

`verify_all.py` runs every verifier in order against `https://rpc.xone.sh/5051`, prints each verifier's output, and ends with a per-verifier and total pass/fail table. It exits non-zero if any check fails. Pass a different RPC URL as the first argument if needed:

```bash
python3 verifiers/verify_all.py https://rpc.xone.sh/5051
python3 verifiers/verify_5051_wave9.py          # run a single wave
python3 tools/indexer_5051.py                   # Wave 9 event indexer and receipt reconciliation
```

Result on December 20, 2026 (03:00 UTC, client `v0.2.21-3e4188eb-20122026`): **1727/1735 checks passed across 22 verifiers**; the Hegota probe passed in full and Wave 22 passed at 50/50. Separately, the `0x0101` `PQ_VERIFY` matrix and post-46500 `0x009b` `PQRegistry` verifier ([`verify_5051_pq_v05_0101_009b.py`](verifiers/verify_5051_pq_v05_0101_009b.py), 30/30) and the Wave 23 batch settlement verifier ([`verify_5051_wave23.py`](verifiers/verify_5051_wave23.py), 50/50) passed in full on December 20, 2026. The 8 checks that did not pass are: the Wave 2 diagnostic that recorded the old GAP-02 sender-dependent CREATE `eth_estimateGas` difference of `185,057` (deployer and secondary account now both estimate `5,270,867`, so the difference is `0`); 4 client-version checks (Wave 4, 14, 15 and 16) that accept only `v0.2.21-b094d581` or `v0.2.21-006270e6`; and 3 Wave 21 checks: 2 GAP-02 sender-probe checks that recorded the old estimate gap, and the latest-state replay of the Wave 21 NEG6 tampered SLH-DSA-SHA2-128s freeze, whose signed deadline (`1797734529`, 02:42 UTC) has passed, so it now reverts with `DeadlineExpired(uint256,uint256)` (`0x1503f5f8`) before the signature check; the mined NEG6 receipt at block `42871` still verifies. Earlier the same day, before the `v0.2.21-3e4188eb-20122026` rollout, the result was **1685/1685 checks passed across 21 verifiers** and the Hegota probe passed in full, including Wave 11 at 97/97, Wave 12 at 101/101, Wave 13 at 95/95, Wave 14 at 60/60 (including the on-chain ERC-8547 `anchorDailyRoot` write), Wave 15 at 61/61, Wave 16 at 83/83 and Wave 17 at 42/42. Wave 18 at 79/79, Wave 19 at 77/77, Wave 20 at 79/79, Wave 21 at 102/102 and Wave 22 at 50/50. Live `5051` moved from client `v0.2.21-b094d581-19122026` to `v0.2.21-006270e6-19122026`; the Wave 4, 14, 15 and 16 client-version checks accept either build. The 4 Wave 4 `debug_trace*` checks on the Wave 6 arbitrage transaction (block `21831`) had started failing with `-32000: reexec 128 is not enough to find historical state` once that block moved outside the RPC's retained-state window; they now verify the same transaction through `eth_getTransactionReceipt`, its event logs, `eth_getTransactionByHash` and `eth_getBlockReceipts`.

## Consensus header verifier: XDPoS PQ epoch prover

[`verifiers/verify_5051_epoch_prover.py`(verifiers/verify_5051_epoch_prover.py) is a standalone, read-only, standard-library Python 3 verifier for the live epoch header state on `https://rpc.xone.sh/5051`. It makes 3 batched JSON-RPC calls (never a block-range scan) and finishes in a few seconds. It checks chain ID `5051`, the head height, the latest 900-block epoch boundary (`epoch_block` and `epoch_block - 1`), the `extraData` length and V2 version byte, the RLP `[round, quorumCert]` layout, that each quorum certificate certifies the parent block, the 3,374 B hybrid signature sizes (65 B ECDSA + 3,309 B ML-DSA-65) in the quorum certificate and the `validator` proposer seal, the empty `penalties` field, `0x0101` `PQ_VERIFY` liveness with a valid and a tampered ML-DSA-44 signature, and that the RPC headers carry no epoch-proof field. Add `--json` for a machine-readable report.

```bash
python3 verifiers/verify_5051_epoch_prover.py          # table output
python3 verifiers/verify_5051_epoch_prover.py --json   # JSON report
```

Result on December 20, 2026 (client `v0.2.21-b6ae0a43-20122026`, head `53105`, epoch boundary `53100`): **34/34 checks passed** in about 1.5 s. No epoch proof was observed in any inspected header.


### Option B PQ epoch prover: live prerequisites after `f13c556a`

[`verifiers/verify_5051_option_b_epoch_prover_live.py`](verifiers/verify_5051_option_b_epoch_prover_live.py) is a standalone, read-only, standard-library Python 3 verifier for the live chain facts that the built-in Option B PQ-quorum epoch proof (xOneRS `fba16bb`, PR #6417) binds to. It checks chain ID `5051`, the genesis hash, client build `f13c556a`, live 2-second sealing, the 60-block XDPoS epoch length and the next epoch boundary, the V2 quorum certificate (3 x 3,374 B hybrid signatures) on the last epoch boundary and the head, `PQRegistry` `0x009b` runtime code, `latestCommittedEpoch` and `pqKeysRoot(epoch)` against raw slot-7 storage, `0x0101` `PQ_VERIFY` with a valid, message-tampered and signature-tampered ML-DSA-65 (scheme `0x0002`) vector, and the v2 proof byte layout (233 B header + 3 x 5,512 B attestation records = 16,769 B).

```bash
python3 verifiers/verify_5051_option_b_epoch_prover_live.py
```

Result on December 20, 2026 (client `v0.2.21-f13c556a-20122026`, head `55641`): **47/47 PASS (0 FAIL)**.

## Waves and articles

| Wave | Scope | Contracts | Verifier | Result | Blocks | Articles | Sources | Manifest |
| --- | --- | ---: | --- | --- | --- | --- | --- | --- |
| Wave 1 | PQ precompiles vs Solidity, calldata gas | 6 lean | [`verify_5051_wave2.py`](verifiers/verify_5051_wave2.py) (shared with Wave 2) | 59/59 (shared) | 17729-17789 | [xone.sh](https://xone.sh/blog/pq-precompiles-vs-solidity-and-calldata-gas-5051/) / [xdc.dev](https://www.xdc.dev/xone/ml-dsa-65-slh-dsa-and-leansphincs-gas-on-live-evm-benchmarking-xone-5051-precompiles-ohe) | [`contracts/wave01/`](contracts/wave01/) | [`deployments/wave02.json`](deployments/wave02.json) |
| Wave 2 | ERC-20, AMM, ERC-721, multisig, governor, PQ smart account | 10 full-size | [`verify_5051_wave2.py`](verifiers/verify_5051_wave2.py) | 59/59 | 18480-18591 | [xone.sh](https://xone.sh/blog/deploying-trending-contracts-on-5051-pq/) / [xdc.dev](https://www.xdc.dev/xone/deploying-full-size-trending-smart-contracts-on-xone-5051-erc-20-amm-erc-721-multisig-governor-pq-smart-account-1d3a) | [`contracts/wave02/`](contracts/wave02/) | [`deployments/wave02.json`](deployments/wave02.json) |
| Wave 3 | CREATE2, timelock, WXDC, ERC-1155, Multicall3, UUPS, ERC-4626, ERC-1271 PQ | 14 | [`verify_5051_wave3.py`](verifiers/verify_5051_wave3.py) | 125/125 | 20334-20426 | [xone.sh](https://xone.sh/blog/wave3-defi-proxies-and-erc1271-pq-on-5051/) / [xdc.dev](https://www.xdc.dev/xone/wave-3-on-xone-5051-create2-timelocks-wxdc-erc-1155-multicall3-uups-proxies-erc-4626-erc-1271-pq-1pe5) | [`contracts/wave03/`](contracts/wave03/) | [`deployments/wave03.json`](deployments/wave03.json) |
| Wave 4 | Lending, liquidation, staking rewards, cliff vesting, RPC tooling | 3 | [`verify_5051_wave4.py`](verifiers/verify_5051_wave4.py) | 137/137 | 20703-20789 | [xone.sh](https://xone.sh/blog/wave4-defi-lending-staking-and-rpc-tooling-on-5051/) / [xdc.dev](https://www.xdc.dev/xone/wave-4-on-xone-5051-lending-liquidation-staking-rewards-cliff-vesting-rpc-developer-tooling-audit-5gkd) | [`contracts/wave04/`](contracts/wave04/) | [`deployments/wave04.json`](deployments/wave04.json) |
| Hegota probe | EIP-7851 and EIP-8151 vs xOne 5051 (post-7702 ECDSA / `ecrecover` exposure) | 0 new (reuses Waves 2-3) | [`verify_5051_hegota_7851_8151.py`](verifiers/verify_5051_hegota_7851_8151.py) | 20/20 | 21311-21315 | [xone.sh](https://xone.sh/blog/hegota-eip-7851-8151-vs-xone-5051/) / [xdc.dev](https://www.xdc.dev/xone/ethereum-hegota-eip-7851-eip-8151-vs-xone-5051-live-proof-of-post-eip-7702-ecdsa-ecrecover-exposure-53h4) | reuses [`wave02`](contracts/wave02/) and [`wave03`](contracts/wave03/) | [`deployments/hegota-7851-8151.json`](deployments/hegota-7851-8151.json) |
| Wave 5 | PQ Safe module, gasless PQ relayer, flash loans, Merkle distributor, Dutch auction | 8 | [`verify_5051_wave5.py`](verifiers/verify_5051_wave5.py) | 86/86 | 21344-21400 | [xone.sh](https://xone.sh/blog/wave5-pq-safe-module-gasless-relayer-and-defi-on-5051/) / [xdc.dev](https://www.xdc.dev/xone/zero-migration-post-quantum-safe-modules-gasless-pq-relayers-and-defi-on-xone-5051-5agj) | [`contracts/wave05/`](contracts/wave05/) | [`deployments/wave05.json`](deployments/wave05.json) |
| Wave 6 | EIP-8141 Type `0x06` tracing, EIP-1153 transient storage, flash-loan arbitrage | 7 | [`verify_5051_wave6.py`](verifiers/verify_5051_wave6.py) | 59/59 | 21825-21853 | [xone.sh](https://xone.sh/blog/wave6-eip8141-tracing-eip1153-and-flash-arb-on-5051/) / [xdc.dev](https://www.xdc.dev/xone/eip-8141-type-0x06-tracing-eip-1153-transient-storage-and-flash-loan-arbitrage-on-xone-5051-14cb) | [`contracts/wave06/`](contracts/wave06/) | [`deployments/wave06.json`](deployments/wave06.json) |
| Wave 7 | PQ permit / Permit2, EIP-2535 diamond, ERC-6551 TBA, streaming, Foundry | 21 | [`verify_5051_wave7.py`](verifiers/verify_5051_wave7.py) | 82/82 | 22242-22380 | [xone.sh](https://xone.sh/blog/wave7-pq-permit-diamond-tba-streaming-and-foundry-on-5051/) / [xdc.dev](https://www.xdc.dev/xone/pq-permit-permit2-eip-2535-diamond-erc-6551-tba-streaming-and-foundry-on-xone-5051-5cdj) | [`contracts/wave07/`](contracts/wave07/) | [`deployments/wave07.json`](deployments/wave07.json) |
| Wave 8 | PQ guardian bridge, EIP-7702 session keys, ERC-4337 PQ paymaster, CLOB / perp, Hardhat | 13 | [`verify_5051_wave8.py`](verifiers/verify_5051_wave8.py) | 69/69 | 22783-22930 | [xone.sh](https://xone.sh/blog/wave8-pq-bridge-7702-sessions-paymaster-clob-and-hardhat-on-5051/) / [xdc.dev](https://www.xdc.dev/xone/pq-guardian-bridge-eip-7702-session-keys-4337-pq-paymaster-clobperp-hardhat-on-xone-5051-e4i) | [`contracts/wave08/`](contracts/wave08/) | [`deployments/wave08.json`](deployments/wave08.json) |
| Wave 9 | Liquid staking, CDP vault, prediction market, dual-scheme PQ recovery, ERC-7579, indexer | 11 | [`verify_5051_wave9.py`](verifiers/verify_5051_wave9.py) | 81/81 | 23364-23496 | [xone.sh](https://xone.sh/blog/wave9-lst-cdp-prediction-pq-recovery-and-erc7579-on-5051/) / [xdc.dev](https://www.xdc.dev/xone/liquid-staking-cdp-liquidation-prediction-markets-dual-scheme-pq-recovery-erc-7579-on-xone-5051-5h7m) | [`contracts/wave09/`](contracts/wave09/) | [`deployments/wave09.json`](deployments/wave09.json) |
| Wave 10 | ENS `.xdc` registry, ERC-3643 RWA, Curve StableSwap, gasless ML-DSA-65 DAO, ERC-2981 royalties, batch disperse | 11 | [`verify_5051_wave10.py`](verifiers/verify_5051_wave10.py) | 91/91 | 23915-23997 | [xone.sh](https://xone.sh/blog/wave10-ens-rwa-stableswap-pq-dao-and-royalties-on-5051/) / [xdc.dev](https://www.xdc.dev/xone/ens-xdc-registry-erc-3643-rwa-curve-stableswap-gasless-ml-dsa-65-dao-erc-2981-royalties-on-xone-5051-177k) | [`contracts/wave10/`](contracts/wave10/) | [`deployments/wave10.json`](deployments/wave10.json) |
| Wave 11 | Concentrated liquidity AMM, clearing Dutch auction, PQ-delegated Merkle airdrop, covered call vault, PQ trade finance escrow, ERC-4626 multi-strategy vault, TypeScript `ethers` v6 / `viem` v2 SDK | 13 | [`verify_5051_wave11.py`](verifiers/verify_5051_wave11.py) | 97/97 | 24438-24557 | [xone.sh](https://xone.sh/blog/wave11-clmm-options-pq-escrow-aggregator-and-ts-sdk-on-5051/) / [xdc.dev](https://www.xdc.dev/xone/uniswap-v3-clmm-clearing-dutch-auction-pq-merkle-airdrop-covered-calls-pq-trade-escrow-typescript-sdk-on-xone-5051-1njl) | [`contracts/wave11/`](contracts/wave11/) | [`deployments/wave11.json`](deployments/wave11.json) |
| Wave 12 | ERC-5192 soulbound credentials, PQ EAS attestations, ERC-6909, EIP-1153 singleton hook pool, HTLC atomic swap, Vickrey auction, PT/YT tokenization, batch-mint on-chain SVG NFT, `web3.py` v8 SDK | 14 | [`verify_5051_wave12.py`](verifiers/verify_5051_wave12.py) | 101/101 | 25019-25296 | [xone.sh](https://xone.sh/blog/wave12-eas-6909-hooks-htlc-ptyt-and-web3py-on-5051/) / [xdc.dev](https://www.xdc.dev/xone/erc-5192-soulbound-pq-eas-attestations-erc-6909-eip-1153-hook-pool-htlc-vickrey-auction-ptyt-web3py-v8-on-xone-5051-2e9f) | [`contracts/wave12/`](contracts/wave12/) | [`deployments/wave12.json`](deployments/wave12.json) |
| Wave 13 | PQ Send with Undo vault (`0x0113`), hybrid 2-of-3 PQ treasury (`0x0113` + `0x0115`), subscription billing, bonding curve launchpad + AMM, EIP-1167 beacon clones, pure-Go client | 12 + 3 clones | [`verify_5051_wave13.py`](verifiers/verify_5051_wave13.py) | 95/95 | 25691-26284 | [xone.sh](https://xone.sh/blog/wave13-pq-undo-hybrid-treasury-bonding-beacon-go-on-5051/) / [xdc.dev](https://www.xdc.dev/xone/pq-send-with-undo-vault-2-of-3-pq-treasury-0x01130x0115-subscriptions-bonding-amm-beacon-clones-go-on-xone-5051-5181) | [`contracts/wave13/`](contracts/wave13/) | [`deployments/wave13.json`](deployments/wave13.json) |
| Wave 14 | EIP-7851 (`SETSELFDELEGATE` `0xA7`, `0xef0100` -> `0xef0101`) and EIP-8151 restricted `ecrecover` with Bogota vouching, EIP-7702 `tx.origin == msg.sender` reentrancy + EIP-1153 guard, ERC-8801 crypto-agile PQ account, ERC-8547 action-log Merkle anchors | 8 | [`verify_5051_wave14.py`](verifiers/verify_5051_wave14.py) | 60/60 | 26994-27624 | [xone.sh](https://xone.sh/blog/wave14-eip7851-8151-7702-erc8801-erc8547-on-5051/) / [xdc.dev](https://www.xdc.dev/xone/eip-7851-eip-8151-live-on-xone-5051-0xef0101-deactivation-bogota-vouching-eip-7702-reentrancy-erc-8801-erc-8547-2ecl) | [`contracts/wave14/`](contracts/wave14/) | [`deployments/wave14.json`](deployments/wave14.json) |
| Wave 15 | ERC-7683-style PQ intent settlement and Dutch order fills signed with ML-DSA-65 (`0x0113`), BN254 / ZK precompile suite (`0x05`-`0x09`) with a Groth16-style pairing check, `0x0a` KZG point-evaluation probe, live Rust client | 4 + 2 superseded | [`verify_5051_wave15.py`](verifiers/verify_5051_wave15.py) | 61/61 | 28469-28882 | [xone.sh](https://xone.sh/blog/wave15-erc7683-dutch-bn254-groth16-rust-on-5051/) / [xdc.dev](https://www.xdc.dev/xone/pq-intents-dutch-orders-bn254-pairings-and-a-rust-client-on-xone-5051-2fff) | [`contracts/wave15/`](contracts/wave15/) | [`deployments/wave15.json`](deployments/wave15.json) |
| Wave 16 | EIP-8565 `VOUCH` (`0xa5`) probe, live `DELEGATECALL` `TSTORE` vouch-spoofing under Bogota EIP-8151 rules, hybrid secp256k1 AND ML-DSA-65 (`0x0113`) account with one-way `dropClassicalKey()`, ERC-8547 anchor completion, ERC-7683 PQ intent escrow with ML-DSA-65 filler quotes, zero-crate Rust client | 7 + 2 abandoned | [`verify_5051_wave16.py`](verifiers/verify_5051_wave16.py) | 83/83 | 28469-28838 | [xone.sh](https://xone.sh/blog/wave16-eip8565-vouch-hybrid-mldsa-erc7683-rust-on-5051/) / [xdc.dev](https://www.xdc.dev/xone/eip-8565-vouch-probe-hybrid-secp256k1-ml-dsa-65-account-erc-8547-anchor-completion-erc-7683-pq-intent-escrow-on-xone-5051-5226) | [`contracts/wave16/`](contracts/wave16/) | [`deployments/wave16.json`](deployments/wave16.json) |
| Wave 17 | Keyless native-XDC PQ vault (`KeylessPQVault`) released only by `0x0113` ML-DSA-65 or `0x0115` SLH-DSA-SHA2-128s signatures, crypto-agile PQ token launchpad (`PQTokenLaunchpad`) with PQ-gated creator fees and factory tokens `QALP` and `HSBT`, PQ-vouched ERC-721 + ERC-2981 QNFT collection (`PQQNFTCollection`), day-to-day RPC and indexing suite | 5 | [`verify_5051_wave17.py`](verifiers/verify_5051_wave17.py) | 42/42 | 32315-32384 | [xone.sh](https://xone.sh/blog/wave17-pq-keyless-vault-launchpad-qnft-and-rpc-suite-on-5051/) / [xdc.dev](https://www.xdc.dev/xone/keyless-post-quantum-vaults-pq-token-launchpads-and-qnfts-on-xone-5051-ml-dsa-65-slh-dsa-128s-49b4) | [`contracts/wave17/`](contracts/wave17/) | [`deployments/wave17.json`](deployments/wave17.json) |
| Wave 18 | Top x402 HTTP 402 payment use cases: `X402USD` (ERC-20 + EIP-3009) pay-per-request settlement via `X402Facilitator`, post-quantum x402 authorization via `X402PQFacilitator` (`0x0113` ML-DSA-65, `0x0115` SLH-DSA-SHA2-128s), prepaid metered tab (`X402MeteredTab`), atomic 70/25/5 revenue split (`X402RevenueSplit`), paywall unlock and time-boxed pass (`X402PaywallPass`), SLA escrow with refund (`X402Escrow`), real HTTP 402 -> 200 roundtrips | 7 | [`verify_5051_wave18.py`](verifiers/verify_5051_wave18.py) | 79/79 | 34142-34329 | [xone.sh](https://xone.sh/blog/wave18-top-x402-use-cases-on-xone-5051/) | [`contracts/wave18/`](contracts/wave18/) | [`deployments/wave18.json`](deployments/wave18.json) |
| Wave 19 | In-place post-quantum wallet rotation (`PQProgrammableWallet`) from ECDSA to ML-DSA-65 (`0x0113`) to SLH-DSA-SHA2-128s (`0x0115`) at one address with preserved native XDC and ERC-20 spending allowances, and a single-transaction 3-of-5 ML-DSA-65 multisig (`PQ3of5Multisig`) with inline public keys vs a 4-byte (`uint32`) public-key registry | 3 | [`verify_5051_wave19.py`](verifiers/verify_5051_wave19.py) | 77/77 | 35761-35861 | [xone.sh](https://xone.sh/blog/wave19-in-place-pq-wallet-rotation-and-3of5-mldsa-multisig-on-5051/) | [`contracts/wave19/`](contracts/wave19/) | [`deployments/wave19.json`](deployments/wave19.json) |
| Wave 20 | ML-DSA-65 spending-policy vault (`PQAgentPaymentVault`) paying `W20USD` only to allowlisted merchants against a valid `0x0113` ML-DSA-65 signature within a per-payment cap and rolling epoch cap, with deadlines, nonce replay protection, owner freeze and key rotation (3 valid payments, 8 of 8 invalid attempts reverted), and a unidirectional ML-DSA-65 payment channel (`PQPaymentChannel`) settling cumulative off-chain vouchers on-chain (2 settlements paid `85 W20USD`, close refunded `115 W20USD`), breaking even against per-call vault payments from 4 off-chain calls | 3 | [`verify_5051_wave20.py`](verifiers/verify_5051_wave20.py) | 79/79 | 39379-39450 | [xone.sh](https://xone.sh/blog/wave20-pq-policy-vault-and-mldsa-payment-channels-on-5051/) | [`contracts/wave20/`](contracts/wave20/) | [`deployments/wave20.json`](deployments/wave20.json) |
| Wave 21 | Post-quantum protocol admin guard (`PQProtocolGuard`) in front of a UUPS-style EIP-1967 proxy (`PQGuardedProxy`, `ProtocolImplV1`/`ProtocolImplV2`) and an ERC-20 `W21T` token (`PQGuardedToken`): `executeUpgrade`, `executeMint` and `executeTreasurySweep` need both the classical `adminEOA` as sender and a valid `0x0113` ML-DSA-65 signature, and a hash-based `0x0115` SLH-DSA-SHA2-128s guardian can freeze the protocol and unfreeze-and-rotate the admin EOA and ML-DSA key (8 of 8 negative tests reverted on-chain) | 5 | [`verify_5051_wave21.py`](verifiers/verify_5051_wave21.py) | 102/102 | 42810-42881 | [xone.sh](https://xone.sh/blog/wave21-pq-protocol-admin-guard-uups-mint-treasury-on-5051/) | [`contracts/wave21/`](contracts/wave21/) | [`deployments/wave21.json`](deployments/wave21.json) |
| Wave 22 | Post-quantum pull oracle and atomic DeFi liquidation: `PQPullOracle` accepts a fresh price only with two distinct valid `0x0113` ML-DSA-65 publisher signatures out of three slots registered by `keccak256` key hash; `PQLendingEngine` pushes that price report and liquidates an under-collateralized borrower inside one `liquidateWithPQPrice` transaction; a hash-based `0x0115` SLH-DSA-SHA2-128s guardian, relayed by any account, pauses the oracle and unpauses it while rotating a publisher slot (9 of 9 negative tests reverted on-chain) | 4 | [`verify_5051_wave22.py`](verifiers/verify_5051_wave22.py) | 50/50 | 46469-46510 | [xone.sh](https://xone.sh/blog/wave22-pq-pull-oracle-and-atomic-liquidation-on-5051/) | [`contracts/wave22/`](contracts/wave22/) | [`deployments/wave22.json`](deployments/wave22.json) |
| Wave 23 | Post-quantum institutional batch settlement and SSTORE2 public key registry: `PQPubkeyCodeRegistry` deploys a 1,952 B ML-DSA-65 public key once as a 1,953 B SSTORE2 data contract read with `EXTCODECOPY`; `PQBatchSettlement` compares classical payouts, raw-calldata ML-DSA-65 (`0x0113`) payouts, SSTORE2 registered-key payouts and single-signature ML-DSA-65 batch settlement (`N = 10`, `N = 25`); a hash-based `0x0115` SLH-DSA-SHA2-128s guardian revokes the registered key (9 of 9 negative tests reverted on-chain) | 3 + 1 SSTORE2 data contract | [`verify_5051_wave23.py`](verifiers/verify_5051_wave23.py) | 50/50 | 50199-50396 | [xone.sh](https://xone.sh/blog/wave23-pq-batch-settlement-and-sstore2-pubkey-registry-on-5051/) | [`contracts/wave23/`](contracts/wave23/) | [`deployments/wave23.json`](deployments/wave23.json) |
| Wave 24 | Crypto-agile post-quantum verifier registry and mempool-safe commit-reveal emergency sweep: `PQVerifierRegistry` maps `schemeId` to `MLDSA65Adapter` (1, `0x0113`), `SLHDSA128sAdapter` (2, `0x0115`) or `HybridDualPQAdapter` (3, atomic AND of both); `PQCommitRevealVault` rotates its scheme in place `1 -> 3 -> 2` while keeping its address and balances; `commitSweep` publishes only a 32-byte hash and a relayer later calls `revealAndSweep` with the recipient, amounts and PQ proof after `minCommitDelay` (15 blocks); `deprecateScheme(1)` rejects later scheme-1 verification (8 of 8 negative tests reverted on-chain) | 6 | [`verify_5051_wave24.py`](verifiers/verify_5051_wave24.py) | 108/108 | 53883-53969 | [xone.sh](https://xone.sh/blog/wave24-pq-verifier-registry-and-commit-reveal-sweep-on-5051/) | [`contracts/wave24/`](contracts/wave24/) | [`deployments/wave24.json`](deployments/wave24.json) |
| Wave 25 | Quantum circuit breaker and PQ-only escape hatch for an ERC-4626 yield vault: `QuantumCircuitBreaker` switches between `NORMAL` and `PQ_ONLY_EMERGENCY` on a hash-based `0x0115` SLH-DSA-SHA2-128s guardian signature with a monotonic `guardianNonce`; in emergency, `PQCircuitBreakerERC4626` rejects classical `deposit`, `redeem` and share transfers while the relayer-submitted `redeemWithPQSSTORE2` escape hatch, backed by a 1,952 B ML-DSA-65 (`0x0113`) public key stored once in `SSTORE2PQKeyRegistry`, still pays principal plus yield to a fresh destination; `restoreNormal` returns the vault to classical operation (9 of 9 negative tests reverted on-chain) | 4 + 1 SSTORE2 data contract | [`verify_5051_wave25.py`](verifiers/verify_5051_wave25.py) | 72/72 | 57049-57114 | [xone.sh](https://xone.sh/blog/wave25-quantum-circuit-breaker-and-pq-erc4626-on-5051/) | [`contracts/wave25/`](contracts/wave25/) | [`deployments/wave25.json`](deployments/wave25.json) |
| Wave 26 | Post-quantum 2-of-3 social recovery via SSTORE2 ML-DSA-65 and dead-man's-switch inheritance vault with SLH-DSA-128s owner veto: `SSTORE2PQKeyRegistry` stores each 1,952 B ML-DSA-65 (`0x0113`) public key once as a 1,953 B SSTORE2 data contract; `PQSocialRecoveryInheritanceVault` accepts a heartbeat `checkInWithPQSSTORE2` and a 2-of-3 guardian social recovery through SSTORE2 keys, lets the owner cancel a rogue recovery with a hash-based `0x0115` SLH-DSA-SHA2-128s veto, rotates `ownerKeyId` in place after the challenge window, and sweeps the vault's `W26USD` and native `XDC` to the heir after the inactivity window (9 of 9 negative tests reverted on-chain) | 3 + 6 SSTORE2 data contracts | [`verify_5051_wave26.py`](verifiers/verify_5051_wave26.py) | 85/85 | 60900-60975 | [xone.sh](https://xone.sh/blog/wave26-pq-social-recovery-and-inheritance-vault-on-5051/) | [`contracts/wave26/`](contracts/wave26/) | [`deployments/wave26.json`](deployments/wave26.json) |
| Wave 27 | Two-sided post-quantum gasless RFQ / OTC atomic swap desk with SLH-DSA-128s break-glass: `SSTORE2PQKeyRegistry` stores each 1,952 B ML-DSA-65 (`0x0113`) public key once as a 1,953 B SSTORE2 data contract; `PQRfqSwapDesk` settles a maker quote and a taker counter-quote, both signed off-chain with ML-DSA-65, atomically in one relayer transaction (`settleRfqRaw` 945,225 gas and 11,236 B calldata; `settleRfqSSTORE2` 502,218 gas cold / 476,056 gas warm and 7,204 B), supports partial fills, bounded relayer fees, gasless maker cancellation and custody withdrawal, and lets a hash-based `0x0115` SLH-DSA-SHA2-128s guardian freeze the desk and revoke a compromised maker key (9 of 9 negative tests reverted on-chain) | 4 + 3 SSTORE2 data contracts | [`verify_5051_wave27.py`](verifiers/verify_5051_wave27.py) | 89/89 | 8141-8191 | [xone.sh](https://xone.sh/blog/wave27-pq-rfq-otc-atomic-swap-desk-on-5051/) | [`contracts/wave27/`](contracts/wave27/) | [`deployments/wave27.json`](deployments/wave27.json) |
| Wave 28 | Post-quantum Merkle airdrop and cliff/linear token vesting with SSTORE2 ML-DSA-65 claims and SLH-DSA-128s clawback: `SSTORE2PQKeyRegistry` stores each 1,952 B ML-DSA-65 (`0x0113`) public key once as a 1,953 B SSTORE2 data contract; `PQMerkleAirdropAndVesting` runs a 4-leaf Merkle airdrop comparing `claimAirdropClassical` (372,024 gas, 196 B), `claimAirdropRaw` (494,628 gas, 5,764 B) and `claimAirdropSSTORE2` (372,820 gas, 3,748 B, -24.6% gas and -35.0% calldata vs Raw), plus cliff/linear vesting releases via SSTORE2 ML-DSA-65 and `0x0115` SLH-DSA-SHA2-128s governance clawback and emergency pause (10 of 10 negative tests reverted on-chain) | 3 + 3 SSTORE2 data contracts | [`verify_5051_wave28.py`](verifiers/verify_5051_wave28.py) | 62/62 | 11717-11775 | [xone.sh](https://xone.sh/blog/wave28-pq-merkle-airdrop-and-vesting-on-5051/) | [`contracts/wave28/`](contracts/wave28/) | [`deployments/wave28.json`](deployments/wave28.json) |

Contract counts include factory-created contracts (CREATE2 children, EIP-1167 clones, ERC-6551 token bound accounts) and the Foundry / Hardhat workflow deployments. The full address and receipt registry is in [`DEPLOYMENTS.md`](DEPLOYMENTS.md).

## Repository structure

```
.
├── README.md                  this file
├── DEPLOYMENTS.md             full address and deploy-receipt registry, all waves
├── LICENSE                    MIT
├── contracts/
│   ├── wave01/LeanSuite.sol   lean ERC-20, WXDC, ERC-721, ERC-1155, Multicall3, PQ verifier
│   ├── wave02/FullSuite.sol   full-size trending contracts
│   ├── wave03/ ... wave28/    one Solidity suite per wave (Wave 14 also ships the deployed pure-Yul source,
│   │                          Waves 15 and 16 also ship a Rust client)
│   ├── wave07/foundry/        Foundry project (foundry.toml, src, test)
│   └── wave08/hardhat/        Hardhat contract and example config
├── deployments/               sanitized JSON manifests per wave (deployments + run records)
├── verifiers/                 standalone read-only verifiers + verify_all.py
├── tools/
│   ├── indexer_5051.py        chunked eth_getLogs indexer and receipt reconciler (Wave 9)
│   ├── ts-sdk-5051/           Wave 11 TypeScript SDK workflow (ethers v6 + viem v2), ABI and public ML-DSA-65 test vector
│   ├── web3py_5051.py         Wave 12 web3.py v8 SDK workflow
│   ├── go-client-5051/        Wave 13 pure-Go (stdlib only) client
│   └── *.abi.json, *.json     PQBatchSVGNFT ABI and public ML-DSA-65 test vector for the web3.py workflow
└── docs/
    ├── KNOWN_GAPS.md          known RPC / protocol gaps and their status
    └── waves.md               per-wave reference
```

## SDK workflows

The SDK and client scripts reproduce the developer workflows from Waves 11, 12 and 13. Both read their inputs from files in this repository, take the RPC URL from `XONE_5051_RPC` (default `https://rpc.xone.sh/5051`), and take a signing key only from the environment variable `XONE_5051_PRIVATE_KEY`. Without that variable they run only their read-only steps.

- **TypeScript, ethers v6 and viem v2 (Wave 11):** [`tools/ts-sdk-5051/`](tools/ts-sdk-5051/). Run `npm install && npm run run:5051` inside that folder (Node.js 22.6+). To deploy a fresh `TSCounterBox`, compile `contracts/wave11/Wave11.sol` and pass the creation bytecode in `TS_COUNTER_BYTECODE`, or pass an existing address in `TS_COUNTER_ADDRESS`. The recorded run deployed `TSCounterBox` at `0xfe8bc16c3e3fad6b5a63c4c723a7f60f2ffd8ee7` (block `24553`).
- **web3.py v8 (Wave 12):** [`tools/web3py_5051.py`](tools/web3py_5051.py). Run `pip install "web3>=8,<9"` and then `python3 tools/web3py_5051.py`. It reads and decodes the on-chain SVG `tokenURI(1)` of `PQBatchSVGNFT`, sends `mintBatch(sender, 2)` only when `XONE_5051_PRIVATE_KEY` is set, and checks the ML-DSA-65 precompile `0x0113` with a valid and a tampered signature. In web3.py v8, passing `request_kwargs={"headers": ...}` replaces the default headers, so `Content-Type: application/json` must be sent together with any custom `User-Agent`.

- **Pure Go, standard library only (Wave 13):** [`tools/go-client-5051/`](tools/go-client-5051/). Run `go run .` inside that folder (Go 1.24+). It reads the recorded addresses and the public ML-DSA-65 test vector from `deployments/wave13.json`, reads the beacon implementation and the three EIP-1167 clone states, sends `cloneB.increment()` only when `XONE_5051_PRIVATE_KEY` is set, and otherwise checks the recorded Go write transaction `0x4fd3e50c64dbea7b99271512a8da90d14c78170b1a872fbfe8df5d292291293b` (block `26284`) and its `Incremented` log. It finishes with a direct `0x0113` call using a valid and a tampered signature, and prints the result as JSON. `XONE_5051_RPC` overrides the RPC URL.

The ML-DSA-65 test vectors shipped with these scripts contain only a public key, a signature and a digest.

- **Rust (Wave 15):** [`contracts/wave15/rust-client/`](contracts/wave15/rust-client/). Run `cargo build --release && ./target/release/wave15_rust_client` inside that folder. It reads the recorded addresses and pairing input from `deployments/wave15.json` and the public ML-DSA-65 test vector from `mldsa_vectors.json`, reads `ZKPrecompileSuite.verifiedCount()` and `PQIntentSettlement7683.orderCount()`, sends `verifyAndRecordProof` only when `XONE_5051_PRIVATE_KEY` is set, and otherwise checks the recorded Rust write transaction `0xbf85d5816d6f8fd4369d8b9f35569a026bd6aec16c6a5094953074aabb57acbf` (block `28882`) and its `ProofVerified` log. It finishes with direct `0x0113` calls using a valid and a tampered signature. `XONE_5051_RPC` overrides the RPC URL.

- **Rust, zero external crates (Wave 16):** [`contracts/wave16/rust-client/`](contracts/wave16/rust-client/). Run `cargo build --release && ./target/release/xone_5051_rust_client 0x5587b377Cff2824C49FDB4C4d31B99C59D0829d2 0xDAb8127ddb4366dD413e83921964E2451e2Dde8c 0xf7C7De12ECA984d8c9d5B7ddAc1a37D996133d48 0xe9A5f19E7957758e58925F975BaA819b218486b6 0xe5F6682985429b39811e219f9Ec618fbFE8467ff 0x82d957e8d670cfa811009cd0bba473df0977000d9b155d29ce8b6f43d5d044e8 0xe1e382a4e7954bdcf8eee88945bbb58288627ed183eec52271e05ef209b439ad` inside that folder. It is read-only, sends JSON-RPC over HTTPS through the system `curl`, and reads the hybrid account nonce, `classicalDropped()` and balance, the settler `orderCount()` and both orders, the `VouchProbe` `0xa5` error, `dailyRoot(20261219)` on the ERC-8547 account, and the `0xef0101` code of the migrated EOA. It prints `RUST_CLIENT_RESULT: OK` when the chain ID and PQ stage match.

## Known RPC and gas notes

These behaviours are live on `5051` and matter when you deploy or index. Details and evidence are in [`docs/KNOWN_GAPS.md`](docs/KNOWN_GAPS.md).

1. **`eth_estimateGas` underestimates contract creation (CREATE).** Across the waves, estimates for deployments were short of actual `gasUsed` by roughly 100,000 to 180,000 gas, and the estimate depends on the `from` address. Example: identical `FullERC20` init code estimated `5,085,810` from the deployer and `5,270,867` from another account, with actual `5,228,206`. A deployment sent with the raw estimate can run out of gas, as recorded in reverted tx `0x38be1df3e91c115d73bcfa8154def5fb611c1d3c9ca50a76c2f6e44982cb96c4` (block `17679`). Until the fix is rolled out on `5051`, add a fixed buffer of at least `250,000` gas to CREATE gas limits.
2. **`eth_getLogs` allows at most 10,000 blocks per query.** Wider ranges return `-32602: exceed maximum block range 10000`. `tools/indexer_5051.py` shows chunked queries.
3. **EIP-7623 calldata floor gas.** Transactions with large calldata, such as ML-DSA-65 signatures (3,309 B), pay at least the calldata floor. For example, an ML-DSA-65 execution on the Wave 9 recovery wallet used `375,704` gas, set by that floor.
4. **Historical state is pruned.** The public RPC serves state only for a recent window of blocks, and the window moves forward. Older receipts, logs and blocks stay available. Some verifier checks that originally read historical state or traces at older blocks now replay the same facts from receipts, event logs, transactions and block receipts, and compare the final state at `latest`. This is noted in comments in `verifiers/verify_5051_wave3.py`, `verifiers/verify_5051_wave4.py` and `verifiers/verify_5051_wave5.py`. The Wave 4 verifier confirms that tracing a pruned transaction returns the documented pruned-state error.
5. **Later waves can change earlier state.** The Wave 6 flash-loan arbitrage (tx `0xd16064eae236a0be7a3c5f88b9d704a7837a2521659d2c6b24a588a820dbb690`, block `21831`) swapped on the Wave 2 `FullAMMPair` and paid a fee to the Wave 5 `FlashLender`. The Wave 2 and Wave 5 verifiers therefore check the current live values and say so in comments. The shared multisig recipient account was also spent from later, so the Wave 2 verifier proves the 2 XDC payout from the execute receipt's native transfer log instead of the recipient's current balance.

## Scope note

This repository covers Waves 1 to 16 and the Hegota probe. The contracts are demonstration deployments on a devnet. They are not audited.

## License

MIT License. Copyright (c) 2026 xOne. See [`LICENSE`](LICENSE).
