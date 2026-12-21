# Deployments on xOne 5051

Public registry of smart contracts deployed and exercised on the xOne 5051 devnet (`https://rpc.xone.sh/5051`, chain ID `5051`) on December 19, 2026.

Every address below was re-checked against the live RPC while this registry was built: each address has runtime bytecode, and every recorded deploy transaction receipt has `status: 0x1` at the listed block. Addresses are shown in full. Contracts created by a factory (CREATE2 children, EIP-1167 clones, ERC-6551 accounts) list the factory call as their deploy transaction.

Machine-readable manifests with the full run records (interactions, receipts, gas figures) are in [`deployments/`](deployments/).

## Waves 1-2: Lean contracts, PQ precompile verifier and full-size trending contracts

Manifest: [`deployments/wave02.json`](deployments/wave02.json)

| Contract | Live address on 5051 | Deploy tx hash | Block | Track / standard | Source |
| --- | --- | --- | ---: | --- | --- |
| `LeanERC20` | `0x3a9e3dd122bb553f12d2e4a702d3e79ff800e128` | `0xdd70c70dd615f99c7963deb6406417d31a7c09c39501c6dbb9c2daaf9f545d80` | 17729 | ERC-20 (lean) | [`contracts/wave01/LeanSuite.sol`](contracts/wave01/LeanSuite.sol) |
| `LeanWXDC` | `0x99cc9432eaedd13a9077f0e784e06ed16d501957` | not recorded | 17734 | Wrapped native WXDC (lean) | [`contracts/wave01/LeanSuite.sol`](contracts/wave01/LeanSuite.sol) |
| `LeanERC721` | `0x6c8d0c64af3ee7297dfedfce02926d212aee9590` | `0x78f311f6861f9837a6fe408828fe6c46a54405c4739d0590dfa1560848b63743` | 17740 | ERC-721 (lean) | [`contracts/wave01/LeanSuite.sol`](contracts/wave01/LeanSuite.sol) |
| `LeanERC1155` | `0xdef19f5bebd8cd31b0c92027b5f23e15dabc52d0` | not recorded | 17743 | ERC-1155 (lean) | [`contracts/wave01/LeanSuite.sol`](contracts/wave01/LeanSuite.sol) |
| `LeanMulticall3` | `0x6ef699b338aac54e8ee2b5fd4732eb0afdcd7dd1` | not recorded | 17746 | Multicall3 (lean) | [`contracts/wave01/LeanSuite.sol`](contracts/wave01/LeanSuite.sol) |
| `LeanPQVerifier` | `0x65fdb557519fac9ae6989e8b798856c984a47a9c` | `0xdc336833d257210827867b01f6fb8a458eb0c5c96d85b09d3d080a31b137cd97` | 17749 | PQ precompile verifier (0x0113 / 0x0115) | [`contracts/wave01/LeanSuite.sol`](contracts/wave01/LeanSuite.sol) |
| `FullERC20-A` | `0xcf7ca02f5cd8d0a4e1d4e547a936a9532134e675` | `0xc6f5c2bc779f2a4e873a17660436da96df60ec8ac769c2701333e91149c6a321` | 18480 | ERC-20 (XFA) | [`contracts/wave02/FullSuite.sol`](contracts/wave02/FullSuite.sol) |
| `FullERC20-B` | `0x654cda34b7db616eb1ffc10290a9a78790d87f58` | `0x58d0a02423c7d9df475adcc55e48ab28241aceaaa00400cb075848e18e803932` | 18481 | ERC-20 (XFB) | [`contracts/wave02/FullSuite.sol`](contracts/wave02/FullSuite.sol) |
| `FullAMMPair` | `0xce69a7b82203d4d8120bad1390b133f193a0b238` | `0x2d5caa0e3715e70e193fdea02eb31edd4627cfa55cef2478a38785468b2ddca4` | 18488 | Constant-product AMM pair | [`contracts/wave02/FullSuite.sol`](contracts/wave02/FullSuite.sol) |
| `FullERC721` | `0x61ecdce2eb34a37f1a07806f078fde32cf251ed3` | `0x967c1a24961ae2bfd817431dbbbe43383b18bb514ddf2a20caa9ae6caa460930` | 18499 | ERC-721 | [`contracts/wave02/FullSuite.sol`](contracts/wave02/FullSuite.sol) |
| `ERC721Holder` | `0xf97fd9e6c9df782d6e1b35c136ca7fafb40f017e` | `0x2c721f3dc6ad6b375293c4b9cbdbddceabfad59b84d9c04ff8aed0c98ffc97bb` | 18501 | ERC-721 receiver | [`contracts/wave02/FullSuite.sol`](contracts/wave02/FullSuite.sol) |
| `MultisigWallet` | `0xcbd972062f2ce57b6637fd16264a70a909c645da` | `0x3e49f95a536bc5549510494432c59843e5683da099a150d6e1eefd1360c82fee` | 18508 | 2-of-3 multisig | [`contracts/wave02/FullSuite.sol`](contracts/wave02/FullSuite.sol) |
| `GovernorTarget` | `0x0d9d2cd241113514fbf96287289de796daeb9451` | `0x0c7c88f54fffdbaf5a886c73046af5b415aff5369e70244a68537d9415e0d117` | 18565 | Governance target | [`contracts/wave02/FullSuite.sol`](contracts/wave02/FullSuite.sol) |
| `SimpleGovernor` | `0xcb8dacd46ebfa35d9a5e5fdaab00db4315ce0c7e` | `0x07405a55b00f3970bd839ee26b9aadae0740c0913672bd93139c91b67d7165c5` | 18516 | Governor | [`contracts/wave02/FullSuite.sol`](contracts/wave02/FullSuite.sol) |
| `PQSmartAccount` | `0x0737f0968cd342b21f3cefc9cd3bc5a64eeda18f` | `0x7ca7b3e8c817127cfddbddc32469c1c0744c71360e37e1678a634fed85ce00c5` | 18542 | PQ smart account (ML-DSA-65) | [`contracts/wave02/FullSuite.sol`](contracts/wave02/FullSuite.sol) |
| `SimplePermit2` | `0x58d0abb718a1ca0238d9a5c0f3a85d4f7e2945f2` | `0xa5d667528d2a81ff1de8fa22f7e03ad809d4100fcb8782686dd65b0f4c658e9a` | 18551 | Permit2-style EIP-712 approvals | [`contracts/wave02/FullSuite.sol`](contracts/wave02/FullSuite.sol) |

## Wave 3: CREATE2, timelock, WXDC, ERC-1155, Multicall3, UUPS, ERC-4626, ERC-1271 PQ

Manifest: [`deployments/wave03.json`](deployments/wave03.json)

| Contract | Live address on 5051 | Deploy tx hash | Block | Track / standard | Source |
| --- | --- | --- | ---: | --- | --- |
| `DeterministicFactory` | `0xebfb7d402d841e24023643f3fcaa76da1c3c8f78` | `0xef0d2579b17337f3a0957d1cd76fc093f3e464d6c498324bffd459b68c11ddd3` | 20335 | CREATE2 factory | [`contracts/wave03/Wave3.sol`](contracts/wave03/Wave3.sol) |
| `SimpleTimelock` | `0xd269df9b46076d19f61cff7ee9278cf28b4cb12f` | `0xa5782e7516df35bab358bdbff98a8d70080bd835a4957789a038d50b7adf5ff7` | 20339 | Timelock | [`contracts/wave03/Wave3.sol`](contracts/wave03/Wave3.sol) |
| `TimelockTarget` | `0x0ba86eb93e0b64e9842819bfc6730ab9cbd6d995` | `0xf699e7e7232634c20b59302f8564ea4f9803ab1c05142a881aea261f07609319` | 20340 | Timelock target | [`contracts/wave03/Wave3.sol`](contracts/wave03/Wave3.sol) |
| `FullWXDC` | `0x16b3a48d2c5ff627cad3c6a59060dd3bf505b001` | `0xdbee765a7214c08a8f11e305dd2929b66f5374bddaeb65831a05bc7efd0fb914` | 20355 | Wrapped native WXDC | [`contracts/wave03/Wave3.sol`](contracts/wave03/Wave3.sol) |
| `FullERC1155` | `0x8ad0949ae9f3b18f23db45390ac68285d9c7ded6` | `0x12c6b85ade7dbb93939377a4d99a036fa6e38de7cfe873d7ac2a2470b82831b8` | 20363 | ERC-1155 | [`contracts/wave03/Wave3.sol`](contracts/wave03/Wave3.sol) |
| `ERC1155Holder` | `0xae3099c156618272ea2f6b099149b277e11422e3` | `0x8c508924de6d3b342da56e4fdad94711dc5dc860f11fbc963ec4bb195f439f09` | 20365 | ERC-1155 receiver | [`contracts/wave03/Wave3.sol`](contracts/wave03/Wave3.sol) |
| `FullMulticall3` | `0x9f3f76d2ab07e6cb1c6ec7157d414481439ea095` | `0xa0d7de1fe7528aa7e3bfeee976b63bec64ac859dccf13aad3110029addbeb6e2` | 20384 | Multicall3 | [`contracts/wave03/Wave3.sol`](contracts/wave03/Wave3.sol) |
| `BoxV1` | `0x6208c02afedd90d7f11ee0e5e1712d87e0dfddd6` | `0x98ec138757d188a3d6bbeaa725f5feeffe8e17daca07e3170f2c280c1ea0ba59` | 20392 | UUPS implementation V1 | [`contracts/wave03/Wave3.sol`](contracts/wave03/Wave3.sol) |
| `ERC1967Proxy -> BoxV1` | `0x68f873584cf5ee83f9d83c742b1390a00399c0fc` | `0x6c994c1d15751c3f21270624b960a6556320e16c4ba579da378f37d6ad994a75` | 20394 | ERC-1967 / UUPS proxy | [`contracts/wave03/Wave3.sol`](contracts/wave03/Wave3.sol) |
| `BoxV2` | `0xaf77ed8e998e6f350907c7665622562bfe551679` | `0xd8d32267fa52b5db76d811bff40239f1481872060ff005a2f43936f8f3a0a675` | 20397 | UUPS implementation V2 | [`contracts/wave03/Wave3.sol`](contracts/wave03/Wave3.sol) |
| `FullERC4626` | `0xcefd47ac47824948a7ac260954408fef4f04d5e6` | `0x1952bedb0f1358e33a5a34dcde7aa54e120070b51a9e375c5907c3c02d5355c5` | 20403 | ERC-4626 vault | [`contracts/wave03/Wave3.sol`](contracts/wave03/Wave3.sol) |
| `PQERC1271Account` | `0x7f82b03e9a851e59f4a1de2046485501f4f3d28b` | `0x49398c0cf6a12d1c8a6a57573f1901e91969feea499a87d7e32a10a4aff84235` | 20416 | ERC-1271 PQ account | [`contracts/wave03/Wave3.sol`](contracts/wave03/Wave3.sol) |
| `DAppPermitConsumer` | `0xaedf95de9d470e2adbd9cf68bad9ed66d97d268c` | `0x13fcfd4d5ee4fc8ec8bf235f6bef49e2c23433f729d70cb6634ad9e2ef34e02c` | 20417 | ERC-1271 consumer dApp | [`contracts/wave03/Wave3.sol`](contracts/wave03/Wave3.sol) |
| `DeterministicVault (CREATE2 child)` | `0x34020f3acc415b3230135c4f2d0077fbf9c82a8c` | `0xc46d8ac4050feec5939184c9889a8b36170b7b6f3c35caec84f880652819c0d1` | 20336 | CREATE2 child | [`contracts/wave03/Wave3.sol`](contracts/wave03/Wave3.sol) |

## Wave 4: Lending / liquidation, staking rewards, cliff vesting

Manifest: [`deployments/wave04.json`](deployments/wave04.json)

| Contract | Live address on 5051 | Deploy tx hash | Block | Track / standard | Source |
| --- | --- | --- | ---: | --- | --- |
| `SimpleLendingPool` | `0x2d17e7d4cab711684636d0bf46dd724f385d995b` | `0xa848ab89fa225cc5cf9572ac3b4f658acf129657463b9fdde2c3b338aaebb952` | 20705 | Lending / liquidation | [`contracts/wave04/Wave4.sol`](contracts/wave04/Wave4.sol) |
| `StakingRewards` | `0x656ff2d00731095cd05fe3547d638403a2df0701` | `0x6834e64b53a93697f24bb7636f9de76efba775717abec23995d39aca48633bda` | 20746 | Staking rewards | [`contracts/wave04/Wave4.sol`](contracts/wave04/Wave4.sol) |
| `LinearCliffVesting` | `0x378b1f994e774970d552a7ade09e90212e143455` | `0x6cf89dc70f0b90f82d6a9f6beb1f8baa1440e86da81ada614a38bb6706c1a005` | 20766 | Cliff + linear vesting | [`contracts/wave04/Wave4.sol`](contracts/wave04/Wave4.sol) |

## Wave 5: PQ Safe module, gasless PQ relayer, flash loans, Merkle distributor, Dutch auction

Manifest: [`deployments/wave05.json`](deployments/wave05.json)

| Contract | Live address on 5051 | Deploy tx hash | Block | Track / standard | Source |
| --- | --- | --- | ---: | --- | --- |
| `ModularSafe` | `0x36aBd66617408ED223daE529A647914FE1B76B5F` | `0xb9b2f1690b517880cfbb28028fa77b44e3ef0fc8318926ba5cdf1e22f6f25d9c` | 21344 | Modular Safe-style multisig | [`contracts/wave05/Wave5.sol`](contracts/wave05/Wave5.sol) |
| `PQSafeModule` | `0x7F5Ab6eB624474ceFC962DfEcd0Bf3DDcc59998f` | `0x18975fdfaaa113d75c1f291f7de3533c55b8d820d8bcce0ab1f5bd6235db7005` | 21356 | PQ Safe module | [`contracts/wave05/Wave5.sol`](contracts/wave05/Wave5.sol) |
| `PQMetaTxRelayer` | `0xa83c3358d428C59CeEacf6815a829775454958ca` | `0x93c95189d5fb6ce8d1126f3e54337d6c3c4a744ee2fdbea06794ed85b8a09570` | 21368 | Gasless PQ meta-tx relayer | [`contracts/wave05/Wave5.sol`](contracts/wave05/Wave5.sol) |
| `RelayedCounter` | `0x69c16c59DB4E5A20EeC86e027670d1C626534D2C` | `0x87886079bee990c2ba908d7905e9016af13b59cf9904f62bab272ac349af7d03` | 21369 | Relayer target | [`contracts/wave05/Wave5.sol`](contracts/wave05/Wave5.sol) |
| `FlashLender` | `0xcfD22b67ac61C9764C7b8b8342B51525Bf80E784` | `0x5752dcafaaa078ab2047c06b666fdc686ed52b806af011b349a186143997d883` | 21375 | ERC-3156 flash lender | [`contracts/wave05/Wave5.sol`](contracts/wave05/Wave5.sol) |
| `FlashBorrower` | `0x889308947AB5a0717F7A7529D2dE46624514d19B` | `0x23d468a66dc9cc0b50d789d8c0cd3eb8abc8c3183ba2038ed2a91d7850979b1d` | 21376 | ERC-3156 flash borrower | [`contracts/wave05/Wave5.sol`](contracts/wave05/Wave5.sol) |
| `MerkleDistributor` | `0x10517f0326039BB520B3827f3911640108100FDF` | `0x312762461a5c65b30930060f8b3dd462c41747097addc03d4d3ed1c7312bba38` | 21384 | Merkle distributor | [`contracts/wave05/Wave5.sol`](contracts/wave05/Wave5.sol) |
| `NFTDutchAuction` | `0x5FE5D7eF33E17B4cBc676220617A7f83e8c2eD72` | `0xcff507e0efda192600e47aca80e7502e97750d7b3de49ab4b85d98344cccda22` | 21389 | NFT Dutch auction | [`contracts/wave05/Wave5.sol`](contracts/wave05/Wave5.sol) |

## Wave 6: Flash-loan arbitrage, EIP-1153 transient storage, oracles

Manifest: [`deployments/wave06.json`](deployments/wave06.json)

| Contract | Live address on 5051 | Deploy tx hash | Block | Track / standard | Source |
| --- | --- | --- | ---: | --- | --- |
| `ArbPool` | `0x00d37B0eE46E68fEA0E18A832FF6680189B1acab` | `0xfea079ea686ff95968eb471c714d540beb851f53a127a8c26e764d328575089b` | 21825 | AMM pool (arbitrage leg) | [`contracts/wave06/Wave6.sol`](contracts/wave06/Wave6.sol) |
| `FlashArbExecutor` | `0x3F9fa8fa86239346ADdEEA7402c07bCE5427758F` | `0x54e4f4fbcca2005bc21df3ca02ab7e369e317d65e235e75b06b22ad5588894dd` | 21826 | Flash-loan arbitrage executor | [`contracts/wave06/Wave6.sol`](contracts/wave06/Wave6.sol) |
| `VulnerableVault` | `0x53F1b0Af57F1Ef1D177e066F1a4Dcbd91B499e14` | `0xff723ccdcb8ad91dcc6cf936773623c641bd83748e36433b1e9b1e231e4c7a89` | 21832 | Reentrancy-vulnerable vault | [`contracts/wave06/Wave6.sol`](contracts/wave06/Wave6.sol) |
| `TransientGuardedVault` | `0x33E377b8638882400Ad11D91f1BE0910e394cE6a` | `0x9592f7a54e95fb4a2300f8e352ae428732217acc015eeb7d68a8e1536577c351` | 21833 | EIP-1153 transient-storage guard | [`contracts/wave06/Wave6.sol`](contracts/wave06/Wave6.sol) |
| `ReentrancyAttacker` | `0x751F6F07804cE21dB2c43d5E1Fd7b6D6f2F59dd6` | `0xc7980bab1c343c50df2cd5e5ed0c69eb0243a8184f40e0f5d87281d8ad5634b6` | 21834 | Reentrancy attacker (test) | [`contracts/wave06/Wave6.sol`](contracts/wave06/Wave6.sol) |
| `AggregatorV3Oracle` | `0xe5Fb04c84a0b9429021fF924Fd9A3a61CcaFd2C6` | `0x7fdf21176aaa805851bb40bd8195d9b556fa815b7aabef7f7f30c62a98d42ca4` | 21844 | Chainlink-style oracle | [`contracts/wave06/Wave6.sol`](contracts/wave06/Wave6.sol) |
| `SimpleTWAPOracle` | `0x4cFeAfD2B094B079B2448c004FdB3bc0F4f69381` | `0x1e8d000d1bd8da3bce6016f090bec02bd1d659609bac587527a376c81de3e169` | 21845 | TWAP oracle | [`contracts/wave06/Wave6.sol`](contracts/wave06/Wave6.sol) |

## Wave 7: PQ permit / Permit2, EIP-2535 diamond, EIP-1167 clones, ERC-6551, streaming, Foundry

Manifest: [`deployments/wave07.json`](deployments/wave07.json)

| Contract | Live address on 5051 | Deploy tx hash | Block | Track / standard | Source |
| --- | --- | --- | ---: | --- | --- |
| `PQPermitERC20` | `0x180B2C803483e0BF832d17C17a10347ec559D41D` | `0x6ad3b4f63102138d117fe5e60fbaa2feed78f6bbfe88ce69d3342cc80b77f2f4` | 22242 | PQ permit ERC-20 | [`contracts/wave07/Wave7.sol`](contracts/wave07/Wave7.sol) |
| `PQPermit2` | `0xC45880b5E309eB5D1F8F959Cc157920d0102e206` | `0x098de21a2a5fe105995e03a752a7b183238b774c6a60b4981acebd56ca576baa` | 22244 | PQ Permit2 | [`contracts/wave07/Wave7.sol`](contracts/wave07/Wave7.sol) |
| `DiamondCutFacet` | `0x2f68b23160E0F9CD66bcFabeF1C359a9B2E7FCA1` | `0xfd2e1582b520a3ef2929f176e74aed83cb537dd8ce62e0a694559330669c4fd4` | 22258 | EIP-2535 facet | [`contracts/wave07/Wave7.sol`](contracts/wave07/Wave7.sol) |
| `DiamondLoupeFacet` | `0xc56bD61BF375F4F068d8ec505c7DB21e892e7321` | `0x371a96dba90b19510fb2fb58cf0902309443133716ad54f80076a90a0f89640b` | 22259 | EIP-2535 facet | [`contracts/wave07/Wave7.sol`](contracts/wave07/Wave7.sol) |
| `CounterFacetV1` | `0x1022619ec8dCB23C2F31E91a9C40173cd74bBa29` | `0xa4569af748de2e2dfc354680cf97b67dffe58c9c96062508069a7b6f563da020` | 22261 | EIP-2535 facet | [`contracts/wave07/Wave7.sol`](contracts/wave07/Wave7.sol) |
| `CounterFacetV2` | `0x231dB34244C1B92b8CA8FE2F722a3b89Bdf76851` | `0xc8cf3b9f180692d2853d967ac5252c95b34bda815404179b165a2c77f1c09fc2` | 22262 | EIP-2535 facet | [`contracts/wave07/Wave7.sol`](contracts/wave07/Wave7.sol) |
| `MathFacet` | `0xF4C99d94484EC1dfbF88F99B2e045dbf2F037926` | `0x94832e174920fb2a6233c540f62920a6a95ea4d0301316247a60bd23541341e0` | 22264 | EIP-2535 facet | [`contracts/wave07/Wave7.sol`](contracts/wave07/Wave7.sol) |
| `Diamond` | `0xAbccd878778cF877da77BB1c6e505Cc4223E9c84` | `0xc0cbb6ddd9846e39a84ac4ea3c8930fe02cccfbac5b9da954d7ec6d78b6c430f` | 22265 | EIP-2535 diamond | [`contracts/wave07/Wave7.sol`](contracts/wave07/Wave7.sol) |
| `VaultCloneImpl` | `0x281F8c8E10b871234782e0F633396E82d3AE4F38` | `0xcffe9e7656326d3709b3e6e576210381d241e8b706a2b15087fec80bdc1fe2ef` | 22272 | EIP-1167 implementation | [`contracts/wave07/Wave7.sol`](contracts/wave07/Wave7.sol) |
| `ClonesFactory` | `0xc7188eD1b9C887E564F38b35243b08476B0580Cd` | `0x80127a678c591ac75f40d98dc1412374fd2f52747f31a1c8a9f1a43f22bc5e9b` | 22274 | EIP-1167 clone factory | [`contracts/wave07/Wave7.sol`](contracts/wave07/Wave7.sol) |
| `Wave7NFT` | `0x06bF22cAD7f76219dF3b645c5c3cD1FC324bF3A0` | `0xe56be56718ab3da3870f7aa58c3f90933e134e8a4eb47c537b17f28b3f50f62d` | 22284 | ERC-721 | [`contracts/wave07/Wave7.sol`](contracts/wave07/Wave7.sol) |
| `ERC6551Registry` | `0xD8318Fcd4406288011c550405EC22bcb14Fb3ee0` | `0xa1c3644b542cc27422639022860e0edb252d6602e5b4f5b2f47faed0480b471c` | 22285 | ERC-6551 registry | [`contracts/wave07/Wave7.sol`](contracts/wave07/Wave7.sol) |
| `ERC6551Account` | `0x401be180eFacd2b735664D0Eb0A8D9a7B2A33fa3` | `0xf99a03153e2ba5e3fc601c30d30cb89580fd9dbf767b535a36d3751075159f45` | 22286 | ERC-6551 account implementation | [`contracts/wave07/Wave7.sol`](contracts/wave07/Wave7.sol) |
| `SoulboundBadge` | `0x09AbAA405c3C344c082D154Ca7Eb28347ABD29dB` | `0x68db76f29d195c8fbe3eba0f910f817a15f892b087a6618c495ea5c00ec5d864` | 22287 | ERC-5192 soulbound | [`contracts/wave07/Wave7.sol`](contracts/wave07/Wave7.sol) |
| `LinearStream` | `0xB44ff166D72A70C23a20b5687A903469d53e2f35` | `0x75925bd2ca9a61eb9166b773683d9f8d3b116da78039444366cc2950a2722641` | 22298 | Token streaming | [`contracts/wave07/Wave7.sol`](contracts/wave07/Wave7.sol) |
| `TwoPartyEscrow` | `0x74C98b94cB68b78FfACD4646a9a43bEE792F92B0` | `0x013910c63ce2fdd3bc4bbbb5310669d4c83a8fd39525c40f5055bd72a1ebacfb` | 22299 | Escrow | [`contracts/wave07/Wave7.sol`](contracts/wave07/Wave7.sol) |
| `CommitRevealAuction` | `0xb1256e710488cd44133381F59Fff5Dc7B952680B` | `0x3c304a732dc92d1b3575a1271d280975bf8252225b395b7aa540f4ac8fe6a123` | 22310 | Commit-reveal auction | [`contracts/wave07/Wave7.sol`](contracts/wave07/Wave7.sol) |
| `EIP-1167 clone #1` | `0x950824258B0e22fB663aCdAE86a85568252147f4` | `0xe6eab906902dfa0e07e729c6160c13d041b39d966ca06058b456decc1ac28425` | 22275 | EIP-1167 clone | [`contracts/wave07/Wave7.sol`](contracts/wave07/Wave7.sol) |
| `EIP-1167 clone #2 (CREATE2)` | `0x21962Db17D136697f40ACC7e82E876551c7e6064` | `0xb6b9726356cb775c1dc4411d69ce686d4f9becf729e0a6e52a2ebbbd291475af` | 22277 | EIP-1167 CREATE2 clone | [`contracts/wave07/Wave7.sol`](contracts/wave07/Wave7.sol) |
| `ERC-6551 token bound account` | `0x4FA3E3b2d401CB5bE4aB5004Ca557318756BdB4D` | `0xdcbdcf7b27fc3e03b30a0cd020553fc928f99c8bec047862ed51b1622fd2fd6e` | 22289 | ERC-6551 TBA | [`contracts/wave07/Wave7.sol`](contracts/wave07/Wave7.sol) |
| `FoundryCounter (forge create)` | `0x6e682D5c58eA5B2B0cb7088fd2282dE2E71a48bB` | `0xb0b4947b49da819125c370f8076789a142313dfc66d4bd2c1eb4b8829b9e0b01` | 22359 | Foundry workflow | [`contracts/wave07/foundry/src/FoundryCounter.sol`](contracts/wave07/foundry/src/FoundryCounter.sol) |

## Wave 8: PQ guardian bridge, EIP-7702 session keys, ERC-4337 PQ paymaster, CLOB / perp, Hardhat

Manifest: [`deployments/wave08.json`](deployments/wave08.json)

| Contract | Live address on 5051 | Deploy tx hash | Block | Track / standard | Source |
| --- | --- | --- | ---: | --- | --- |
| `BridgeSourceToken` | `0x0F91418e97AD07F5dCd3cd1352d479b79C0CC7fD` | `0xbb3eaff72f4c9c8d71465dc1666c2a192b8ecbdbe4d9ea11460656b608455a64` | 22783 | Bridge source token | [`contracts/wave08/Wave8.sol`](contracts/wave08/Wave8.sol) |
| `WrappedBridgeToken` | `0x84a4255AF6Af1DAC5EB54b26C37978680E5D1638` | `0x12a04e9dd6c96887d3875f25976fe8960cda4825d633609dd4b7be75fbe83d61` | 22785 | Bridge wrapped token | [`contracts/wave08/Wave8.sol`](contracts/wave08/Wave8.sol) |
| `PQGuardianBridge` | `0xA40Ba231E5F5B4685944126875682C7C30036546` | `0x11d0bd3dca1780790a3a3713360327f9d972bf1ff99937645b09e87001f172ad` | 22786 | PQ guardian bridge (2-of-3 ML-DSA-65) | [`contracts/wave08/Wave8.sol`](contracts/wave08/Wave8.sol) |
| `SessionTargetVault` | `0x8930f9603c23b3aedaE9AC081aAD037F6A7B8320` | `0x2fe64e48accdc79f6fe3cd1666705f9068f1f687d6715b0e7ad4dccbb10fae06` | 22797 | Session-key target | [`contracts/wave08/Wave8.sol`](contracts/wave08/Wave8.sol) |
| `PQSession7702Executor` | `0x2581F6c85d9064C65c8096bd15d28b802f98D8B7` | `0xf5e0600423513b4c74d095fe75edb0400a406b99354e976246e854114b2cf40a` | 22798 | EIP-7702 PQ session keys | [`contracts/wave08/Wave8.sol`](contracts/wave08/Wave8.sol) |
| `PQEntryPoint` | `0x4B9D98928a97716EF5b46920dB52E7522A06987E` | `0x581eadb99a0b005c9a36358740d786b7216527451b4f8c1abf148ebe3d0a61ff` | 22861 | ERC-4337-style entry point | [`contracts/wave08/Wave8.sol`](contracts/wave08/Wave8.sol) |
| `PQVerifyingPaymaster` | `0xaac42EaD742FdE2E10af367C94962B179209b52c` | `0x7b62f4184aca9ef2fe3ee01a3d76f6779edfd0a0b18f7e6994038225e7f48ffd` | 22862 | ERC-4337 PQ paymaster | [`contracts/wave08/Wave8.sol`](contracts/wave08/Wave8.sol) |
| `PQ4337Account` | `0xc015905794AAAb4f66616A1978B43Bb80cCB779F` | `0xc281cbc1ae6a0ed6814efae248ffc053a25e5f63ce1e05de7dd5b27d97530d6c` | 22863 | ERC-4337 PQ account | [`contracts/wave08/Wave8.sol`](contracts/wave08/Wave8.sol) |
| `XBASE` | `0xf1cb759Fb645DE308488079792041EDa0c0AbaA8` | `0x4588f9ba7665eba1617a92ea1beeeb2542c59722f69a2707ff7fc72b2a4088cd` | 22869 | ERC-20 base | [`contracts/wave08/Wave8.sol`](contracts/wave08/Wave8.sol) |
| `XQUOTE` | `0x5A0ac01113Bdf102728b0493Cd41d73112bd7793` | `0x5fbcb864443ab288d2e664fa444bdfc473c71cccb6e92010d854f0e3d5c7a64e` | 22870 | ERC-20 quote | [`contracts/wave08/Wave8.sol`](contracts/wave08/Wave8.sol) |
| `SimpleCLOB` | `0x5E38ce48018B34533e82246155613CA7dBAa6C80` | `0xe083adf9ca691d0a323f0455d567e20d0669d092f0acee36de091e402b2da5e8` | 22871 | CLOB | [`contracts/wave08/Wave8.sol`](contracts/wave08/Wave8.sol) |
| `PerpClearinghouse` | `0x2e0bc9483fc4c008ef36738a74E36f94553075b3` | `0x46d3dc169f3b2c577355a28aee65fdc9bc39725bbc907bf215553f9ce27031d5` | 22882 | Perp clearinghouse | [`contracts/wave08/Wave8.sol`](contracts/wave08/Wave8.sol) |
| `Wave8HardhatBox (Hardhat deploy)` | `0xfb1C721b61F9e0e88CA2F3774273D3E5690af0a5` | `0xf18f6e3ba2133319df3b0a93d948ad464b3d775e9fd2798a9f1914ef88e70eb7` | 22926 | Hardhat workflow | [`contracts/wave08/hardhat/contracts/Wave8HardhatBox.sol`](contracts/wave08/hardhat/contracts/Wave8HardhatBox.sol) |

## Wave 9: Liquid staking, CDP vault, prediction market, dual-scheme PQ recovery, ERC-7579

Manifest: [`deployments/wave09.json`](deployments/wave09.json)

| Contract | Live address on 5051 | Deploy tx hash | Block | Track / standard | Source |
| --- | --- | --- | ---: | --- | --- |
| `LiquidStakingXDC` | `0xdCEfAE7a607B3364FaDD385ac81764D8cdb2A735` | `0x2a125a70cbeaf79c29219ea5feaea1a5a0f9e6bff7f3c270ee7d37b79f6acc68` | 23364 | Liquid staking (stXDC) | [`contracts/wave09/Wave9.sol`](contracts/wave09/Wave9.sol) |
| `PUSDStablecoin` | `0xe941276D347610e3062782ccC5b41187Cf7C5E25` | `0x86318fcba64b8d45be5e738cac829c090723b128df3afef2165305aba7119636` | 23379 | CDP stablecoin | [`contracts/wave09/Wave9.sol`](contracts/wave09/Wave9.sol) |
| `CDPVault` | `0x88e73912B22e1a70410cf38d77DDED65AA831Fbe` | `0x3afe907e5ee5e18edefd761344586b22fa4d079892ec14ffb7c01528080b8cc5` | 23380 | CDP vault + stability pool | [`contracts/wave09/Wave9.sol`](contracts/wave09/Wave9.sol) |
| `MockPUSDC` | `0x84914b8A5f51C5DAf68E2Fa42bC6D35ee156430E` | `0x561ad83fac3b292349b92363fbc66f70b57fef8a884ae67ffa596c493d5ad78d` | 23396 | ERC-20 (prediction market collateral) | [`contracts/wave09/Wave9.sol`](contracts/wave09/Wave9.sol) |
| `BinaryPredictionMarket` | `0x9155fB543Da2C3CE3CB6ED0a97d193C3668C1cD9` | `0x9d0eabb33ed2d4308671abb954552af1eb151dc009c2a45bcb6a61c2801a8040` | 23397 | Binary prediction market | [`contracts/wave09/Wave9.sol`](contracts/wave09/Wave9.sol) |
| `Wave9TargetCounter_T4` | `0x2f205A0c2DdF5cC4362761B71A9330E667b76452` | `0xe2084358378b02ece9a38e230ba1f87705a9c817161b04336271e1a6feaf5da8` | 23414 | Recovery wallet target | [`contracts/wave09/Wave9.sol`](contracts/wave09/Wave9.sol) |
| `DualPQRecoveryWallet` | `0xaB4b599200C258A10cbf683E199fed9c569b1C13` | `0xb3d94682d297cac055cc7cb80ac3a63b87f79473386f661307b4eeea3f900092` | 23415 | Dual-scheme PQ social recovery (0x0113 + 0x0115) | [`contracts/wave09/Wave9.sol`](contracts/wave09/Wave9.sol) |
| `Wave9TargetCounter_T5` | `0x8ccc8aa449a532d5c2b74c0e017f58a29048acb9` | `0xdf6eb9385a484504331e5051444b1aeb5de5809ab730f6a4fba53993033a9d77` | 23485 | ERC-7579 target | [`contracts/wave09/Wave9.sol`](contracts/wave09/Wave9.sol) |
| `PQMLDSAValidatorModule` | `0x2258d9a3123cb6e8196c9d9ae813d39cd1d0cbbf` | `0xeb2ac27c7d39bba00e03d016d829b881362b3f210692cfe62ad0689a86656ad8` | 23486 | ERC-7579 validator module | [`contracts/wave09/Wave9.sol`](contracts/wave09/Wave9.sol) |
| `BatchExecutorModule` | `0x26a2186f59cee3d9374108fecdc2c18ffdb04faa` | `0x88525d9cf7492996b12d828ffae064db6de8ccd381105064e066c7890c6e4c20` | 23487 | ERC-7579 executor module | [`contracts/wave09/Wave9.sol`](contracts/wave09/Wave9.sol) |
| `ERC7579Account` | `0x8c3bd77363c05a8260705d2f1a642b284f6c7821` | `0xa94b3861732f1822af6069fc787c24262f8f9db2cc12f977251e5cf13fc8c453` | 23488 | ERC-7579 modular account | [`contracts/wave09/Wave9.sol`](contracts/wave09/Wave9.sol) |

## Wave 10: ENS .xdc registry, ERC-3643 RWA, StableSwap, gasless PQ DAO, ERC-2981 royalties, disperse

Manifest: [`deployments/wave10.json`](deployments/wave10.json)

| Contract | Live address on 5051 | Deploy tx hash | Block | Track / standard | Source |
| --- | --- | --- | ---: | --- | --- |
| `XDCNameRegistry` | `0x635d36db3ee09ff58faf21be6195f57a76e21b9b` | `0xd12e0a09fef6493432138265811ca793ee98263a8548b64076d025d2e8a9d79b` | 23917 | ENS-style .xdc name registry | [`contracts/wave10/Wave10.sol`](contracts/wave10/Wave10.sol) |
| `RWAIdentityRegistry` | `0xfa214472244041a168f3b2a94ba429959e71c0e3` | `0xad43824d4891b831d0f8b33e2f2ac3a1e5cca57e11e5fd69af7bec8d108586ad` | 23938 | ERC-3643 identity registry | [`contracts/wave10/Wave10.sol`](contracts/wave10/Wave10.sol) |
| `ERC3643RWAToken` | `0x642fc194fde480d9b79c7a840d02c2487bf5aa15` | `0xe0e67494e5bc04eedde3cea6f05d1018cf39e481eb134db2f35ce078c20e2e94` | 23939 | ERC-3643 permissioned RWA token | [`contracts/wave10/Wave10.sol`](contracts/wave10/Wave10.sol) |
| `StableTokenA_sUSDC` | `0x814ef91a1d9e5dc638aeba5ec9945d2523308a8f` | `0x3124bdec640081d3f40dc0f54e1cff47e71109669d7c2e0a6ad61e746a3e0f0a` | 23951 | Stable token | [`contracts/wave10/Wave10.sol`](contracts/wave10/Wave10.sol) |
| `StableTokenB_sUSDT` | `0x020b29ad53eadf606f177aecd8f3321664ab44ff` | `0x147085101cdfd032e5cf8344a4490dfa45e007c0d9e9eca32f6d24ce8ba1bbee` | 23952 | Stable token | [`contracts/wave10/Wave10.sol`](contracts/wave10/Wave10.sol) |
| `StableSwap2Pool` | `0x48537303eaef8559bfccc3d1e4700270e661c929` | `0x33b434ae82dd68e40dab22852648287d5113fedad49c39e975615e4f8e23f5cb` | 23953 | Curve-style StableSwap | [`contracts/wave10/Wave10.sol`](contracts/wave10/Wave10.sol) |
| `PQTimelockTarget` | `0xcb09d33978fc947937dbec10d86625d1ee475d8e` | `0xce110b684748e9977ed84c928fd2a62e64bf502863f3e99ece0a315f0dc5bc29` | 23963 | DAO timelock target | [`contracts/wave10/Wave10.sol`](contracts/wave10/Wave10.sol) |
| `PQRelayedGovernor` | `0x9de0bde189604f3f304bcbd96d0c2de1cb1a078b` | `0x227cf6e3d17af1ce4b3147d38b0f6b03fd8d821073daf9a33d07a7d145f3feca` | 23964 | Gasless ML-DSA-65 DAO governor | [`contracts/wave10/Wave10.sol`](contracts/wave10/Wave10.sol) |
| `ERC2981RoyaltyNFT` | `0x9882eaafa98a7cbc22eba5d7ba445ae883779521` | `0x91e7b8abb1ee603418286d0f1997f216370e0f4f3d14dc89984edf91dafe650c` | 23980 | ERC-2981 royalty NFT | [`contracts/wave10/Wave10.sol`](contracts/wave10/Wave10.sol) |
| `RoyaltyMarketplace` | `0xdcec3209f28bec83063b764a4ce09c019fd69c89` | `0x8381a23564de4eda76586bcf9475c9eaf140128ee93d09b66c33d145970a7042` | 23981 | Royalty marketplace | [`contracts/wave10/Wave10.sol`](contracts/wave10/Wave10.sol) |
| `BatchDisperse` | `0xde08191777a79e0f15706190a2ab34e46ce5dd2d` | `0xc409dfebfe9781b3ff84aa6c90aca86235216ca03a1eebd2e449901ba9a9d3c1` | 23982 | Batch disperse | [`contracts/wave10/Wave10.sol`](contracts/wave10/Wave10.sol) |

## Wave 11: Concentrated liquidity AMM, clearing Dutch auction, PQ Merkle airdrop, covered calls, PQ trade escrow, ERC-4626 aggregator, TypeScript SDK

Manifest: [`deployments/wave11.json`](deployments/wave11.json)

| Contract | Live address on 5051 | Deploy tx hash | Block | Track / standard | Source |
| --- | --- | --- | ---: | --- | --- |
| `CLMMToken0` | `0x34bcf204b8d9dc5dcc324963c905910ef0a5d9d7` | `0x19c0abf4c03b6c7b2348c6dde7c3ebc9889418655531d14b0e7f9b2cfadca9f7` | 24439 | Concentrated liquidity AMM token 0 | [`contracts/wave11/Wave11.sol`](contracts/wave11/Wave11.sol) |
| `CLMMToken1` | `0xaa7aa8e4d8705c5e1ab55959e077d45c02a32614` | `0xc16d49f70e25a0482f3f6188cc327eb78cf329bba13de8e6e5c2e3b6215c5351` | 24440 | Concentrated liquidity AMM token 1 | [`contracts/wave11/Wave11.sol`](contracts/wave11/Wave11.sol) |
| `ConcentratedPool` | `0x1ae681e5b93835b6ed3311f6ba3514b98232e064` | `0xba962c8881a447f2242b66e282d4ec318dfcbbf0a4f8ac7cb8954a41daacbf60` | 24441 | Uniswap v3-style concentrated liquidity pool | [`contracts/wave11/Wave11.sol`](contracts/wave11/Wave11.sol) |
| `ClearingDutchAuction` | `0x38afade79404b9d894c85a0cceae6617a61f5ef5` | `0x4445397c734c0da438cd70bc59cc77fe6d2f5bb89ec8c68472c6b66c6419a7f1` | 24463 | Uniform clearing-price Dutch auction | [`contracts/wave11/Wave11.sol`](contracts/wave11/Wave11.sol) |
| `AirdropToken` | `0xac3ce39e78a829187233d5d49881119b94fa0efc` | `0xd86b33843dba125a31fe26537db08e242d242906dc2ef92881aaf821bda7e8ad` | 24475 | Merkle airdrop token | [`contracts/wave11/Wave11.sol`](contracts/wave11/Wave11.sol) |
| `PQMerkleDistributor` | `0xa7825a41e66b6d1417f9743a31df7e37ba77ac31` | `0x27aa8cdcbe96324cc54d6d0d657df47b936d5c4d72c51ab28259a961e049fb1f` | 24476 | Merkle airdrop with ML-DSA-65 delegated claim (0x0113) | [`contracts/wave11/Wave11.sol`](contracts/wave11/Wave11.sol) |
| `CoveredCallVault` | `0xaa10b167956274d1025e86dcfb1ef714995bc58b` | `0xe9e86e846483cbd2e3fa7163bc12a2b8bf457ce484324f03f4c44c6319767f43` | 24484 | European covered call vault | [`contracts/wave11/Wave11.sol`](contracts/wave11/Wave11.sol) |
| `TradeFinancePQEscrow` | `0x7f24a72fa7b2f7efaf92b3b20c8d16b817f18538` | `0x427220dc952c19c06cce24c6cf2cc069add2458605290598f2f3f04cfc8e47c8` | 24501 | Trade finance escrow with ML-DSA-65 arbiter award (0x0113) | [`contracts/wave11/Wave11.sol`](contracts/wave11/Wave11.sol) |
| `VaultUSDC` | `0x08f0e3c3d7b208f248447809263b55bc779c2e54` | `0x26cf24fe5882557f6df4f321eb5c4d3c41d822bfdf716d361d7425d39e546358` | 24508 | ERC-4626 vault underlying token | [`contracts/wave11/Wave11.sol`](contracts/wave11/Wave11.sol) |
| `MockYieldStrategyA` | `0xa9175af3919c8d5d2251a92384f4eae4709f78b2` | `0x3132f77837a24b02a04f503784deb9622ce4a93b58cb327cc491be887ba09af4` | 24509 | Yield strategy A | [`contracts/wave11/Wave11.sol`](contracts/wave11/Wave11.sol) |
| `MockYieldStrategyB` | `0xd2f8437058789b8c13bd19c8bcfbe02b52c8acb3` | `0x61a72eef9cd15585556c66ee7d68c3a4c50c88a193e999ec1217ea3444d8170d` | 24511 | Yield strategy B | [`contracts/wave11/Wave11.sol`](contracts/wave11/Wave11.sol) |
| `MultiStrategyERC4626Vault` | `0x367f9ffb4b511f509d5ca2f3c407cc3cccd57388` | `0x0b77c9866d714b1a42081753eb026cb113b03074b1455a7e42771d58ca3fc1c4` | 24512 | ERC-4626 multi-strategy vault (virtual-offset inflation defense) | [`contracts/wave11/Wave11.sol`](contracts/wave11/Wave11.sol) |
| `TSCounterBox` | `0xfe8bc16c3e3fad6b5a63c4c723a7f60f2ffd8ee7` | `0x1d3316d80ae21c891d6a016ec09b524b859ee1b87a5ebb7736e412b05b42160d` | 24553 | TypeScript SDK counter (deployed with ethers v6) | [`contracts/wave11/Wave11.sol`](contracts/wave11/Wave11.sol) |

## Wave 12: ERC-5192 soulbound, PQ EAS attestations, ERC-6909, EIP-1153 hook pool, HTLC, Vickrey auction, PT/YT, batch SVG NFT, web3.py

Manifest: [`deployments/wave12.json`](deployments/wave12.json)

| Contract | Live address on 5051 | Deploy tx hash | Block | Track / standard | Source |
| --- | --- | --- | ---: | --- | --- |
| `SoulboundCredential5192` | `0xb2e0944bb2d08030de6fcc0f8e1455ea55908f9a` | `0x0f55107f396c7669be553e3964ecc120ceb80673fb6281c7c5e14a82e89fbc91` | 25019 | ERC-5192 soulbound credential | [`contracts/wave12/Wave12.sol`](contracts/wave12/Wave12.sol) |
| `PQEASRegistry` | `0x1c6d9b470b564d0358d79dcf01bdf6b03bd0d919` | `0x97a38f42e084af2ef8ab13241d20a91fa600a79d548eaeb30f4e5f09e87cc769` | 25020 | PQ attestation registry (ML-DSA-65 via 0x0113) | [`contracts/wave12/Wave12.sol`](contracts/wave12/Wave12.sol) |
| `ERC6909MultiToken` | `0x704022410c58962fba0a4eaffa012b9d584f77ac` | `0x03edcf72e65ad7effced31e75f123eb90575d6dbc9b47f5d83ab669a9ae30aad` | 25029 | ERC-6909 multi-token | [`contracts/wave12/Wave12.sol`](contracts/wave12/Wave12.sol) |
| `DynamicFeeHook` | `0x6c45ecf11e58a41e06691cbfadce62b361c4fb82` | `0x1007e3f8bcba2ca64a16a049cbd6be378eb6a1e99bb10a4ce4b7360927d2f989` | 25031 | Dynamic fee swap hook | [`contracts/wave12/Wave12.sol`](contracts/wave12/Wave12.sol) |
| `SingletonHookPool` | `0xae1e22f29e73a73e3f801c6967f40757c2cf93a7` | `0xe9e1f895c6917319c5108804589f825e0de4f2e78c3296058164d3cfba260a35` | 25032 | Singleton pool with hooks and EIP-1153 transient storage | [`contracts/wave12/Wave12.sol`](contracts/wave12/Wave12.sol) |
| `FlashAccountingRouter` | `0x79df26a007cbcb15f92d150a3619ca328b8b0168` | `0x3877bde15a80dedb25ab992ef7a9323c098be07a7a475022c8eef2c65271f64e` | 25094 | Flash-accounting unlock router | [`contracts/wave12/Wave12.sol`](contracts/wave12/Wave12.sol) |
| `HTLCAtomicSwap` | `0x4ea67019058aa1b374f386280b2344ac902f022b` | `0xe7f31fe2fcfed3f5095db843f8f7cf2b513311b98ec46e444ba3fa87033117ba` | 25107 | HTLC atomic swap | [`contracts/wave12/Wave12.sol`](contracts/wave12/Wave12.sol) |
| `VickreyAuction` | `0x7fabb43b3b06d69f6bedff78fcedf2be1bae33a0` | `0xac6bbee0b84aa94d4de0e3a8b592ec7ab7d7ce26a5cf06824d58a3476748cdd9` | 25118 | Vickrey second-price auction | [`contracts/wave12/Wave12.sol`](contracts/wave12/Wave12.sol) |
| `PTYTUnderlying` | `0x113ac3a3f8983c0e2a639dff965a3fd0561d316c` | `0x244f743abb98f8701059a30115902b54ee258fb95207b9678be27d526403c990` | 25191 | PT/YT underlying token | [`contracts/wave12/Wave12.sol`](contracts/wave12/Wave12.sol) |
| `PrincipalToken` | `0x0a7eb5afd176adcf6fe376651f546150d077703e` | `0x6b605988da8517774ccf66ac1458f84f16914a8c2be40b0f71cf318233b5d69d` | 25192 | Principal token (PT) | [`contracts/wave12/Wave12.sol`](contracts/wave12/Wave12.sol) |
| `YieldToken` | `0x909dfb0ba56857da74da127742a67e3953e15b18` | `0xf3b22eba2165646aa75a2cee9eaf8c29259130b84da0206c9fb00a67790ffb5b` | 25193 | Yield token (YT) | [`contracts/wave12/Wave12.sol`](contracts/wave12/Wave12.sol) |
| `YieldBearingVault` | `0x80908cb3fea1bf06bbb9fb2931af0fae4af5dff1` | `0xb7c6e037974174efeba219474c9be4c305e6d5338b626c8e53d07ffb838d7039` | 25194 | Yield-bearing vault | [`contracts/wave12/Wave12.sol`](contracts/wave12/Wave12.sol) |
| `PTYTTokenizer` | `0xea1bb09bbbbac66bc300482a8e1278b129bb4b14` | `0x9a61ca6975d403a9e7e4cd812cffca61809a6a54729def0625c7e0818cda1fc0` | 25195 | Pendle-style PT/YT tokenizer | [`contracts/wave12/Wave12.sol`](contracts/wave12/Wave12.sol) |
| `PQBatchSVGNFT` | `0xfe19042075ef04bf9a764883ddc9b6fba138931f` | `0xb29bb7d53925010f7b94200445d698f499da8f7d47e383c9f0baac875ce53e83` | 25210 | Consecutive batch-mint on-chain SVG NFT with ML-DSA-65 voucher (0x0113) | [`contracts/wave12/Wave12.sol`](contracts/wave12/Wave12.sol) |

## Wave 13: PQ Send with Undo vault, hybrid 2-of-3 PQ treasury, subscription billing, bonding curve AMM, EIP-1167 beacon clones, Go client

Manifest: [`deployments/wave13.json`](deployments/wave13.json)

| Contract | Live address on 5051 | Deploy tx hash | Block | Track / standard | Source |
| --- | --- | --- | ---: | --- | --- |
| `PQReversibleVault` | `0x3caeeee5d03510060afc8968ca4de4db9f41ac08` | `0x131f4ce26b6e413a5508ce61020b8f290595324a95a5ea7020a63b8de924e52a` | 25693 | PQ Send with Undo vault (ML-DSA-65 clawback via 0x0113) | [`contracts/wave13/Wave13.sol`](contracts/wave13/Wave13.sol) |
| `HybridPQTreasury` | `0x0b64fcc5cc9e50161233b44fe8f349a2152d9baf` | `0x72b27232c1e24911cdaa9b0628e7224a4edff639512a47e4164b154bd8da97f3` | 25708 | Hybrid 2-of-3 PQ treasury (0x0113 ML-DSA-65 + 0x0115 SLH-DSA-128s) | [`contracts/wave13/Wave13.sol`](contracts/wave13/Wave13.sol) |
| `SubBillingToken` | `0x899e1399ff158233c58beeaa0e97da4c049cf866` | `0xd89d578ec216cb7cd4f427333c805faa98b285923830c053f01282ebd875d4aa` | 25774 | Subscription billing token (sbUSD) | [`contracts/wave13/Wave13.sol`](contracts/wave13/Wave13.sol) |
| `SubscriptionBilling` | `0xbfab6001e7b1c94d6f1f1dc4061d1bcf697267b4` | `0x1a45f7a8484a313ddb25043fedad0b4dd557ae5642cd719cf0633196dd4e316f` | 25775 | On-chain subscription and pull-payment billing | [`contracts/wave13/Wave13.sol`](contracts/wave13/Wave13.sol) |
| `LaunchToken` | `0xf53ce5d43234d0256024c493082b7b5d23792cbb` | `0x21b3303c8cee4236dd596f78c0dc69275f4b37dd88d1898e88f3696266b9b2ee` | 25795 | Bonding curve launch token | [`contracts/wave13/Wave13.sol`](contracts/wave13/Wave13.sol) |
| `CurveAMM` | `0xff99af4186be6e021d8be53f7323bb74cdde9134` | `0x46cd86e89a3a3d9759002995d9247c9a063df2b257c82ce80c85ae942c7c7a19` | 25979 | Constant-product AMM after graduation | [`contracts/wave13/Wave13.sol`](contracts/wave13/Wave13.sol) |
| `BondingCurveLaunchpad` | `0x02bf482b221bc6403ea89263dd27269e04e0d1ba` | `0x3cab567af488c9ccfbbc78381d4e6a0c1c04e601c0dea152aa63571c3c45e6c6` | 25980 | Bonding curve launchpad with auto-graduation | [`contracts/wave13/Wave13.sol`](contracts/wave13/Wave13.sol) |
| `CounterImplV1` | `0xefc8ce1e533f0d60387d075cac696be36132a161` | `0x9a5512054e1557d78b756df54c4d85221a7826c86780797659b0f30f3ded6dfc` | 26064 | Beacon implementation V1 (+1) | [`contracts/wave13/Wave13.sol`](contracts/wave13/Wave13.sol) |
| `CounterImplV2` | `0xe6b6a846903f61711e1f0dedcf4c5eaa3f86ebb1` | `0xc314db657b7f2462a80088d713918828a9002a06d695470f1dc0088a621f2e38` | 26150 | Beacon implementation V2 (+10) | [`contracts/wave13/Wave13.sol`](contracts/wave13/Wave13.sol) |
| `UpgradeableBeacon` | `0xfacdfe9e21ec154372a9ce6fef25a404c24c972d` | `0xdb6e54c93543ab12cdea6c6e80aab1d9db7e2c0419a1068039d593fcded91133` | 26151 | ERC-1967 UpgradeableBeacon | [`contracts/wave13/Wave13.sol`](contracts/wave13/Wave13.sol) |
| `BeaconProxy` | `0xf9bf35fa468299bc83a4de3183c72d730b377c86` | `0x0a9586a7c36e665245e588e701157d41aa2aa55a2f9394508474958048c4bcb9` | 26152 | Beacon proxy | [`contracts/wave13/Wave13.sol`](contracts/wave13/Wave13.sol) |
| `BeaconCloneFactory` | `0xf039c15497b440ba0c1227c4f5e03ba75a6850d5` | `0x67c214ab83ae1bc21cdedafda0410a867ab69ccbfb843dcc053311b0a26767a5` | 26154 | EIP-1167 beacon clone factory | [`contracts/wave13/Wave13.sol`](contracts/wave13/Wave13.sol) |
| `EIP-1167 cloneA` | `0x3d46d46cbbd5682bf7866fff4511b2dc94737108` | `0x943a5c265f11dd652fe119423784e9a2c4e165783b6072f5a7c44f00000b7caf` | 26156 | EIP-1167 cloneA created by BeaconCloneFactory | [`contracts/wave13/Wave13.sol`](contracts/wave13/Wave13.sol) |
| `EIP-1167 cloneB` | `0x018869cd04cf9add119a62926ebdc7f8e231b016` | `0x518d7e5e76caca03fd67231d41fa1766ceb3e51801a7408a244b6cd041604895` | 26157 | EIP-1167 cloneB created by BeaconCloneFactory | [`contracts/wave13/Wave13.sol`](contracts/wave13/Wave13.sol) |
| `EIP-1167 cloneC` | `0xe27d508aa6e2eaef962853d6b86fae4071d45c14` | `0x2dcd8cd65d4dd1fa1b5769ec46160012799837345c263c84dd9b14c2cb89cd76` | 26159 | EIP-1167 cloneC created by BeaconCloneFactory | [`contracts/wave13/Wave13.sol`](contracts/wave13/Wave13.sol) |

## Wave 14: EIP-7851 and EIP-8151 live, EIP-7702 tx.origin reentrancy, ERC-8801 crypto-agile PQ account, ERC-8547 action-log anchors

Manifest: [`deployments/wave14.json`](deployments/wave14.json)

| Contract | Live address on 5051 | Deploy tx hash | Block | Track / standard | Source |
| --- | --- | --- | ---: | --- | --- |
| `SelfDelegateHelper` | `0x58491e9a51ae2b50e3d284da480510e412017f67` | `0x8e222b216f54167bf01aae0ec619b84c3211ce471832505c763dc45ae2081c2b` | 26998 | EIP-7851 SETSELFDELEGATE helper (4 B runtime 0x600035a7) | raw init code `0x63600035a76000526004601cf3` (4 B runtime `0x600035a7`) |
| `PQ7851Account` | `0x7db645b966da3b0af1a08dfbd45a6026e3fa173b` | `0x445534c20537d751159c49d160f6890e94b2ef5e3b0b7d37fd143713fefc6e01` | 26999 | EIP-7851 / EIP-8151 PQ account implementation (0xef0100 -> 0xef0101, ERC-1271 ML-DSA-65, Bogota vouching) | [`contracts/wave14/Wave14.sol`](contracts/wave14/Wave14.sol) |
| `Wave14GaslessToken` | `0xf89e84498ac42e893fdf2b691aaae00350e7dc66` | `0xa974a07d684ba18095d44f8a3e90d57da5641b9d26af2fc38cef2cf48b8fa5be` | 27001 | ERC-2612 permit / ERC-3009 / Permit2 / ERC-1271 gasless token | [`contracts/wave14/Wave14.sol`](contracts/wave14/Wave14.sol) |
| `UnupgradeableMultisig` | `0xe80157ba7fe315da6eb876561096d46a9d5e6b04` | `0x32d7c349382233fb45133b983f1d10295b07fe90641f383a7892498437eb6c91` | 27003 | Unupgradeable ECDSA multisig using legacy ecrecover (EIP-8151 vouching target) | [`contracts/wave14/Wave14.sol`](contracts/wave14/Wave14.sol) |
| `VulnerableOriginVault` | `0x380e6f363eed8fb90d03b2263a4c131ac759bb23` | `0x8fd5f4eeee77bc57053a3ff9a0422a56b2b2e2ac12ed824c6250092b34ac4dcc` | 27176 | Vault guarded by tx.origin == msg.sender | [`contracts/wave14/Wave14.sol`](contracts/wave14/Wave14.sol) |
| `SafeReentrancyVault` | `0xb71b215e058814a30b7bd17f475022f562cedab3` | `0x46d5408bdd13e56aaca27e7d6e64b3643d2d345ecc103607da3d977bc08a1a8c` | 27177 | Vault guarded by EIP-1153 transient reentrancy lock | [`contracts/wave14/Wave14.sol`](contracts/wave14/Wave14.sol) |
| `Reentering7702Attacker` | `0x92410c0a5c2a27b4039606eba0638f2a6fc02837` | `0xfa0ce705eea51bf568387f4cd212f4298ac58f3c3cbf275445d96f9eb98d4436` | 27178 | EIP-7702 delegate that re-enters on receive() | [`contracts/wave14/Wave14_T234.sol`](contracts/wave14/Wave14_T234.sol) |
| `ERC8801And8547Account` | `0xe9a5f19e7957758e58925f975baa819b218486b6` | `0xc6b39872bc1b46c3df0aa1d55c7ba820141288d228f687cad85bd71aef9bd591` | 27568 | ERC-8801 crypto-agile PQ account (0x0113 / 0x0115) + ERC-8547 action-log Merkle anchor (pure Yul, 713 B) | [`contracts/wave14/ERC8801And8547.yul`](contracts/wave14/ERC8801And8547.yul) |

## Wave 15: ERC-7683-style PQ intent settlement, ML-DSA-65 Dutch order fills, BN254 / ZK precompile suite, live Rust client

Manifest: [`deployments/wave15.json`](deployments/wave15.json)

| Contract | Live address on 5051 | Deploy tx hash | Block | Track / standard | Source |
| --- | --- | --- | ---: | --- | --- |
| `IntentToken` | `0x9d4836393d879b981bc74deeec50cfc433e0034b` | `0x36e6eadd0948dcc03d3b0bbb4fd352c943dbb3aff9a82c739db2b77238234fab` | 28566 | Test token `W15IT` for intent and Dutch order settlement | [`contracts/wave15/Wave15ERC7683DutchBN254.sol`](contracts/wave15/Wave15ERC7683DutchBN254.sol) |
| `PQIntentSettlement7683` | `0x58bca54e154aa2450eed008f42dd8fc33cb46bea` | `0xa0e60bba47f8839b72f8b6016f1b99cbca6a6f48298f62a4c863dc4459be89e6` | 28691 | ERC-7683-style PQ intent settlement (ML-DSA-65 `openFor` via `0x0113`) | [`contracts/wave15/Wave15ERC7683DutchBN254.sol`](contracts/wave15/Wave15ERC7683DutchBN254.sol) |
| `DutchOrderBookPQ` | `0x2eb58f874559ff21b2a08ffd814331d3a6de5174` | `0x2ef8dfef1aaa0952bdc6c5aaa2fa26e0dfd743486ba4f2aaf8ec1202d306d6b3` | 28692 | Dutch order book with off-chain ML-DSA-65 orders and nonce bitmap | [`contracts/wave15/Wave15ERC7683DutchBN254.sol`](contracts/wave15/Wave15ERC7683DutchBN254.sol) |
| `ZKPrecompileSuite` | `0xfc5612dfdc02c230d068fa3818fa82028cd53b31` | `0x6ac0496a67b9d725db2ad45bb45596da6793cdd377b0cd170c41f8a5ff1cc136` | 28571 | BN254 / ZK precompile suite (`0x05`-`0x09`, `0x0a` probe) | [`contracts/wave15/Wave15ERC7683DutchBN254.sol`](contracts/wave15/Wave15ERC7683DutchBN254.sol) |

Superseded first versions (still deployed on chain):

| Contract | Live address on 5051 | Deploy tx hash | Block | Track / standard | Source |
| --- | --- | --- | ---: | --- | --- |
| `PQIntentSettlement7683 (v1, superseded)` | `0xc533be4928ec796810ebedfb5d82255febfe5c17` | `0x9a789115c9f0cbdca0e6e34d45dc9f60b62b0e09b290f6d63ceabd14e28a97cd` | 28568 | Superseded first version (application-level inline-assembly verifier bug; replaced by the v2 deployment above) | [`contracts/wave15/Wave15ERC7683DutchBN254.sol`](contracts/wave15/Wave15ERC7683DutchBN254.sol) |
| `DutchOrderBookPQ (v1, superseded)` | `0x96fdffe6f64f9b0b8ad4853ed788ba37d922c01e` | `0xb8f1500b43e233146ad47c3c216ee60b051f72aa39e6452149ada2c547863007` | 28569 | Superseded first version (application-level inline-assembly verifier bug; replaced by the v2 deployment above) | [`contracts/wave15/Wave15ERC7683DutchBN254.sol`](contracts/wave15/Wave15ERC7683DutchBN254.sol) |

Wave 14 follow-up: the ERC-8547 `anchorDailyRoot(20261219, ...)` write on `ERC8801And8547Account` was broadcast on chain in `0x54d088a816a4ce307b46958fd75e7761e6fb11a40b000e8322f8d984698e1ecf` (block `28469`, `status: 0x1`, `363,416` gas); the duplicate `dayEpoch` write `0x7d35cf8d2826803516999d01a906fe12ee38efb9b4522e3a138e81bf9f2bc5d5` (block `28471`) reverted with `status: 0x0`.

## Wave 16: EIP-8565 VOUCH probe, DELEGATECALL TSTORE vouch-spoofing, hybrid secp256k1 AND ML-DSA-65 account, ERC-8547 anchor completion, ERC-7683 PQ intent escrow, zero-crate Rust client

Manifest: [`deployments/wave16.json`](deployments/wave16.json)

| Contract | Live address on 5051 | Deploy tx hash | Block | Track / standard | Source |
| --- | --- | --- | ---: | --- | --- |
| `VouchProbe` | `0xf7c7de12eca984d8c9d5b7ddac1a37d996133d48` | `0x6728c500469ceb9667c982077c219b4cf8e225a2d5e051fd7d1a2568ac110d5b` | 28585 | Track 1a: EIP-8565 `VOUCH` (`0xa5`) probe (raw bytecode) | raw bytecode 0x600d600c600039600d6000f36001602aa560015f5260205ff3 |
| `ControlProbe` | `0x0fd0453f77199859445f2b654388a93837f5acfa` | `0x1152bd22307fb05f5a505e64205820e5c3be55378a87de91393b7607bd3dfb93` | 28586 | Track 1a: control probe (`0x5b` instead of `0xa5`, raw bytecode) | raw bytecode (VouchProbe init with 0xa5 replaced by 0x5b) |
| `TStoreDelegateLib` | `0x1274d0cd3b1200cc09dc10eaa5e4fbd5686176bb` | `0xf21153f5117c1085bc6db3d1426214a09f1f3dbd5af9a81bbcd3d5f9a5b9a6cf` | 28597 | Track 1b: `DELEGATECALL` library that writes transient storage | [`contracts/wave16/Wave16.sol`](contracts/wave16/Wave16.sol) |
| `MigratedSpoofAccount` | `0x25be6b9420348a7c70e51ae5a1148a825dc57912` | `0x5741c361a6d77344d49c7c45249347d3cd2818b5d2ffaf0d02cec9a48dad8cd9` | 28598 | Track 1b: `0xef0101` delegation target with `spoofViaLibrary()` | [`contracts/wave16/Wave16.sol`](contracts/wave16/Wave16.sol) |
| `UnupgradeableEcRecoverVerifier` | `0x6b03f97519d92bc60659aa1d95eb9b7e76e85985` | `0xdd741f7cb828e90900cb85350f0a2f3c5ad0769d81c70e92cd81dda7f7d992d4` | 28599 | Track 1b: EIP-8151 Bogota vouching verifier | [`contracts/wave16/Wave16.sol`](contracts/wave16/Wave16.sol) |
| `HybridK1AndMLDSAAccount` | `0x5587b377cff2824c49fdb4c4d31b99c59d0829d2` | `0x3ad091151b62f3d62353cd8caafdce8f809081077b0d711d0939d766f3866293` | 28780 | Track 2: hybrid secp256k1 AND ML-DSA-65 account with `dropClassicalKey()` | [`contracts/wave16/Wave16.sol`](contracts/wave16/Wave16.sol) |
| `ERC7683PQSettler` | `0xdab8127ddb4366dd413e83921964e2451e2dde8c` | `0x9c11e5c9f09d64badf7f76d732b119d4a4651c328309c483fb406b7943ff00ea` | 28808 | Track 4: ERC-7683 PQ intent settlement escrow | [`contracts/wave16/Wave16.sol`](contracts/wave16/Wave16.sol) |

Abandoned hybrid-account deployments (still deployed on chain):

| Contract | Live address on 5051 | Deploy tx hash | Block | Track / standard | Source |
| --- | --- | --- | ---: | --- | --- |
| `HybridK1AndMLDSAAccount (v1, abandoned)` | `0xbe95a1c7024ca8a1c8f132cf35c08ba26619a9f3` | `0xe4983d94e0a7cb16bdab018a38cedae973a650d0758a067dc6c762f9222bcbc0` | 28717 | Abandoned: v1 had no `receive()`, so plain XDC funding reverted | [`contracts/wave16/Wave16.sol`](contracts/wave16/Wave16.sol) |
| `HybridK1AndMLDSAAccount (v2, abandoned)` | `0x17b4a9f9fe1878fac4e6182b9329f54d553640c6` | `0xba692fc6d5c5310cbd4e12c9f66e2fe1478000ab6f9275356a795eb5d72fcdf4` | 28722 | Abandoned: v2 hit a `solc 0.8.28 --via-ir` optimization issue that turned the `mload(0x00)` check after `staticcall(0x0113)` into a constant revert | [`contracts/wave16/Wave16.sol`](contracts/wave16/Wave16.sol) |

Related accounts: migrated EOA `0xe5f6682985429b39811e219f9ec618fbfe8467ff` (EIP-7702 Type `0x04` to `MigratedSpoofAccount`, then EIP-7851 `0xef0101`); ERC-8547 anchor account from Wave 14 `ERC8801And8547Account` `0xe9a5f19e7957758e58925f975baa819b218486b6`.

## Wave 17: keyless native-XDC PQ vault, crypto-agile PQ token launchpad, PQ-vouched ERC-721 + ERC-2981 QNFT collection, day-to-day RPC and indexing suite

Manifest: [`deployments/wave17.json`](deployments/wave17.json)

| Contract | Live address on 5051 | Deploy tx hash | Block | Track / standard | Source |
| --- | --- | --- | ---: | --- | --- |
| `KeylessPQVault` | `0xfe9b33df4186566e3c24de4ac891fa68e62e0f60` | `0x1299d70b6032a7dc0826e4872013802761d7204effe42ef48baa27bd8acf3eb7` | 32315 | Track 1: keyless native-XDC vault released only by 0x0113 ML-DSA-65 or 0x0115 SLH-DSA-SHA2-128s EIP-712 signatures | [`contracts/wave17/Wave17.sol`](contracts/wave17/Wave17.sol) |
| `PQTokenLaunchpad` | `0xe9329c2b0ef4549a5eb67d3a9997f4ff69bb72ae` | `0x9f852d900d6afcbb1567ada75f511a82571ff21d3ed9439b2d887f4bdb97827e` | 32367 | Track 2: crypto-agile PQ token launchpad and creator fee vault | [`contracts/wave17/Wave17.sol`](contracts/wave17/Wave17.sol) |
| `LaunchpadERC20 (QALP)` | `0x0b631fc7077dba44db2fed3b4b20352ce90cd499` | `0x5b7f9361fa8df5313a80faaa558070d4502c9a1438e73dc24492241a3188f074` | 32368 | Track 2: factory-deployed LaunchpadERC20 | [`contracts/wave17/Wave17.sol`](contracts/wave17/Wave17.sol) |
| `LaunchpadERC20 (HSBT)` | `0x6a1c84d3d5516f5eb11651fd8ab0930cf35490ec` | `0x4c77bd1d644a745b41e8f2f0162a10f3c70dd4a6bc4e50b49781cc38344d964f` | 32370 | Track 2: factory-deployed LaunchpadERC20 | [`contracts/wave17/Wave17.sol`](contracts/wave17/Wave17.sol) |
| `PQQNFTCollection` | `0xdc5b43ba0e220caaf6e76fec0250f8fdc0407161` | `0xe1879e31cf6bd4d981411907b5536287be06536d267bfc7fd01931ed9d5cddf3` | 32378 | Track 3: PQ-vouched ERC-721 + ERC-2981 QNFT collection | [`contracts/wave17/Wave17.sol`](contracts/wave17/Wave17.sol) |

`QALP` and `HSBT` were created by `PQTokenLaunchpad` through internal `CREATE`; their deploy tx is the launch transaction sent to the launchpad.


## Wave 18: top x402 HTTP 402 payment use cases

Manifest: [`deployments/wave18.json`](deployments/wave18.json)

| Contract | Live address on 5051 | Deploy tx hash | Block | Track / standard | Source |
| --- | --- | --- | ---: | --- | --- |
| `X402USD` | `0xc762d36521966296fcdf3091c546c433db9b71cb` | `0x2f36896e49016ba757a066e4373e689cd3d6bb08566c9fe34fd29a0cfc0b4051` | 34142 | Settlement asset: ERC-20 with EIP-712 and EIP-3009 transferWithAuthorization | [`contracts/wave18/Wave18X402.sol`](contracts/wave18/Wave18X402.sol) |
| `X402Facilitator` | `0xd3975ae27b24ef494f78228cedeeef649b8c5582` | `0xe4ed8071f3b252a7212fa86298f1bcd7e74642a0543d620579dcc422ea8542b4` | 34143 | Pattern 1: pay-per-request API settlement | [`contracts/wave18/Wave18X402.sol`](contracts/wave18/Wave18X402.sol) |
| `X402PQFacilitator` | `0x9a9a955d5edc7a32085b05a260a8348b43618da1` | `0xdd10043aa4b7d7a3fecbc3da6e5540887da475e81e75adb88a496220762d6b63` | 34144 | Pattern 2: post-quantum x402 authorization (0x0113 ML-DSA-65, 0x0115 SLH-DSA-SHA2-128s) | [`contracts/wave18/Wave18X402.sol`](contracts/wave18/Wave18X402.sol) |
| `X402MeteredTab` | `0x2e28b1af915e2230158610848fd09e300be1a312` | `0x7ee380000ee3625909cbaf53f14525eb998ffe648d344c88e7b9f47ab4975d04` | 34145 | Pattern 3: prepaid metered credit tab | [`contracts/wave18/Wave18X402.sol`](contracts/wave18/Wave18X402.sol) |
| `X402RevenueSplit` | `0xe980a2fdc0eefc0fca780768383aca2e20674303` | `0xa229fa9125d172726fa3257195c806bc81ab10b52efdc89eff98108f0f031a5e` | 34146 | Pattern 4: atomic 70/25/5 revenue split | [`contracts/wave18/Wave18X402.sol`](contracts/wave18/Wave18X402.sol) |
| `X402PaywallPass` | `0x484bd859067a890e8b7b56c6fb26f416eb3828bd` | `0x1aba4d7405d5f2cc99dad37ac569547280283b2f392d8656232aac2aaae8f401` | 34147 | Pattern 5: permanent unlock and time-boxed access pass | [`contracts/wave18/Wave18X402.sol`](contracts/wave18/Wave18X402.sol) |
| `X402Escrow` | `0x278cf0067987e5d4550f4bcf0ae1f051613a1c8e` | `0x448e70c1a49f13b967056c8ad9b3e12009afbccfb897813bbff6aa4385d007fd` | 34148 | Pattern 6: SLA-backed conditional escrow with refund | [`contracts/wave18/Wave18X402.sol`](contracts/wave18/Wave18X402.sol) |

## Hegota EIP-7851 / EIP-8151 probe

This probe deployed no new contracts. It reused contracts from Waves 2 and 3 to test post-EIP-7702 ECDSA / `ecrecover` exposure. Manifest: [`deployments/hegota-7851-8151.json`](deployments/hegota-7851-8151.json)

| Role | Address |
| --- | --- |
| FullERC20-A (XFA) token | `0xcf7ca02f5cd8d0a4e1d4e547a936a9532134e675` |
| SimplePermit2 | `0x58d0abb718a1ca0238d9a5c0f3a85d4f7e2945f2` |
| PQERC1271Account (EIP-7702 delegation target) | `0x7f82b03e9a851e59f4a1de2046485501f4f3d28b` |
| DAppPermitConsumer | `0xaedf95de9d470e2adbd9cf68bad9ed66d97d268c` |
| Probe EOA (delegated via EIP-7702) | `0x1a68f80be40bbd5ac68a5a0c4dca91f06024e362` |
| Probe spender EOA | `0x0d581b608d9d75a2994036818a9c8209dca3190c` |
| Probe recipient EOA | `0x93364d720116b3bb9528276143c9858e5590fede` |
| Reference EIP-8141 PQ frame account | `0x1f662db9bf3aa5ce7a2f8164e228f1627eac358a` |
| Reference EIP-7702 delegated EOA | `0xdae285582ee9408af12f597fc581eccc1f6ee268` |

| Probe transaction | Tx hash |
| --- | --- |
| `REF_7702_TX` | `0xa7590422c0634337c4ffb38085436631f0f67c4b0d8334bd2e81284a8cad2c91` |
| `REF_8141_TX` | `0xbdee622a1ac430501fbd5a8a62433e6d71d58f0277fbd29a753a882d5afac65f` |
| `TX_B1_FUND_XDC` | `0x2ecd1ad582df4615cb0ca7f25788e573c5437fc6d316cdf6534786e0a1fa571b` |
| `TX_B2_FUND_XFA` | `0x756cfa0a206bab433e62088be2712e3ae127e0c07e136cf24be0501b696283a3` |
| `TX_B3_APPROVE` | `0xb8593d3e173d8805867cf5557da4d161092783bf7c21db71540d05989dd878f6` |
| `TX_B4_7702` | `0xce5f8fab1cf264576d513d143f4637c2a68f671127a3ddfc526710ac2e5c6aa4` |
| `TX_B5_CLASSICAL` | `0x1c0762fe32990d04257c0dde27bed0bdafff92004dde290b169343792eda4376` |
| `TX_B6_PERMIT2` | `0x45b35ad459c17727ac910f9cb630748f131cb2967b7f8f65f65dd3de832728fd` |
| `TX_C_ML_TAMPERED` | `0x645dd06492bd5bcf054f07673655c4e3db0d04b17f2d7407c29199612048de09` |
| `TX_C_ML_VALID` | `0xcd11a62ee6aef0fe970a184a867e57322366a1e8371a99d81771b316147a2704` |
| `TX_C_SLH_TAMPERED` | `0x18ad354bcec87f6d11db46a033cc2678d23a0761cc3f46b3eb0bb9eb725c2ff8` |
| `TX_C_SLH_VALID` | `0x782856b7e9fb5e5d72327501c2bcf892b64cb43b2fd9d5f70ccb13e6f860a54d` |
| `TRANSFER_TOPIC` | `0xddf252ad1be2c89b69c2b068fc378daa952ba7f163c4a11628f55a4df523b3ef` |
| `PERMIT_TOPIC` | `0x0b0bf031efffadb99b38efb3f72c13031b3153200d54c32d86704949cd7c70aa` |



## Wave 19: in-place post-quantum wallet rotation and single-transaction 3-of-5 ML-DSA-65 multisig

Manifest: [`deployments/wave19.json`](deployments/wave19.json)

| Contract | Live address on 5051 | Deploy tx hash | Block | Track / standard | Source |
| --- | --- | --- | --- | --- | --- |
| `Wave19Token` | `0x7CF77813139DE40b509fa7718a3794B128A25198` | `0x7348e9fa93ec9d8c91f8b12b47078cb78c503e2542b2709b47d54356d71bd32b` | 35761 | ERC-20 spending-allowance token (18 decimals) used by the in-place wallet | [`contracts/wave19/Wave19.sol`](contracts/wave19/Wave19.sol) |
| `PQProgrammableWallet` | `0x435D0d71b092BdDc31c1281224f46405A2c43b95` | `0x9e8ea08ee417e8a138b60830879cbce2bd038f10060936ca2dbe42f0b452825e` | 35762 | Track 1: in-place authority rotation ECDSA -> ML-DSA-65 (0x0113) -> SLH-DSA-SHA2-128s (0x0115) with preserved allowances | [`contracts/wave19/Wave19.sol`](contracts/wave19/Wave19.sol) |
| `PQ3of5Multisig` | `0x615af6b122E8450c100c96912F8fff2F61C0339F` | `0x8cdbd4e9e8be09dad98fcd3d855ee71a3b04a3e38824c2a3d52dabdd47382057` | 35822 | Track 2: single-transaction 3-of-5 ML-DSA-65 multisig, inline public keys vs 4-byte (uint32) public-key registry | [`contracts/wave19/Wave19.sol`](contracts/wave19/Wave19.sol) |

**Total contract addresses documented: 196** (plus the accounts referenced by the Hegota probe).


## Wave 20: ML-DSA-65 spending-policy vault and unidirectional ML-DSA-65 payment channel

Manifest: [`deployments/wave20.json`](deployments/wave20.json)

| Contract | Live address on 5051 | Deploy tx hash | Block | Track / standard | Source |
| --- | --- | --- | --- | --- | --- |
| `W20USDC` | `0xb30D8745BF3Dc5391020eda56287e5cA4b18F4D7` | `0x01dd5ff806904c63dbdc7531a6b33ebe2e3868ebc065f5c133d076d719d16c22` | 39379 | ERC-20 payment token (6 decimals) used by the policy vault and the payment channel | [`contracts/wave20/Wave20.sol`](contracts/wave20/Wave20.sol) |
| `PQAgentPaymentVault` | `0x123A74eF8CA8f73957E8ECbC3E8A93fd401CAA1f` | `0xf8f6f3aeddef1c56119e28b1d9f126b027b91032d2c48efae4d6284e1ea84d05` | 39381 | Track 1: ML-DSA-65 spending-policy vault with merchant allowlist, per-payment cap, epoch cap, deadlines, nonce replay protection, owner freeze and key rotation | [`contracts/wave20/Wave20.sol`](contracts/wave20/Wave20.sol) |
| `PQPaymentChannel` | `0x35A5Fb35C485C2c3ca2fFbB75Ed981200E4Edb2d` | `0xb08a65ae43d8710f7fbc45c5e57065dd086ed8af5deca1c48804567823441c79` | 39436 | Track 2: unidirectional ML-DSA-65 payment channel settling cumulative off-chain vouchers on-chain | [`contracts/wave20/Wave20.sol`](contracts/wave20/Wave20.sol) |

**Total contract addresses documented: 196** (plus the accounts referenced by the Hegota probe).


## Wave 21: post-quantum protocol admin guard (UUPS upgrade, mint and treasury sweep)

Manifest: [`deployments/wave21.json`](deployments/wave21.json)

| Contract | Live address on 5051 | Deploy tx hash | Block | Track / standard | Source |
| --- | --- | --- | --- | --- | --- |
| `PQProtocolGuard` | `0xf95DC55EA3931Bb2c95487333188372e40d107DC` | `0x69b23ecef5b5edcdb57f47237982c222ea5d0c938b908ed40017352d1156a2c2` | 42810 | Post-quantum protocol admin guard: privileged actions need the classical admin EOA as sender AND a valid 0x0113 ML-DSA-65 signature; break-glass freeze and rotation by the 0x0115 SLH-DSA-SHA2-128s guardian | [`contracts/wave21/Wave21.sol`](contracts/wave21/Wave21.sol) |
| `PQGuardedToken` | `0xFe1dB9cC80a33D110D8Ea06383Fe4251ee736943` | `0xd7d4689b092da17a7afc255765a045d7035fbddca041ff9b505f621f9d140af1` | 42811 | ERC-20 W21T (18 decimals) whose mint and treasury sweep are callable only by the guard | [`contracts/wave21/Wave21.sol`](contracts/wave21/Wave21.sol) |
| `ProtocolImplV1` | `0xf8546FfCB75bC4aA6e489FC74531aADe1a66e775` | `0x5c141ef3958f86c10fc5ca84a4aa7d76ceb21f453b1f323b468b215b536776e3` | 42813 | UUPS-style logic contract V1 (version 1) behind the EIP-1967 proxy; upgradeTo callable only by the guard | [`contracts/wave21/Wave21.sol`](contracts/wave21/Wave21.sol) |
| `ProtocolImplV2` | `0x8c35D299D6702EC809F236B8A70f83B61951D06B` | `0x1d7aab4daaa097cb59bdebeb3987be3067cd5e83d20dca71518dab46110f114c` | 42815 | UUPS-style logic contract V2 (version 2) behind the EIP-1967 proxy; upgradeTo callable only by the guard | [`contracts/wave21/Wave21.sol`](contracts/wave21/Wave21.sol) |
| `PQGuardedProxy` | `0x2a32e878a49ce74A82396A90153805f1982E2EF4` | `0x5efb031b4de0732cfe2424771b515c68d85f88a79cc29483e251efd4b0423b88` | 42817 | Minimal EIP-1967 proxy whose upgrades are reachable only through the guard | [`contracts/wave21/Wave21.sol`](contracts/wave21/Wave21.sol) |

**Total contract addresses documented: 196** (plus the accounts referenced by the Hegota probe).


## Wave 22: post-quantum pull oracle, atomic DeFi liquidation and SLH-DSA-SHA2-128s circuit-breaker

Manifest: [`deployments/wave22.json`](deployments/wave22.json)

| Contract | Live address on 5051 | Deploy tx hash | Block | Track / standard | Source |
| --- | --- | --- | --- | --- | --- |
| `W22Collateral` | `0x47970628438b0225a81De2EC84ea3A4099c1FbFC` | `0x46f8b8fd820e9f194d51e8e8e6edb819a7ec29dcc4823bc252159feb3ab03dd2` | 46469 | ERC-20 collateral token W22C (18 decimals) for the Wave 22 lending market | [`contracts/wave22/Wave22.sol`](contracts/wave22/Wave22.sol) |
| `W22Debt` | `0xCb713AA4bc9881d140A145f9FD294389646166b3` | `0x994f7ca6d149291b4763b63c0068afa4770aa02d5cf3fa47673894ba2c8c70e3` | 46471 | ERC-20 debt token W22D (6 decimals) for the Wave 22 lending market | [`contracts/wave22/Wave22.sol`](contracts/wave22/Wave22.sol) |
| `PQPullOracle` | `0x68847f77FC81B5456bF7150385250098bae89B42` | `0xb5dd470948a0fc20bd9d78c82d80dc948be6dda5157f6a059cd52b3503f329fe` | 46472 | 2-of-3 ML-DSA-65 (0x0113) pull oracle storing only keccak256 publisher key hashes, with a hash-based SLH-DSA-SHA2-128s (0x0115) break-glass guardian that pauses and unpauses-and-rotates a publisher slot | [`contracts/wave22/Wave22.sol`](contracts/wave22/Wave22.sol) |
| `PQLendingEngine` | `0xAD95c27b5F908B73e0ff10974202fE6538A3cfE8` | `0x04e34b9dec78c2346e233c33f730ae0cc5d528079df68cc258cc3a3a4f229714` | 46473 | Lending market (max LTV 75%, liquidation threshold 80%, bonus 5%) with atomic liquidateWithPQPrice that pushes a 2-of-3 ML-DSA-65 price report and liquidates in one transaction | [`contracts/wave22/Wave22.sol`](contracts/wave22/Wave22.sol) |

**Total contract addresses documented: 196** (plus the accounts referenced by the Hegota probe).

## Wave 23: post-quantum institutional batch settlement and SSTORE2 ML-DSA-65 public key registry

Manifest: [`deployments/wave23.json`](deployments/wave23.json)

| Contract | Live address on 5051 | Deploy tx hash | Block | Track / standard | Source |
| --- | --- | --- | --- | --- | --- |
| `W23USD` | `0xd29c8a01D55E7ae775586094ffe860949DF8FC96` | `0x7eaf9c180f449b64c56dab4a1852a3d7099f6bccca9c0d96a1b65bacadc45ca8` | 50199 | ERC-20 settlement token W23USD (6 decimals) minted to the batch settlement contract | [`contracts/wave23/Wave23.sol`](contracts/wave23/Wave23.sol) |
| `PQPubkeyCodeRegistry` | `0x50DE6866cb64f74DA5807d733b660b6136dd08aB` | `0x231b8653ebdb71ba62053987b8920096ee85ac0ffe3f3883125d7919b788f9d6` | 50201 | ML-DSA-65 public key registry that deploys each 1,952 B key once as an SSTORE2 data contract, with SLH-DSA-SHA2-128s (`0x0115`) emergency revocation | [`contracts/wave23/Wave23.sol`](contracts/wave23/Wave23.sol) |
| `PQBatchSettlement` | `0xB7FeE73905548D133a3E7C2ce2Be4A7b70DbcA0D` | `0x32bee88bb889607643fd640e8adaf6148969ba7ab65a8d1839d0b89d94e2909b` | 50203 | Institutional settlement: classical, raw-calldata ML-DSA-65, SSTORE2 registered-key and single-signature ML-DSA-65 batch payouts | [`contracts/wave23/Wave23.sol`](contracts/wave23/Wave23.sol) |
| SSTORE2 ML-DSA-65 pubkey data contract | `0xfbaca47d7bfDD3d46c30B5B1Fc86Ac28632Ca64b` | `0x95e1f6f4fcda32bc8f1c382020971243e29770b784ce8b7d28f6de637e1a7e92` | 50207 | Internal `CREATE` in `registerPubkey`; 1,953 B runtime (`0x00` prefix + 1,952 B public key) read with `EXTCODECOPY` | [`contracts/wave23/Wave23.sol`](contracts/wave23/Wave23.sol) |

**Total contract addresses documented: 200** (plus the accounts referenced by the Hegota probe).

## Wave 24: crypto-agile post-quantum verifier registry and mempool-safe commit-reveal emergency sweep

Manifest: [`deployments/wave24.json`](deployments/wave24.json)

| Contract | Live address on 5051 | Deploy tx hash | Block | Track / standard | Source |
| --- | --- | --- | --- | --- | --- |
| `W24USD` | `0xCbC217Cc980d0C1dE9b96198d0eE2EBC2Ba191b8` | `0x1793e09359e899dec432ed3a78b1e934ae38c0f0e13238f27e4d51e6f507a56b` | 53883 | ERC-20 vault token W24USD (6 decimals) minted to the commit-reveal vault | [`contracts/wave24/Wave24.sol`](contracts/wave24/Wave24.sol) |
| `MLDSA65Adapter` | `0x5c1975cb48461b841B37d78505FA9343Cc8e9EcD` | `0x55149750e9155184cd5113274b9d73f382c759c71e4ab826985a564405338377` | 53884 | Scheme 1 adapter verifying ML-DSA-65 (`0x0113`) signatures | [`contracts/wave24/Wave24.sol`](contracts/wave24/Wave24.sol) |
| `SLHDSA128sAdapter` | `0x97e2C68eBbF368115C3fC240c5D7ef0AB818820a` | `0x6c3152746d99e9d5e657fd600249e5892fecec71b60604d9f89fc9375c5139fb` | 53886 | Scheme 2 adapter verifying SLH-DSA-SHA2-128s (`0x0115`) signatures | [`contracts/wave24/Wave24.sol`](contracts/wave24/Wave24.sol) |
| `HybridDualPQAdapter` | `0x14662fC57dBdc0D5D3560d73c2bF7c4218C16E04` | `0x07fb59dcc502268d5b09e1ecb2caf4e9199d1a1de5950e70f94436a4bd475cf9` | 53888 | Scheme 3 adapter: hybrid dual-PQ, atomic AND of ML-DSA-65 (`0x0113`) and SLH-DSA-SHA2-128s (`0x0115`) | [`contracts/wave24/Wave24.sol`](contracts/wave24/Wave24.sol) |
| `PQVerifierRegistry` | `0xc117Da9566e81E20f9F92F3762BF406601c840D5` | `0x31ed86f085ded16603019bfda55540f24ca3e359093d35258b2486cfc8123662` | 53890 | Crypto-agile registry mapping `schemeId` to an adapter, with `registerScheme` and `deprecateScheme` | [`contracts/wave24/Wave24.sol`](contracts/wave24/Wave24.sol) |
| `PQCommitRevealVault` | `0x1B83ce0b191DD6C5e1F52C4039577089b98Dd9f6` | `0xed4e8e6fc893525f15d86e2755820e874c816cb086c0b4e5d5db900cac6a6f03` | 53896 | Commit-reveal emergency sweep vault with in-place scheme rotation `1 -> 3 -> 2` | [`contracts/wave24/Wave24.sol`](contracts/wave24/Wave24.sol) |

**Total contract addresses documented: 206** (plus the accounts referenced by the Hegota probe).

## Wave 25: quantum circuit breaker and PQ-only escape hatch for an ERC-4626 yield vault

Manifest: [`deployments/wave25.json`](deployments/wave25.json)

| Contract | Live address on 5051 | Deploy tx hash | Block | Track / standard | Source |
| --- | --- | --- | --- | --- | --- |
| `Wave25Asset` (`W25USD`) | `0x94Ff86443FD7A3f10f9FbB1A3872E2a62fc788E9` | `0x28102dd417eff082adf26ba2faa2f371d07efc05d033cae1cbd842cfdcff7551` | 57053 | ERC-20 vault asset W25USD (6 decimals) | [`contracts/wave25/Wave25.sol`](contracts/wave25/Wave25.sol) |
| `SSTORE2PQKeyRegistry` | `0x997BB33883457DA1EB41a0B4728725E2E19eA2b6` | `0x4edb9ba906e9ad9a059ac8dbf38a225af3dec998c1951ea21d60f98a6332920b` | 57055 | SSTORE2 registry storing each user's 1,952 B ML-DSA-65 (`0x0113`) public key once as contract code | [`contracts/wave25/Wave25.sol`](contracts/wave25/Wave25.sol) |
| `QuantumCircuitBreaker` | `0xED0775204701Ff6C80563397C4c7A40ceAfeBAd5` | `0x8dc8a111a09d65a9f1ae554a41cbcdd58b04d9a969f3e92f13117d10b012dd18` | 57057 | Mode controller (`NORMAL` / `PQ_ONLY_EMERGENCY`) driven by a hash-based `0x0115` SLH-DSA-SHA2-128s guardian | [`contracts/wave25/Wave25.sol`](contracts/wave25/Wave25.sol) |
| `PQCircuitBreakerERC4626` | `0xFde127849003FcfbcF08d1EB1735EcbDd4B40160` | `0x0547c747fec7c8eb1f9f7d564025663377f5e91b1a531ee2438bb956c9fec5b3` | 57059 | ERC-4626 yield vault with classical entrypoints frozen in emergency and a `redeemWithPQSSTORE2` PQ escape hatch | [`contracts/wave25/Wave25.sol`](contracts/wave25/Wave25.sol) |
| SSTORE2 ML-DSA-65 pubkey data contract | `0x030b2bf880C212a48F0734a8480C4a8786a18e27` | `0x3a8ca50ed1203a76280e71dd67d22c47a6e1ace8dc10e6b972f86c1eaba14705` | 57085 | Internal `CREATE` in `registerPubkey`; 1,953 B runtime (`0x00` prefix + 1,952 B public key) | [`contracts/wave25/Wave25.sol`](contracts/wave25/Wave25.sol) |

**Total contract addresses documented: 211** (plus the accounts referenced by the Hegota probe).

## Wave 26: post-quantum 2-of-3 social recovery and dead-man's-switch inheritance vault with SLH-DSA-128s owner veto

Manifest: [`deployments/wave26.json`](deployments/wave26.json)

| Contract | Live address on 5051 | Deploy tx hash | Block | Track / standard | Source |
| --- | --- | --- | --- | --- | --- |
| `Wave26Token` | `0x967ad6B4b2294A93e1Df03dA8Ea4AafcBDd879B8` | `0xcf49abdfc0a85fb2931cc3e1d147b4f7b4fcc64e0b8e60db32e04ee1dd48d0e3` | 60902 | ERC-20 vault token W26USD (6 decimals) | [`contracts/wave26/Wave26.sol`](contracts/wave26/Wave26.sol) |
| `SSTORE2PQKeyRegistry` | `0x93930F7bb8097b328c06fe668DC5465C7CACc9C6` | `0x1357297682e73a43f5f3c1aa488e88882f19b564331f075fd73a39d8e21c2c66` | 60903 | SSTORE2 registry storing each user's 1,952 B ML-DSA-65 (`0x0113`) public key once as contract code | [`contracts/wave26/Wave26.sol`](contracts/wave26/Wave26.sol) |
| `PQSocialRecoveryInheritanceVault` | `0xa88FD8ad295Bd898e56dbfDC23E03054db726d06` | `0x7b2b25e459fed9afacd5f8c615a3792e61a08497a3e01ab5f9c4753d474173b9` | 60915 | Vault with 2-of-3 SSTORE2 ML-DSA-65 social recovery, `0x0115` SLH-DSA-SHA2-128s owner veto, in-place key rotation and dead-man's-switch inheritance sweep | [`contracts/wave26/Wave26.sol`](contracts/wave26/Wave26.sol) |
| SSTORE2 ML-DSA-65 pubkey data contract (owner) | `0xaAc102F14550DD49bA60CB1B3736F5cAB44FD2e1` | `0x3152caebb031b75ee3c9d2636ee0173996871f101242996135ed682c27c020c5` | 60904 | Internal `CREATE` in `registerPubkey`; 1,953 B runtime (`0x00` prefix + 1,952 B public key) | [`contracts/wave26/Wave26.sol`](contracts/wave26/Wave26.sol) |
| SSTORE2 ML-DSA-65 pubkey data contract (guardian1) | `0x8832419A3697aE297885b6cD258b2dfBaAcd493d` | `0x0525c95d97a9c32510664d40c74bda2607e037dd102854adbfbfac5e013b62b3` | 60906 | Internal `CREATE` in `registerPubkey`; 1,953 B runtime (`0x00` prefix + 1,952 B public key) | [`contracts/wave26/Wave26.sol`](contracts/wave26/Wave26.sol) |
| SSTORE2 ML-DSA-65 pubkey data contract (guardian2) | `0xA9F907cEE40276F693E3c6330782a4A8C4fD587e` | `0x30d016ba0d1c8876e5d4e473649324e880b7843bb8afffdc2f546acaf978a3d9` | 60908 | Internal `CREATE` in `registerPubkey`; 1,953 B runtime (`0x00` prefix + 1,952 B public key) | [`contracts/wave26/Wave26.sol`](contracts/wave26/Wave26.sol) |
| SSTORE2 ML-DSA-65 pubkey data contract (guardian3) | `0x4D3a086Bc618e57F0E5A89f6A3c56D695F3f3025` | `0x8f6f31d6034907af6ce965b50fa090b0da0aec72e1920bad98cdfbb348c5ffdc` | 60910 | Internal `CREATE` in `registerPubkey`; 1,953 B runtime (`0x00` prefix + 1,952 B public key) | [`contracts/wave26/Wave26.sol`](contracts/wave26/Wave26.sol) |
| SSTORE2 ML-DSA-65 pubkey data contract (heir) | `0xB77D5EDA4b32A8e711f0DD3508123B95f21119C7` | `0xd876883471900f7e16a0200875c7010afadbad5ff7859033522bd236774fcf08` | 60911 | Internal `CREATE` in `registerPubkey`; 1,953 B runtime (`0x00` prefix + 1,952 B public key) | [`contracts/wave26/Wave26.sol`](contracts/wave26/Wave26.sol) |
| SSTORE2 ML-DSA-65 pubkey data contract (ownerNew) | `0x0529a381523266DA855Dc572b4b48dB82f7aE609` | `0x4fc5e99f50ed51dc2a49e0c625da4739548c5006b92347cc2e4266b5a9da7061` | 60913 | Internal `CREATE` in `registerPubkey`; 1,953 B runtime (`0x00` prefix + 1,952 B public key) | [`contracts/wave26/Wave26.sol`](contracts/wave26/Wave26.sol) |

**Total contract addresses documented: 220** (plus the accounts referenced by the Hegota probe).

## Wave 27: two-sided post-quantum gasless RFQ / OTC atomic swap desk with SLH-DSA-128s break-glass

Manifest: [`deployments/wave27.json`](deployments/wave27.json)

| Contract | Live address on 5051 | Deploy tx hash | Block | Track / standard | Source |
| --- | --- | --- | --- | --- | --- |
| `Wave27Token` | `0x57a242D0e46f5430EC2183D716565f593F6a35FF` | `0xaf1501e07acf19c6f587d0d8ce39b039698c5a0f4d529db908e51b4c2a86f7a8` | 8143 | ERC-20 settlement asset W27BASE (6 decimals) | [`contracts/wave27/Wave27.sol`](contracts/wave27/Wave27.sol) |
| `Wave27Token` | `0x790A16dcc1D9B4356a879276FfDdBbc657Cd29fb` | `0x7936f690984e5d0374bbf1a38417c1f06b6f50f895d8f5a65166eb17538a7fcd` | 8145 | ERC-20 settlement asset W27USD (6 decimals) | [`contracts/wave27/Wave27.sol`](contracts/wave27/Wave27.sol) |
| `SSTORE2PQKeyRegistry` | `0x249cb844C254a580158b5c62e65aF8341d5D6494` | `0x49802c3c37b78f80cce43e3771ada61d24958de63c832de88cdd7d8fc2dc7ac5` | 8147 | SSTORE2 registry storing each 1,952 B ML-DSA-65 (`0x0113`) public key once as contract code | [`contracts/wave27/Wave27.sol`](contracts/wave27/Wave27.sol) |
| `PQRfqSwapDesk` | `0xf7504B9E1f38644EA7114184103b3aa12aa296a9` | `0x2b9ebe1afd472b494ee26d673e1083fd52437da42cbd99259cc0e58e9ead7d05` | 8149 | Two-sided RFQ / OTC atomic swap desk: dual ML-DSA-65 maker and taker quotes, partial fills, gasless cancellation and withdrawal, `0x0115` SLH-DSA-SHA2-128s guardian freeze and key revocation | [`contracts/wave27/Wave27.sol`](contracts/wave27/Wave27.sol) |
| SSTORE2 ML-DSA-65 pubkey data contract (maker1) | `0x85734A277B566c019d90dEAFe5cb5Aa10DD2853B` | `0x0c48a7bedd22e7831c073e70b921a49a34205f5b08a35b5e57aecbb3bf87dfbc` | 8151 | Internal `CREATE` in `registerPubkey`; 1,953 B runtime (`0x00` prefix + 1,952 B public key) | [`contracts/wave27/Wave27.sol`](contracts/wave27/Wave27.sol) |
| SSTORE2 ML-DSA-65 pubkey data contract (maker2) | `0xf84742cAaC8a0565f779031e9f2dd3fde1D5AA73` | `0x619327150933cf8922d130fe0be2795e7860446e48a961eaf296e97ce7f62d72` | 8152 | Internal `CREATE` in `registerPubkey`; 1,953 B runtime (`0x00` prefix + 1,952 B public key) | [`contracts/wave27/Wave27.sol`](contracts/wave27/Wave27.sol) |
| SSTORE2 ML-DSA-65 pubkey data contract (taker1) | `0x604052E5C67987Bc1A6EF6709254165015390FCa` | `0x1dc72c940e193a6efd8c644a6a43dcc562171df09eace021caf3472f76732f03` | 8153 | Internal `CREATE` in `registerPubkey`; 1,953 B runtime (`0x00` prefix + 1,952 B public key) | [`contracts/wave27/Wave27.sol`](contracts/wave27/Wave27.sol) |

**Total contract addresses documented: 227** (plus the accounts referenced by the Hegota probe).
