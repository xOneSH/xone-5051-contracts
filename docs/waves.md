# Per-wave reference

All waves ran on `https://rpc.xone.sh/5051` on December 19, 2026. Addresses are in [`../DEPLOYMENTS.md`](../DEPLOYMENTS.md).

## Wave 1: PQ precompiles vs Solidity
Benchmarked ML-DSA-65 (`0x0113`), SLH-DSA-SHA2-128s (`0x0115`) and leanSPHINCS verification, comparing precompile calls with Solidity verifiers and measuring calldata gas. Deployed six lean contracts, including `LeanPQVerifier`.
Articles: [xone.sh](https://xone.sh/blog/pq-precompiles-vs-solidity-and-calldata-gas-5051/), [xdc.dev](https://www.xdc.dev/xone/ml-dsa-65-slh-dsa-and-leansphincs-gas-on-live-evm-benchmarking-xone-5051-precompiles-ohe). Verifier: `verifiers/verify_5051_wave2.py`.

## Wave 2: full-size trending contracts
Deployed full-size ERC-20 tokens (XFA, XFB), a constant-product AMM pair, ERC-721 with a receiver, a 2-of-3 multisig, a governor with target, a PQ smart account and a Permit2-style contract, then exercised mint, transfer, approvals, swaps, liquidity removal, multisig execution, governance and PQ-authorized calls.
Articles: [xone.sh](https://xone.sh/blog/deploying-trending-contracts-on-5051-pq/), [xdc.dev](https://www.xdc.dev/xone/deploying-full-size-trending-smart-contracts-on-xone-5051-erc-20-amm-erc-721-multisig-governor-pq-smart-account-1d3a). Sources: `contracts/wave02/FullSuite.sol`.

## Wave 3: DeFi primitives, proxies and ERC-1271 PQ
CREATE2 factory with deterministic child and same-salt collision revert, timelock (premature execution reverts, execution after delay succeeds), WXDC wrap/unwrap, ERC-1155 batch flows, Multicall3 aggregate and tryAggregate, UUPS proxy upgrade from BoxV1 to BoxV2, ERC-4626 vault with yield donation, and ERC-1271 validation of ML-DSA-65 and SLH-DSA signatures.
Articles: [xone.sh](https://xone.sh/blog/wave3-defi-proxies-and-erc1271-pq-on-5051/), [xdc.dev](https://www.xdc.dev/xone/wave-3-on-xone-5051-create2-timelocks-wxdc-erc-1155-multicall3-uups-proxies-erc-4626-erc-1271-pq-1pe5). Sources: `contracts/wave03/Wave3.sol`.

## Wave 4: lending, staking, vesting and RPC tooling
Collateralized lending with borrow, repay, interest accrual and liquidation after an oracle price drop; staking rewards; cliff plus linear vesting; and an audit of RPC methods and developer tooling.
Articles: [xone.sh](https://xone.sh/blog/wave4-defi-lending-staking-and-rpc-tooling-on-5051/), [xdc.dev](https://www.xdc.dev/xone/wave-4-on-xone-5051-lending-liquidation-staking-rewards-cliff-vesting-rpc-developer-tooling-audit-5gkd). Sources: `contracts/wave04/Wave4.sol`.

## Hegota probe: EIP-7851 and EIP-8151
Showed that an EOA delegated through EIP-7702 can still originate classical ECDSA transactions and lose tokens through `ecrecover`-based permits, which is the exposure EIP-7851 and EIP-8151 address. No new contracts were deployed.
Articles: [xone.sh](https://xone.sh/blog/hegota-eip-7851-8151-vs-xone-5051/), [xdc.dev](https://www.xdc.dev/xone/ethereum-hegota-eip-7851-eip-8151-vs-xone-5051-live-proof-of-post-eip-7702-ecdsa-ecrecover-exposure-53h4).

## Wave 5: PQ Safe module, gasless PQ relayer and DeFi
A modular Safe-style multisig gained a PQ module that executes with ML-DSA-65 or SLH-DSA signatures; a gasless relayer executed PQ-signed meta-transactions; ERC-3156 flash loans, a Merkle distributor and an NFT Dutch auction were exercised; WebSocket transport was audited.
Articles: [xone.sh](https://xone.sh/blog/wave5-pq-safe-module-gasless-relayer-and-defi-on-5051/), [xdc.dev](https://www.xdc.dev/xone/zero-migration-post-quantum-safe-modules-gasless-pq-relayers-and-defi-on-xone-5051-5agj). Sources: `contracts/wave05/Wave5.sol`.

## Wave 6: EIP-8141 tracing, EIP-1153 and flash-loan arbitrage
Inspected and traced EIP-8141 Type `0x06` and EIP-7702 Type `0x04` transactions, ran a flash-loan arbitrage across pools and the Wave 5 flash lender, compared a reentrancy-vulnerable vault with an EIP-1153 transient-storage guard, exercised `MCOPY`, and deployed Chainlink-style and TWAP oracles.
Articles: [xone.sh](https://xone.sh/blog/wave6-eip8141-tracing-eip1153-and-flash-arb-on-5051/), [xdc.dev](https://www.xdc.dev/xone/eip-8141-type-0x06-tracing-eip-1153-transient-storage-and-flash-loan-arbitrage-on-xone-5051-14cb). Sources: `contracts/wave06/Wave6.sol`.

## Wave 7: PQ permit, diamond, TBA, streaming and Foundry
PQ permit and PQ Permit2 flows, an EIP-2535 diamond with facet upgrades, EIP-1167 clones, ERC-6551 token bound accounts, an ERC-5192 soulbound badge, linear streaming, escrow, a commit-reveal auction, and a Foundry (`forge` / `cast`) workflow.
Articles: [xone.sh](https://xone.sh/blog/wave7-pq-permit-diamond-tba-streaming-and-foundry-on-5051/), [xdc.dev](https://www.xdc.dev/xone/pq-permit-permit2-eip-2535-diamond-erc-6551-tba-streaming-and-foundry-on-xone-5051-5cdj). Sources: `contracts/wave07/`.

## Wave 8: PQ bridge, EIP-7702 sessions, PQ paymaster, CLOB / perp and Hardhat
A lock-and-mint bridge with a 2-of-3 ML-DSA-65 guardian quorum, EIP-7702 scoped PQ session keys, an ERC-4337-style entry point with a verifying PQ paymaster, a CLOB and perp clearinghouse with funding and liquidation, and a Hardhat / ethers v6 / viem v2 workflow.
Articles: [xone.sh](https://xone.sh/blog/wave8-pq-bridge-7702-sessions-paymaster-clob-and-hardhat-on-5051/), [xdc.dev](https://www.xdc.dev/xone/pq-guardian-bridge-eip-7702-session-keys-4337-pq-paymaster-clobperp-hardhat-on-xone-5051-e4i). Sources: `contracts/wave08/`.

## Wave 9: liquid staking, CDP, prediction market, PQ recovery, ERC-7579 and indexer
Liquid staking with a withdrawal queue, a CDP stablecoin vault with stability-pool liquidation, a binary prediction market, a dual-scheme PQ social recovery wallet (ML-DSA-65 owner, SLH-DSA guardian), an ERC-7579 modular account with PQ validator and batch executor modules, and an `eth_getLogs` indexer that reconciled 67/67 logs across 61 receipts.
Articles: [xone.sh](https://xone.sh/blog/wave9-lst-cdp-prediction-pq-recovery-and-erc7579-on-5051/), [xdc.dev](https://www.xdc.dev/xone/liquid-staking-cdp-liquidation-prediction-markets-dual-scheme-pq-recovery-erc-7579-on-xone-5051-5h7m). Sources: `contracts/wave09/Wave9.sol`. Indexer: `tools/indexer_5051.py`.

## Wave 10: ENS-style names, ERC-3643 RWA, StableSwap, PQ DAO and royalties
Commit-reveal `.xdc` name registration with subdomains and renewal, an ERC-3643 permissioned RWA token with identity registry, freezes and forced transfer, a Curve-style StableSwap pool, gasless ML-DSA-65 DAO voting through a relayer and timelock, an ERC-2981 royalty marketplace, and batch disperse.
Articles: [xone.sh](https://xone.sh/blog/wave10-ens-rwa-stableswap-pq-dao-and-royalties-on-5051/), [xdc.dev](https://www.xdc.dev/xone/ens-xdc-registry-erc-3643-rwa-curve-stableswap-gasless-ml-dsa-65-dao-erc-2981-royalties-on-xone-5051-177k). Sources: `contracts/wave10/Wave10.sol`.

## Wave 11: concentrated liquidity, Dutch auction, PQ Merkle airdrop, covered calls, PQ trade escrow, ERC-4626 aggregator and TypeScript SDK
A Uniswap v3-style concentrated liquidity pool with tick crossing and out-of-range fee accounting, a uniform clearing-price Dutch auction, a Merkle airdrop with a standard claim and an ML-DSA-65 delegated claim through `0x0113`, a European covered call vault settled in and out of the money, a trade finance escrow released by an ML-DSA-65 arbiter award, an ERC-4626 multi-strategy vault with a virtual-offset inflation defense, and a live TypeScript workflow that deployed and wrote with ethers v6 and viem v2 and called `0x0113` directly.
Articles: [xone.sh](https://xone.sh/blog/wave11-clmm-options-pq-escrow-aggregator-and-ts-sdk-on-5051/), [xdc.dev](https://www.xdc.dev/xone/uniswap-v3-clmm-clearing-dutch-auction-pq-merkle-airdrop-covered-calls-pq-trade-escrow-typescript-sdk-on-xone-5051-1njl). Sources: `contracts/wave11/Wave11.sol`. SDK: `tools/ts-sdk-5051/`.

## Wave 12: ERC-5192 soulbound, PQ EAS attestations, ERC-6909, EIP-1153 hook pool, HTLC, Vickrey auction, PT/YT, batch SVG NFT and web3.py
ERC-5192 soulbound credentials, a PQ attestation registry that verifies off-chain ML-DSA-65 attestations through `0x0113` and supports revocation, an ERC-6909 multi-token, a singleton pool with a dynamic fee hook and EIP-1153 transient-storage flash accounting, an HTLC atomic swap, a Vickrey second-price auction, Pendle-style PT/YT tokenization with maturity redemption, a consecutive batch-mint on-chain SVG NFT with an ML-DSA-65 voucher, and a live web3.py v8 workflow.
Articles: [xone.sh](https://xone.sh/blog/wave12-eas-6909-hooks-htlc-ptyt-and-web3py-on-5051/), [xdc.dev](https://www.xdc.dev/xone/erc-5192-soulbound-pq-eas-attestations-erc-6909-eip-1153-hook-pool-htlc-vickrey-auction-ptyt-web3py-v8-on-xone-5051-2e9f). Sources: `contracts/wave12/Wave12.sol`. SDK: `tools/web3py_5051.py`.

## Wave 13: PQ Send with Undo vault, hybrid 2-of-3 PQ treasury, subscription billing, bonding curve AMM, EIP-1167 beacon clones and Go client
A reversible transfer vault whose sender can claw back funds with an ML-DSA-65 signature through `0x0113` before the undo window ends, a 2-of-3 treasury that combines `0x0113` ML-DSA-65 and `0x0115` SLH-DSA-SHA2-128s signers with a rolling daily outflow cap, ERC-20 subscription pull billing with period and lifetime caps, a bonding curve launchpad that graduates into a constant-product AMM and locks the LP tokens, and an EIP-1167 beacon clone factory whose three clones were mass-upgraded in one beacon transaction, exercised by a pure-Go client that sent a live write, decoded `eth_getLogs` and called `0x0113` directly.
Articles: [xone.sh](https://xone.sh/blog/wave13-pq-undo-hybrid-treasury-bonding-beacon-go-on-5051/), [xdc.dev](https://www.xdc.dev/xone/pq-send-with-undo-vault-2-of-3-pq-treasury-0x01130x0115-subscriptions-bonding-amm-beacon-clones-go-on-xone-5051-5181). Sources: `contracts/wave13/Wave13.sol`. Go client: `tools/go-client-5051/`.

## Wave 14: EIP-7851 and EIP-8151 live, EIP-7702 tx.origin reentrancy, ERC-8801 and ERC-8547
Moved a fresh EIP-7702 account from `0xef0100` to `0xef0101` with EIP-7851 `SETSELFDELEGATE` (`0xA7`). After the move, legacy ECDSA-only ERC-2612 `permit()`, ERC-3009 `transferWithAuthorization()` and Permit2 `permitTransferFrom()` reverted because EIP-8151 restricted `ecrecover` returned `address(0)`, while ERC-1271 validation through `0x0113` ML-DSA-65 and EIP-8151 Bogota EIP-1153 vouching for an unupgradeable ECDSA multisig succeeded. Block production refused to mine a classical Type `0x02` transaction from the `0xef0101` account. Showed that `tx.origin == msg.sender` stays true on re-entry through a `0xef0100` delegate and drains a vault that relies on it, while an EIP-1153 transient-storage guard blocks the same attack. Deployed a 713-byte pure-Yul ERC-8801 crypto-agile PQ account that routes scheme 1 to `0x0113` ML-DSA-65 and scheme 2 to `0x0115` SLH-DSA-SHA2-128s and registers a new scheme at runtime, and checked its ERC-8547 daily action-log Merkle anchor (valid, tampered and duplicate `anchorDailyRoot`, plus valid and forged `verifyActionInclusion`) with live `eth_call`. Later the same day, `anchorDailyRoot(20261219, ...)` was written on chain (`0x54d088a816a4ce307b46958fd75e7761e6fb11a40b000e8322f8d984698e1ecf`, block `28469`, `status: 0x1`), and a duplicate `dayEpoch` write reverted (`0x7d35cf8d2826803516999d01a906fe12ee38efb9b4522e3a138e81bf9f2bc5d5`, block `28471`, `status: 0x0`). Verifier: `verifiers/verify_5051_wave14.py` (60/60).
Articles: [xone.sh](https://xone.sh/blog/wave14-eip7851-8151-7702-erc8801-erc8547-on-5051/), [xdc.dev](https://www.xdc.dev/xone/eip-7851-eip-8151-live-on-xone-5051-0xef0101-deactivation-bogota-vouching-eip-7702-reentrancy-erc-8801-erc-8547-2ecl). Sources: `contracts/wave14/`.

## Wave 15: ERC-7683-style PQ intents, ML-DSA-65 Dutch orders, BN254 / ZK precompiles and a Rust client
Settled ERC-7683-style cross-chain intents opened by a solver relaying the user's ML-DSA-65 signature through `0x0113`: tampered, replayed and double fills reverted, a 60-second intent expired with a premature refund and a late fill reverting, and the expiry refund returned 100% of escrow. Filled a linearly decaying Dutch order signed off chain with ML-DSA-65 at the exact decayed output, while pre-start, replayed, tampered and expired orders reverted. Checked the BN254 / ZK precompiles `0x05` modexp, `0x06` ecAdd, `0x07` ecMul, `0x08` ecPairing and `0x09` blake2f against reference vectors, recorded a valid Groth16-style pairing-product proof on chain and saw a tampered one revert; the `0x0a` EIP-4844 KZG point-evaluation probe failed for a known-good vector (GAP-11). A live Rust client read state, signed and sent `verifyAndRecordProof`, decoded `ProofVerified` from `eth_getLogs`, and called `0x0113` directly. Also completed the Wave 14 ERC-8547 anchor on chain. Verifier: `verifiers/verify_5051_wave15.py` (61/61).
Articles: [xone.sh](https://xone.sh/blog/wave15-erc7683-dutch-bn254-groth16-rust-on-5051/), [xdc.dev](https://www.xdc.dev/xone/pq-intents-dutch-orders-bn254-pairings-and-a-rust-client-on-xone-5051-2fff). Sources: `contracts/wave15/`.
