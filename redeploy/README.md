# 5051 redeploy of 2026-12-26: modified sources

The 5051 chain was re-genesised on 2026-12-23 (genesis `0x49c4c4928a2cda5bb846c4e12b36f916812b5d81bc6247a75f8a7f5baebcb294`). On 2026-12-26 the contracts of this repository were deployed again from the ML-DSA-65 frame account `0x3534a04b204D8f5C1879150D4503E49c5dCf0b90`. The full record is [`deployments/redeploy-5051-20261226.json`](../deployments/redeploy-5051-20261226.json): every unit with address, CREATE2 salt, constructor arguments, transaction hash and block.

## Why some sources are modified

On 5051 the pool refuses classical ECDSA transactions, so a deploy can only be a SENDER frame of a type `0x06` transaction to the CREATE2 deployer `0x4e59b44847b379578588920ca78fbf26c0b4956c`. In a constructor, `msg.sender` is then the CREATE2 deployer, not the account that sent the transaction. Contracts that take their owner, admin, minter or initial holder from `msg.sender` (or `tx.origin`) in the constructor or in a state-variable initializer would be owned by the deployer contract, and nobody could use their owner functions.

In the files under `src/`, each such `msg.sender` or `tx.origin` (only in constructors and state-variable initializers, including those of base contracts) is replaced with `address(0x3534a04b204D8f5C1879150D4503E49c5dCf0b90)`. Nothing else is changed. Constructor signatures are unchanged.

Contracts with the pinned owner (94): `AggregatorV3Oracle`, `BlindedPQMultisigVault`, `BunkerUSD`, `CDPVault`, `ClearingDutchAuction`, `DeterministicVault`, `DualAuthSLHDSAGate`, `ERC2981RoyaltyNFT`, `ERC3643RWAToken`, `ERC6909MultiToken`, `ERC7579Account`, `ERC8801PQAccount`, `FlashArbExecutor`, `FoundryCounter`, `FullERC1155`, `FullERC20`, `FullERC721`, `GovernorTarget`, `IntentToken`, `LaunchToken`, `LeanERC20`, `LinearCliffVesting`, `LiquidStakingXDC`, `MockPUSDC`, `MockYieldStrategy`, `MultiStrategyERC4626Vault`, `PQAgentPaymentVault`, `PQAttestationAndSlashingVault`, `PQBatchSettlement`, `PQClearingParticipantRegistry`, `PQCryptoAgilityRegistry`, `PQDualModeSessionRouter`, `PQEASRegistry`, `PQERC1271Account`, `PQFrozenGateToken`, `PQPermitERC20`, `PQPubkeyCodeRegistry`, `PQPullOracle`, `PQRelayedGovernor`, `PQSessionPolicyRegistry`, `PQSmartAccount`, `PQTimelockTarget`, `PQValidatorKeyRegistry`, `PQValidatorRegistry`, `PQVerifierRegistry`, `PUSDStablecoin`, `PerpClearinghouse`, `RWAIdentityRegistry`, `ReentrancyAttacker`, `SimpleLendingPool`, `SoulboundCredential5192`, `Stage4Escrow`, `Stage4NFT`, `Stage4PQAccount`, `Stage4Token`, `StakingRewards`, `SubBillingToken`, `SweeperResistantPQVault`, `TSCounterBox`, `UpgradeableBeacon`, `W22Collateral`, `W22Debt`, `W23USD`, `W24USD`, `W30USD`, `W32USD`, `W33USD`, `W34USD`, `W37USD`, `W38Stake`, `W41USD`, `W42Base`, `W42ERC20`, `W42Quote`, `W43In`, `W43NFT1155`, `W43NFT721`, `W43Out`, `W43Token`, `W44USD`, `W45USD`, `W46USD`, `Wave10ERC20`, `Wave11ERC20`, `Wave12ERC20`, `Wave19Token`, `Wave25Asset`, `Wave26Token`, `Wave27Token`, `Wave28Token`, `Wave8ERC20`, `Wave8HardhatBox`, `WrappedBridgeToken`, `X402USD`.

Not pinned: `PQNativeAccount`. `PQZeroEcdsaFactory` also creates it with `new`, and its constructor must keep the factory as `msg.sender`. The copy deployed at top level is owned by the CREATE2 deployer.

## Result

- Deployed: 304 units (286 contracts; some have more than one instance, as in the 2026-12-21 deployment) in 65 transactions, blocks 113,947 to 114,402. Fees: 792.44 XDC.
- Every transaction has status 1 and every frame status 1. Code at every new address has the compiled runtime size.
- `owner()` returns the frame account on every pinned contract that has `owner()`. Contracts with another owner: `BunkerSmartAccount` (0xb4bbde3ee091084d7ade38f21ef5f665220c6cb7), `Stage4LogicV1` (0x0000000000000000000000000000000000000000), `Stage4LogicV2` (0x0000000000000000000000000000000000000000), `BoxV1` (0x0000000000000000000000000000000000000000), `BoxV2` (0x0000000000000000000000000000000000000000), `VaultCloneImpl` (0x0000000000000000000000000000000000000000). These are proxy and clone implementations (owner set in the proxy or clone) and `BunkerSmartAccount`, whose recorded constructor names its owner explicitly.

## Skipped (3)

- `PQCommitRevealVault`: dry run: execution reverted. `SchemeNotActive`: the scheme must first be activated in its `PQVerifierRegistry`.
- `PQSocialRecoveryInheritanceVault`: dry run: execution reverted. `KeyNotRegistered`: the owner, heir and guardian keys must first be registered in `SSTORE2PQKeyRegistry`.
- `PQStealthVault`: dry run: execution reverted. `UnsupportedScheme`: needs a scheme id that the contract accepts.

## Placeholder constructor arguments (47 units)

These had no recorded constructor arguments. They were deployed with placeholder values (key hashes from keccak256 of the contract name, token and registry addresses from the same wave, supplies of 1e24, windows of 3,600). Before real use, deploy them again with real keys and parameters.

| Contract | Address | Placeholder arguments |
|---|---|---|
| DeterministicVault | `0x079b6663986a514aF0B60D5FD836FCD35e8E7e53` | _owner=0x3534, _value=1, _salt=keccak(name) |
| LaunchpadERC20 | `0x1d2542938A35FFC69d3114F87E8FF80b1626CBC7` | _name='LaunchpadERC20', _symbol='LaunchpadERC20', _launchpad=PQTokenLaunchpad |
| PQRfqSwapDesk | `0x7A28AE6d8b212E7ad6905A059e167E6D7F4BFfe9` | _base=Wave27Token, _quote=Wave27Token, _registry=SSTORE2PQKeyRegistry (wave25), _guardianHash=keccak(name) |
| PQMerkleAirdropAndVesting | `0xFbA1a09a748619B046B506EE469F5f8AaFBA642d` | _token=Wave28Token, _registry=SSTORE2PQKeyRegistry (wave25), _campaignId=keccak(name), _merkleRoot=keccak(name), _guardianKeyHash=keccak(name) |
| PQFiatToken | `0xD5E8c739644C8E4321F326183CA2f4AA587d56c6` | _registry=SSTORE2PQKeyRegistry (wave25), _masterSlhPubkeyHash=keccak(name) |
| PQPolicyCommitmentRegistry | `0x450E3B99BF695346AdcD54E1fe600CF667181EF4` | initialPolicyRoot=keccak(name), _slhDsaPkHash=keccak(name) |
| PQPrivateAccount | `0x4589f418F102320B52D3b33623A85591b75a8BF6` | _registry=PQPolicyCommitmentRegistry, _accountSalt=keccak(name) |
| PQTieredTreasuryVault | `0x3A0527a8Db750dF611a3E674e836874f6EF062AC` | token_=W34USD, verifier_=PQMultiTierVerifier, tier1PkHash_=keccak(name), tier2PkHash_=keccak(name), tier3PkHash_=keccak(name), guardianSlhPkHash_=keccak(name) |
| W35USD | `0xaa61745Cd30eC1a265Ca23086cfd8d16AEc81dbB` | initialHolder=0x3534 |
| PQHybridByteAccount | `0x1d0FF90758063C5a9F052EbE26A5E565e632d731` | _token=W35USD, _wotsVerifier=PQStatefulWotsVerifier, _dailyCap=1e24, _initialMerkleRoot=keccak(name), _mlDsaPubKeyHash=keccak(name), _slhPubKeyHash=keccak(name) |
| PQValidatorRegistry | `0x7323ab288d3B44FC5E3A0da00021719244087625` | _cutoverBlock=100 |
| W36USD | `0x2eE2A92C64e82031D291c412DF9769928ec111b3` | initialHolder=0x3534, initialSupply=1e24 |
| PQOrbitLightClient | `0xC4fDB9e9529AE55e6B55fa84124117Fa79Ee372b` | _registry=PQValidatorRegistry, _guardianSlhPubkeyHash=keccak(name) |
| PQFinalityBridgeConsumer | `0x5258E59f03deC3384B8C59278B3d994b7A161d73` | _token=W36USD, _lightClient=PQOrbitLightClient |
| W37USD | `0x25C4785a33ED62542e5a32d3dc882fB8098B0Db1` | initialSupply=1e24 |
| PQClearingParticipantRegistry | `0x1AF0f538d4d68486ff0447d56F6376B4b30c3bc4` | _engineMlDsa87PkHash=keccak(name), _guardianSlhPkHash=keccak(name) |
| PQNettingClearinghouse | `0xfE95f3A2586dC6aD3C752189Abc186f7f79Ba397` | _token=W37USD, _registry=PQClearingParticipantRegistry |
| W38Stake | `0xebe74d188851383DDE4948A2Ed94AfEEbACF0232` | initialSupply=1e24 |
| PQAttestationAndSlashingVault | `0x2530067705314796B5957EA55FdfbC0e8EAf22b9` | _stakeToken=W38Stake, _registry=PQValidatorKeyRegistry |
| ZeroFeePQRegistry | `0x25e50Dc877C773EED0f794a13deE0505c252AE47` | _rotationCooldownBlocks=3600 |
| BlindedPQMultisigVault | `0x024CA8C2f84d651Fb26cc9a43394E240F013566b` | _initialPolicyRoot=keccak(name), _guardianKeyHash=keccak(name), _supermajorityKeyHash=keccak(name) |
| MigrationEscrowBridge | `0x682d7b17B7E0f035c55eAF20904bb660d25b7A3B` | _custodian=0x3534, _guardianKeyHash=keccak(name) |
| DualAuthSLHDSAGate | `0x8f488164Cf3EB7deE7523d8830604039023e81E1` | _ecrecoverPc=0 (built-in precompile default), _slhPc=0 (built-in precompile default) |
| SweeperResistantPQVault | `0x0784Dcf338a47f37ddB8462A38adC00556044f1E` | _spendKeyHash=keccak(name), _guardianKeyHash=keccak(name), _epochSpendCap=1e24, _epochDuration=3600, _mlDsa65Pc=0 (built-in precompile default), _slhPc=0 (built-in precompile default) |
| PQDualModeSessionRouter | `0x01F59aF677bb50C368a1ec8Ab79f4D75976E244a` | _ownerKeyHash=keccak(name), _guardianKeyHash=keccak(name), _mlDsa87Pc=0 (built-in precompile default), _mlDsa44Pc=0 (built-in precompile default), _slhPc=0 (built-in precompile default) |
| PQDelegateModule | `0x7CF65F1D6edA9a7d71963428E22be0480F4b09B2` | _registry=PQForcedExitRegistry, _admin=0x3534 |
| PQExitGateAccount | `0x4927AAe1450b32b7597E657f46FCb072469Ce5b1` | _registry=PQForcedExitRegistry, _usd=W41USD, _paymaster=0x3534, _delegate=PQDelegateModule, _hotKey44Hash=keccak(name), _hotKey65Hash=keccak(name), _recoveryKey87Hash=keccak(name), _coldKeySlhHash=keccak(name), _authorizedExitTarget=0x3534, _exitDelay=3600, _mlDsa44Pc=0 (built-in precompile default), _mlDsa65Pc=0 (built-in precompile default), _mlDsa87Pc=0 (built-in precompile default), _slhPc=0 (built-in precompile default) |
| PQAltGasPaymaster | `0xc96EC218dC99340948143dED19EC1DF9fFcF5838` | _usd=W41USD, _priceWeiPerGas=1, _w41PerXdc=1, _mlDsa44Pc=0 (built-in precompile default), _mlDsa65Pc=0 (built-in precompile default) |
| W42ERC20 | `0x4e4Cd3eE850192421ae4E819a836Ae369eBEFE3C` | _name='W42ERC20', _symbol='W42ERC20', _decimals=18 |
| PQBatchOrderbook | `0x6260Bfb709D517E5227a46191c21618E625FA17F` | _base=W42Base, _quote=W42Quote, _mlDsa44Pc=0 (built-in precompile default), _mlDsa65Pc=0 (built-in precompile default), _slhPc=0 (built-in precompile default) |
| PQHybridDualSettlementGate | `0xbE91bEb6A39aE29e2ADaFa4E22ab47f1833AA2a6` | _base=W42Base, _quote=W42Quote, _dualPqThreshold=1, _mlDsa65Pc=0 (built-in precompile default), _slhPc=0 (built-in precompile default) |
| W43Token | `0xbEa58db9C05d2e39ed30e7cF8863bF11b2E6Ade5` | _name='W43Token', _symbol='W43Token', _decimals=18 |
| LegacyBareAccount | `0x9C853F24446fa0f7004C7a1D69CEaDFD6047440f` | _keyHash=keccak(name) |
| EIP8141DefaultAccount | `0x1dbf7471897F74A66612EEFaB518a7f055Dd954D` | _keystore=PQHybridMultisigKeystore, _keySlot=keccak(name) |
| PQSessionPolicyRegistry | `0xa119Cf611f7c48c9a80D7b6C1E1368FE86EaCa94` | _rootKeyHash=keccak(name), _coldGuardianHash=keccak(name) |
| W44TargetVault | `0x2bAD34bB90c6Ed3dF5B081aeFED1779f18432C87` | _token=W44USD |
| W44UnlistedTarget | `0x492617e82A9C7F971709a9dFF9D3374379BeB2A3` | _token=W44USD |
| PQScopedSessionAccount | `0x8DBf378D45a88b0f77D5115fC725a51d2A7fdbBA` | _registry=PQSessionPolicyRegistry, _settlementToken=W44USD |
| PQParachuteVault | `0xD8164d702850A389F79C9627Cf459A7Ef0dBA3c9` | _registry=PQParachuteRegistry, _token=W45USD, _classicalOwner=0x3534, _minCommitDelayBlocks=3600, _minCommitDelaySeconds=3600, _commitWindowSeconds=3600 |
| PQHashThresholdVault | `0xd44e7445f316d08e3e0deF87868D1950a2FCd29E` | _registry=PQWalletPortabilityRegistry, _token=W46USD, initialScheme=2 (ML-DSA-65), initialKeyHash=keccak(name), initialProfileHash=keccak(name), guardianHashes=3 x default, _routineLimit=1, _maxSigBudget=1 |
| PQAtomicGroupExecutor | `0xE532ad88FA57502D2C5B4332a46aa755802965df` | token_=PQFrozenGateToken |
| PQCryptoAgilityRegistry | `0x2FB455b4EC545596104665a89A0a4965253b3184` | guardianKeyHash_=keccak(name) |
| PQPerpMarginEngine | `0x308DdA496dEd7F469a011573F9dcD7Ccc9b45947` | registry_=PQCryptoAgilityRegistry, oracleKeyHash_=keccak(name), freshnessWindow_=3600, maxJumpBps_=500 |
| PQModularSmartAccount | `0xAdAf0AD4a0F71Fd4C114f419612CA0df51DB7d0A` | _coldRootKeyHash=keccak(name), _opScheme=2 (ML-DSA-65), _opKeyHash=keccak(name), _guard=PQModuleGuard |
| W49USD | `0xdF10956FAEFd7c8974f33f8155E13F77BB980388` | initialHolder=0x3534, initialSupply=1e24 |
| W49RogueDrainModule | `0x07374F7B6da93886289a32527BA9d6C05a8a3eCd` | _token=W49USD, _attacker=0x3534 |
| PQStealthVault | `0x4799db714A0117Ad359A21737dCdD0D0B9325cec` (skipped) | schemeId_=2 (ML-DSA-65), pubkeyHash_=keccak(name) |

## Verifier re-pins

[`deployments/redeploy-5051-20261226-repin.json`](../deployments/redeploy-5051-20261226-repin.json) maps each old address (pre-reset wave records and the 2026-12-21 deployment) to the new address. The address constants in `verifiers/*.py` were rewritten with it. Verifiers that read `deployments/waveNN.json` still read the historical addresses, and every verifier still pins old transaction hashes and blocks. Those checks fail until the waves are run again on this chain.
