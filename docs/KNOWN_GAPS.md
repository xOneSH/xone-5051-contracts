# Known gaps and RPC notes on xOne 5051

Status as observed on the live public RPC `https://rpc.xone.sh/5051` on December 19, 2026. Evidence is given as transaction hashes and blocks so anyone can re-check it. The verifiers in [`../verifiers/`](../verifiers/) re-check several of these items.

## Open gaps

| ID | Area | Description | Live evidence | Workaround / direction |
| --- | --- | --- | --- | --- |
| GAP-02 | RPC gas estimation | `eth_estimateGas` for contract creation (CREATE) is wrong and depends on `from`. For the same init code, the estimate from an account that has deployed before is lower than from an account that has not; the two differ by `185,057` gas in the recorded example. Deployment estimates were short of actual `gasUsed` by about 94,000 to 180,000 gas across Waves 2-10. | Identical `FullERC20` init code: `from` deployer `5,085,810`, `from` other account `5,270,867`, actual `5,228,206`. Out-of-gas deployment `0x38be1df3e91c115d73bcfa8154def5fb611c1d3c9ca50a76c2f6e44982cb96c4` (block `17679`). Default `forge create` ran out of gas at `814,180` gas (`0x3777e98c...d742`, block `22357`); the same deployment succeeded with `--gas-limit 1200000`. | Add a fixed buffer of at least `250,000` gas to CREATE gas limits until the fix is rolled out on `5051`. |
| GAP-03 | Post-quantum account security | EIP-7851 and EIP-8151 are not implemented. After an EOA delegates with EIP-7702 (`0xef0100...`), its classical ECDSA key can still send Type `0x02` transactions on `stage4PurePq`, and ERC-20 allowances can still be spent through `ecrecover` (`SimplePermit2`). | Type `0x04` delegation `0xce5f8fab1cf264576d513d143f4637c2a68f671127a3ddfc526710ac2e5c6aa4` (block `21311`), classical Type `0x02` tx `0x1c0762fe32990d04257c0dde27bed0bdafff92004dde290b169343792eda4376` (block `21313`), `SimplePermit2.permitTransferFrom` `0x45b35ad459c17727ac910f9cb630748f131cb2967b7f8f65f65dd3de832728fd` (block `21315`, balance `1,000 -> 500` XFA). | Implement EIP-7851 and EIP-8151. Meanwhile prefer native ERC-1271 post-quantum smart accounts such as `PQERC1271Account`. |
| GAP-04 | PQ precompile gas | `0x0113` and `0x0115` still report `gasIsPlaceholder: true` in `eth_getPqPrecompiles`. | Solidity `staticcall` measured `17,393` gas (`0x0113`) and `61,947` gas (`0x0115`). | Finalize gas pricing from benchmarks and set `gasIsPlaceholder` to `false`. |
| GAP-05 | RPC ergonomics | `xdc_getPqStage` returns `-32601`; there is no public faucet endpoint; transfers to a new EOA need `204,600` gas under EIP-8037. | `xdc_getPqStage` -> `-32601`; transfer tx `0xd3b4f38c...8d7a` used `204,600` gas. | Use `eth_getPqMigrationStage`. Account for EIP-8037 new-account gas on transfers to fresh addresses. |
| GAP-06 | Hegota parity | `5051` runs `leanSPHINCS-144` through the explicit verifier `0x81a3`, while the Ethereum Hegota devnet direction moves EIP-8141 to 160-bit security parameters and adds a contract-free default PQ account. | Type `0x06` tx `0xbdee622a1ac430501fbd5a8a62433e6d71d58f0277fbd29a753a882d5afac65f` (block `14978`). | Track the 160-bit parameters and the default PQ account together with EIP-7851 and EIP-8151. |
| GAP-07 | WebSocket | Public WebSocket and `eth_subscribe` are not exposed on the public RPC. | WebSocket upgrade to `wss://rpc.xone.sh/5051` returns `HTTP/1.1 405 Method Not Allowed`; `/5051/ws` and `/ws/5051` return `404`; HTTP `eth_subscribe` returns `-32601: notifications not supported`. | Poll over HTTP, or expose a WebSocket route. |
| GAP-08 | Tracing history | `debug_traceTransaction` cannot replay older blocks because historical state is pruned. | Type `0x06` tx at block `14978` and Type `0x04` tx at block `14820` return `-32000: reexec 128 is not enough to find historical state`; recent transactions trace with `callTracer`. | Use an archive-backed trace endpoint, or trace within the retained window. |
| GAP-09 | Ecosystem tooling | Upstream Foundry `cast run` local replay does not support EIP-8141 Type `0x06` transactions. | `cast run` exits `1` with `cannot convert unknown transaction type 0x06 to TxEnv`; replay of Type `0x02` transactions works. | Inspect Type `0x06` transactions with `eth_getTransactionReceipt` and node-side `debug_traceTransaction` within the retention window. |

## RPC and gas behaviour to plan for

- **`eth_getLogs` block-range cap:** a query may span at most 10,000 blocks. Wider ranges fail with `-32602: exceed maximum block range 10000`. Query in chunks; [`../tools/indexer_5051.py`](../tools/indexer_5051.py) is a working example.
- **EIP-7623 calldata floor:** transactions with large calldata pay at least the calldata floor. An ML-DSA-65 signature is 3,309 bytes; an ML-DSA-65 execution on the Wave 9 recovery wallet used `375,704` gas, set by this floor.
- **Content type:** JSON-RPC requests must be `POST` with `Content-Type: application/json`. Other requests return HTTP `405` with `POST application/json only`.
- **Pruned state history:** historical `eth_call` / `eth_getStorageAt` is served only for a recent window of blocks. Older receipts, logs and block headers remain available.

## Resolved

| ID | Resolved | Before | After |
| --- | --- | --- | --- |
| GAP-01 | December 19, 2026 (RPC fee cap raised to 50 XDC) | `1.00 XDC` cap, `gasLimit` ceiling `1,599,997`; large deployments were rejected for exceeding the fee cap. | `FullAMMPair` deployed with `9,464,783` gas (`0x2d5caa0e3715e70e193fdea02eb31edd4627cfa55cef2478a38785468b2ddca4`, block `18488`); `PQSmartAccount` deployed with `10,543,152` gas (`0x7ca7b3e8c817127cfddbddc32469c1c0744c71360e37e1678a634fed85ce00c5`, block `18542`). |
