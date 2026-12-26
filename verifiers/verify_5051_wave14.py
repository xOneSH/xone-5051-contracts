#!/usr/bin/env python3
"""Zero-dependency Python 3 standalone verifier for Wave 14 on https://rpc.xone.sh/5051."""
import json
import sys
import urllib.request

RPC = sys.argv[1] if len(sys.argv) > 1 else "https://rpc.xone.sh/5051"
UA = "xone-5051-wave14-verifier/1.0"
E = 10**18

CONTRACTS = {
    'SelfDelegateHelper': ('0x58491e9A51ae2B50e3D284dA480510E412017F67', 4, '0x8e222b216f54167bf01aae0ec619b84c3211ce471832505c763dc45ae2081c2b', 26998),
    'PQ7851Account': ('0x19605f60fDD0da80485e89226d4bD949d5cC0163', 1428, '0x445534c20537d751159c49d160f6890e94b2ef5e3b0b7d37fd143713fefc6e01', 26999),
    'Wave14GaslessToken': ('0xdD503fd22Dd147e52555Ce8789e7668A7514efCF', 1849, '0xa974a07d684ba18095d44f8a3e90d57da5641b9d26af2fc38cef2cf48b8fa5be', 27001),
    'UnupgradeableMultisig': ('0xD6283B6903914518404284022B8dF9cfb1E0fDA8', 823, '0x32d7c349382233fb45133b983f1d10295b07fe90641f383a7892498437eb6c91', 27003),
    'VulnerableOriginVault': ('0x5C6835c7f2EFC0DD125b4663AF2B0215e17cf5C5', 498, '0x8fd5f4eeee77bc57053a3ff9a0422a56b2b2e2ac12ed824c6250092b34ac4dcc', 27176),
    'SafeReentrancyVault': ('0xDa20509322932D34E8E4ECF8f306df3A345F9DBc', 433, '0x46d5408bdd13e56aaca27e7d6e64b3643d2d345ecc103607da3d977bc08a1a8c', 27177),
    'Reentering7702Attacker': ('0x59571947eB83987cA25Fe728E00dA4F606A655e4', 613, '0xfa0ce705eea51bf568387f4cd212f4298ac58f3c3cbf275445d96f9eb98d4436', 27178),
    'ERC8801And8547Account': ('0xF4b0ceD4C62215B54c73e3180AEe3861089C1726', 713, '0xc6b39872bc1b46c3df0aa1d55c7ba820141288d228f687cad85bd71aef9bd591', 27568),
}

EOA7851 = '0x9b0967Db02F33060506C231d997c9305a9Ae0BD1'
EOA7702 = '0x30FAc7553f6446F75ac08410f4178B1eA8F81aCE'
RECIPIENT = '0x93364D720116B3bb9528276143C9858E5590fede'
DEPLOYER = '0xCa69057aB974c775899F52D66682b386F2bBA7A3'
DEAD_ECDSA_TX = '0x50bfd38b44bc48c0541febfba83779ba907926e3a9be08423ee5a17f02300663'

TXS = [
    ('T1:fund_eoa7851', '0x3aa05d44cbdc946a5ef18e410528d151d5fb4637a90fb41e4dcf440afe518a30', 1, 27004),
    ('T1:step1a_7702_delegate_and_init', '0x8d6522ec8a32c066547034f62fc042d9de8a17232c8ac47f718e36b4968729c2', 1, 27005),
    ('T1:step1b_upgrade_to_7851_0xA7', '0xe4e5cd2ef29589a9cbd6fa06965867663a32aabfe3c9ed5a641f8680b6de0cb6', 1, 27006),
    ('T1:step1c_erc2612_permit_revert', '0x101ad1b1776d8b06687a3e2239637b96917287dc111f9f54f7b3ec1778144c25', 0, 27117),
    ('T1:step1c_erc3009_auth_revert', '0xdde6b3555239dd8652896e4d71a91c9ada5f42cb678feeda82ffd66a2b256663', 0, 27118),
    ('T1:step1c_permit2_revert', '0x56e48edc79c31a0bf1f6a8423db134ebff1411a46b91322105d422dbcfb3acee', 0, 27119),
    ('T1:step1d_erc1271_mldsa65_succeeds', '0xebbf14572aae513807a07c15d238718e0c9b17342b3ca1d766e95fcd58f8b7fe', 1, 27120),
    ('T1:step1d_multisig_unvouched_revert', '0x0f319b5b7f19334abb12dc32215bb00ddee995f1b38ecaacc01a66328b96aaaa', 0, 27121),
    ('T1:step1d_multisig_bogota_vouch_succeeds', '0x94615a757e5e219f723ae6a1ad04a59f9325b798ccbb38c1a19b99112e4ef1ac', 1, 27174),
    ('T2:fund_eoa7702', '0xbd3cc24a65a455009d9777ee0b5c626c607a4aa06fe0329cca0e0f93101e0e87', 1, 27179),
    ('T2:delegate_eoa7702', '0xcea5900b027ee3e72c5e8fa06f0647a43cf929cfe9c65a1d2bc4d3ee6683692d', 1, 27180),
    ('T2:vuln_deposit_victim', '0xe94f1e6dab95977d2ec96efd7481fae9bca8d96574b96ce2cb85076122b53ac0', 1, 27181),
    ('T2:vuln_deposit_attacker', '0xc84aaf18135fb2a67b142f8128ebb0e50d2ec49145a1ee5e0d062927938ded47', 1, 27182),
    ('T2:safe_deposit_victim', '0x592164b02002b5bef4ed7357c9ce1a38416c2ce2eb2acceeeea6e15d0c9b40f8', 1, 27183),
    ('T2:attack_vulnerable_vault', '0x87b9d81b92435521e2fc4ebcabe124163925f49c1601d77d9b0c2d03551e701b', 1, 27376),
    ('T2:safe_deposit_attacker', '0x0e961d5597171dc8dee8234fda4d42d1b5e1cd1154e927c00b46b1b1ab856994', 1, 27378),
    ('T2:attack_safe_vault', '0xf7b643dc1a920fde6dd4465e49aadde89fed319315457c0d1c51f1aa1816115e', 1, 27429),
    ('T3:scheme1_mldsa65_exec', '0x973195228b3c94c635c7497451ea42943a4535c1dc342488c0dbc7c8782921bd', 1, 27570),
    ('T3:scheme2_slhdsa128s_exec', '0xfc257c1f6aa2e3a7fcc398350bac0ede96cee6abfe66d8e6b81c3e8f3dd8952b', 1, 27571),
    ('T3:register_scheme3', '0xb78e952e1ed4fdc3f166d6f4baf1f658cff6ae3835f129fac9ae694feaace5e9', 1, 27622),
    ('T3:unknown_scheme99_revert', '0x86f7ddf0d4b010e8be5930b979a8ee2a3d256e4b35f1bafdd5139b86913b3bba', 0, 27623),
]

T4_ANCHOR_TX = '0x54d088a816a4ce307b46958fd75e7761e6fb11a40b000e8322f8d984698e1ecf'
T4_DUP_TX = '0x7d35cf8d2826803516999d01a906fe12ee38efb9b4522e3a138e81bf9f2bc5d5'
T4_DAY_EPOCH = 20261219
T4_MERKLE_ROOT = '0x1a1eff449d21283dc5446040c9f1f2a6d007a774f46737d26a7034863f7b7fec'
T4_SLOT = '0x794719be69e2d0c69e37401d21ce486fd90446a9f4b451482f77db46a4b138da'
T4_LEAF0 = '0x13b5a5cad32eb0e9a169aa1bcdf240f06e60b84846e92ba15f99425b8b5fd652'
T4_PROOF0 = ['0xddec422a5ec0e1159e654a0ceeada8555d7533764e7664d203e0ea68d4bb5055', '0x9fd3fcd3fdc636a3161747f4928076d561d0e815d658a2ff29a7add04878bab6']
T4_FORGED_LEAF = '0x37162b3ba001bd03da46e3c47dc21c8449062535ac788c7a53e21b567f779500'
T4_ANCHOR_CALLDATA = '0x6fa542f200000000000000000000000000000000000000000000000000000000013529631a1eff449d21283dc5446040c9f1f2a6d007a774f46737d26a7034863f7b7fec00000000000000000000000000000000000000000000000000000000000000040000000000000000000000000000000000000000000000000000000000000080000000000000000000000000000000000000000000000000000000000000148df6c052f0cd69d1489f8988368266d1cd39642aa9e2304e70068876918a25d4a2c070aa8ca478a758190ab410808f073c0806b3a16b3c926a7955caf97a69c1871f63bc26f0997610dd3e1e3fd2109cfd923b00cd2aeace72a49bf54d8980e274355ba70c93a00f1f339313eb6b5592d773b16716c04d65ed03c10edbc50908e8f27ef1e0971631a1136294bcd2e94ab265715aeffb0313b9ef28e8c5df32575ef54d090e88707a9e54b7597db3c450a3f7c87b70ba3e9c3fbd751d3942805a05d0bf90e51e86283864bd917c202c988f7387051dcd31eb9a293ff7c5a3643e4609ef15c2f70ca5d2fc821e7b10b760754d228d20a4b907f2b795adf590ee8e2ee511cb6e1572cf68704893095610b6189d3a8b323a2128a708d29ab76642789ff4c4fbe6ca862cd9f595d71a5bb52c93de5c6cb3b3de5e9f69f92345606abe59b05c92311c263872cb8b71481c0f9550de2b6925d4bf6115ac191e04420105c699c9a62a5df142cf906da2342df174f3a53c2ea42ea8db165a39e9c01118c2911f6c3f085226b806514554531a85adb2588051bc3cc85d4d2f21e812582ff1e071909ae8f5ba0a0eadbe383837ffda2348f6397536e6aba646b41a424ed79fdfa7a6f26529d735494d2d623560144aa0b465ccd9ba5cc6789e65f3b08759539904bd438d98f0b7c67eee3ec92b75b1b2821e6cf796228f22302dd1dfea6c3e20c5108eb84a3b79cc6568e6317d6c1a3b5587c662d31b5842d9cd12f7542d8fd2a3b9c5834c577f5b01c6975eeb6bafbf82e24059ac76c7f0def40fdbecd1ed99c7f049c05879132f0882a47017a04f09f6658a893e85bb93fe4cfdaeb98006ea2c25c558031a3167e70e4a429fd6e5611f6400fe3133fb6d8bd512fa1cb6c4cf5aaf54dc4f02b6fc731ea52348e89032d65e58e431ada5a0dd549ad134528f9ebac8a611667f639bd8fc1830fdd44faea7257b5d1bc320572bb6441977c4a8f8999168aeda36faaf730b5bfe7aa416c517ed06cc3330c1807ad2235da7296d251c833053f6de78c380064f868684ccd9645c1ee3bcb797c5a9b42f2a1b855bdf617a5ca4547d2997a591718c25f9a9e87aa2ada3bdc9e14a6be83ddea25dbd8b80794df3f5062e4014a993f7a38b5c771e3b50d6baceceb239c1a3b05e6d78124d4f19f3e699e32876271e9b86b9639ef61ca92f561fdc94f14b505849d83157cdf35cb424b8bcc7bbdcc5cc60c2f36a00b5b6bfe055c2bb15d4bc06a4dc7dc7f8e2d8a86a3560838d5b909a80b90460887a59b710ad9d034c86c27daefba7c257e846a25c7106a058b4a85a1b5da322b7dd2c2c72767f2701a8d00e015322708280f4ac1752bcac5a57df9f7838c7b2750ce5553c7cc07807aa337e1f6d254b104e46f889edb0c85f2fdb60358c2c98c5e3e1269265c1ae5ad0f78ee5f2aeb1d7c1c6773692439260f56383b3de57502ad53ae5a182af391b3447bb211dec1c73a8a7fd743036bd210348ca09633edca775fd2eca172aefe95dd28dfe2b7981a7fd956252646285884e3cc267575b3387d355113160b388a9de4fe511c71a9b585d1087ef09b6db6f133a3f811eb387acbe8b622b1be7dcb12ae8a6a7b18790c5b948ca56ec1681b69d151ba17f896cdc79b9e1476e688e7ae8783b157a74005a6895e5888b401e25ff942a111f7da20787134c8080f9080faf0c9ec5a63f339477e7594694a13279d6e57875950cdf4fe7897ea67fffa19378fdbe63480362790bdb78fa4f5bb711a775c534e9e8d77ee5f7c231ebd1ab32b4a7a0fd27e706ec8abe2fa8c30f7d66f7cdc744f08b1235649c7a0c70f68109dcf84478c60591ff83de1382320a4261c36184e58df00d796748f1310dc4ebf268c600dcd9ae4b31d0823c567dac332434679e3d1d10a955a3a4a9fd89aae7d0d878a254eb9d927230b1e39119564076c1771f7e74404eb042ce68e7cffe7b31a7cf97b8cef08cb2d3716f5fe457dce2bba3f2d4dafc46fbdef423a40c2bbc801dce0b7f7d8993b691fec937808a95465109ee1b91903dbe6c17a41a2aec5539f344e369a918a1d202e81496041eb7e20217f7cc6cc89e891e9a04825b1de552c436001f120d0e7bf50fd9c1ee598824fe6952c009078e44cffc31c568c563f5c469d5da27eb49243d9cb92729b64bc6a00ad3121c80feb608c430c4e943710940061ad3fb4bc3f921aacfbf1b01af1133adda962d23c6e4f760ddadc149cf75b3a83438fba9374d31a8d58c7e5e0903b4532e711a1316a70a998eee1c4796a4e34200be0a3dac86b017289f49a23a658bded9f9078b20675f65998b53dc0d7a0bb23f7aaa9ff957ba002840e65010dbf1ec1dc9b1f76a9bfd6097d853c014d965f78e569219ad5741aec75018c6e19b9b2220c8520fb6e5ece0b4e7ff3781c0482e0e35982683ca4e02cb6c20dd09d5e3d7997499d848edc786b477e33ff14b28671d02c312b6cc4e92ad3615aced4300a515dea2eb5bc364361fc6eac29c84fae13fda5fad4e7a90387b6dcd0097ab5145373f2b22925f743d2c628eee963a67173707f9d16eb33ea9dfe543e1eef2ca05a97960c4182e83afc48e9c3fe9db5f1e4b444cb1022f6c8fafb798f4c3df54a816785c34da22169fdc82107079002b129ad7ab13320284fdd1a83af3db0274bf773da93a2a109ebfb48c7a1906045a327d60e5c1e6ed1ef33bf9568b8143bf16c6c40028fd8a56c82099a3fee78dd3550b27d573f7a547b08d828041649085cea50ece01b2ecfca08632893b6e28a3e5760472af66ebfd9d70497173f59cf5766a6a1d732000910e4c018ab3c0eb4d0b67ad85e4d0b1bf31f987621971003e76936b55c6ceaeee0d1b32f3309e0fcac1fff8311332c1b184e22288d8fa4579ccd4049b198625666e1ae20cc8bf7a9453b2e547db2b13ba09f7284ba443b8f04d0d75ead4269f9083486edc3090313f59f76f5c331abc037f10ab07e6acfd69c33750b6a6679433ab224e1a2a333701ab631ddf86c76fa6394027ded60dc7b76cfa621f79652594c717ed91a01d2a905dc54baab25edca51a191ce40ea7b272f617f8a46bf7ce046d60bf326ae3f79081788d99bd3ef45fbb87f5dda491a65e4cb594f0e1f8c998f97d96c3138d2e1452edf307bfa40b2a4ff58004e2a39740b0224ef32bd1da3a1b09cc336fadd0e8f05be99bfad75ebddf4a3d9edf4098aaff054d5c8f5c3daf50cc0342a2a07f4b9711ffd360416d54f5c71441e601403c9a5f80536cfd71b2fff2c427b32e6ca401fdb75ef8d78f9ed4273eef4f759167ca21d42536aa5e026fd1ebba4161d8b2ae950ffe5e98f1d6e9893370ebc3210f6aaaa03966e4685c9783b48aedf45d4ed7122b461242196a9df14acec81a825b911f321f11f6fc0dcee6b3c0a3ad9975b7bd4cf2f821f9283c1941374c5716dc54576e2ba3e1ec680f689ceb42c3bd292c5e26349ad5afe85a48ea906019badea973b629c2600500a283e18bbb51153cd65692b5ffc60ca20f2622a485cdb3250fa70c345017d94c07c1cbf1f9c8b44ae0818500e8be1a10a8c7787e1025999fffeaaa617a278cbecd1f2959bb3ff1eb5cb6b179810b47e85bccade8b2511d1f53b5df1a3eaf86c812d302f6720587b0972e6bac317bf18c3ca768a1f611a535991f90ea22b34962ba1d8a247169bbeebca1306354d22bf9d3ba8a8885604cb86141674c5493fb4189c36a8a5740bdc1dc4b860446854cf4e2e8592a646313e1fd2e4c8341e7872f13fc5c2e23a7af2ed2e674a60125d6198372802f98972bb3db28195f054c4344e78e1596264d69a72c402c6ab8306e5a595fc8eadc83386f1e5475c59cc6b18fc3779a2e99c5cafea5adaef6b00882bd2ae2e257e629da34a577dffcf5657c0a2d50df83fddee0fc84ca26cc664175283c9c6a91a57952ee9eaa0b7862fb7bb154ee9a18979ab34ba974dd17a1d8ab2b5aae5f10a6c67ce9d43379a5ff8f7ee934fcf81ca1fc8557529f984252253905280fa7efc381ee59b547be39e5fca68998fac68375278bf730ad180e293988160fbdbf2dee991cdc6a33f4a0c02464f624ac2395a3f27ac55848b544a7cb7e8ea5819ee609f24331489316259271af010092dc1e81330c70735f6ebfb3cb15dc7d699cea997a94fe73766fd07f0a81b45845f0fa9e1a7a4e108a95343bc94687b65314630cda2924cfb29ac17abd97b6848a4be15aa09e95ea51137276b0672cf17f55d3c9f8cfc6b77d7f4a44556a170d56eb62844f9882a889fe098b2a10038a4fd389b00adfd01087a47f4d4475a2b8a374ccc50f47922c7c13bf6952a4ae1abc3b8e2abe34e719f8eb47eb2d78fbe9fac326211d14580772901a5f8a361cda85a296505cb8e33c0860120652f03066788fd4776572c4a437f5f77f6e7645bc4c5c15fa44707f325089c5df02fa661384562bcb3251c1e7de3ae8762091277d5e6db2d6348ef53ef703763e9c201d907b6961da35560e7ab021a2cddaab544066de7c71c69bba040c9032d4f5380aaa179d59571710e6da3e1c78a350054f0d6572084e8e9310ae02d643bfc54753194db66deef4af0b9b247e3aa951c349aaecb305d4d68f4ec6c9cbbce8b7099c7091f7a33ec164d671fee204557d8357b75d638e5a6dfc218ec6af64024e3b111fbc3a7009ca6f24f22e70bca8daeaa13e0ae018b5e0a15d9555fca722f76f7158c736ca3b7892bf1b3fe652d0bcb1b084c8ebc7e2c54594b8e0b7aa5c512d67177ab51cbb43d34e0f2a93ee931a30c50ec8497a59c7a08d3de2dfd0a241b3bf44cfb5ed4dfa88166d521a87bab09d643b941117cd3c7868b0f775db7fae5269430bd79f493ed5f6e3dbe171b850a0a6bd087d24b2ffe64996ed77e1468220227bd485840c88ad1390fb6ad52932e87144d41bf8189ea754cb978c84693a338685ba4b8f9a319fc2e491906a302e1cf5205496468aa3239dcc29b94f255aedc71c6599a51b94cc01ff1584095b1ad589f5ead8dbcc78a13909219ecb44c8f20c3487430202467629f5ef72b74a280c7fc1d731212815bb90dfba51036aab82ac3d6cbace15570e1dbc4e7ac53f3b7887822604f55d39ececdfa9d0561f8591eb6fcb1a7447147d8dc9c428c3a8d86d6806d9c8030ef132c78b45a498277792f5273584bbad1bba7a48a4181f30121ebf3c7596f12ebc811c196c70ee4c20e4cfec3f76d79de3d9c3c2a27ab0fc448337217d5ca663ece3c8800b133058c7ac2175aedd582b81325b88f92c22dc02627271806d213e83278e34b72fbe89ddf98729681b9a4feb4d692080aae8f2b5f5db8e6272a04147d8a7da5ef7a410826780778d5166138d333036ba7b891749db8805b93888f40736a62470f910e2490e3a3a760f2f673406f634ba71f19b08f2c83bfdd0d22f304c0d9bfb92cf4ab67ed4f0fbcfe486d3bc8fbc645eadd715aeddcb724e611209a264bbbdb3a9293d19ab8f44f7889286b38d46c53ca1c20d526bd73cf3b649d2be13508676c4a7213a17574d2ef049644776598a3f7890c8c661a67d6014997ab98ed8ec2f376181942124f2966e49a4bd574f764523449df3e9d7936c97b016e7db12ec1f761343752d05c1709971062dd367654cda5304a5013ba670831ecc98c94f20b835a6e5b11e76e11fc58938e568dbb9b6ce3104a31e9d8accd5bcffd8a8c006ed60a192ca543fc2d43659a41d68d126d3ee6ba0307b92f30b168645becbdaaf4348a618e8c7d39fe8b26296d96e3c23dd10d9046c13fe22a1e148fa46881508c89505f5f54fd9162b461ab3bbe68426f2070fa5499b5300742b87a235a6f685b353ad3e3a6f54f3ab1cc61676b5bde54fba2f91204c6897cb7d1bd1cbd165756a99c2d0e49d7e89f32007ad822d28d777ec61ea48a34aa61c2aea9c2432c6e7092d82897c0fd3be68839bd8ddd001a0cbeaba71ced03188df8051e08af1aeccbbd91bcb42e3fefb0d62974427be7d9b13d27008e17caaa5537ede44e580e2e9ca2cf08ee8d804feead2e459e2f55d1636ec2ff577e6c06d0a4e2985a1120d27ea90583d5886b8e50ad388304b4df75f1e5825f9b62b4b89b8c90bc16011c653f16c71b940228e89d0824a406fbdc7e23d8caf7fd362f9f4fe5152c1f6fa355ccc1531b770c6d3da60e89f694f73d3d1f874b07f0da348aa4e8de7f37f0c0dccc18581a3dcc488022ee4551203ff2d6fba4ff937b202b0f05c44b0425249fa217a52fe54db5c768178de4fcbc1296e0b799ff20aaf245d3b51c6986930c3858053e393c5f70439cb493a235f90865a51348f91ca9cd50a7dc27e1596cd8369b769037ff038b07a199c3a4a5e324ad66ad970662e69769f858f921c7a3de57446a1ac382cca2790f288f8d22939d447f7834bdfcedf220152282bb7ce58755a234586a21154ae41476c3b08aa328f9660f765b79f60e0d9ff18deababa8f92dff99032bfce808080f114bbc035860bd55fe844b28f32f714c1de205657f1ac489ca467c47ea76a63b29749dc4d880d31325004b3b55a093d4c927081126aba5917df214212be5bce492ee4eeaa0c138fccfedfbff3097eb6265324886be95135de25339998acdb425b93722ad9ac79fc2574f28b8ae71354196204c0477b93237fc1845f41441bc9296cdf04ec5bcd0058324b3c56b1454be4e7acc6490a77eb37ce5d6a3d37dc180ad28ee9c5f0d870aa86b983850ad6d5b2ccbb15590f79ad60b1a6206cad124f8292939221f4486aaf7f7a16c76c82a31821339203b0603abe06e5c8780c7740aa6aef698fab2029252b51dc5cd5a8842c62067b198b503b52f9d8458c286ade2ad6128079c76e1f0c6645c5960124dbe2b2a214741c9e88182b7c9d0349d673ffbbcec1e3019bc8d3d8d2809d63d60a33d6982acab1d3ef06b55e63ff65b2f5c1b3d55f1f2bf33b06531fb7c504d349260f7e1d087a33799cd71183ee35a377c9b32976446b3ea7548909df09ab4d86171b2e5f2b9308d909f229793125983568ded059ec5f065e91ce50e36375d3b6539ad9792cf8e0addac5425c96c5c3614717bc6f2fb2148018c793f2f3797fbb0a5186a6b1ff0617665f7d70fbacbfe24ac4c9b16e0a24f765cefde9aecf3e7f4b6be14767feb3f9b1aa1d28497347f5098f1ad05dd7cd8ec3551b5f6f518ca23bc8526978186a63b33419100035851c388cf63384afbb41a4a1383681a25caf0a8d8717fe8691c1f6652cba3ced15e5906d280d0a365f3d40cbfa46458bbfc3a8c1509d2a9c354738f12d38c721900361195c199d655aedbf9920dfcbe0c486a2c187c455088afafe24d735d2b32516fd72639e8555c80b7d221616971aaf00005061621293d424c83939ca5093638579dc4f30000000000000000000000000000000005080d13202700000000000000000000000000000000000000'
SEL_HITS = '0x85e97f9e'
SEL_ORIG = '0xcbadc0b2'
SEL_BLK = '0x32db89f2'
SEL_SAW = '0xb989ab6f'

passed = 0
failed = 0


def rpc_raw(method, params=None):
    data = json.dumps({"jsonrpc": "2.0", "id": 1, "method": method, "params": params or []}).encode()
    req = urllib.request.Request(RPC, data=data, headers={"Content-Type": "application/json", "User-Agent": UA})
    with urllib.request.urlopen(req, timeout=30) as r:
        return json.loads(r.read().decode())


def rpc(method, params=None):
    j = rpc_raw(method, params)
    if "error" in j:
        raise RuntimeError(f"{method} error: {j['error']}")
    return j["result"]


def check(name, cond, detail=""):
    global passed, failed
    if cond:
        passed += 1
        print(f"[PASS] {name}" + (f" -- {detail}" if detail else ""))
    else:
        failed += 1
        print(f"[FAIL] {name}" + (f" -- {detail}" if detail else ""))


def pad_addr(a):
    return "00" * 12 + a[2:].lower()


def pad_u256(n):
    return f"{n:064x}"


def call_hex(to, data_hex, override=None):
    params = [{"to": to, "data": data_hex}, "latest"]
    if override:
        params.append(override)
    return rpc("eth_call", params)


def call_u256(to, data_hex, override=None):
    return int(call_hex(to, data_hex, override), 16)


def main():
    # 1. Baseline RPC & PQ Precompiles
    cid = rpc("eth_chainId")
    check("Chain ID == 0x13bb (5051)", cid == "0x13bb", cid)
    cv = rpc("web3_clientVersion")
    check("web3_clientVersion includes v0.2.21-b094d581 or v0.2.21-006270e6", any(v in cv for v in ("v0.2.21-b094d581", "v0.2.21-006270e6")), cv)
    stage = rpc("eth_getPqMigrationStage", ["latest"])
    check("PQ stage == stage4PurePq", stage.get("stage") == "stage4PurePq", str(stage.get("stage")))
    pre = {p["address"].lower(): p for p in rpc("eth_getPqPrecompiles")}
    check("Precompile 0x0113 ML-DSA-65 active", pre.get("0x0000000000000000000000000000000000000113", {}).get("name") == "VERIFY_MLDSA65")
    check("Precompile 0x0115 SLH-DSA-128s active", pre.get("0x0000000000000000000000000000000000000115", {}).get("name") == "VERIFY_SLHDSA_SHA2_128S")

    # 2. All 8 deployed contracts: bytecode size + deploy receipts
    for name, (addr, exp_len, dtx, dblk) in CONTRACTS.items():
        code = rpc("eth_getCode", [addr, "latest"])
        rt_len = (len(code) - 2) // 2
        check(f"Deploy bytecode {name} ({exp_len} B)", rt_len == exp_len, f"got={rt_len} B at {addr}")
        rc = rpc("eth_getTransactionReceipt", [dtx])
        ok = rc is not None and int(rc["status"], 16) == 1 and int(rc["blockNumber"], 16) == dblk and (rc.get("contractAddress") or "").lower() == addr.lower()
        check(f"Deploy receipt {name}", ok, f"blk={dblk} tx={dtx[:14]}...")

    # 3. All 21 live interaction receipts
    for lbl, txh, exp_st, exp_blk in TXS:
        rc = rpc("eth_getTransactionReceipt", [txh])
        ok = rc is not None and int(rc["status"], 16) == exp_st and int(rc["blockNumber"], 16) == exp_blk
        check(f"Receipt {lbl}", ok, f"blk={exp_blk} st={exp_st}")

    # 4. Track 1 state: EIP-7851 0xef0101 + deactivated ECDSA unmined + ERC-1271 + Bogota vouch
    pq7851_impl = CONTRACTS["PQ7851Account"][0]
    code_7851 = rpc("eth_getCode", [EOA7851, "latest"]).lower()
    check("T1 eoa7851 code == 0xef0101 || PQ7851Account", code_7851 == "0xef0101" + pq7851_impl[2:].lower(), code_7851)
    rc_dead = rpc("eth_getTransactionReceipt", [DEAD_ECDSA_TX])
    n_dead = int(rpc("eth_getTransactionCount", [EOA7851, "latest"]), 16)
    check("T1 post-0xef0101 classical ECDSA tx unmined (EIP-3607/7851)", rc_dead is None and n_dead == 3, f"receipt={rc_dead} nonce={n_dead}")
    gtok = CONTRACTS["Wave14GaslessToken"][0]
    b_eoa = call_u256(gtok, "0x70a08231" + pad_addr(EOA7851))
    b_rec = call_u256(gtok, "0x70a08231" + pad_addr(RECIPIENT))
    check("T1 Wave14GaslessToken balances (750 / 250)", b_eoa == 750 * E and b_rec == 250 * E, f"eoa={b_eoa//E} rec={b_rec//E}")
    msig = CONTRACTS["UnupgradeableMultisig"][0]
    msig_n = call_u256(msig, "0xaffed0e0")
    msig_bal = int(rpc("eth_getBalance", [msig, "latest"]), 16)
    check("T1 UnupgradeableMultisig nonce == 1 & balance == 0", msig_n == 1 and msig_bal == 0, f"nonce={msig_n} bal={msig_bal}")
    pq_n = call_u256(EOA7851, "0xb7265863")
    check("T1 eoa7851 pqNonce == 1 (after vouchAndExecute)", pq_n == 1, f"pqNonce={pq_n}")

    # 5. Track 2 state: EIP-7702 tx.origin == msg.sender reentrancy pitfall & safe guard
    att_impl = CONTRACTS["Reentering7702Attacker"][0]
    code_7702 = rpc("eth_getCode", [EOA7702, "latest"]).lower()
    check("T2 eoa7702 code == 0xef0100 || Reentering7702Attacker", code_7702 == "0xef0100" + att_impl[2:].lower(), code_7702)
    vv = CONTRACTS["VulnerableOriginVault"][0]
    sv = CONTRACTS["SafeReentrancyVault"][0]
    vv_bal = int(rpc("eth_getBalance", [vv, "latest"]), 16)
    vv_hits = call_u256(vv, SEL_HITS)
    vv_orig = call_u256(vv, SEL_ORIG)
    att_saw = call_u256(EOA7702, SEL_SAW)
    check("T2 VulnerableOriginVault drained (bal=0, hits=2, origin==sender on reentry)", vv_bal == 0 and vv_hits == 2 and vv_orig == 1 and att_saw == 1, f"bal={vv_bal} hits={vv_hits} origEq={vv_orig} saw={att_saw}")
    sv_bal = int(rpc("eth_getBalance", [sv, "latest"]), 16)
    sv_hits = call_u256(sv, SEL_HITS)
    att_blk = call_u256(EOA7702, SEL_BLK)
    check("T2 SafeReentrancyVault protected (bal=0.005 XDC, hits=1, blocked=True)", sv_bal == 5 * E // 1000 and sv_hits == 1 and att_blk == 1, f"bal={sv_bal} hits={sv_hits} blocked={att_blk}")

    # 6. Track 3 state: ERC-8801 Crypto-Agile PQ Smart Account
    uni = CONTRACTS["ERC8801And8547Account"][0]
    uni_n = call_u256(uni, "0xaffed0e0")
    check("T3 ERC8801 nonce == 2 (0x0113 ML-DSA-65 + 0x0115 SLH-DSA-128s)", uni_n == 2, f"nonce={uni_n}")
    cfg3 = call_u256(uni, "0xb67f835b" + pad_u256(3))
    exp_cfg3 = 0x0116 | (2592 << 160) | (4627 << 192) | (1 << 224)
    check("T3 ERC8801 schemeConfig(3) registered (ML-DSA-87 params)", cfg3 == exp_cfg3, hex(cfg3))

    # 7. Track 4 live verification: ERC-8547 anchorDailyRoot (valid + tampered + duplicate) & Merkle inclusion
    # On-chain completion (2026-12-19): anchorDailyRoot broadcast + duplicate-epoch revert
    rc_anchor = rpc("eth_getTransactionReceipt", [T4_ANCHOR_TX])
    tx_anchor = rpc("eth_getTransactionByHash", [T4_ANCHOR_TX])
    ok_anchor = (rc_anchor is not None and int(rc_anchor["status"], 16) == 1
                 and (tx_anchor.get("to") or "").lower() == uni.lower()
                 and tx_anchor["input"].lower() == T4_ANCHOR_CALLDATA.lower())
    check("T4 ERC8547 anchorDailyRoot(20261219) ON-CHAIN tx status 0x1 + exact signed calldata", ok_anchor,
          f"tx={T4_ANCHOR_TX} blk={int(rc_anchor['blockNumber'], 16) if rc_anchor else None} gasUsed={int(rc_anchor['gasUsed'], 16) if rc_anchor else None}")
    stored = rpc("eth_getStorageAt", [uni, T4_SLOT, "latest"])
    check("T4 ERC8547 dailyRoot storage slot == merkleRoot (live state)", stored.lower() == T4_MERKLE_ROOT.lower(), stored)
    rc_dup = rpc("eth_getTransactionReceipt", [T4_DUP_TX])
    tx_dup = rpc("eth_getTransactionByHash", [T4_DUP_TX])
    ok_dup = rc_dup is not None and int(rc_dup["status"], 16) == 0 and tx_dup["input"].lower() == T4_ANCHOR_CALLDATA.lower()
    check("T4 ERC8547 duplicate dayEpoch=20261219 ON-CHAIN tx REVERTS (status 0x0)", ok_dup,
          f"tx={T4_DUP_TX} blk={int(rc_dup['blockNumber'], 16) if rc_dup else None} st={int(rc_dup['status'], 16) if rc_dup else None}")
    res_valid = rpc_raw("eth_call", [{"to": uni, "data": T4_ANCHOR_CALLDATA}, "latest"])
    check("T4 ERC8547 re-anchor of anchored dayEpoch reverts on eth_call (post-anchor state)", "error" in res_valid, str(res_valid.get("error", {}).get("message", "")))
    bad_cd = bytearray(bytes.fromhex(T4_ANCHOR_CALLDATA[2:]))
    bad_cd[2000] ^= 0xFF
    res_bad = rpc_raw("eth_call", [{"to": uni, "data": "0x" + bad_cd.hex()}, "latest"])
    check("T4 ERC8547 anchorDailyRoot tampered ML-DSA-65 reverts (eth_call)", "error" in res_bad, str(res_bad.get("error", {}).get("message", "")))
    ov = {uni: {"stateDiff": {T4_SLOT: T4_MERKLE_ROOT}}}
    res_dup = rpc_raw("eth_call", [{"to": uni, "data": T4_ANCHOR_CALLDATA}, "latest", ov])
    check("T4 ERC8547 duplicate dayEpoch reverts (eth_call stateDiff)", "error" in res_dup, str(res_dup.get("error", {}).get("message", "")))
    def enc_inc(ep, leaf, proof):
        return "0x2769a777" + pad_u256(ep) + leaf[2:] + pad_u256(96) + pad_u256(len(proof)) + "".join(p[2:] for p in proof)
    inc_ok = call_u256(uni, enc_inc(T4_DAY_EPOCH, T4_LEAF0, T4_PROOF0))
    inc_bad = call_u256(uni, enc_inc(T4_DAY_EPOCH, T4_FORGED_LEAF, T4_PROOF0))
    check("T4 ERC8547 verifyActionInclusion(valid leaf) == True (live on-chain storage)", inc_ok == 1, str(bool(inc_ok)))
    check("T4 ERC8547 verifyActionInclusion(forged leaf) == False (live on-chain storage)", inc_bad == 0, str(bool(inc_bad)))

    print(f"\nSUMMARY: {passed}/{passed + failed} PASS, {failed} FAIL")
    sys.exit(0 if failed == 0 else 1)


if __name__ == "__main__":
    main()
