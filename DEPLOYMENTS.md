# Deployments on xOne 5051

Public registry of smart contracts deployed and exercised on the xOne 5051 devnet (`https://rpc.xone.sh/5051`, chain ID `5051`) on December 19, 2026.

Every address below was re-checked against the live RPC while this registry was built: each address has runtime bytecode, and every recorded deploy transaction receipt has `status: 0x1` at the listed block. Addresses are shown in full. Contracts created by a factory (CREATE2 children, EIP-1167 clones, ERC-6551 accounts) list the factory call as their deploy transaction.

Machine-readable manifests with the full run records (interactions, receipts, gas figures) are in [`deployments/`](deployments/).

## Live after the 5051 re-genesis (2026-12-23)

The 5051 chain was re-genesised on 2026-12-23. The contracts were deployed again on 2026-12-26 from a post-quantum frame account through the CREATE2 deployer. Addresses, salts, transactions and blocks: [`deployments/redeploy-5051-20261226.json`](deployments/redeploy-5051-20261226.json). Modified sources and notes: [`redeploy/README.md`](redeploy/README.md). The sections below are earlier chains.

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

### Contracts by wave and folder

Folders with no table here (for example `wave27`) were not redeployed on the reset chain by the campaign.

#### `lane helpers`

| Contract | Address | Deploy tx | Block | Gas used |
| --- | --- | --- | ---: | ---: |
| `PQPrecompileCaller` | [`0xafc8b6b51ae4ae087937307bc320e2be4b896979`](https://scan.xone.sh/address/0xafc8b6b51ae4ae087937307bc320e2be4b896979) | [`0xe5c375ff…954cb4`](https://scan.xone.sh/tx/0xe5c375ffa57d827feec9c13aff6d1c51459cfb7a65cb2180f51edfb892954cb4) | [9516](https://scan.xone.sh/block/9516) | 1,438,778 |
| `Delegate7702` | [`0xa4e2d8d2e3725b46f8cb92dcb31856a07d4c6a78`](https://scan.xone.sh/address/0xa4e2d8d2e3725b46f8cb92dcb31856a07d4c6a78) | [`0x17ad3548…f780de`](https://scan.xone.sh/tx/0x17ad354836ee918a54b7ad92248ae5934bc0eeb1cf9a33ec49b0464ad9f780de) | [9517](https://scan.xone.sh/block/9517) | 624,039 |

#### `raw init code`

| Contract | Address | Deploy tx | Block | Gas used |
| --- | --- | --- | ---: | ---: |
| `LeanSphincsFrameAccount (xOneRS labs/pq frame_account.rs account_code(0x81a3))` | [`0xfdacf5f86401b6958ebe89b51cd08555eccd9cb6`](https://scan.xone.sh/address/0xfdacf5f86401b6958ebe89b51cd08555eccd9cb6) | [`0xbb88b2ae…c59f8b`](https://scan.xone.sh/tx/0xbb88b2aef673bc8d03339ea312c721e50d1ec4515d3aa54cd6567f1a7cc59f8b) | [9627](https://scan.xone.sh/block/9627) | 381,541 |
| `w14.SelfDelegateHelper` | [`0x976fffd303e1f81d8b2b68eca47d58dcd388c7e1`](https://scan.xone.sh/address/0x976fffd303e1f81d8b2b68eca47d58dcd388c7e1) | [`0x38829c61…2f01e2`](https://scan.xone.sh/tx/0x38829c616de3a67332230fe06717c42074e7491423ef2fc1a7249e8f7f2f01e2) | [9947](https://scan.xone.sh/block/9947) | 213,930 |
| `w16.VouchProbe` | [`0x3102f39d9793d1bad08065005f38ce29e4567efd`](https://scan.xone.sh/address/0x3102f39d9793d1bad08065005f38ce29e4567efd) | [`0x7c71ad64…dd626b`](https://scan.xone.sh/tx/0x7c71ad642ab677b8f9f53539c27cb2d3c488ff6e42012f52feaebe22dedd626b) | [10150](https://scan.xone.sh/block/10150) | 227,898 |
| `w16.ControlProbe` | [`0xd2df1e6416bc17584813f9cea17900ac2828a447`](https://scan.xone.sh/address/0xd2df1e6416bc17584813f9cea17900ac2828a447) | [`0x8e24ef86…f522f3`](https://scan.xone.sh/tx/0x8e24ef861573ba626afd740cffef16df0d2ae55313d23bd7e9c43bbdbef522f3) | [10151](https://scan.xone.sh/block/10151) | 227,898 |
| `w16.SelfDelegateHelper` | [`0xfa939bc060ba67865bfbaf033e2ed431383c27dc`](https://scan.xone.sh/address/0xfa939bc060ba67865bfbaf033e2ed431383c27dc) | [`0xb3d50eb4…441f8b`](https://scan.xone.sh/tx/0xb3d50eb4bd8cbc2acf0ebda7d75a139f975992923ec6d6d93b8d8f1f0b441f8b) | [10158](https://scan.xone.sh/block/10158) | 213,930 |

#### `bunker-mode-e2e`

| Contract | Address | Deploy tx | Block | Gas used |
| --- | --- | --- | ---: | ---: |
| `BunkerUSD` | [`0x4129f5faf898b832b4f568ce7c83672f8b3f0b64`](https://scan.xone.sh/address/0x4129f5faf898b832b4f568ce7c83672f8b3f0b64) | [`0xb903c1f3…1676a6`](https://scan.xone.sh/tx/0xb903c1f3309ee1bef450fbc2137b2b873b555c2657e70d6d7e2c7590611676a6) | [9666](https://scan.xone.sh/block/9666) | 2,517,652 |
| `BunkerSmartAccount` | [`0x7c987432920597b0491fc9f64df35ece888ca936`](https://scan.xone.sh/address/0x7c987432920597b0491fc9f64df35ece888ca936) | [`0x850fb4f4…1de6a9`](https://scan.xone.sh/tx/0x850fb4f4e3e11ccead5d1ce0cd7560c4cbdcc5eb7c59ef50cc8a8faaf91de6a9) | [9668](https://scan.xone.sh/block/9668) | 8,953,185 |

#### `privnet-article6-stage4`

| Contract | Address | Deploy tx | Block | Gas used |
| --- | --- | --- | ---: | ---: |
| `Stage4Token` | [`0xdcdfc8e0820cf31af50e61ec8d5af569a718b971`](https://scan.xone.sh/address/0xdcdfc8e0820cf31af50e61ec8d5af569a718b971) | [`0x10967834…7b8442`](https://scan.xone.sh/tx/0x109678342ddf0936e54f85353f3a3616a2a1ec9e6f0c8fd59569d523527b8442) | [9881](https://scan.xone.sh/block/9881) | 2,687,981 |
| `Stage4NFT` | [`0xfa6c7005d924a6f944e1ed9d372c027a9c0e3c4f`](https://scan.xone.sh/address/0xfa6c7005d924a6f944e1ed9d372c027a9c0e3c4f) | [`0xd6705be3…b311ce`](https://scan.xone.sh/tx/0xd6705be35c4912abfaff29aa32fedea9fbe8af3ec03168002db75d206ab311ce) | [9892](https://scan.xone.sh/block/9892) | 4,433,953 |
| `Stage4NFTReceiver` | [`0xe557f828abf47165cdb68b9048c281e8003d860c`](https://scan.xone.sh/address/0xe557f828abf47165cdb68b9048c281e8003d860c) | [`0xaec4613d…aad278`](https://scan.xone.sh/tx/0xaec4613d68367be2bc950e82d8d13aae896f97b287133d6cfaaaa16aadaad278) | [9893](https://scan.xone.sh/block/9893) | 571,445 |
| `Stage4LogicV1` | [`0x8edd1a99352644dd3830fcb1ab8d6e44c54643e6`](https://scan.xone.sh/address/0x8edd1a99352644dd3830fcb1ab8d6e44c54643e6) | [`0x0c817bcc…52700a`](https://scan.xone.sh/tx/0x0c817bcc30e37a2774e2ccb197e356fd43fccc4e7363473691445df4f152700a) | [9903](https://scan.xone.sh/block/9903) | 1,095,431 |
| `Stage4LogicV2` | [`0x2804e627d40d33b1b0b80e66f440351d02213214`](https://scan.xone.sh/address/0x2804e627d40d33b1b0b80e66f440351d02213214) | [`0xbd22e7a4…139c26`](https://scan.xone.sh/tx/0xbd22e7a4563feb030dc0a5e10f1249a8ffe4842f55f1e08984087abaa4139c26) | [9904](https://scan.xone.sh/block/9904) | 1,219,142 |
| `Stage4Proxy` | [`0x0ba9283ebae75bb6d1be2e25bb8942e709379ae8`](https://scan.xone.sh/address/0x0ba9283ebae75bb6d1be2e25bb8942e709379ae8) | [`0x819f906a…bd45a7`](https://scan.xone.sh/tx/0x819f906a5b53eed4dc1bf0f3a8235015f38c56735d63bd3ce128e78befbd45a7) | [9905](https://scan.xone.sh/block/9905) | 779,288 |
| `Stage4Escrow` | [`0x70ee7fa3e0725980758d705fd042354d11726a32`](https://scan.xone.sh/address/0x70ee7fa3e0725980758d705fd042354d11726a32) | [`0x38acff5f…d732f7`](https://scan.xone.sh/tx/0x38acff5fd97b90231179f327cd4d2b0bef9912345e02b658cd860f665bd732f7) | [9911](https://scan.xone.sh/block/9911) | 2,171,253 |
| `Stage4Escrow` | [`0x133bbde6f09cde914ea98333e98261edc8f38ea7`](https://scan.xone.sh/address/0x133bbde6f09cde914ea98333e98261edc8f38ea7) | [`0xbd9e6c2a…2e3e77`](https://scan.xone.sh/tx/0xbd9e6c2a012c651c6e95df9c8a104da74d993daf6f142bdb9a25f94e7c2e3e77) | [9917](https://scan.xone.sh/block/9917) | 2,171,253 |
| `Stage4PQAccount` | [`0xd9e878d9351a0d6fc020cad4caf45980e8054205`](https://scan.xone.sh/address/0xd9e878d9351a0d6fc020cad4caf45980e8054205) | [`0x4645868a…7ebc82`](https://scan.xone.sh/tx/0x4645868a9a1887980dbaf9f9e2fc6a0022b6579e7f64ad844efd0724887ebc82) | [9921](https://scan.xone.sh/block/9921) | 3,529,185 |
| `Stage4PQMultisig` | [`0x74398b52e5f6fb9df7dcff32179d64c4e44a7c5e`](https://scan.xone.sh/address/0x74398b52e5f6fb9df7dcff32179d64c4e44a7c5e) | [`0x821eed17…d89e49`](https://scan.xone.sh/tx/0x821eed1723afde3b6b3b8edbffd0db6f67946b2bb961cb544c186c0e60d89e49) | [9934](https://scan.xone.sh/block/9934) | 3,116,112 |

#### `privnet-article2-validators`

| Contract | Address | Deploy tx | Block | Gas used |
| --- | --- | --- | ---: | ---: |
| `XDCValidator` | [`0xc5fa532ad97f58ceebdf12c13ee3cd72fb0fb0ed`](https://scan.xone.sh/address/0xc5fa532ad97f58ceebdf12c13ee3cd72fb0fb0ed) | [`0x420cdc39…cdb00a`](https://scan.xone.sh/tx/0x420cdc394ab3285efd74878e4e2b96105f960e7681ece7f57e60da4dbdcdb00a) | [9969](https://scan.xone.sh/block/9969) | 24,559,947 |
| `PQRegistry` | [`0x102361c7630c59d2724d153b0c4de7bc51e7da55`](https://scan.xone.sh/address/0x102361c7630c59d2724d153b0c4de7bc51e7da55) | [`0xa9f3a669…533f4a`](https://scan.xone.sh/tx/0xa9f3a669a12921526d6ee1f1587b70d7477e99a40a7530a0973cb8dcde533f4a) | [10020](https://scan.xone.sh/block/10020) | 23,674,757 |

#### `wave01`

| Contract | Address | Deploy tx | Block | Gas used |
| --- | --- | --- | ---: | ---: |
| `LeanERC20` | [`0x5daf966a95dbe24c1e79962e7b3379f98680fcc6`](https://scan.xone.sh/address/0x5daf966a95dbe24c1e79962e7b3379f98680fcc6) | [`0x8499251e…39965f`](https://scan.xone.sh/tx/0x8499251e4702dfa7d106fd18aa2b9293d0cd32476e3db81d63908c17a039965f) | [9452](https://scan.xone.sh/block/9452) | 1,729,702 |
| `LeanERC20` | [`0xdc01f43ac6d2f8a2a9de3a34ef0cd40e423b6d2d`](https://scan.xone.sh/address/0xdc01f43ac6d2f8a2a9de3a34ef0cd40e423b6d2d) | [`0xe4d45c3b…2be251`](https://scan.xone.sh/tx/0xe4d45c3bd5c408cc35d18fd0d32517fbda8473c574294714362c0e200c2be251) | [9454](https://scan.xone.sh/block/9454) | 1,729,702 |
| `LeanWXDC` | [`0x6ae73218ab39ef58811e5294b5381697d0a8a686`](https://scan.xone.sh/address/0x6ae73218ab39ef58811e5294b5381697d0a8a686) | [`0x3c964555…ba62e2`](https://scan.xone.sh/tx/0x3c96455543ac08a2630b1c0e6508f0e35d4042f610ee854a85e5709944ba62e2) | [9461](https://scan.xone.sh/block/9461) | 1,220,736 |
| `LeanERC721` | [`0x221a27978ba77d78a9e68d70dd4b16304b17d1a2`](https://scan.xone.sh/address/0x221a27978ba77d78a9e68d70dd4b16304b17d1a2) | [`0x6c38713b…f83e45`](https://scan.xone.sh/tx/0x6c38713b3a0da4862d5d89b743459fd54a45884a90d22168f141688bc0f83e45) | [9469](https://scan.xone.sh/block/9469) | 1,143,396 |
| `LeanERC1155` | [`0xbd1e553e2d1d72306ea267c620daa5d5639af063`](https://scan.xone.sh/address/0xbd1e553e2d1d72306ea267c620daa5d5639af063) | [`0xae7db813…79404d`](https://scan.xone.sh/tx/0xae7db8139d00e98208f893e1e3ff4b20773435549f00ce11eee1e50e9079404d) | [9476](https://scan.xone.sh/block/9476) | 1,188,412 |
| `LeanMulticall3` | [`0xd0487c4f8850d924860b01bd90c51c009ad00fc8`](https://scan.xone.sh/address/0xd0487c4f8850d924860b01bd90c51c009ad00fc8) | [`0x24c10242…22a175`](https://scan.xone.sh/tx/0x24c102426aedafd2ca86e0b853d8465ded6a554814295849f8f0c98a2522a175) | [9484](https://scan.xone.sh/block/9484) | 1,610,549 |
| `LeanAMMPair` | [`0xfb5b6e2009012ded551c36c85a82afe3586b15a2`](https://scan.xone.sh/address/0xfb5b6e2009012ded551c36c85a82afe3586b15a2) | [`0xa964c4bd…d9659f`](https://scan.xone.sh/tx/0xa964c4bdebc040659ab7d3108b3e17f4f0273fc41b9289a8da1acd096dd9659f) | [9488](https://scan.xone.sh/block/9488) | 2,992,513 |
| `LeanPQVerifier` | [`0x0e31c56d0d24bd27784f188da0e1850d4ffcb580`](https://scan.xone.sh/address/0x0e31c56d0d24bd27784f188da0e1850d4ffcb580) | [`0x2adb6fc7…597025`](https://scan.xone.sh/tx/0x2adb6fc7e85e26ca19473a0f184201e50f7b457cf6ff5135487f29bba0597025) | [9498](https://scan.xone.sh/block/9498) | 1,301,178 |

#### `wave02`

| Contract | Address | Deploy tx | Block | Gas used |
| --- | --- | --- | ---: | ---: |
| `FullERC20` | [`0x50baf5c3f3db64d70b86b9f6d3025f8ba1d91856`](https://scan.xone.sh/address/0x50baf5c3f3db64d70b86b9f6d3025f8ba1d91856) | [`0xeab8ea45…b2ff02`](https://scan.xone.sh/tx/0xeab8ea45d30fd5e5897b778f625ad8ebdeb908ffbcc454c12548250724b2ff02) | [9516](https://scan.xone.sh/block/9516) | 5,228,122 |
| `FullAMMPair` | [`0xf141949fa3c7d19bf42f200ad8cbc9ecfd83b190`](https://scan.xone.sh/address/0xf141949fa3c7d19bf42f200ad8cbc9ecfd83b190) | [`0x7dc6dd55…be8456`](https://scan.xone.sh/tx/0x7dc6dd55d11b4930c8118aa46ca9afd746bd6c689bf671eb3c010b32f3be8456) | [9540](https://scan.xone.sh/block/9540) | 9,464,783 |
| `ERC721Holder` | [`0x9c9e5be81b83066116e8631571005168c1dc4207`](https://scan.xone.sh/address/0x9c9e5be81b83066116e8631571005168c1dc4207) | [`0x0e3b3187…0001a8`](https://scan.xone.sh/tx/0x0e3b318759fcff778b295441baab546fd181031ecf5e0da120082ad4ec0001a8) | [9556](https://scan.xone.sh/block/9556) | 814,049 |
| `FullERC721` | [`0x7e0cf8265751a86501f70b34a69f7be1d3253b87`](https://scan.xone.sh/address/0x7e0cf8265751a86501f70b34a69f7be1d3253b87) | [`0x78a7a517…0b9512`](https://scan.xone.sh/tx/0x78a7a5173eadf92c0b800e32d985c99ad8d2c42af3a984c8be1cd865900b9512) | [9557](https://scan.xone.sh/block/9557) | 7,420,777 |
| `MultisigWallet` | [`0x5006cbbc19628c974edb8fac8963a9e1da60490a`](https://scan.xone.sh/address/0x5006cbbc19628c974edb8fac8963a9e1da60490a) | [`0x7f60c0a0…3a6ae8`](https://scan.xone.sh/tx/0x7f60c0a056345a6af05b811bc3798b35df00c39b594bddb40d46d6e7e93a6ae8) | [9581](https://scan.xone.sh/block/9581) | 6,705,901 |
| `GovernorTarget` | [`0xc0fc7629921430229ed3f791616fca71de8c699f`](https://scan.xone.sh/address/0xc0fc7629921430229ed3f791616fca71de8c699f) | [`0xd9814fac…a6318c`](https://scan.xone.sh/tx/0xd9814facb162603be4511a7d2174bafa955cd813da56889c94f858517fa6318c) | [9600](https://scan.xone.sh/block/9600) | 2,406,089 |
| `SimpleGovernor` | [`0xf7c6c0d4c4d4c654aa11909936f44fdab58bb8fe`](https://scan.xone.sh/address/0xf7c6c0d4c4d4c654aa11909936f44fdab58bb8fe) | [`0xca5783de…ec6655`](https://scan.xone.sh/tx/0xca5783deacc0e4549d05bfd90570c7d59a573a9871c711f8d287d200c3ec6655) | [9601](https://scan.xone.sh/block/9601) | 5,885,457 |
| `PQSmartAccount` | [`0x3bbbb8bc392eb26b3475b25450870fd50b99d39a`](https://scan.xone.sh/address/0x3bbbb8bc392eb26b3475b25450870fd50b99d39a) | [`0x96fe626e…40066e`](https://scan.xone.sh/tx/0x96fe626ebc6c9c9ea255df8911eb12e172deede088a933e891b6a5520a40066e) | [9608](https://scan.xone.sh/block/9608) | 10,543,212 |
| `SimplePermit2` | [`0x06c83244cedbf285eedec0c1e850b27c7d5507df`](https://scan.xone.sh/address/0x06c83244cedbf285eedec0c1e850b27c7d5507df) | [`0xf8418374…66a853`](https://scan.xone.sh/tx/0xf841837467296b6515b17cec4507396b63697df5ca700f3b65ae2230fe66a853) | [9621](https://scan.xone.sh/block/9621) | 2,654,511 |
| `FullAMMPair` | [`0x65e9d0fa2607ecd6c64655eae8c6b46c47b964e0`](https://scan.xone.sh/address/0x65e9d0fa2607ecd6c64655eae8c6b46c47b964e0) | [`0x61808ce3…5ca48f`](https://scan.xone.sh/tx/0x61808ce326664a39c4dcd5aa39d96fbc0217683db72d0940b3480b170d5ca48f) | [9700](https://scan.xone.sh/block/9700) | 9,464,783 |

#### `wave03`

| Contract | Address | Deploy tx | Block | Gas used |
| --- | --- | --- | ---: | ---: |
| `DeterministicFactory` | [`0xdefcc4f9ec2bce9b7918d3c2eb6b0f6ec3418cb6`](https://scan.xone.sh/address/0xdefcc4f9ec2bce9b7918d3c2eb6b0f6ec3418cb6) | [`0x70116ac3…507d79`](https://scan.xone.sh/tx/0x70116ac32939190ea1d70ba45546447fa3932a51bad900ddaa1839ab09507d79) | [9662](https://scan.xone.sh/block/9662) | 1,067,639 |
| `SimpleTimelock` | [`0x1e55173aec502a38c2f4070361386cbb091c4d29`](https://scan.xone.sh/address/0x1e55173aec502a38c2f4070361386cbb091c4d29) | [`0x32a3ce10…1009c2`](https://scan.xone.sh/tx/0x32a3ce104664251f722cfab9fff980519d8935d33db02c263acc23b35c1009c2) | [9670](https://scan.xone.sh/block/9670) | 2,948,419 |
| `TimelockTarget` | [`0x43370b0119a267853af9f4cac6a7e70b920c17d7`](https://scan.xone.sh/address/0x43370b0119a267853af9f4cac6a7e70b920c17d7) | [`0x487f13eb…471006`](https://scan.xone.sh/tx/0x487f13eb29b46e245c117160bda56d276952bb5624f02142b2071bd34a471006) | [9671](https://scan.xone.sh/block/9671) | 916,468 |
| `FullWXDC` | [`0x4ecac1413a60c20e0e37bd416762ff66dffc844d`](https://scan.xone.sh/address/0x4ecac1413a60c20e0e37bd416762ff66dffc844d) | [`0x3c040119…051900`](https://scan.xone.sh/tx/0x3c040119e218aa184e841061fdb7771b9206974239d25c4450632d218b051900) | [9685](https://scan.xone.sh/block/9685) | 3,638,881 |
| `ERC1155Holder` | [`0x601c5b4698d0920ae3b3f74f3a45742e1a1a5dd2`](https://scan.xone.sh/address/0x601c5b4698d0920ae3b3f74f3a45742e1a1a5dd2) | [`0xf896b3df…066599`](https://scan.xone.sh/tx/0xf896b3df22a1ec6c5d8c6dbb2da9f2e5e6ead503dfc183a14d7b223907066599) | [9698](https://scan.xone.sh/block/9698) | 1,698,745 |
| `FullERC1155` | [`0xf0f16bbe3b63d134a2e3a683715bb714a6a77172`](https://scan.xone.sh/address/0xf0f16bbe3b63d134a2e3a683715bb714a6a77172) | [`0x5516b742…5b911e`](https://scan.xone.sh/tx/0x5516b7423ec31712260bb3aab021d8c7e1e1c45e38d1cb1e3c5d8a26665b911e) | [9700](https://scan.xone.sh/block/9700) | 7,981,246 |
| `FullMulticall3` | [`0x5c401bafd802479bc04a981642f031f5f38e218e`](https://scan.xone.sh/address/0x5c401bafd802479bc04a981642f031f5f38e218e) | [`0x86a125fe…d70e3d`](https://scan.xone.sh/tx/0x86a125fec33b7a87d99fcc2be8c6daf6eb028b0b15a0ef2f75f5dec5a9d70e3d) | [9717](https://scan.xone.sh/block/9717) | 4,323,924 |
| `BoxV1` | [`0x0daf1645358dc3605ffe00cf603eea90114473cc`](https://scan.xone.sh/address/0x0daf1645358dc3605ffe00cf603eea90114473cc) | [`0x38ba0c89…e60e0d`](https://scan.xone.sh/tx/0x38ba0c899bac631e3f5e416412866b14adec06094c0e1e1a49a1ae6a0be60e0d) | [9726](https://scan.xone.sh/block/9726) | 2,132,512 |
| `BoxV2` | [`0xebee0196cf740eefe5700786f8fdca4ccccf9a0b`](https://scan.xone.sh/address/0xebee0196cf740eefe5700786f8fdca4ccccf9a0b) | [`0x0969166f…472eae`](https://scan.xone.sh/tx/0x0969166f2001aedec291672effdb0f27560588a2f5bf0a176cecd3bab8472eae) | [9728](https://scan.xone.sh/block/9728) | 2,307,217 |
| `ERC1967Proxy` | [`0xe43eb03c40113d71cc1707ba4913056a69efaf19`](https://scan.xone.sh/address/0xe43eb03c40113d71cc1707ba4913056a69efaf19) | [`0xdbf1e798…9340c8`](https://scan.xone.sh/tx/0xdbf1e798d2875073e35eb9433c236f9c3dc341bcf46904b4113b7f22d99340c8) | [9729](https://scan.xone.sh/block/9729) | 721,750 |
| `FullERC4626` | [`0x82fb54313b1c6cc289b95c47f76057e891a90703`](https://scan.xone.sh/address/0x82fb54313b1c6cc289b95c47f76057e891a90703) | [`0x9f9e5e4c…9980cc`](https://scan.xone.sh/tx/0x9f9e5e4c0ccf0842d92c629d25c6aa35ab70df367e8ee74bfdbc2195149980cc) | [9740](https://scan.xone.sh/block/9740) | 6,835,256 |
| `PQERC1271Account` | [`0x54cce7eb211e3d0db75dd62ecc67b6baafd03ac7`](https://scan.xone.sh/address/0x54cce7eb211e3d0db75dd62ecc67b6baafd03ac7) | [`0x2219102b…ee56ed`](https://scan.xone.sh/tx/0x2219102bbde74006979dab5a106479196ce2a22ba0d86fe18c6679b278ee56ed) | [9752](https://scan.xone.sh/block/9752) | 10,158,602 |
| `DAppPermitConsumer` | [`0xfe889160bc4631906c3262e1750bd062c937c3c0`](https://scan.xone.sh/address/0xfe889160bc4631906c3262e1750bd062c937c3c0) | [`0x365b5f10…e3d43b`](https://scan.xone.sh/tx/0x365b5f10aa1aa5dfc5c0f7bddd505c201914bb6be8429a6b911a499aafe3d43b) | [9753](https://scan.xone.sh/block/9753) | 1,868,873 |

#### `wave04`

| Contract | Address | Deploy tx | Block | Gas used |
| --- | --- | --- | ---: | ---: |
| `SimpleLendingPool` | [`0x9a732ae1834d8414a020e7e5374bd0035ed99c50`](https://scan.xone.sh/address/0x9a732ae1834d8414a020e7e5374bd0035ed99c50) | [`0xbea94739…af3574`](https://scan.xone.sh/tx/0xbea94739bd593eeed016e0a3c482887865b4d4e8be20587dd54490993aaf3574) | [9865](https://scan.xone.sh/block/9865) | 7,667,071 |
| `StakingRewards` | [`0xa7c367bb1601448d056f24931ac6b87e80e9d2d8`](https://scan.xone.sh/address/0xa7c367bb1601448d056f24931ac6b87e80e9d2d8) | [`0xbd01a235…f2684b`](https://scan.xone.sh/tx/0xbd01a235984e6501cc1b786e552fa1687b0cdba35cfef2b0d432bcc0b9f2684b) | [9887](https://scan.xone.sh/block/9887) | 5,409,616 |
| `LinearCliffVesting` | [`0x0592908854d6f8f30e34dbe4fce59fc65bd73db1`](https://scan.xone.sh/address/0x0592908854d6f8f30e34dbe4fce59fc65bd73db1) | [`0x28964018…e5b2b2`](https://scan.xone.sh/tx/0x28964018a6d0d57315d4c8b8bcf3620445f0fe6c60617c6cc18c2272e4e5b2b2) | [9910](https://scan.xone.sh/block/9910) | 3,760,371 |
| `SafeTok` | [`0xee5442f2964aff46f42432b44d20dcd5c3dc206b`](https://scan.xone.sh/address/0xee5442f2964aff46f42432b44d20dcd5c3dc206b) | [`0x6786bae7…321f5b`](https://scan.xone.sh/tx/0x6786bae777ece021090a35e5a2bd1c68c27cbb2be09fedbfa9efaf4366321f5b) | [9949](https://scan.xone.sh/block/9949) | 296,242 |

#### `wave05`

| Contract | Address | Deploy tx | Block | Gas used |
| --- | --- | --- | ---: | ---: |
| `ModularSafe` | [`0xbdac64f58bcf4b224ce25a1115df1b4b807bd3ad`](https://scan.xone.sh/address/0xbdac64f58bcf4b224ce25a1115df1b4b807bd3ad) | [`0x56d41eeb…ad6ed0`](https://scan.xone.sh/tx/0x56d41eebb194cfba9737da84e036f1f1dbf438e23dbee51dcaf42f005fad6ed0) | [9963](https://scan.xone.sh/block/9963) | 5,369,637 |
| `PQMetaTxRelayer` | [`0x40924384249613f6f316a17cdf592c8afb5fee43`](https://scan.xone.sh/address/0x40924384249613f6f316a17cdf592c8afb5fee43) | [`0xc96e312e…0ede0d`](https://scan.xone.sh/tx/0xc96e312e2e162373851e9ae9bd76536df0ad1cc15a183c5e862e611ef80ede0d) | [9965](https://scan.xone.sh/block/9965) | 3,598,985 |
| `FlashLender` | [`0x377ecd858a5db4f37402478f87f892177b9fd35b`](https://scan.xone.sh/address/0x377ecd858a5db4f37402478f87f892177b9fd35b) | [`0xba98f9b8…922e73`](https://scan.xone.sh/tx/0xba98f9b8280d47c5179351a207e36ac78bb076df3fa638316084f7f0de922e73) | [9706](https://scan.xone.sh/block/9706) | 3,115,592 |
| `PQSafeModule` | [`0x2152ed6305fec6d918e17a9b1cde6105616146b4`](https://scan.xone.sh/address/0x2152ed6305fec6d918e17a9b1cde6105616146b4) | [`0xb1f5c8f6…453385`](https://scan.xone.sh/tx/0xb1f5c8f68e496fe97c0529c45146d0a3d3b4253cd669ca1832108211e9453385) | [10684](https://scan.xone.sh/block/10684) | 11,295,093 |
| `RelayedCounter` | [`0x0303048c282eca00399d3d98ae816cf8a86c25ac`](https://scan.xone.sh/address/0x0303048c282eca00399d3d98ae816cf8a86c25ac) | [`0xa691c9bf…58908d`](https://scan.xone.sh/tx/0xa691c9bf46413f61ddbbc51bdf5bd9e393c803d6288f702018b1ffcfd758908d) | [10705](https://scan.xone.sh/block/10705) | 2,085,168 |
| `FlashLender` | [`0x984092cbad957a0bb5ebdd4925fd1737304a36bd`](https://scan.xone.sh/address/0x984092cbad957a0bb5ebdd4925fd1737304a36bd) | [`0x8852ac3f…153718`](https://scan.xone.sh/tx/0x8852ac3f8a99a3576d2bda30a62576349509b406a72e89e549d97e938c153718) | [10717](https://scan.xone.sh/block/10717) | 3,115,592 |
| `FlashBorrower` | [`0x4d798053a7687c7aa99a96db03ac59c498f681d5`](https://scan.xone.sh/address/0x4d798053a7687c7aa99a96db03ac59c498f681d5) | [`0x86fc6415…b13544`](https://scan.xone.sh/tx/0x86fc6415e070c5f674e85827959c3b0c5227023417c1b2223bd8bc773ab13544) | [10719](https://scan.xone.sh/block/10719) | 1,986,161 |
| `MerkleDistributor` | [`0x14a8b9b15b60671da50094bf3fafa0fe3dc25331`](https://scan.xone.sh/address/0x14a8b9b15b60671da50094bf3fafa0fe3dc25331) | [`0xf64476ef…62b00c`](https://scan.xone.sh/tx/0xf64476efb73c26fe7a080257831a4e711058a5b430478485593f66aff962b00c) | [10730](https://scan.xone.sh/block/10730) | 1,785,376 |
| `NFTDutchAuction` | [`0x869ec0a6f58b9e05e3f002253c74ae310b6d777d`](https://scan.xone.sh/address/0x869ec0a6f58b9e05e3f002253c74ae310b6d777d) | [`0xdd22700c…737e36`](https://scan.xone.sh/tx/0xdd22700c7d59f04fdacd2d6ef0f3ddd1de871bb1c8f1dcdb553f0a461a737e36) | [10741](https://scan.xone.sh/block/10741) | 2,946,664 |

#### `wave08`

| Contract | Address | Deploy tx | Block | Gas used |
| --- | --- | --- | ---: | ---: |
| `Wave8ERC20` | [`0xb98db4d407f2108343247d70cee3165bc57f6c02`](https://scan.xone.sh/address/0xb98db4d407f2108343247d70cee3165bc57f6c02) | [`0x29504a8d…962a0e`](https://scan.xone.sh/tx/0x29504a8d9ce0da0936635308655b373bd6ef0a191f609260b75ef38e7d962a0e) | [9396](https://scan.xone.sh/block/9396) | 3,480,011 |
| `Wave8ERC20` | [`0x0bc89961c268171e40ddb944f48a2a66b9d4e5d2`](https://scan.xone.sh/address/0x0bc89961c268171e40ddb944f48a2a66b9d4e5d2) | [`0x972098b4…c93d9a`](https://scan.xone.sh/tx/0x972098b43d85adee71feed6590d7daaed768c6bcdb73982fc6f5605b2cc93d9a) | [9398](https://scan.xone.sh/block/9398) | 3,480,035 |
| `Wave8ERC20` | [`0xfc5dc2bade79c6fb4692229689777defafd870f8`](https://scan.xone.sh/address/0xfc5dc2bade79c6fb4692229689777defafd870f8) | [`0x7eb26caa…4e76dc`](https://scan.xone.sh/tx/0x7eb26caaf738b6ce75c4f1ce4845fa7dec9b560893ca1aa6c73016a5664e76dc) | [9632](https://scan.xone.sh/block/9632) | 3,480,131 |
| `WrappedBridgeToken` | [`0x18c1a442c2a1794c650f93e6c8f2ed117713a787`](https://scan.xone.sh/address/0x18c1a442c2a1794c650f93e6c8f2ed117713a787) | [`0xd1ae7ac8…f93dd1`](https://scan.xone.sh/tx/0xd1ae7ac85a1dddeda92f699c5ec5c89624380321f3d66b4c5f27b68dd6f93dd1) | [9638](https://scan.xone.sh/block/9638) | 2,671,667 |
| `SessionTargetVault` | [`0x0a57f836df4a2bc223ea253e3958f87970ebf2b1`](https://scan.xone.sh/address/0x0a57f836df4a2bc223ea253e3958f87970ebf2b1) | [`0x2d9e653b…1b7d24`](https://scan.xone.sh/tx/0x2d9e653b65103ecf3889563bb359bb195961f5db7833236d3b5d78feea1b7d24) | [9641](https://scan.xone.sh/block/9641) | 2,284,621 |
| `PQSession7702Executor` | [`0xf8aeee93621c04d9694660a74682ab76e2cff999`](https://scan.xone.sh/address/0xf8aeee93621c04d9694660a74682ab76e2cff999) | [`0x22b07384…d3a8a6`](https://scan.xone.sh/tx/0x22b073843674b08cd199e67bd643291da69a4a9f50f20c99ade0cab156d3a8a6) | [9646](https://scan.xone.sh/block/9646) | 4,985,884 |
| `PQEntryPoint` | [`0x0afea6e499fd4126e332ebb3042969adbaf0ef11`](https://scan.xone.sh/address/0x0afea6e499fd4126e332ebb3042969adbaf0ef11) | [`0x6b0eec15…36ea6d`](https://scan.xone.sh/tx/0x6b0eec15664bd9b8b2f3f5dac3072a81bc5cd6f2ddf15879675d40cd5336ea6d) | [9652](https://scan.xone.sh/block/9652) | 3,499,940 |
| `SimpleCLOB` | [`0x831e14cc160314251705651aa1ec23eab80d3b79`](https://scan.xone.sh/address/0x831e14cc160314251705651aa1ec23eab80d3b79) | [`0x526aa4b1…7ad36a`](https://scan.xone.sh/tx/0x526aa4b173573da06aff5603cd7e3cff151fa4244cebf4c725fac17eda7ad36a) | [9658](https://scan.xone.sh/block/9658) | 6,625,222 |
| `PerpClearinghouse` | [`0xf13fce4818b518384182a8c1a93db7d5163b341c`](https://scan.xone.sh/address/0xf13fce4818b518384182a8c1a93db7d5163b341c) | [`0x0d99781c…8bc027`](https://scan.xone.sh/tx/0x0d99781c78e6abb21e6dd3947e88dac01aeb30c946b4089031b354178a8bc027) | [9671](https://scan.xone.sh/block/9671) | 4,684,910 |
| `Wave8HardhatBox` | [`0xaf3047b04992aa0575da5cbd7d39376f36dea371`](https://scan.xone.sh/address/0xaf3047b04992aa0575da5cbd7d39376f36dea371) | [`0x25dd3587…320fd9`](https://scan.xone.sh/tx/0x25dd358794ddfa1da51ba143e12d19652fe14b99b7b5eda6cfcc6c003c320fd9) | [9686](https://scan.xone.sh/block/9686) | 2,280,940 |
| `PQ4337Account` | [`0x2586e369668f98b0dfe37eb4454a1a61f8357f61`](https://scan.xone.sh/address/0x2586e369668f98b0dfe37eb4454a1a61f8357f61) | [`0xc7054440…d64305`](https://scan.xone.sh/tx/0xc7054440f64c98bc0cb0ab1c1668f35695c5113c22bfbdeef2d2c90b18d64305) | [9723](https://scan.xone.sh/block/9723) | 8,987,799 |
| `PQVerifyingPaymaster` | [`0x2f0d92c468e97177a77aaf8405be89a190ac8ba0`](https://scan.xone.sh/address/0x2f0d92c468e97177a77aaf8405be89a190ac8ba0) | [`0xc3034695…18da8a`](https://scan.xone.sh/tx/0xc303469504fd5769ca53554f1eb5ca36248257542380dc6dc4251a532918da8a) | [9724](https://scan.xone.sh/block/9724) | 8,657,150 |
| `PQGuardianBridge` | [`0x969b0e463fac4b988bed22fe63dc746cc91420b6`](https://scan.xone.sh/address/0x969b0e463fac4b988bed22fe63dc746cc91420b6) | [`0x25ffd013…6ceb52`](https://scan.xone.sh/tx/0x25ffd013a72aee7571f00d27d6d0c6f851ec4519bed21ad6d110c0dfda6ceb52) | [10871](https://scan.xone.sh/block/10871) | 25,182,435 |

#### `wave06`

| Contract | Address | Deploy tx | Block | Gas used |
| --- | --- | --- | ---: | ---: |
| `ArbPool` | [`0x83839b655349b40749655ac5c6c34a37bcf57113`](https://scan.xone.sh/address/0x83839b655349b40749655ac5c6c34a37bcf57113) | [`0x36e72198…3b400f`](https://scan.xone.sh/tx/0x36e72198de71d1aab59622b9255041caa8dea752cb1d1d40a4f60da17c3b400f) | [9399](https://scan.xone.sh/block/9399) | 4,261,848 |
| `VulnerableVault` | [`0x2127e22f82122dcc2fe6848f1bbfb4eb01ff8d16`](https://scan.xone.sh/address/0x2127e22f82122dcc2fe6848f1bbfb4eb01ff8d16) | [`0x78ffb4f3…6654fa`](https://scan.xone.sh/tx/0x78ffb4f33e86c9e0a26c758bc50dffa7bedfd5d38916fbbe1d786179a06654fa) | [9411](https://scan.xone.sh/block/9411) | 1,205,346 |
| `TransientGuardedVault` | [`0xd274371d1289c2941943679812afaed8c2819765`](https://scan.xone.sh/address/0xd274371d1289c2941943679812afaed8c2819765) | [`0x3f953843…db4540`](https://scan.xone.sh/tx/0x3f953843b1681e222cfcac9f1e81234fb4bd1c7b3ff94b22037e137424db4540) | [9413](https://scan.xone.sh/block/9413) | 3,014,582 |
| `ReentrancyAttacker` | [`0x80d0481bd2dec6c7219c1dac3f93bb053df1f0f2`](https://scan.xone.sh/address/0x80d0481bd2dec6c7219c1dac3f93bb053df1f0f2) | [`0x05bb8b31…a02c14`](https://scan.xone.sh/tx/0x05bb8b3170453674c40998f911b715d68ebd356db5c2817aaac792c17ca02c14) | [9414](https://scan.xone.sh/block/9414) | 1,983,905 |
| `AggregatorV3Oracle` | [`0x408ead5ff020003d3c146eb0085738308eda634f`](https://scan.xone.sh/address/0x408ead5ff020003d3c146eb0085738308eda634f) | [`0x1a7eb83b…8c306c`](https://scan.xone.sh/tx/0x1a7eb83bb443a625de6189e2e48857e3c5d6ad182dcfe38064adc0e10f8c306c) | [9429](https://scan.xone.sh/block/9429) | 3,214,889 |
| `SimpleTWAPOracle` | [`0xc3aeb522fe4d3a7e322fc7525a3e4ad875a9a15a`](https://scan.xone.sh/address/0xc3aeb522fe4d3a7e322fc7525a3e4ad875a9a15a) | [`0x48bc58a6…f14e8b`](https://scan.xone.sh/tx/0x48bc58a6aa473ce64ea6a1698b118ec8e4970958e5259ddb0342913161f14e8b) | [9434](https://scan.xone.sh/block/9434) | 2,662,109 |
| `FlashArbExecutor` | [`0x8f463961d5f5a6bbda895a90f101175263329578`](https://scan.xone.sh/address/0x8f463961d5f5a6bbda895a90f101175263329578) | [`0x93b422aa…f271bc`](https://scan.xone.sh/tx/0x93b422aa11def92dfff0719b0c6a8381d4a6da30fa7bf7a3ee321df0bcf271bc) | [9709](https://scan.xone.sh/block/9709) | 5,413,791 |

#### `wave07`

| Contract | Address | Deploy tx | Block | Gas used |
| --- | --- | --- | ---: | ---: |
| `CommitRevealAuction` | [`0x784276072bd5e96d175d0e3e3b4040aafbec297a`](https://scan.xone.sh/address/0x784276072bd5e96d175d0e3e3b4040aafbec297a) | [`0xc2c64ff8…bae7ed`](https://scan.xone.sh/tx/0xc2c64ff8e3bf24444ae8f42d4b159ca85a4a5558015ea080dcfc285975bae7ed) | [9461](https://scan.xone.sh/block/9461) | 3,748,984 |
| `PQPermitERC20` | [`0x7aa042493ba7c731a7cb2fae8ef769ea8ce589d7`](https://scan.xone.sh/address/0x7aa042493ba7c731a7cb2fae8ef769ea8ce589d7) | [`0xac5590b6…605a24`](https://scan.xone.sh/tx/0xac5590b6c9f0c208e68b480a9120c2207d7f6269cc8b1e51d07371dc4b605a24) | [9467](https://scan.xone.sh/block/9467) | 6,336,884 |
| `PQPermit2` | [`0x15e641e5602f639e4d12bfaed52396e9cd8a5d9b`](https://scan.xone.sh/address/0x15e641e5602f639e4d12bfaed52396e9cd8a5d9b) | [`0xea75d1d6…9b8f0f`](https://scan.xone.sh/tx/0xea75d1d600718f91a0928df61505f80f7f2d865a974c1956994b1fda799b8f0f) | [9479](https://scan.xone.sh/block/9479) | 8,230,790 |
| `DiamondCutFacet` | [`0x2e7e921c7f31eb803321dd4003a6b103268689a8`](https://scan.xone.sh/address/0x2e7e921c7f31eb803321dd4003a6b103268689a8) | [`0x898dbe78…9f3930`](https://scan.xone.sh/tx/0x898dbe7864438cdd80203bda0b05822acf51228e7fc43ed2b133f00cae9f3930) | [9508](https://scan.xone.sh/block/9508) | 5,983,859 |
| `DiamondLoupeFacet` | [`0x60a1c71b4b09888cac637f1c8ede4e1b2dcaa177`](https://scan.xone.sh/address/0x60a1c71b4b09888cac637f1c8ede4e1b2dcaa177) | [`0x721b71cb…ac6715`](https://scan.xone.sh/tx/0x721b71cb1686a13d90657ce291ea65317233cf42a55092bfd728707a27ac6715) | [9510](https://scan.xone.sh/block/9510) | 2,860,023 |
| `CounterFacetV1` | [`0xad8f6ac6d3c1fee6d70f235c608e5c6dcb2f554e`](https://scan.xone.sh/address/0xad8f6ac6d3c1fee6d70f235c608e5c6dcb2f554e) | [`0x6edb514d…5726dc`](https://scan.xone.sh/tx/0x6edb514d55f40fafc77088c0aeb215d429a97e19f33c9057eeb68a945f5726dc) | [9511](https://scan.xone.sh/block/9511) | 792,475 |
| `CounterFacetV2` | [`0x3c8da041ccd2ca37b57153630f98ba43897f595a`](https://scan.xone.sh/address/0x3c8da041ccd2ca37b57153630f98ba43897f595a) | [`0x8645b024…561dc5`](https://scan.xone.sh/tx/0x8645b02473ea59165392b468c904299b6efbb3a6eede568322efa99968561dc5) | [9513](https://scan.xone.sh/block/9513) | 792,475 |
| `MathFacet` | [`0xbabc8682b95dca203dc00eba482df4c74ccb4a8f`](https://scan.xone.sh/address/0xbabc8682b95dca203dc00eba482df4c74ccb4a8f) | [`0xe5e1793f…a05aaa`](https://scan.xone.sh/tx/0xe5e1793fb9c5aa058576948844e4af25fa2d00543441d76bc78dadfdcaa05aaa) | [9514](https://scan.xone.sh/block/9514) | 467,829 |
| `Diamond` | [`0xd047d84f7b70917549232e39ca541e28e228af97`](https://scan.xone.sh/address/0xd047d84f7b70917549232e39ca541e28e228af97) | [`0xb37aecfa…609591`](https://scan.xone.sh/tx/0xb37aecfaa58d0bdb780bdabba37204bea96adfa613b608bb3304a7a2e4609591) | [9516](https://scan.xone.sh/block/9516) | 2,175,954 |
| `VaultCloneImpl` | [`0x427a931a3cc624b6beb70de8b5e8f1ddda200afd`](https://scan.xone.sh/address/0x427a931a3cc624b6beb70de8b5e8f1ddda200afd) | [`0x718dcc5c…ac6c2b`](https://scan.xone.sh/tx/0x718dcc5cecd586311a3244f571ca3d5665ce98aa7fba114d9bc11dcf69ac6c2b) | [9529](https://scan.xone.sh/block/9529) | 2,275,561 |
| `ClonesFactory` | [`0xad5f70f15549c735aaedc15a6588428a1c0eae52`](https://scan.xone.sh/address/0xad5f70f15549c735aaedc15a6588428a1c0eae52) | [`0x0e172f19…24f1f7`](https://scan.xone.sh/tx/0x0e172f197f9a7ecef47be71583708be1309f7eb8f8e0a8a336e0d18d8c24f1f7) | [9530](https://scan.xone.sh/block/9530) | 1,433,984 |
| `Wave7NFT` | [`0x54e40eaabfa1983c07085c80c20647c3cd1454da`](https://scan.xone.sh/address/0x54e40eaabfa1983c07085c80c20647c3cd1454da) | [`0x0a33a319…269fef`](https://scan.xone.sh/tx/0x0a33a319449b8a54fea95cf97054cac6293bf35b2ac4bde851e8989edd269fef) | [9538](https://scan.xone.sh/block/9538) | 1,829,957 |
| `ERC6551Registry` | [`0x4fa228b5c8eb13dc1e18f1aae42398cb58397a3e`](https://scan.xone.sh/address/0x4fa228b5c8eb13dc1e18f1aae42398cb58397a3e) | [`0x31c10c75…978780`](https://scan.xone.sh/tx/0x31c10c75b2235db6f08de7b8ccc63974c7229965391890bb6c4d1b6367978780) | [9540](https://scan.xone.sh/block/9540) | 1,554,819 |
| `ERC6551Account` | [`0x955cdf0ab3eab3a4ce091bdc9839fcb5b4fb689f`](https://scan.xone.sh/address/0x955cdf0ab3eab3a4ce091bdc9839fcb5b4fb689f) | [`0x29af9c6a…64e919`](https://scan.xone.sh/tx/0x29af9c6a6819696040b4db4b9087e918c1c49864c05a728e1dcdf2a92a64e919) | [9541](https://scan.xone.sh/block/9541) | 2,259,693 |
| `SoulboundBadge` | [`0x468cadfd33b177785f9564d45777dfc6bbbf691a`](https://scan.xone.sh/address/0x468cadfd33b177785f9564d45777dfc6bbbf691a) | [`0x74dd3ce7…6bca53`](https://scan.xone.sh/tx/0x74dd3ce7af5cf274f2b264cbd5206e81b9791175b3deb5c50029683cc46bca53) | [9543](https://scan.xone.sh/block/9543) | 2,074,224 |
| `LinearStream` | [`0x1aae1bcc6c37844e3be49081b16bb80be534656c`](https://scan.xone.sh/address/0x1aae1bcc6c37844e3be49081b16bb80be534656c) | [`0x8203eec5…a792bb`](https://scan.xone.sh/tx/0x8203eec5f88261e81d365237b21c2b6a61825709be76eaaeed99ba25e8a792bb) | [9568](https://scan.xone.sh/block/9568) | 4,397,220 |
| `TwoPartyEscrow` | [`0xac0ab4ff8f72b9f77a68992d812cbf882e99a889`](https://scan.xone.sh/address/0xac0ab4ff8f72b9f77a68992d812cbf882e99a889) | [`0x0c9bd7e1…a84820`](https://scan.xone.sh/tx/0x0c9bd7e103f458a3f7722a90edf3d9c7bafc72d4855c61f8b74727a4f0a84820) | [9579](https://scan.xone.sh/block/9579) | 2,920,506 |
| `FoundryCounter` | [`0x941430b9b88b394fa8eda1d7864f3eef3e0b7c64`](https://scan.xone.sh/address/0x941430b9b88b394fa8eda1d7864f3eef3e0b7c64) | [`0x2d5e9e34…68c825`](https://scan.xone.sh/tx/0x2d5e9e34d478edbeeff42ef48ffe7fedb508494f1e9ba671826477000168c825) | [9592](https://scan.xone.sh/block/9592) | 990,211 |

#### `wave09`

| Contract | Address | Deploy tx | Block | Gas used |
| --- | --- | --- | ---: | ---: |
| `LiquidStakingXDC` | [`0x37675e0966649a863e9c0aa3bee7642862256b7c`](https://scan.xone.sh/address/0x37675e0966649a863e9c0aa3bee7642862256b7c) | [`0x91881c47…0697e7`](https://scan.xone.sh/tx/0x91881c475733eabf803ea8edd974287f1f6ac660a46e5064aa44be27c00697e7) | [9735](https://scan.xone.sh/block/9735) | 4,760,005 |
| `PUSDStablecoin` | [`0xc9678f1ceb6e22db205d2394a74db79ece83f49e`](https://scan.xone.sh/address/0xc9678f1ceb6e22db205d2394a74db79ece83f49e) | [`0x7f689054…eac62e`](https://scan.xone.sh/tx/0x7f689054abbcc0c4422b437023ac33fd870a1030ebee01281746a33353eac62e) | [9755](https://scan.xone.sh/block/9755) | 3,057,254 |
| `CDPVault` | [`0x2fbf4a5e87fbfd3734ade9f3bba8616998db72de`](https://scan.xone.sh/address/0x2fbf4a5e87fbfd3734ade9f3bba8616998db72de) | [`0xf4760bac…a163a2`](https://scan.xone.sh/tx/0xf4760bac679675eca4fb133bb16552b593fc95cf793a06262403c730ada163a2) | [9756](https://scan.xone.sh/block/9756) | 6,374,563 |
| `MockPUSDC` | [`0xf7a2e2f2aa9f463d5c88981d58ded8f87fc07245`](https://scan.xone.sh/address/0xf7a2e2f2aa9f463d5c88981d58ded8f87fc07245) | [`0x8911d0f3…c342b0`](https://scan.xone.sh/tx/0x8911d0f37b68b1bcf559ca585f9569aec8cde3482837752f6adef5685ec342b0) | [9775](https://scan.xone.sh/block/9775) | 2,738,799 |
| `BinaryPredictionMarket` | [`0x1ee05cbe6b30f1e3ae2adcb5c58631ba440f172a`](https://scan.xone.sh/address/0x1ee05cbe6b30f1e3ae2adcb5c58631ba440f172a) | [`0x6f841fe2…429569`](https://scan.xone.sh/tx/0x6f841fe2156d3d2c8372eeb05b4f5abd6705169449ccd9f93e0e02e998429569) | [9777](https://scan.xone.sh/block/9777) | 6,727,302 |
| `Wave9TargetCounter` | [`0xa08250c9cf835602cb020eaffd961c2d1e12e002`](https://scan.xone.sh/address/0xa08250c9cf835602cb020eaffd961c2d1e12e002) | [`0x572f5f53…f5d112`](https://scan.xone.sh/tx/0x572f5f539f9241c58108dbf3cf797d72c4a83913284ce9ab20ff014514f5d112) | [9795](https://scan.xone.sh/block/9795) | 708,963 |
| `Wave9TargetCounter` | [`0xf366048a59f14e606eca858de7a3f7269f569fc2`](https://scan.xone.sh/address/0xf366048a59f14e606eca858de7a3f7269f569fc2) | [`0x77a586e1…267af8`](https://scan.xone.sh/tx/0x77a586e1e36cdb42baa17c8fefd8a52d9232ab55a9ce555e5c0b01fd13267af8) | [9796](https://scan.xone.sh/block/9796) | 708,963 |
| `DualPQRecoveryWallet` | [`0x9ec6302196d33d397ca93b4b2ae6473ac8c01d14`](https://scan.xone.sh/address/0x9ec6302196d33d397ca93b4b2ae6473ac8c01d14) | [`0x96b3eb56…4b9159`](https://scan.xone.sh/tx/0x96b3eb56377c19914002197ca55b943ac6a8461c86127965e3ada379e04b9159) | [9799](https://scan.xone.sh/block/9799) | 5,087,765 |
| `PQMLDSAValidatorModule` | [`0x96980eb60984db5320633527775d8f51f7d645a4`](https://scan.xone.sh/address/0x96980eb60984db5320633527775d8f51f7d645a4) | [`0xcf1912eb…f92528`](https://scan.xone.sh/tx/0xcf1912eb435ad3e605fff4e634f95c5a1d1ee6e8b779f8603f05a28cf8f92528) | [9809](https://scan.xone.sh/block/9809) | 1,849,995 |
| `BatchExecutorModule` | [`0x6913c68308e4ee2e71b46d7b3a07f95d63c703d4`](https://scan.xone.sh/address/0x6913c68308e4ee2e71b46d7b3a07f95d63c703d4) | [`0xd2bf2a5f…9a58ad`](https://scan.xone.sh/tx/0xd2bf2a5f22cc33b14534975df07c8b9b4c4ab0c8b4cb6de538650871a79a58ad) | [9810](https://scan.xone.sh/block/9810) | 2,024,714 |
| `ERC7579Account` | [`0x6ded47fc03142a1fe3ec4845a20889056dd2cee9`](https://scan.xone.sh/address/0x6ded47fc03142a1fe3ec4845a20889056dd2cee9) | [`0xe04b9196…33eda2`](https://scan.xone.sh/tx/0xe04b9196576a81ca3604fc6308be26ec41c8cad83482aed67dbc1972da33eda2) | [9812](https://scan.xone.sh/block/9812) | 5,693,359 |

#### `wave10`

| Contract | Address | Deploy tx | Block | Gas used |
| --- | --- | --- | ---: | ---: |
| `XDCNameRegistry` | [`0x0d0ec13786711e4945fe27bda7d7f7f69a16f21c`](https://scan.xone.sh/address/0x0d0ec13786711e4945fe27bda7d7f7f69a16f21c) | [`0x0c15fc68…6e6f4c`](https://scan.xone.sh/tx/0x0c15fc68a500c22922092439475b55d5b358a9132b381255ea8db86a936e6f4c) | [9824](https://scan.xone.sh/block/9824) | 7,061,193 |
| `RWAIdentityRegistry` | [`0xff17861f598ed9bc566e20d2b62af7dc3f776e74`](https://scan.xone.sh/address/0xff17861f598ed9bc566e20d2b62af7dc3f776e74) | [`0x0784ab5e…6362f0`](https://scan.xone.sh/tx/0x0784ab5e61a7c7b227fc98b5a2e6819a8186ca42ce9ae15ff787af21d66362f0) | [9848](https://scan.xone.sh/block/9848) | 1,557,138 |
| `ERC3643RWAToken` | [`0x3ce5d406ff914e78578836233cb96a208e81b6fe`](https://scan.xone.sh/address/0x3ce5d406ff914e78578836233cb96a208e81b6fe) | [`0xb901364f…cdd069`](https://scan.xone.sh/tx/0xb901364f37b293159c5e7274c46382dd2666c80a7bfb3ad3886b7a0447cdd069) | [9849](https://scan.xone.sh/block/9849) | 5,075,406 |
| `Wave10ERC20` | [`0x54ca772eb613f6fb01d7eaed5d445688b6725e2d`](https://scan.xone.sh/address/0x54ca772eb613f6fb01d7eaed5d445688b6725e2d) | [`0x8c9a6373…de9f23`](https://scan.xone.sh/tx/0x8c9a637377552f765c5a31fe7582d0bc862a72226444c943a06fdee2bfde9f23) | [9863](https://scan.xone.sh/block/9863) | 3,233,894 |
| `Wave10ERC20` | [`0x1a518664554d3b457aed7fba3b6b6f54bdbc0100`](https://scan.xone.sh/address/0x1a518664554d3b457aed7fba3b6b6f54bdbc0100) | [`0x5d1cc506…1d6e92`](https://scan.xone.sh/tx/0x5d1cc50606d08513051ade543df6de06375847e8c75d99076b27341d901d6e92) | [9865](https://scan.xone.sh/block/9865) | 3,233,918 |
| `StableSwap2Pool` | [`0x631b61c0680bdc68022b075eae1ffa83a6ea99d0`](https://scan.xone.sh/address/0x631b61c0680bdc68022b075eae1ffa83a6ea99d0) | [`0x34c07e8a…fdca28`](https://scan.xone.sh/tx/0x34c07e8a1cde0c9fa7fd7fd8376e9ba9d9feaa5674232b9c9032510439fdca28) | [9866](https://scan.xone.sh/block/9866) | 5,970,682 |
| `PQTimelockTarget` | [`0x871e71d8107c3059c99a4d2ec67eb52f3a01d146`](https://scan.xone.sh/address/0x871e71d8107c3059c99a4d2ec67eb52f3a01d146) | [`0x9d94c543…7fc4ef`](https://scan.xone.sh/tx/0x9d94c543337fd0f37268faf6cc39050393ba75f15349cf84d5bb2f10a57fc4ef) | [9880](https://scan.xone.sh/block/9880) | 1,150,937 |
| `PQRelayedGovernor` | [`0xbc50bba94185c192fac24eed3ea81660486ebca1`](https://scan.xone.sh/address/0xbc50bba94185c192fac24eed3ea81660486ebca1) | [`0x83a39941…f7bfa0`](https://scan.xone.sh/tx/0x83a399410a31b36c050f145678945a9f2416c1f692dd6dfd557894aad9f7bfa0) | [9881](https://scan.xone.sh/block/9881) | 6,982,829 |
| `ERC2981RoyaltyNFT` | [`0x36c1b828bfb819c911751f304f8df2772b246f5b`](https://scan.xone.sh/address/0x36c1b828bfb819c911751f304f8df2772b246f5b) | [`0x33f5ec1e…0c49d3`](https://scan.xone.sh/tx/0x33f5ec1ee0366ea27a8f9109bae8ee27e479c678feac2e44a2478a23a80c49d3) | [9893](https://scan.xone.sh/block/9893) | 4,627,888 |
| `RoyaltyMarketplace` | [`0x6f53dda0e4076f3dd35d1c19afc362c275cde8c6`](https://scan.xone.sh/address/0x6f53dda0e4076f3dd35d1c19afc362c275cde8c6) | [`0xaa2a88ae…4f21f7`](https://scan.xone.sh/tx/0xaa2a88aea747ced0a48197e157c970fea75485fdeee81dbd6ae1fdcd204f21f7) | [9895](https://scan.xone.sh/block/9895) | 4,149,866 |
| `BatchDisperse` | [`0xfcf177650359caf44f8a63dadf4b052528345981`](https://scan.xone.sh/address/0xfcf177650359caf44f8a63dadf4b052528345981) | [`0x09fe4eb6…fd9980`](https://scan.xone.sh/tx/0x09fe4eb64440b3493ebacd4c8b315d9be69c82037e0037afebfd8d353dfd9980) | [9905](https://scan.xone.sh/block/9905) | 2,174,970 |

#### `wave11`

| Contract | Address | Deploy tx | Block | Gas used |
| --- | --- | --- | ---: | ---: |
| `Wave11ERC20` | [`0x9fd3b8f434ae5a267fb17b8709e29af100d2595c`](https://scan.xone.sh/address/0x9fd3b8f434ae5a267fb17b8709e29af100d2595c) | [`0xe1128760…b3c1fc`](https://scan.xone.sh/tx/0xe1128760f5eb5d23df0d36560085157b2c22785598479aa409ae69e04fb3c1fc) | [9912](https://scan.xone.sh/block/9912) | 3,191,932 |
| `Wave11ERC20` | [`0x637440386bb0febd00144dfcf5d2ca5858872a7c`](https://scan.xone.sh/address/0x637440386bb0febd00144dfcf5d2ca5858872a7c) | [`0xc79431dd…7729c1`](https://scan.xone.sh/tx/0xc79431dd3ed580b05e296c8fb19e5828dc3f3327a646a6d6c8a1013db87729c1) | [9913](https://scan.xone.sh/block/9913) | 3,191,932 |
| `ConcentratedPool` | [`0x4414cd5eb0c2465ad9e27c73a21f07f9f9812358`](https://scan.xone.sh/address/0x4414cd5eb0c2465ad9e27c73a21f07f9f9812358) | [`0x5344812b…5c48da`](https://scan.xone.sh/tx/0x5344812bd7f32e7cac4884565220bf8b2186ff4c36e3a11766cfb667915c48da) | [9915](https://scan.xone.sh/block/9915) | 10,336,842 |
| `ClearingDutchAuction` | [`0x4add5bfff95bf8be21839608f0ff828924d5939c`](https://scan.xone.sh/address/0x4add5bfff95bf8be21839608f0ff828924d5939c) | [`0x3429c62b…d5ab44`](https://scan.xone.sh/tx/0x3429c62b415e12def829eaa8e4f964fce802c39cff155f89b9696df3d2d5ab44) | [9931](https://scan.xone.sh/block/9931) | 4,049,368 |
| `Wave11ERC20` | [`0xccd41aef95c33038bbfd9a2d3c1ec70574bae6e4`](https://scan.xone.sh/address/0xccd41aef95c33038bbfd9a2d3c1ec70574bae6e4) | [`0x8bec3347…307b9e`](https://scan.xone.sh/tx/0x8bec33471f250a2e20213d61d0aee3404d812f57bbcd9566e9d2d11249307b9e) | [9936](https://scan.xone.sh/block/9936) | 3,191,980 |
| `PQMerkleDistributor` | [`0x31f8ef6a90395d2057a784809bfa23a330b5b00a`](https://scan.xone.sh/address/0x31f8ef6a90395d2057a784809bfa23a330b5b00a) | [`0x2fd00374…67f904`](https://scan.xone.sh/tx/0x2fd00374fe1b937a0566f0d3fb3d68726b66445988174981f14166e41367f904) | [9937](https://scan.xone.sh/block/9937) | 3,840,093 |
| `CoveredCallVault` | [`0x95a706b7505aed94ac474bf6c43aca5e3086c3af`](https://scan.xone.sh/address/0x95a706b7505aed94ac474bf6c43aca5e3086c3af) | [`0xa1d88385…f607af`](https://scan.xone.sh/tx/0xa1d88385bc7a160ee8f1cceba6be57c016e83d25911058adabbb7d8aa6f607af) | [9946](https://scan.xone.sh/block/9946) | 3,747,488 |
| `TradeFinancePQEscrow` | [`0x1c25443ee0cc71f32561d1bb8e019ecd088c9b7d`](https://scan.xone.sh/address/0x1c25443ee0cc71f32561d1bb8e019ecd088c9b7d) | [`0x97e7ea13…14fbf0`](https://scan.xone.sh/tx/0x97e7ea134b5dd8823a387133a0d4c8a0cc577c4695e1e83bb774e61a6f14fbf0) | [9954](https://scan.xone.sh/block/9954) | 4,366,128 |
| `Wave11ERC20` | [`0x950214aedd3c9b639f02aaee13a4ca7beec31ca1`](https://scan.xone.sh/address/0x950214aedd3c9b639f02aaee13a4ca7beec31ca1) | [`0x22471356…3e0260`](https://scan.xone.sh/tx/0x224713560d7085600de53274b376ef601207244b2e40261b4526ce79693e0260) | [9965](https://scan.xone.sh/block/9965) | 3,191,944 |
| `MockYieldStrategy` | [`0x57179a5c7e100f3b709f0ac3f31f05658d096306`](https://scan.xone.sh/address/0x57179a5c7e100f3b709f0ac3f31f05658d096306) | [`0xcd8b0bc0…f587e7`](https://scan.xone.sh/tx/0xcd8b0bc082de5c07e27cbe95f02e200ba46814b105ff2325303bedc8d9f587e7) | [9966](https://scan.xone.sh/block/9966) | 2,637,381 |
| `MockYieldStrategy` | [`0x8f49d8536f77df095d9b7a75b1250dcb8394f0f6`](https://scan.xone.sh/address/0x8f49d8536f77df095d9b7a75b1250dcb8394f0f6) | [`0x0be43db7…426172`](https://scan.xone.sh/tx/0x0be43db720b5a88725f69e2f0d81a990b545cc179817fb2465bb3dae14426172) | [9968](https://scan.xone.sh/block/9968) | 2,637,381 |
| `MultiStrategyERC4626Vault` | [`0xb32b155e0941b0cf78d8f7bb703abc7133240ebd`](https://scan.xone.sh/address/0xb32b155e0941b0cf78d8f7bb703abc7133240ebd) | [`0x10b4df60…3ba329`](https://scan.xone.sh/tx/0x10b4df606ece1cb2227e2eef9f2c58c9b0ce4091e9acbf559c91ab482f3ba329) | [9969](https://scan.xone.sh/block/9969) | 6,938,951 |
| `TSCounterBox` | [`0x706a34d14c08e548fe9c816c128f7aed469ecc43`](https://scan.xone.sh/address/0x706a34d14c08e548fe9c816c128f7aed469ecc43) | [`0x7f3a4931…6c6f62`](https://scan.xone.sh/tx/0x7f3a49315d5a96c9b14c105bc6100707a79a35e05b334730aff086e4046c6f62) | [9986](https://scan.xone.sh/block/9986) | 2,154,263 |

#### `wave12`

| Contract | Address | Deploy tx | Block | Gas used |
| --- | --- | --- | ---: | ---: |
| `SoulboundCredential5192` | [`0xa6e75f7e4e2f7286829817f1d307df82e5b33098`](https://scan.xone.sh/address/0xa6e75f7e4e2f7286829817f1d307df82e5b33098) | [`0xb4e0a3ca…8ad260`](https://scan.xone.sh/tx/0xb4e0a3ca1a5a5c9b9b0c306b87569fad2e671adbf881cba898af67e78f8ad260) | [9379](https://scan.xone.sh/block/9379) | 3,681,812 |
| `PQEASRegistry` | [`0x6d2cb9067aad1d11a281d8f060613d4560b43142`](https://scan.xone.sh/address/0x6d2cb9067aad1d11a281d8f060613d4560b43142) | [`0x302f6020…cc1194`](https://scan.xone.sh/tx/0x302f6020aa972238328b0afcfe0681b658ce69f0b5fb7b439754d5930fcc1194) | [9380](https://scan.xone.sh/block/9380) | 6,388,194 |
| `ERC6909MultiToken` | [`0x11d68e30c2bd40f1b0ee92e2bcc4cb2b5f959139`](https://scan.xone.sh/address/0x11d68e30c2bd40f1b0ee92e2bcc4cb2b5f959139) | [`0xed50b782…070015`](https://scan.xone.sh/tx/0xed50b7825598b8b60553afb1dd733621ca370671b9b13097b4dcb5780a070015) | [9394](https://scan.xone.sh/block/9394) | 2,923,094 |
| `DynamicFeeHook` | [`0x56aa55800069a0a170945d6e84785682f0639bc3`](https://scan.xone.sh/address/0x56aa55800069a0a170945d6e84785682f0639bc3) | [`0x43378627…03b21b`](https://scan.xone.sh/tx/0x43378627702d1bbc4ee1a5b45ca12fb6c4186f678c1e065bf20134098303b21b) | [9396](https://scan.xone.sh/block/9396) | 1,589,349 |
| `SingletonHookPool` | [`0xe8c338e302b269fd68b8a258688168969933f362`](https://scan.xone.sh/address/0xe8c338e302b269fd68b8a258688168969933f362) | [`0x71693c48…ba299f`](https://scan.xone.sh/tx/0x71693c4884fc53e8db57c9038050b8fb5465faaacf50f83e722eb16aecba299f) | [9398](https://scan.xone.sh/block/9398) | 5,033,672 |
| `FlashAccountingRouter` | [`0xa5a6697b5ca9405bad4dff9aaf937db09d1a4e14`](https://scan.xone.sh/address/0xa5a6697b5ca9405bad4dff9aaf937db09d1a4e14) | [`0x9d5fbdee…546061`](https://scan.xone.sh/tx/0x9d5fbdee86333a514ef6d82791d64641f34a45397f5ce2e7631ac326e6546061) | [9399](https://scan.xone.sh/block/9399) | 3,510,217 |
| `HTLCAtomicSwap` | [`0x9dce7af23b06e101c925cca17ccc833486439cea`](https://scan.xone.sh/address/0x9dce7af23b06e101c925cca17ccc833486439cea) | [`0xafadec11…d37a41`](https://scan.xone.sh/tx/0xafadec119c4dab0b136c39eb123a825ede1121b4fc2d169bd2f345c4b4d37a41) | [9420](https://scan.xone.sh/block/9420) | 2,273,847 |
| `VickreyAuction` | [`0x84c9c7d502a233b4d17be138bd0727bc551ebe65`](https://scan.xone.sh/address/0x84c9c7d502a233b4d17be138bd0727bc551ebe65) | [`0x76d4fba2…583d65`](https://scan.xone.sh/tx/0x76d4fba29c7e4042a9de626eedd24235d4cd57efd789d57619617d3523583d65) | [9447](https://scan.xone.sh/block/9447) | 3,560,278 |
| `Wave12ERC20` | [`0x8c8cba1f37fe3dccd17d923d7ba148b0be782b04`](https://scan.xone.sh/address/0x8c8cba1f37fe3dccd17d923d7ba148b0be782b04) | [`0xd911de50…6297c9`](https://scan.xone.sh/tx/0xd911de5050913f4186dbe45f29d2b39c2250e705a49e478ab2738ecf006297c9) | [9503](https://scan.xone.sh/block/9503) | 3,678,642 |
| `Wave12ERC20` | [`0xb4c31b56aa094c2a4708c3ce03d2aaa3b9bbc7ae`](https://scan.xone.sh/address/0xb4c31b56aa094c2a4708c3ce03d2aaa3b9bbc7ae) | [`0x70507114…3bd840`](https://scan.xone.sh/tx/0x7050711497befd062266b384b8eba178a540be97105e02e48869137ba53bd840) | [9504](https://scan.xone.sh/block/9504) | 3,678,618 |
| `Wave12ERC20` | [`0xf477ac0c30e7b587059e01bc0f71490578d1944f`](https://scan.xone.sh/address/0xf477ac0c30e7b587059e01bc0f71490578d1944f) | [`0x06e23830…0efb2a`](https://scan.xone.sh/tx/0x06e238302b5966e077d031421401b2a5eb5187782b67ff73800fa283610efb2a) | [9506](https://scan.xone.sh/block/9506) | 3,678,618 |
| `YieldBearingVault` | [`0x2b70667c3e27a163e04174c0e41c6e3faa08d77c`](https://scan.xone.sh/address/0x2b70667c3e27a163e04174c0e41c6e3faa08d77c) | [`0x3808cb19…82185e`](https://scan.xone.sh/tx/0x3808cb19a8c4ccb1f7b56c02480b26772a4f4e0fe293ebc7530c93703782185e) | [9507](https://scan.xone.sh/block/9507) | 4,971,143 |
| `PTYTTokenizer` | [`0x9348caf772a9c06f1ba53a08202f52aae0030d12`](https://scan.xone.sh/address/0x9348caf772a9c06f1ba53a08202f52aae0030d12) | [`0xbb0ed405…0c00d4`](https://scan.xone.sh/tx/0xbb0ed405889de63b14ba2c1ab80cb81b9ff8ec845628761ac9d0d9428a0c00d4) | [9509](https://scan.xone.sh/block/9509) | 5,296,022 |
| `PQBatchSVGNFT` | [`0x7523aba547ae7facc07c7f7a103a9ce7f1dcbfdc`](https://scan.xone.sh/address/0x7523aba547ae7facc07c7f7a103a9ce7f1dcbfdc) | [`0x982afc22…163bd9`](https://scan.xone.sh/tx/0x982afc22eaa967122c2bcae0b4f25e8c5fec92c1486a73797654ea900d163bd9) | [9555](https://scan.xone.sh/block/9555) | 6,885,634 |

#### `wave13`

| Contract | Address | Deploy tx | Block | Gas used |
| --- | --- | --- | ---: | ---: |
| `PQReversibleVault` | [`0xf137c83247841a06f65cbe96b4817bea94be148e`](https://scan.xone.sh/address/0xf137c83247841a06f65cbe96b4817bea94be148e) | [`0x384f4f43…3d00ed`](https://scan.xone.sh/tx/0x384f4f4395e76bd115f9dd2a39b88fecda2b7b3a3e01548dfe3761a7013d00ed) | [9609](https://scan.xone.sh/block/9609) | 3,685,137 |
| `HybridPQTreasury` | [`0x578046fe1802c5df4526fe334f72d5ec3185507f`](https://scan.xone.sh/address/0x578046fe1802c5df4526fe334f72d5ec3185507f) | [`0xf2065cfc…3e30ab`](https://scan.xone.sh/tx/0xf2065cfca68c85050174978637be55b68d09e5e9cb4efeff99d2e912293e30ab) | [9640](https://scan.xone.sh/block/9640) | 4,681,853 |
| `SubBillingToken` | [`0x578adfacdcaf66fd94189f3980cb579b2f0e6bc5`](https://scan.xone.sh/address/0x578adfacdcaf66fd94189f3980cb579b2f0e6bc5) | [`0x04cec0bf…0e93b4`](https://scan.xone.sh/tx/0x04cec0bf2e40722d2533ace0fc03fe3798c5939bf72138bf37fcb572950e93b4) | [9654](https://scan.xone.sh/block/9654) | 2,593,432 |
| `SubscriptionBilling` | [`0x27e8881e129d34840e81410bbfc2d5cf77d75696`](https://scan.xone.sh/address/0x27e8881e129d34840e81410bbfc2d5cf77d75696) | [`0x50a87397…e85c37`](https://scan.xone.sh/tx/0x50a8739752afefe39e6186c90b2d29ef77d8b221772dd7cd9be7eb3298e85c37) | [9655](https://scan.xone.sh/block/9655) | 2,722,278 |
| `LaunchToken` | [`0xe4785209d30e8ec9e124d3aa0df4b6f901b6f296`](https://scan.xone.sh/address/0xe4785209d30e8ec9e124d3aa0df4b6f901b6f296) | [`0xe545a588…256972`](https://scan.xone.sh/tx/0xe545a58836a147ac75ef25b50f4223e3f76ae0c3e5cf8606f711d32091256972) | [9705](https://scan.xone.sh/block/9705) | 3,090,125 |
| `CurveAMM` | [`0xaad57275035645928b4b5b26b9a76cd1b132ed8f`](https://scan.xone.sh/address/0xaad57275035645928b4b5b26b9a76cd1b132ed8f) | [`0x57c59012…04913c`](https://scan.xone.sh/tx/0x57c590129cfa93b4e8aeb09df5582396d03f5eafc57ea9e761807c1f1304913c) | [9707](https://scan.xone.sh/block/9707) | 2,009,097 |
| `BondingCurveLaunchpad` | [`0x195f03752be3de185057878af311ee88f001c197`](https://scan.xone.sh/address/0x195f03752be3de185057878af311ee88f001c197) | [`0x972a86c9…ec98c1`](https://scan.xone.sh/tx/0x972a86c95cada28158a1303964fca5d5b41e81a84e2b506629b89aa85bec98c1) | [9708](https://scan.xone.sh/block/9708) | 3,107,620 |
| `CounterImplV1` | [`0xf8854b93009cc6424fd3a48b91c29e04a620e571`](https://scan.xone.sh/address/0xf8854b93009cc6424fd3a48b91c29e04a620e571) | [`0x51a2c974…bcb7e0`](https://scan.xone.sh/tx/0x51a2c9749903d17ce46b83abef8f322e7a5d55483906c5d3f1cae30887bcb7e0) | [9725](https://scan.xone.sh/block/9725) | 617,831 |
| `CounterImplV2` | [`0xafae125a2709a426d6e571fe86f8b03eb2a203ab`](https://scan.xone.sh/address/0xafae125a2709a426d6e571fe86f8b03eb2a203ab) | [`0x79a80512…dea576`](https://scan.xone.sh/tx/0x79a80512977748879d536dec4621070e692e7da45247dcda0608114facdea576) | [9727](https://scan.xone.sh/block/9727) | 617,831 |
| `UpgradeableBeacon` | [`0x36cc6a606e70a705a3f76a46a6e9cb83431444f0`](https://scan.xone.sh/address/0x36cc6a606e70a705a3f76a46a6e9cb83431444f0) | [`0xad8e33f8…3fcdb2`](https://scan.xone.sh/tx/0xad8e33f86d71bcc9bc2b7b0eb02ab20ca72aba7f0fd3cc279f015363d33fcdb2) | [9729](https://scan.xone.sh/block/9729) | 770,535 |
| `BeaconProxy` | [`0x0e9d3188b07b2f469086328c7d5851a8dd5be1fd`](https://scan.xone.sh/address/0x0e9d3188b07b2f469086328c7d5851a8dd5be1fd) | [`0x39fa7ea9…497260`](https://scan.xone.sh/tx/0x39fa7ea94087092110ccf168834576f21312384cd8cc815bca3d4f9419497260) | [9730](https://scan.xone.sh/block/9730) | 715,374 |
| `BeaconCloneFactory` | [`0x7b1ff6a5fa524e5275c3a73c6d66e90e519b7874`](https://scan.xone.sh/address/0x7b1ff6a5fa524e5275c3a73c6d66e90e519b7874) | [`0x88549486…ee42fa`](https://scan.xone.sh/tx/0x88549486ced949b3e6776b4c0f88113a827e1bfad74656b2d9fbbf8fcdee42fa) | [9732](https://scan.xone.sh/block/9732) | 863,952 |

#### `wave14`

| Contract | Address | Deploy tx | Block | Gas used |
| --- | --- | --- | ---: | ---: |
| `ERC8547MerkleAnchor` | [`0x9fe97505ed5121d3df7ff38302f8eff8355df8bf`](https://scan.xone.sh/address/0x9fe97505ed5121d3df7ff38302f8eff8355df8bf) | [`0x05f63bfa…c86fd5`](https://scan.xone.sh/tx/0x05f63bfa4309d0f23f39d1c286847f8e017a6c215693a932619aaf2e24c86fd5) | [9878](https://scan.xone.sh/block/9878) | 2,046,286 |
| `ERC8801PQAccount` | [`0x71b93512a0c4e2093ace04a5bb212161d29b0ea1`](https://scan.xone.sh/address/0x71b93512a0c4e2093ace04a5bb212161d29b0ea1) | [`0x66d49f2c…85675a`](https://scan.xone.sh/tx/0x66d49f2c35563fc3271567937bcb34d2f9bfc05eba4f85b24aa9482f4485675a) | [9880](https://scan.xone.sh/block/9880) | 3,105,264 |
| `ERC8801And8547Account` | [`0x12834b1432cbfd8fe63a57825413d93d3e1333fa`](https://scan.xone.sh/address/0x12834b1432cbfd8fe63a57825413d93d3e1333fa) | [`0x8d01b32b…7ce2b5`](https://scan.xone.sh/tx/0x8d01b32be2043b7a8bb1ad76e48d8622987eb6c6d7a1dd8762c73108b67ce2b5) | [9920](https://scan.xone.sh/block/9920) | 2,442,855 |
| `Wave14GaslessToken` | [`0x24c51ebbb3976e10736f9b6c12951d94e3fcbe48`](https://scan.xone.sh/address/0x24c51ebbb3976e10736f9b6c12951d94e3fcbe48) | [`0x7ce6c269…e6f051`](https://scan.xone.sh/tx/0x7ce6c2698b91aabc817de70476cbc81a0146c6ab6c2d48e2bd632d1d28e6f051) | [9933](https://scan.xone.sh/block/9933) | 3,283,509 |
| `UnupgradeableMultisig` | [`0x15e160cf3b8f1c59307bc2349f8ba9baba5f55ba`](https://scan.xone.sh/address/0x15e160cf3b8f1c59307bc2349f8ba9baba5f55ba) | [`0x5bee93dd…5650b2`](https://scan.xone.sh/tx/0x5bee93dd23db8e55e07201e35bad8b0e0f37637a1ea991bbbf09e800d25650b2) | [9934](https://scan.xone.sh/block/9934) | 1,600,120 |
| `PQ7851Account` | [`0x4db076593f31e4f3093837b8f97d992928602dfa`](https://scan.xone.sh/address/0x4db076593f31e4f3093837b8f97d992928602dfa) | [`0x06826079…b8d4e5`](https://scan.xone.sh/tx/0x06826079e9a72f7fe571e467cdcfd7aaebdbfd24945dac18802dd88aceb8d4e5) | [9948](https://scan.xone.sh/block/9948) | 2,516,780 |
| `Wave14GaslessToken` | [`0xa493f7230e9dab5e9bca67a1e85c627133ee3987`](https://scan.xone.sh/address/0xa493f7230e9dab5e9bca67a1e85c627133ee3987) | [`0xa481011b…7b37c9`](https://scan.xone.sh/tx/0xa481011b5756c9ac962c1a1cc9bcfffca159dc0eb284fec8a281a7f16b7b37c9) | [9950](https://scan.xone.sh/block/9950) | 3,283,497 |
| `VulnerableOriginVault` | [`0xca423c8e06c8e1c70a603bf33d9b77cdaf33373b`](https://scan.xone.sh/address/0xca423c8e06c8e1c70a603bf33d9b77cdaf33373b) | [`0xa235f0fc…348c60`](https://scan.xone.sh/tx/0xa235f0fcdc6d008610bec66c13c77522a1c9b2c07e7d4a4f9a0d787aa2348c60) | [9990](https://scan.xone.sh/block/9990) | 1,064,523 |
| `SafeReentrancyVault` | [`0xb2037dcfcccdb7ccb62dd752cd12d0ddf4cde16f`](https://scan.xone.sh/address/0xb2037dcfcccdb7ccb62dd752cd12d0ddf4cde16f) | [`0xd6f2ef15…791c36`](https://scan.xone.sh/tx/0xd6f2ef15e8a3291916c0c9e87eafaaf4fc0f9c7b4eb99376c26283e4fb791c36) | [9991](https://scan.xone.sh/block/9991) | 964,017 |
| `Reentering7702Attacker` | [`0x01a30afc5a0a466de00766679c07bfc0b5f0672f`](https://scan.xone.sh/address/0x01a30afc5a0a466de00766679c07bfc0b5f0672f) | [`0xe069cc70…0a48e6`](https://scan.xone.sh/tx/0xe069cc70f97ad8acae92e400fc21a08e299ffedabaa8e97e9cbc54f3be0a48e6) | [9993](https://scan.xone.sh/block/9993) | 1,401,684 |

#### `wave15`

| Contract | Address | Deploy tx | Block | Gas used |
| --- | --- | --- | ---: | ---: |
| `IntentToken` | [`0xf64af7f4f84bb096b0928533bfb968c19ca4ee25`](https://scan.xone.sh/address/0xf64af7f4f84bb096b0928533bfb968c19ca4ee25) | [`0x2df782af…ddfd02`](https://scan.xone.sh/tx/0x2df782af2004fce0fc9b8109654c8a747ec6a8e9ec6da0d3295b73f66dddfd02) | [10064](https://scan.xone.sh/block/10064) | 2,992,365 |
| `PQIntentSettlement7683` | [`0xa0b256d792b4ba41521a0a0b663a3aa0b091ae43`](https://scan.xone.sh/address/0xa0b256d792b4ba41521a0a0b663a3aa0b091ae43) | [`0xff5f6e8f…d6ede2`](https://scan.xone.sh/tx/0xff5f6e8f76ee40c6d478afce6f6ac0afd83f388d6f6dd1db5703c500c4d6ede2) | [10065](https://scan.xone.sh/block/10065) | 5,552,371 |
| `DutchOrderBookPQ` | [`0xb1909d4b28f4da2c2f5cd4e81ef4e4c29739e667`](https://scan.xone.sh/address/0xb1909d4b28f4da2c2f5cd4e81ef4e4c29739e667) | [`0x00ae479b…0fcdbd`](https://scan.xone.sh/tx/0x00ae479b3e9bb2cc6fcf68ec79f567de7f7df657cb56e8bf0440efaf7c0fcdbd) | [10067](https://scan.xone.sh/block/10067) | 4,261,147 |
| `ZKPrecompileSuite` | [`0x3f74b2549ab1691770e9d65bf55fb19d50b2c446`](https://scan.xone.sh/address/0x3f74b2549ab1691770e9d65bf55fb19d50b2c446) | [`0xcf56b3b7…c0ad53`](https://scan.xone.sh/tx/0xcf56b3b7832188ea870f0cec4cdc5c1322fe2900f5309bcbada6152a14c0ad53) | [10069](https://scan.xone.sh/block/10069) | 2,012,262 |

#### `wave16`

| Contract | Address | Deploy tx | Block | Gas used |
| --- | --- | --- | ---: | ---: |
| `TStoreDelegateLib` | [`0x60ebfe7900a0f596060372c5c115a81076d3eea5`](https://scan.xone.sh/address/0x60ebfe7900a0f596060372c5c115a81076d3eea5) | [`0x077e1511…5b1eb5`](https://scan.xone.sh/tx/0x077e15112ed37173148790770868c9daf14ec885d50307b2d5eb358bc75b1eb5) | [10156](https://scan.xone.sh/block/10156) | 444,615 |
| `MigratedSpoofAccount` | [`0x3ad61fcb81a2ec2448bf665847e521f56f6849c3`](https://scan.xone.sh/address/0x3ad61fcb81a2ec2448bf665847e521f56f6849c3) | [`0x801d4ef2…dd78e0`](https://scan.xone.sh/tx/0x801d4ef25c3700f457b398f2fe2e947d57704dce8c30133f6d7ca63a55dd78e0) | [10160](https://scan.xone.sh/block/10160) | 1,582,447 |
| `UnupgradeableEcRecoverVerifier` | [`0xa4014d924651f72054953878f15bd8d8667f3e8f`](https://scan.xone.sh/address/0xa4014d924651f72054953878f15bd8d8667f3e8f) | [`0x99a6f85b…6b9075`](https://scan.xone.sh/tx/0x99a6f85b08280993db4e1e8b027d13d250a8bc5e75476c49b8f4dfac2a6b9075) | [10169](https://scan.xone.sh/block/10169) | 1,414,657 |
| `HybridK1AndMLDSAAccount` | [`0x9131ec2b177b27092090adda56a54580be29d804`](https://scan.xone.sh/address/0x9131ec2b177b27092090adda56a54580be29d804) | [`0x6fa8e324…aca675`](https://scan.xone.sh/tx/0x6fa8e3247bb9b6b135ec84140841af5a811d1fe25601290c4375995707aca675) | [10931](https://scan.xone.sh/block/10931) | 2,538,191 |
| `ERC7683PQSettler` | [`0x29aa2713b3caee2e4781ed400341be12375efa72`](https://scan.xone.sh/address/0x29aa2713b3caee2e4781ed400341be12375efa72) | [`0xb9c1d0ee…8c28fa`](https://scan.xone.sh/tx/0xb9c1d0ee5c0d4c0e67e55130c310002ac75acb6a94d57384b2690659008c28fa) | [10942](https://scan.xone.sh/block/10942) | 3,048,368 |

#### `wave18`

| Contract | Address | Deploy tx | Block | Gas used |
| --- | --- | --- | ---: | ---: |
| `X402USD` | [`0x99a7ac161416a487d97a37acb5716412bdf00a73`](https://scan.xone.sh/address/0x99a7ac161416a487d97a37acb5716412bdf00a73) | [`0x330b8732…52b933`](https://scan.xone.sh/tx/0x330b87326078084ceb32759ac4675c622cae15a33b3829c9cfd93866ec52b933) | [9394](https://scan.xone.sh/block/9394) | 4,403,510 |
| `X402Facilitator` | [`0x0873421b551943b94cb0ba619fc8564b982ffc38`](https://scan.xone.sh/address/0x0873421b551943b94cb0ba619fc8564b982ffc38) | [`0xda6fc7a6…dbea0e`](https://scan.xone.sh/tx/0xda6fc7a6cdeb2d1b5a388da7594b624012e011f87ba2e09d3695a97d68dbea0e) | [9396](https://scan.xone.sh/block/9396) | 1,029,132 |
| `X402PQFacilitator` | [`0x61203d553b01f4563324dd7eceba353780941188`](https://scan.xone.sh/address/0x61203d553b01f4563324dd7eceba353780941188) | [`0x7ca43945…bfa75a`](https://scan.xone.sh/tx/0x7ca439452973b359b992a273b4cbf6534d553bcee4c43f8fb20c9e3683bfa75a) | [9397](https://scan.xone.sh/block/9397) | 3,434,177 |
| `X402MeteredTab` | [`0xe680e3fbb1768fed7fc57659916917b812d8c020`](https://scan.xone.sh/address/0xe680e3fbb1768fed7fc57659916917b812d8c020) | [`0xa72fd02b…1702ab`](https://scan.xone.sh/tx/0xa72fd02b351ae4c6166799bf92eb36bf68a6e12eebee8c35f8de092bcd1702ab) | [9399](https://scan.xone.sh/block/9399) | 3,501,160 |
| `X402RevenueSplit` | [`0x37cd92e2f8177dff3f57c83b65258d4750010cdf`](https://scan.xone.sh/address/0x37cd92e2f8177dff3f57c83b65258d4750010cdf) | [`0x5e4cc260…dcfa39`](https://scan.xone.sh/tx/0x5e4cc2603009ba04c19ea8abdef890b8dd52cb20f4e9eb1ebfc74ce57cdcfa39) | [9401](https://scan.xone.sh/block/9401) | 2,429,683 |
| `X402PaywallPass` | [`0x009c394d3c0659e63dcf61f3d7d8cf1bf857d3d0`](https://scan.xone.sh/address/0x009c394d3c0659e63dcf61f3d7d8cf1bf857d3d0) | [`0x6bac2ea6…24675b`](https://scan.xone.sh/tx/0x6bac2ea67a6559dea32b67a7bee781581f1c92e7b47c77708511bf881124675b) | [9402](https://scan.xone.sh/block/9402) | 2,564,047 |
| `X402Escrow` | [`0xbaf6e9d7515c843b943055e40603dc7b3153c8e8`](https://scan.xone.sh/address/0xbaf6e9d7515c843b943055e40603dc7b3153c8e8) | [`0x50aece50…211fdf`](https://scan.xone.sh/tx/0x50aece50a4d7dd1173bc7878b3e222475f4431438ccea546ead7d270f9211fdf) | [9404](https://scan.xone.sh/block/9404) | 2,873,362 |

#### `wave19`

| Contract | Address | Deploy tx | Block | Gas used |
| --- | --- | --- | ---: | ---: |
| `Wave19Token` | [`0x003880c8ca7eda7826285e701794af6c30a0cbe5`](https://scan.xone.sh/address/0x003880c8ca7eda7826285e701794af6c30a0cbe5) | [`0x6d3bf985…b02a22`](https://scan.xone.sh/tx/0x6d3bf985492d4f2d675fb18b2b02ef872d7b1f3377a9330c0af1b6b024b02a22) | [9526](https://scan.xone.sh/block/9526) | 2,519,874 |
| `PQProgrammableWallet` | [`0x533d9ebc28cc11828b203d4c22defc0416cbbddf`](https://scan.xone.sh/address/0x533d9ebc28cc11828b203d4c22defc0416cbbddf) | [`0xe90b78b1…b46269`](https://scan.xone.sh/tx/0xe90b78b17a1628e851862d882917491ca0b5a2d9e60f07b0f074b5f0a0b46269) | [9527](https://scan.xone.sh/block/9527) | 6,083,888 |
| `PQ3of5Multisig` | [`0xc7e913d32e42af08ece58e139c1ec155b3d37b74`](https://scan.xone.sh/address/0xc7e913d32e42af08ece58e139c1ec155b3d37b74) | [`0x66f4c832…84b7c6`](https://scan.xone.sh/tx/0x66f4c83216055da023f579a4ab14d329e906cb56dc49aff39645ff032c84b7c6) | [9529](https://scan.xone.sh/block/9529) | 6,311,114 |
| `PQ3of5Multisig` | [`0x12a36b6c2bda103ebbb02d5433530339e16cbd92`](https://scan.xone.sh/address/0x12a36b6c2bda103ebbb02d5433530339e16cbd92) | [`0x11e4410f…0e2d9b`](https://scan.xone.sh/tx/0x11e4410f8bf9ea451d3a0ca4ee593ffebccfd700adef7d5c10399fca8b0e2d9b) | [9583](https://scan.xone.sh/block/9583) | 6,311,114 |

#### `wave20`

| Contract | Address | Deploy tx | Block | Gas used |
| --- | --- | --- | ---: | ---: |
| `W20USDC` | [`0x98c196e2ba77da945f61e7eaa6433d8930611b85`](https://scan.xone.sh/address/0x98c196e2ba77da945f61e7eaa6433d8930611b85) | [`0x979fdcb4…c06f3b`](https://scan.xone.sh/tx/0x979fdcb48989136887114ef9970667eed5b1b4eb9ee3bc93633b0ec028c06f3b) | [9697](https://scan.xone.sh/block/9697) | 2,317,041 |
| `PQAgentPaymentVault` | [`0x48b0ad673030299325c7ed130f956bb48c18ebc7`](https://scan.xone.sh/address/0x48b0ad673030299325c7ed130f956bb48c18ebc7) | [`0x772ca884…2b9f35`](https://scan.xone.sh/tx/0x772ca8845cc7b6e786c3309dd36524fecb6dd3435884e8879a052a907f2b9f35) | [9699](https://scan.xone.sh/block/9699) | 4,991,161 |
| `PQPaymentChannel` | [`0x311b39586187b36e789d33e8607409e4c0b80a45`](https://scan.xone.sh/address/0x311b39586187b36e789d33e8607409e4c0b80a45) | [`0x53d0683d…d618b0`](https://scan.xone.sh/tx/0x53d0683d7748fb0df0c92ac8a11dcffc2280ab594d69dd7022521a4959d618b0) | [9700](https://scan.xone.sh/block/9700) | 4,963,650 |

#### `wave21`

| Contract | Address | Deploy tx | Block | Gas used |
| --- | --- | --- | ---: | ---: |
| `PQProtocolGuard` | [`0x38fead3944bd19d9150208f1722755e9c0a6bc2a`](https://scan.xone.sh/address/0x38fead3944bd19d9150208f1722755e9c0a6bc2a) | [`0x42b647c8…b9c798`](https://scan.xone.sh/tx/0x42b647c8955bb5cefd8dadd2d3e520bc4865e6b14fe72c381bbd5abeeeb9c798) | [9886](https://scan.xone.sh/block/9886) | 6,946,016 |
| `PQGuardedToken` | [`0x6743d7f6e90bd23738ccd162d089e582b8d21981`](https://scan.xone.sh/address/0x6743d7f6e90bd23738ccd162d089e582b8d21981) | [`0xc741fc78…87ec1c`](https://scan.xone.sh/tx/0xc741fc789bf3f515dce3ee20926dc0100fbd9b1613d95c94a4f70404f687ec1c) | [9888](https://scan.xone.sh/block/9888) | 3,012,232 |
| `ProtocolImplV1` | [`0x843fe6b2f6fd9c055122f86603259752824a401e`](https://scan.xone.sh/address/0x843fe6b2f6fd9c055122f86603259752824a401e) | [`0xeb4667f8…67b779`](https://scan.xone.sh/tx/0xeb4667f884fa94c7a6ea8294d415a9c94510f3cfcdb3251152bc0dcf3367b779) | [9890](https://scan.xone.sh/block/9890) | 883,669 |
| `ProtocolImplV2` | [`0x120a41fd2a506db8dcc7b3c663252d699e91b21c`](https://scan.xone.sh/address/0x120a41fd2a506db8dcc7b3c663252d699e91b21c) | [`0x3b6de5a3…b5f5e6`](https://scan.xone.sh/tx/0x3b6de5a373894958e78901b757b29a57dae636df2a255ae94284c4e26cb5f5e6) | [9891](https://scan.xone.sh/block/9891) | 968,643 |
| `PQGuardedProxy` | [`0x906c6a32f8679ff755991803b84c880a71bb4a82`](https://scan.xone.sh/address/0x906c6a32f8679ff755991803b84c880a71bb4a82) | [`0x0f2fbf09…6ca211`](https://scan.xone.sh/tx/0x0f2fbf0911bef3d8983a5b06b4c437145412481fb4d55b6ec5a07dc3bc6ca211) | [9892](https://scan.xone.sh/block/9892) | 883,554 |

#### `wave22`

| Contract | Address | Deploy tx | Block | Gas used |
| --- | --- | --- | ---: | ---: |
| `W22Collateral` | [`0x25b6bfd067af294d594b551fb7986d104f6821be`](https://scan.xone.sh/address/0x25b6bfd067af294d594b551fb7986d104f6821be) | [`0x05d46e35…ad32a3`](https://scan.xone.sh/tx/0x05d46e3585b1d800f717e6418c32c701a7fac602d7113ffc053dce9247ad32a3) | [9935](https://scan.xone.sh/block/9935) | 2,444,986 |
| `W22Debt` | [`0x0aebd5a4b8f17ad545502f12aee4d6286acad273`](https://scan.xone.sh/address/0x0aebd5a4b8f17ad545502f12aee4d6286acad273) | [`0x5eb87efc…7ccb84`](https://scan.xone.sh/tx/0x5eb87efc44d5e91d876062d84079d670c785f5715a3ad441dadd9ecfad7ccb84) | [9937](https://scan.xone.sh/block/9937) | 2,441,894 |
| `PQPullOracle` | [`0xebbceaee022d4500a4707ba618706777c7d4044e`](https://scan.xone.sh/address/0xebbceaee022d4500a4707ba618706777c7d4044e) | [`0x19cec2ea…4c0966`](https://scan.xone.sh/tx/0x19cec2eaee352778e7cb9ade5a4e305b00b2898d7df051c5247d2afeee4c0966) | [9939](https://scan.xone.sh/block/9939) | 6,421,254 |
| `PQLendingEngine` | [`0xacb06b7b0d818037370c6058d4ad0bd088d3b998`](https://scan.xone.sh/address/0xacb06b7b0d818037370c6058d4ad0bd088d3b998) | [`0x738a4c14…06a46b`](https://scan.xone.sh/tx/0x738a4c14ecb3e7dbd4bdf0d2ba7e0159d959403b85c11c0e891804050d06a46b) | [9940](https://scan.xone.sh/block/9940) | 5,919,831 |

#### `wave23`

| Contract | Address | Deploy tx | Block | Gas used |
| --- | --- | --- | ---: | ---: |
| `W23USD` | [`0x766fe6dbe65f7cea6db078d9326a136e35ae1475`](https://scan.xone.sh/address/0x766fe6dbe65f7cea6db078d9326a136e35ae1475) | [`0x1fb4b038…9a7c45`](https://scan.xone.sh/tx/0x1fb4b038736f3ce31e754b3aaeb4bb8c3594b867235d41e0429e9dfef59a7c45) | [9996](https://scan.xone.sh/block/9996) | 1,741,657 |
| `PQPubkeyCodeRegistry` | [`0xad39c4c778b4bca3ef0b94294f3bb9656daa6aff`](https://scan.xone.sh/address/0xad39c4c778b4bca3ef0b94294f3bb9656daa6aff) | [`0x5f1fdbbf…5c2447`](https://scan.xone.sh/tx/0x5f1fdbbfc09615aff2bff2ed91f813c422a00cd63a811d0f2482a72ce25c2447) | [9998](https://scan.xone.sh/block/9998) | 4,127,568 |
| `PQBatchSettlement` | [`0x2c42d92f83c470d635e25c06ecd9c5fd5b1a0abf`](https://scan.xone.sh/address/0x2c42d92f83c470d635e25c06ecd9c5fd5b1a0abf) | [`0x2aa05a5b…3272c3`](https://scan.xone.sh/tx/0x2aa05a5b8270aff57bd773558316c2d1f811989d5788319a4dee918a443272c3) | [10000](https://scan.xone.sh/block/10000) | 6,782,412 |

#### `wave24`

| Contract | Address | Deploy tx | Block | Gas used |
| --- | --- | --- | ---: | ---: |
| `W24USD` | [`0x5c0d80a21ed0fb601a9bb1536f541e0e368d2068`](https://scan.xone.sh/address/0x5c0d80a21ed0fb601a9bb1536f541e0e368d2068) | [`0x79b2d55d…dc2702`](https://scan.xone.sh/tx/0x79b2d55df45e5218002874caa317f742098022de599c3dd3b98d7f8b88dc2702) | [10051](https://scan.xone.sh/block/10051) | 1,733,927 |
| `MLDSA65Adapter` | [`0x3f5c7227b32a476519185754a8e7f4fe10f62d8c`](https://scan.xone.sh/address/0x3f5c7227b32a476519185754a8e7f4fe10f62d8c) | [`0x18c2890a…d8decf`](https://scan.xone.sh/tx/0x18c2890aedfc632df20fba50bf9c0dd2b3fbdc16ddb3f23fc83e003b96d8decf) | [10053](https://scan.xone.sh/block/10053) | 1,011,957 |
| `SLHDSA128sAdapter` | [`0x9ef4ec964a0021c966888a9aef8abead6ad9014f`](https://scan.xone.sh/address/0x9ef4ec964a0021c966888a9aef8abead6ad9014f) | [`0xf8e90e29…845cfd`](https://scan.xone.sh/tx/0xf8e90e295f3b355cbdb9763b3767c4b15c5f281c794305d91c4c6859a2845cfd) | [10055](https://scan.xone.sh/block/10055) | 1,010,411 |
| `HybridDualPQAdapter` | [`0x08701518e9cc3f589021e38deef86b04c598d601`](https://scan.xone.sh/address/0x08701518e9cc3f589021e38deef86b04c598d601) | [`0x6e930acb…a205a6`](https://scan.xone.sh/tx/0x6e930acb437b033aaec5fb373100943e43e37f4e2310c05b8aa39bb0baa205a6) | [10056](https://scan.xone.sh/block/10056) | 1,291,770 |
| `PQVerifierRegistry` | [`0x5831fdb920981cf371049fdee540b4aeda0ffc68`](https://scan.xone.sh/address/0x5831fdb920981cf371049fdee540b4aeda0ffc68) | [`0x4b79b8f2…847acf`](https://scan.xone.sh/tx/0x4b79b8f2464a36a1ee0a60a5c9d933525c16c0756061965b1d4df154b9847acf) | [10058](https://scan.xone.sh/block/10058) | 3,892,392 |
| `PQCommitRevealVault` | [`0xe2b6cbe25ddb1a9ffa7f8424c0274688a82303d4`](https://scan.xone.sh/address/0xe2b6cbe25ddb1a9ffa7f8424c0274688a82303d4) | [`0xa937d5fb…0d3cda`](https://scan.xone.sh/tx/0xa937d5fba208de1e268498a6d59e427831e63c8f1b072f7f5654923e3e0d3cda) | [10065](https://scan.xone.sh/block/10065) | 5,761,910 |

#### `wave17`

| Contract | Address | Deploy tx | Block | Gas used |
| --- | --- | --- | ---: | ---: |
| `KeylessPQVault` | [`0x5d71101c104d0eecf52b5faea508b7ce3d18f576`](https://scan.xone.sh/address/0x5d71101c104d0eecf52b5faea508b7ce3d18f576) | [`0xd384dab4…65d4e0`](https://scan.xone.sh/tx/0xd384dab47db06f5c93a28057cdb5feb6c55f703d1f110220385a60032b65d4e0) | [10986](https://scan.xone.sh/block/10986) | 2,866,170 |
| `PQTokenLaunchpad` | [`0x1c20e268bc20e41866d48928bad77dce17e85abd`](https://scan.xone.sh/address/0x1c20e268bc20e41866d48928bad77dce17e85abd) | [`0xdbb5e517…929618`](https://scan.xone.sh/tx/0xdbb5e5179d2b44b5f1edb82184910cfa6fe029c6f360b5ecfed7d62e83929618) | [11052](https://scan.xone.sh/block/11052) | 8,645,208 |
| `PQQNFTCollection` | [`0x22eee7f0e5bab231747c8e856a404b213f19302b`](https://scan.xone.sh/address/0x22eee7f0e5bab231747c8e856a404b213f19302b) | [`0x3c73a4f4…16673b`](https://scan.xone.sh/tx/0x3c73a4f4d65216b5381bdc2079295dbc17b4dc52e4cceb5ef5f975e2c116673b) | [11085](https://scan.xone.sh/block/11085) | 6,433,978 |

#### `wave25`

| Contract | Address | Deploy tx | Block | Gas used |
| --- | --- | --- | ---: | ---: |
| `Wave25Asset` | [`0xc4d7876e5e878cdba096b0928dbad3c27250d2e4`](https://scan.xone.sh/address/0xc4d7876e5e878cdba096b0928dbad3c27250d2e4) | [`0x3f57ea64…dc49d0`](https://scan.xone.sh/tx/0x3f57ea64ab05e3dc4293badddba50d2bbbc509539ed3ce49ba413275a2dc49d0) | [11110](https://scan.xone.sh/block/11110) | 2,523,836 |
| `SSTORE2PQKeyRegistry` | [`0x0ad1492bfe1efb0f4488fdd7b8f6f523f2028ca0`](https://scan.xone.sh/address/0x0ad1492bfe1efb0f4488fdd7b8f6f523f2028ca0) | [`0xfb897cb5…5be2d0`](https://scan.xone.sh/tx/0xfb897cb569f58883db16dff1416709a6f231e61b7940b9b259d2a656045be2d0) | [11112](https://scan.xone.sh/block/11112) | 2,157,784 |
| `QuantumCircuitBreaker` | [`0x79f673406e1b0e67cc0dd9a9cc927adebe5c97de`](https://scan.xone.sh/address/0x79f673406e1b0e67cc0dd9a9cc927adebe5c97de) | [`0xf4069880…c2cf9f`](https://scan.xone.sh/tx/0xf4069880957f722e38bef384e55b4a0c08fa8bff8c11d408ff41f3873ec2cf9f) | [11113](https://scan.xone.sh/block/11113) | 2,804,848 |
| `PQCircuitBreakerERC4626` | [`0x97934619779477ba9301f5de579f5a863a7a2e12`](https://scan.xone.sh/address/0x97934619779477ba9301f5de579f5a863a7a2e12) | [`0x0df61b26…2ac4ea`](https://scan.xone.sh/tx/0x0df61b264310b9fb1b080e85fe8fdab5c9f7fcff756b5694f894f111e42ac4ea) | [11115](https://scan.xone.sh/block/11115) | 9,684,338 |

#### `wave26`

| Contract | Address | Deploy tx | Block | Gas used |
| --- | --- | --- | ---: | ---: |
| `Wave26Token` | [`0x6e4f85cecfc47664aa945eee6f04a62d1f69b1a3`](https://scan.xone.sh/address/0x6e4f85cecfc47664aa945eee6f04a62d1f69b1a3) | [`0x1a7987aa…81aee9`](https://scan.xone.sh/tx/0x1a7987aa72d8cfdf776f5f649e5e7d9a73ff48fb52ce08aeaf9dbf419781aee9) | [11182](https://scan.xone.sh/block/11182) | 2,523,836 |
| `SSTORE2PQKeyRegistry` | [`0xa6b9860a23e19304575288daed83dd8295460188`](https://scan.xone.sh/address/0xa6b9860a23e19304575288daed83dd8295460188) | [`0xc015584d…6ac7b6`](https://scan.xone.sh/tx/0xc015584d5ccd9a13bbbb3b2ce7b86d61ccb94420763fec021bd15a7f5d6ac7b6) | [11278](https://scan.xone.sh/block/11278) | 1,754,225 |
| `PQSocialRecoveryInheritanceVault` | [`0xcfd27fd49955997a5f659cc922c66c59dcdc7ccf`](https://scan.xone.sh/address/0xcfd27fd49955997a5f659cc922c66c59dcdc7ccf) | [`0x5ed4f5a0…97d84a`](https://scan.xone.sh/tx/0x5ed4f5a02535d289e384d93c2a52d0a8339496f7a6b0dac07df4f425cb97d84a) | [11292](https://scan.xone.sh/block/11292) | 11,234,967 |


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

## Wave 28: post-quantum Merkle airdrop and cliff/linear token vesting with SSTORE2 ML-DSA-65 claims and SLH-DSA-128s clawback

Manifest: [`deployments/wave28.json`](deployments/wave28.json)

| Contract | Live address on 5051 | Deploy tx hash | Block | Track / standard | Source |
| --- | --- | --- | --- | --- | --- |
| `Wave28Token` | `0x7C57C994F0A20E46Ab7cf130474c3fC2C4B3f9ea` | `0x2d716b9a5566c3dfddcbb09d9315c278b7e28c10844bfe84bdb03a5d1c42b06f` | 11719 | ERC-20 governance/vesting token W28GOV (6 decimals) | [`contracts/wave28/Wave28.sol`](contracts/wave28/Wave28.sol) |
| `SSTORE2PQKeyRegistry` | `0x3CD2d0e93D321fBcA08f0F520aA4AaC5f46bC65A` | `0x6798d0639711c720451e62d594920c9a7984a815d5d938c73ad51e22d6c57049` | 11721 | SSTORE2 registry storing each 1,952 B ML-DSA-65 (`0x0113`) public key once as contract code | [`contracts/wave28/Wave28.sol`](contracts/wave28/Wave28.sol) |
| `PQMerkleAirdropAndVesting` | `0x361aF63965a07AD3E23Be954D1E9b8B6F71cABB8` | `0x8bcd303222a105be64481c69cf41864f6b0b1a6c5b15c90759234859a0fde717` | 11722 | 4-leaf Merkle airdrop (Classical, Raw ML-DSA-65, SSTORE2 ML-DSA-65) and cliff/linear vesting engine with `0x0115` SLH-DSA-SHA2-128s guardian clawback and emergency pause | [`contracts/wave28/Wave28.sol`](contracts/wave28/Wave28.sol) |
| SSTORE2 ML-DSA-65 pubkey data contract (claimant1) | `0xEA490aC4FDb8dcc902B45f64240654A5C5fAA999` | `0x830b2335039e995ed22e424470e956641c3b8cedab75208d661208b9affd20c5` | 11723 | Internal `CREATE` in `registerPubkey`; 1,953 B runtime (`0x00` prefix + 1,952 B public key) | [`contracts/wave28/Wave28.sol`](contracts/wave28/Wave28.sol) |
| SSTORE2 ML-DSA-65 pubkey data contract (claimant2) | `0x7c3c52C9d885f46E342Db9CF77b0Bc43C230d8d3` | `0x6d8239ae250770f0a786d9d98de288991e5bade6559791fd5fc5bada6411b4e3` | 11725 | Internal `CREATE` in `registerPubkey`; 1,953 B runtime (`0x00` prefix + 1,952 B public key) | [`contracts/wave28/Wave28.sol`](contracts/wave28/Wave28.sol) |
| SSTORE2 ML-DSA-65 pubkey data contract (claimant3) | `0xa46f26Ab59e34D711587eecC1aA4406647B8cabB` | `0x50a1dd4343853ccb4c596557b461d58da8899f0f1bf00ff18d8a4899245d4053` | 11727 | Internal `CREATE` in `registerPubkey`; 1,953 B runtime (`0x00` prefix + 1,952 B public key) | [`contracts/wave28/Wave28.sol`](contracts/wave28/Wave28.sol) |

**Total contract addresses documented: 233** (plus the accounts referenced by the Hegota probe).

## Wave 29: post-quantum regulated fiat-backed stablecoin with gasless ML-DSA-65 authorizations and SLH-DSA-128s master control

Manifest: [`deployments/wave29.json`](deployments/wave29.json)

| Contract | Live address on 5051 | Deploy tx hash | Block | Track / standard | Source |
| --- | --- | --- | --- | --- | --- |
| `SSTORE2PQKeyRegistry` | `0xAF57Ef351e8128823Da7Ffa5fc7f89E472C02c4c` | `0xd8878d115ac9acaeac5d323c13644ad7c80e494a4abf8707a6143c6cd43690e0` | 15328 | SSTORE2 registry storing each 1,952 B ML-DSA-65 (`0x0113`) public key once as contract code, with owner-controlled revocation | [`contracts/wave29/Wave29.sol`](contracts/wave29/Wave29.sol) |
| `PQFiatToken` (`W29USD`) | `0x6F37fDcba8e6b67da66F02d9fbBA2B8a78ac80fa` | `0xd77a9f9e3e1502a7d13e8b4868b2fa1b426acf4bcc75daf917f807dda3981b1d` | 15330 | 6-decimal ERC-20 regulated stablecoin with Raw and SSTORE2 ML-DSA-65 EIP-3009-style authorizations, role-scoped ML-DSA-65 minter quotas and `0x0115` SLH-DSA-SHA2-128s master compliance controls | [`contracts/wave29/Wave29.sol`](contracts/wave29/Wave29.sol) |
| SSTORE2 ML-DSA-65 pubkey data contract (issuerMinter) | `0xC101b7D85e543B98EB975383A4FDc969E7e25E68` | `0x6da779ccb0910bf05dd96529aebb5a1ffbc4fd1c44bbf63874a96160968c85c3` | 15332 | Internal `CREATE` in `registerPubkey`; 1,953 B runtime (`0x00` prefix + 1,952 B public key) | [`contracts/wave29/Wave29.sol`](contracts/wave29/Wave29.sol) |
| SSTORE2 ML-DSA-65 pubkey data contract (alice) | `0xD4338Dd403dCfe670c54feA57db063eC390b1b54` | `0x9939539496f012f94133527b223f21830c2828340bbc3e6fdd14b5eab04884b0` | 15334 | Internal `CREATE` in `registerPubkey`; 1,953 B runtime (`0x00` prefix + 1,952 B public key) | [`contracts/wave29/Wave29.sol`](contracts/wave29/Wave29.sol) |
| SSTORE2 ML-DSA-65 pubkey data contract (bob) | `0xBdEd2d99a6a46c9c9bCf07Da5dbD7ff39B13391d` | `0x0125702e9bf3aed38e13a68a1909f13f2bbee4eadf8dfb028ff9a79b0222650e` | 15336 | Internal `CREATE` in `registerPubkey`; 1,953 B runtime (`0x00` prefix + 1,952 B public key) | [`contracts/wave29/Wave29.sol`](contracts/wave29/Wave29.sol) |

**Total contract addresses documented: 238** (plus the accounts referenced by the Hegota probe).

## Wave 30: post-quantum stealth addresses with ERC-5564 announcer, ERC-6538 registry and counterfactual CREATE2 vaults

Manifest: [`deployments/wave30.json`](deployments/wave30.json)

| Contract | Live address on 5051 | Deploy tx hash | Block | Track / standard | Source |
| --- | --- | --- | --- | --- | --- |
| `W30USD` | `0x2fe6aF5c672376C3569fC1ad2d00c42E21A7Ed30` | `0x3ffe02e38975b66c39463256285542bedad13bc154b03c4fa3a7b4e4e720cb6c` | 19045 | 6-decimal ERC-20 test token used for stealth ERC-20 payments and sweeps | [`contracts/wave30/Wave30.sol`](contracts/wave30/Wave30.sol) |
| `PQStealthMetaRegistry` | `0x153C61640d5a8Ef7e7525Fd10d1409864543485d` | `0xc5bb089ce89aade6c1cd3021fc9ad117a149de37ae37d833244aae36cbae7ded` | 19046 | ERC-6538-style registry storing only `keccak256` hashes of ML-DSA-65 and SLH-DSA-128s meta-addresses, with `0x0115` SLH-DSA-128s break-glass revocation | [`contracts/wave30/Wave30.sol`](contracts/wave30/Wave30.sol) |
| `PQStealthAnnouncer` | `0x878eFc98447d16F687c81E424E43E3C5AB2517f7` | `0x5e85609572662f77f4c74bf16d68a908550ca245592698504f3552d64a8f6581` | 19047 | ERC-5564-style announcer emitting stealth payment announcements (33 B classical or 1,088 B ML-KEM-768 payload plus 1 B view tag) and funding counterfactual vaults | [`contracts/wave30/Wave30.sol`](contracts/wave30/Wave30.sol) |
| `PQStealthVaultFactory` | `0x7949C0867B13F287B1ceb4e7f96cC31C7D98D1fA` | `0xfd09ee9d89e6735b51ca55e6969c63a48ea9732087bc1dcdf3ef04903c0f3025` | 19049 | CREATE2 factory for gasless relayer deploy-and-sweep of counterfactual `PQStealthVault` instances | [`contracts/wave30/Wave30.sol`](contracts/wave30/Wave30.sol) |
| `PQStealthVault` (vault1_MLDSA_ERC20) | `0xCeE321d7F94Fd1F17412AE313dce6371b4Dd2Cbd` | `0xe9502d23d19d76f5f1276c252158556232c93ce558eb7d974c9df50828d70d29` | 19074 | Counterfactual CREATE2 `PQStealthVault` for ML-DSA-65 (`0x0113`) ERC-20 sweep, created internally by `deployAndSweepERC20` | [`contracts/wave30/Wave30.sol`](contracts/wave30/Wave30.sol) |
| `PQStealthVault` (vault2_MLDSA_Native) | `0x3D2096351A9d054F931f14467c2D0d721c440591` | `0xb77949df4b1897235702a462d4835da644e7943807905c1b95d0bf8af2fa35f5` | 19086 | Counterfactual CREATE2 `PQStealthVault` for ML-DSA-65 (`0x0113`) native XDC sweep, created internally by `deployAndSweepNative` | [`contracts/wave30/Wave30.sol`](contracts/wave30/Wave30.sol) |
| `PQStealthVault` (vault3_SLH_ERC20) | `0x5779A39AeB8744FA6551A049448CD35ad3B84D12` | `0x20f2e9dd3dedf899af27c5b734789111149cecf5e312bdc769e9da656be5b519` | 19090 | Counterfactual CREATE2 `PQStealthVault` for cold SLH-DSA-128s (`0x0115`) ERC-20 sweep, created internally by `deployAndSweepERC20` | [`contracts/wave30/Wave30.sol`](contracts/wave30/Wave30.sol) |

## Wave 31: post-quantum shared keystore and atomic 1-tx fleet key rotation

Manifest: [`deployments/wave31.json`](deployments/wave31.json)

| Contract | Live address on 5051 | Deploy tx hash | Block | Track / standard | Source |
| --- | --- | --- | --- | --- | --- |
| `W31USD` | `0x57a242D0e46f5430EC2183D716565f593F6a35FF` | `0xc4fe02b00e1b39c19bf9c265007187a22092728aef98c6794b0bb478eaa44b22` | 6692 | 6-decimal ERC-20 test token for fleet transfers and gasless relayer fee settlement | [`contracts/wave31/Wave31.sol`](contracts/wave31/Wave31.sol) |
| `PQSharedKeystore` | `0x790A16dcc1D9B4356a879276FfDdBbc657Cd29fb` | `0xdfe5a8b142a32fb81aae2462c59fc11b455600e66fd4635b8f1dd9752b8852d7` | 6694 | Shared keystore mapping `keySlot` to `keccak256(mlDsaPubkey)`, SSTORE2 ML-DSA-65 (`0x0113`) pointer and `0x0115` SLH-DSA-128s break-glass guardian | [`contracts/wave31/Wave31.sol`](contracts/wave31/Wave31.sol) |
| `PQKeystoreAccountFactory` | `0x249cb844C254a580158b5c62e65aF8341d5D6494` | `0x00499ddade3a7cf0895a3ec9bdbe8c16a9ee686c6f4abc3a42f47f1de8d4ae2d` | 6696 | Deterministic CREATE2 factory for `PQKeystoreAccount` fleet instances | [`contracts/wave31/Wave31.sol`](contracts/wave31/Wave31.sol) |
| `PQKeystoreAccount` (Trading) | `0x372471fA2485f3699225344A3321CFc39D130692` | `0x4a6a6ad7631c1351aabed60e06a8b738e9de183a62b84e150fadf9b5ad07b9e2` | 6700 | CREATE2 smart account reading active PQ key and `keyEpoch` from `PQSharedKeystore` | [`contracts/wave31/Wave31.sol`](contracts/wave31/Wave31.sol) |
| `PQKeystoreAccount` (Treasury) | `0xE7C4Bea6D1d35a0742506EA8055CF806d03Ed346` | `0xd73b3f891a0f8ddb3b67a31025228005a7e82364b472e1182142eea2eb2f5213` | 6702 | CREATE2 smart account reading active PQ key and `keyEpoch` from `PQSharedKeystore` | [`contracts/wave31/Wave31.sol`](contracts/wave31/Wave31.sol) |
| `PQKeystoreAccount` (Vault) | `0xf60c9fC78A452c3c69dd93FdEaF599e3FBB8CfF9` | `0xc8a7c832876a2549af567ba1505f1e662c621aeed66f6b7292ef459995205b91` | 6704 | CREATE2 smart account reading active PQ key and `keyEpoch` from `PQSharedKeystore` | [`contracts/wave31/Wave31.sol`](contracts/wave31/Wave31.sol) |
| SSTORE2 ML-DSA-65 pubkey pointer (Epoch 1) | `0x6D73fcAE09724dA2d1b81C714BfcD9b88f406AC4` | Internal CREATE in `registerKeySlot` | 6698 | 1,953 B runtime (`0x00` STOP prefix + 1,952 B ML-DSA-65 pubkey) | [`contracts/wave31/Wave31.sol`](contracts/wave31/Wave31.sol) |
| SSTORE2 ML-DSA-65 pubkey pointer (Epoch 2) | `0x981f8756D251dCF866bdfA83799BeFC342E8a624` | Internal CREATE in `rotateKeyMLDSA` | 6726 | 1,953 B runtime (`0x00` STOP prefix + 1,952 B ML-DSA-65 pubkey) | [`contracts/wave31/Wave31.sol`](contracts/wave31/Wave31.sol) |
| SSTORE2 ML-DSA-65 pubkey pointer (Epoch 3) | `0x4a2d95E9BC0Fa6C2370cb2E7a430205a3E53d7d8` | Internal CREATE in `emergencyRotateKeySLHDSA` | 6746 | 1,953 B runtime (`0x00` STOP prefix + 1,952 B ML-DSA-65 pubkey) | [`contracts/wave31/Wave31.sol`](contracts/wave31/Wave31.sol) |

## Waves 32–49: live 5051 PQ precompile probes & local Anvil dry-runs (staged pending GAP-13)

After `5051` crossed into `stage4PurePq` (block `8,100`), RPC admission began rejecting classical ECDSA transaction types (`0x00`, `0x01`, `0x02`, `0x04`) without a pre-provisioned genesis EIP-8141 Type `0x06` frame factory (`GAP-13`). Waves 32–49 include full Solidity sources (`contracts/wave32/` .. `contracts/wave49/`), live `5051` PQ precompile `eth_call` / `eth_estimateGas` / calldata-floor manifests (`deployments/wave32.json` .. `deployments/wave49.json`), and standalone verifiers (`verifiers/verify_5051_wave32.py` .. `verifiers/verify_5051_wave49.py`) verified against live `5051` precompiles and local Anvil dry-runs.

**Total contract addresses documented: 254** (plus the accounts referenced by the Hegota probe).
