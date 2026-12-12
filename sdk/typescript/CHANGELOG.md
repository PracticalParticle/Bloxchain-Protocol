# Changelog — @bloxchain/sdk

All notable changes to this package are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [2.1.0](https://github.com/PracticalParticle/Bloxchain-Protocol/compare/sdk-v2.0.2...sdk-v2.1.0) (2026-12-12)


### Features

* **sdk:** catalog mint gas, batch sizing, role hashes, named errors, flow grants ([dac676a](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/dac676abc1cb5ba1c1cb7aab7e51b0ed0c710e13))
* **sdk:** warn in flowReadiness when meta-approve can skip the time lock ([84a23e9](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/84a23e97e30a634262c71bbc342ca31f95588b89))


### Bug Fixes

* **sdk:** harden DX from CodeRabbit Wave A/B review ([41883c0](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/41883c063168a370615ac7b6151810d699e0a333))
* **sdk:** harden review follow-ups for gas, grants, and explain ([8f8ce33](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/8f8ce3318dc4e23be0fc0a078a8a8faccc47ec4a))
* **sdk:** harden review follow-ups for gas, grants, and explain ([04f3f18](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/04f3f18bead8edf45b6f9096c6b3933efb4fa61d))
* **sdk:** reject sign+execute bitmap unions in grantFlow merge ([40c9cde](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/40c9cde91b188b3174be70dbd988b3592448169a))
* **sdk:** tighten grantFlow sign/execute mix checks to meta bits ([6a26eaa](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/6a26eaa62f463e68d085b234f6e64039fd979845))

## [2.0.2](https://github.com/PracticalParticle/Bloxchain-Protocol/compare/sdk-v2.0.1...sdk-v2.0.2) (2026-12-02)


### Bug Fixes

* **sdk:** peer contracts ^2.0.0 + VERSIONING for npm major 2 ([38832f6](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/38832f689bd7107cb1744eda947741c44c73434d))
* **sdk:** peer contracts ^2.0.0 and document npm major 2 ([a700684](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/a7006849618c2d37b4f0ff96160e82dfcf7eb014))

## [2.0.1](https://github.com/PracticalParticle/Bloxchain-Protocol/compare/sdk-v2.0.0...sdk-v2.0.1) (2026-12-02)


### Bug Fixes

* **sdk:** override ws 8.23.0 for publish audit gate ([34e18ff](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/34e18ff2375f6b8e692bcdbe172559cca411ac88))
* **sdk:** override ws to 8.23.0 for publish audit gate ([e1c4322](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/e1c4322e79ba18b47052521fbcd6b5dd01689523))

## [2.0.0](https://github.com/PracticalParticle/Bloxchain-Protocol/compare/sdk-v1.4.0...sdk-v2.0.0) (2026-12-02)


### ⚠ BREAKING CHANGES

* **sdk:** isAccountBlox / inspectAccountBlox / AccountBloxInspection / AccountBloxRejection are now isAccount / inspectAccount / AccountInspection / AccountRejection. accountBloxAbi (and the abi/AccountBlox subpaths) are now testAccountAbi (abi/TestAccount). GAS_ENVELOPE.cloneOfAccountBlox is now cloneOfTestAccount. DEVELOPER_TOOL_CONTRACTS and factorySupportsClonesOf are removed, and OfficialNetwork.developerTools is no longer read.

### Features

* **sdk:** rename AccountBlox to TestAccount and drop the developerTools path ([9556988](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/9556988f41523746d8c926a92f9273eac2538328))
* **sdk:** resolve the EIP-712 domain per account for mixed fleets (L5a) ([c1f654a](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/c1f654a4a6877c929687aaa58aa87e16a7950d3a))


### Bug Fixes

* **sdk:** allow InternalRpcError revert evidence in protocolVersion ([89428e9](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/89428e949335c59af11ac68ea53cfa33924f077a))
* **sdk:** mint simulate uses catalog send gas (dual regime) ([ad68fd0](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/ad68fd078cc6a573f6c1219acf4954ab31f53701))
* **sdk:** rethrow backend RPC errors in protocolVersion resolver ([d051189](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/d05118917be0dcc02a787dd7b81f707aca812605))
* **sdk:** sepolia-only raised mint gas overlay (f3) ([af7be7e](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/af7be7eee24f889042c1a1556837118dca3add79))
* **sdk:** treat negative-code execution reverts as missing protocolVersion ([e25980a](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/e25980ae1bbec5c3b2a93ee0939365b872ef72f1))

## [1.4.0](https://github.com/PracticalParticle/Bloxchain-Protocol/compare/sdk-v1.3.0...sdk-v1.4.0) (2026-11-05)


### Features

* add BasicAccount and a pinned BasicFactory ([afd3873](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/afd3873a09612c658b0dc66d846199698b02a996))
* add BasicAccount and a pinned BasicFactory ([54d950d](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/54d950d5fef8c26422e14026d33ed99b2ec61bdb))
* add new error types for meta-transaction handling and payment validation ([d3ce2a1](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/d3ce2a149efa193fc46a154c538248c5ae19e162))
* clarify EIP-712 signing process for meta-transactions in EngineBlox library ([6a02b97](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/6a02b97188d30a5e94694dcd516b1222af5e9e91))
* **contracts:** require deployer == initialOwner on both BasicFactory mints ([f734d06](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/f734d069605f1f80c448f5b7ac3d5d770b545b2c))
* enhance error handling and test coverage in guard-controller and fuzz testing ([8754d2f](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/8754d2ff0ec8485fdce6303eea7b418ce4995c7b))
* enhance error handling in contract-errors.ts and update documentation ([dba5165](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/dba5165a054a189408a9d3d10d95f6b38fd1a394))
* enhance guard-controller and RBAC tests with improved schema handling and error reporting ([e7369e1](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/e7369e1aa3474cef19a7f70fe9851bc4927de8ef))
* enhance guard-controller tests with schema pre-checks and improved error handling ([b298043](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/b298043b14de723dfdb9266ffade47891810c271))
* enhance ownership transfer logic and documentation in SecureOwnable contract ([b6ac4bb](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/b6ac4bbe9b360a7d2c51d84b6bafdebd99fb81b2))
* enhance payment validation and documentation in transaction handling ([06a9ee1](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/06a9ee19089fb190ea0191714a870616facb33a4))
* enhance README and test configurations for improved clarity and consistency ([4dca1db](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/4dca1db4c2834b5acce747f5d815f366ad801f8c))
* enhance typed-data signing validation in MetaTransactionSigner ([c617c59](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/c617c5939ff816a514474642be9f83d9049a4b32))
* **examples:** index CopyBlox clones by owner ([d446288](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/d446288100460a3482ee2fc66589b2876c29781e))
* expand error handling in contract-errors.ts with new error types ([ffc93ea](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/ffc93ead69a5633f20adaca9ac3e5136f9d14ea5))
* **factory:** add deterministic CREATE2 mint to BasicFactory ([12086a0](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/12086a0c1860d43a6dd4c9f1130b288a171daf47))
* implement meta-transaction handler validation in BaseStateMachine ([5b2c8bf](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/5b2c8bfded5c5525ed8d15f80bf4f19f1cf7c53c))
* integrate definition contract calls for execution parameters ([cba4efe](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/cba4efe85d33b1ecd3a957720df5b9ecad96aa8d))
* introduce bounded returndata handling in EngineBlox library ([af9ab57](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/af9ab57a2d51f497185bd9a9ac6f7532b05b2717))
* introduce ContractFunctionMustBeProtected error for enhanced function protection ([e04a672](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/e04a6723ccebe499a23715432510032a447aa5db))
* introduce CONTROLLER_CONFIG_OPERATION and enhance GuardControll… ([d5a231d](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/d5a231d4b3d6eddfb8a39b9325f245cd09f8b53f))
* introduce CONTROLLER_CONFIG_OPERATION and enhance GuardController functionality ([4eef1c8](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/4eef1c89226ea2d969b71ba6d88d2587434966d3))
* refine EIP-712 message hashing for meta-transactions in EngineBlox library ([3f27b9e](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/3f27b9e0e51c4ce2662510233e5189a4b0f55975))
* **sdk:** add factory wrapper, account gate, gas envelope and address helpers ([86dd148](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/86dd1484c8b8f3564a503807a9e25af48d381184))
* **sdk:** add flowReadiness probe and guard/RBAC public-builder docs ([c5a28b3](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/c5a28b3d0f20522b1a25b2b3302cd2297ddead26))
* **sdk:** declare CreateX catalog /2 and drop CopyBlox client ([78a9ce2](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/78a9ce2ab8510f318b376f49244d52cdb3b2f986))
* **sdk:** declare CreateX catalog /2 and drop CopyBlox client ([c45d761](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/c45d761ae983607e0b38a946b55d0c503a928f78))
* **sdk:** enforce self-owner mint in the BasicFactory client and docs ([9bc0ebf](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/9bc0ebf03f63c2ff7ed91dbe882d58eea3302a97))
* **sdk:** make BasicFactory the official mint and deprecate CopyBlox ([e2fe8e2](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/e2fe8e28b7878463f50da02906048aa9ece400ee))
* **sdk:** public-integrator surface — exports, EIP-712, errors, deadline, inner status ([6d3213a](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/6d3213aa05804c751580f38ec7e375c9673a277f))
* standardize EIP-712 type hashes and signing process in EngineBlox library ([d79d293](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/d79d293eb0dbae775e7223f1d87a8c9845015c66))
* update deployment scripts and add new wallet creation functionality ([0e54b06](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/0e54b0635f794fd707ebff186c5ac7fc4beafafd))
* update EngineBlox ABI and GuardController definitions for new payment selectors ([7658827](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/76588270597593c0a024d99a7ee5f6e6ad969da3))


### Bug Fixes

* add validation for non-negative gas limit in BaseStateMachine ([124ec65](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/124ec654801054929f5badd2e8a4380a0b5b7020))
* address still-valid review findings on artifacts, CopyBlox, and … ([b3e63d8](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/b3e63d848d5ab0fa03878427f0dbe0a7ab5627da))
* address still-valid review findings on artifacts, CopyBlox, and provisioner ([f4798f0](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/f4798f02fcd8eb07629d46d71d2ccd6c1a348d2a))
* close Dependabot advisories that fit the current toolchain ([d046785](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/d0467852ea8911e8608db47af010bf34bcd69ada))
* correct chainId assignment in MetaTransactionSigner class ([fe3bb37](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/fe3bb379ba7a75255ad3fa15482f87204d3b6119))
* describe disabled initializers and honor per-network mint gas ([e19ab17](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/e19ab17273d46a81be5b00a69a727d9073141090))
* describe disabled initializers and honor per-network mint gas ([35358f1](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/35358f1d6b74412f74d52ee23e1e046fcac3c2d0))
* enhance gas option type handling in TransactionOptions interface ([8553caf](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/8553cafebb254d20799046074c4dba5f43f551ab))
* improve gas limit handling in BaseStateMachine ([3e475ee](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/3e475eed0bfe7eb998bc89a3cef1a3c27ffea89b))
* **sdk:** address review notes on explainError docs, ABIs, and RBAC sanity ([41ff788](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/41ff788217b66ca1b439bc9b7c6e5be3dfee67bf))
* **sdk:** address review findings on provisioning surface ([b06002b](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/b06002bdb198cdf203feb36665fe0908cf85c2dc))
* **sdk:** apply review fixes for Polygon gas, promote, and discovery ([6e32409](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/6e324096ab7c3a9aeba06659c895abc63cb9258a))
* **sdk:** peer-only viem, absolute Builder deadline, type widenings ([01390cc](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/01390cc890248ee2e00696c4ff6c48b9eeba6ca8))
* **sdk:** peer-only viem, absolute Builder deadline, type widenings ([1b3fb81](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/1b3fb819c2000fdf97bd061ed956478fc483fad3))
* **sdk:** reject pending-declaration rows with a set address ([e3370bd](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/e3370bde31fd2a96f6277512bf340803092b5063))
* tighten gas metadata checks and contract-failure classification ([ac86ac0](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/ac86ac04a1d3846fc08b15de10792781d0737efb))
* tighten gas metadata checks and contract-failure classification ([9427e99](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/9427e99d32af000a7ac7c8378eed423657c3d1a4))

## [1.3.0](https://github.com/PracticalParticle/Bloxchain-Protocol/compare/sdk-v1.2.1...sdk-v1.3.0) (2026-11-05)


### Features

* align release line with `@bloxchain/contracts@1.3.0` (official mint surface / CreateX catalog)

## [1.2.1](https://github.com/PracticalParticle/Bloxchain-Protocol/compare/sdk-v1.2.0...sdk-v1.2.1) (2026-11-04)


### Bug Fixes

* close Dependabot advisories that fit the current toolchain ([d046785](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/d0467852ea8911e8608db47af010bf34bcd69ada))

## [1.2.0](https://github.com/PracticalParticle/Bloxchain-Protocol/compare/sdk-v1.1.1...sdk-v1.2.0) (2026-10-08)


### Features

* add BasicAccount and a pinned BasicFactory ([afd3873](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/afd3873a09612c658b0dc66d846199698b02a996))
* add BasicAccount and a pinned BasicFactory ([54d950d](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/54d950d5fef8c26422e14026d33ed99b2ec61bdb))
* **contracts:** require deployer == initialOwner on both BasicFactory mints ([f734d06](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/f734d069605f1f80c448f5b7ac3d5d770b545b2c))
* **factory:** add deterministic CREATE2 mint to BasicFactory ([12086a0](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/12086a0c1860d43a6dd4c9f1130b288a171daf47))
* **sdk:** declare CreateX catalog /2 and drop CopyBlox client ([78a9ce2](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/78a9ce2ab8510f318b376f49244d52cdb3b2f986))
* **sdk:** declare CreateX catalog /2 and drop CopyBlox client ([c45d761](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/c45d761ae983607e0b38a946b55d0c503a928f78))
* **sdk:** enforce self-owner mint in the BasicFactory client and docs ([9bc0ebf](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/9bc0ebf03f63c2ff7ed91dbe882d58eea3302a97))
* **sdk:** make BasicFactory the official mint and deprecate CopyBlox ([e2fe8e2](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/e2fe8e28b7878463f50da02906048aa9ece400ee))


### Bug Fixes

* describe disabled initializers and honor per-network mint gas ([e19ab17](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/e19ab17273d46a81be5b00a69a727d9073141090))
* describe disabled initializers and honor per-network mint gas ([35358f1](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/35358f1d6b74412f74d52ee23e1e046fcac3c2d0))
* **sdk:** apply review fixes for Polygon gas, promote, and discovery ([6e32409](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/6e324096ab7c3a9aeba06659c895abc63cb9258a))
* **sdk:** reject pending-declaration rows with a set address ([e3370bd](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/e3370bde31fd2a96f6277512bf340803092b5063))

## [1.1.1](https://github.com/PracticalParticle/Bloxchain-Protocol/compare/sdk-v1.1.0...sdk-v1.1.1) (2026-09-16)


### Bug Fixes

* **sdk:** peer-only viem, absolute Builder deadline, type widenings ([01390cc](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/01390cc890248ee2e00696c4ff6c48b9eeba6ca8))
* **sdk:** peer-only viem, absolute Builder deadline, type widenings ([1b3fb81](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/1b3fb819c2000fdf97bd061ed956478fc483fad3))

## [1.1.0](https://github.com/PracticalParticle/Bloxchain-Protocol/compare/sdk-v1.0.0...sdk-v1.1.0) (2026-09-16)


### Features

* **examples:** index CopyBlox clones by owner ([d446288](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/d446288100460a3482ee2fc66589b2876c29781e))
* **sdk:** add factory wrapper, account gate, gas envelope and address helpers ([86dd148](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/86dd1484c8b8f3564a503807a9e25af48d381184))
* **sdk:** add flowReadiness probe and guard/RBAC public-builder docs ([c5a28b3](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/c5a28b3d0f20522b1a25b2b3302cd2297ddead26))
* **sdk:** public-integrator surface — exports, EIP-712, errors, deadline, inner status ([6d3213a](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/6d3213aa05804c751580f38ec7e375c9673a277f))


### Bug Fixes

* address still-valid review findings on artifacts, CopyBlox, and … ([b3e63d8](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/b3e63d848d5ab0fa03878427f0dbe0a7ab5627da))
* address still-valid review findings on artifacts, CopyBlox, and provisioner ([f4798f0](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/f4798f02fcd8eb07629d46d71d2ccd6c1a348d2a))
* **sdk:** address review notes on explainError docs, ABIs, and RBAC sanity ([41ff788](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/41ff788217b66ca1b439bc9b7c6e5be3dfee67bf))
* **sdk:** address review findings on provisioning surface ([b06002b](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/b06002bdb198cdf203feb36665fe0908cf85c2dc))
* tighten gas metadata checks and contract-failure classification ([ac86ac0](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/ac86ac04a1d3846fc08b15de10792781d0737efb))
* tighten gas metadata checks and contract-failure classification ([9427e99](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/9427e99d32af000a7ac7c8378eed423657c3d1a4))

### Added — public-integrator surface

Additive only. Every item below closes a seam measured on a real outside build that
had only `npm i @bloxchain/sdk viem`; each replaces a file that builder had to write
by hand. See [`docs/integrator-checklist.md`](../../docs/integrator-checklist.md).

- **ABI subpath exports.** `exports` gains `./abi/*` (per-contract ES modules, e.g.
  `@bloxchain/sdk/abi/CopyBlox`), `./abi/*.json` (the raw files) and `./package.json`.
  The `./abi` barrel now covers every shipped contract plus a minimal ERC-20, and adds
  `ABIS` (keyed by contract name) and `ALL_ERROR_ABI` (every custom error, de-duplicated).
- **EIP-712 constants are public.** `META_TX_DOMAIN`, `META_TX_DOMAIN_NAME`,
  `META_TX_PRIMARY_TYPE`, `META_TX_TYPES`, `EIP712_DOMAIN_TYPE` and
  `buildTypedDataMessage` are exported from the package root, joined by
  `META_TX_TYPED_DATA_TYPES_AS_SIGNED` (the set including `EIP712Domain`, as a signer
  policy sees it) and `buildMetaTxTypedData(metaTx, verifyingContract, chainId?)`.
- **`readAs` sender for permissioned reads.** Core wrappers take an optional trailing
  `readAs?: Address` constructor argument; `setReadSender()` / `getReadSender()` and a
  per-call `readAs` argument on every role-gated view. A read-only client can now query
  `_validateAnyRole` views instead of being refused `NoPermission(0x0)`. The zero
  address is rejected with an explanatory error.
- **Structured error unwrap.** New `explainError`, `extractRevertData`, `decodeRevert`,
  `classifySignerError`, `errorTextChain`, `isRevertNamed`, `isAddressShapedHex`.
  `explainError` returns `{ kind, errorName, args, selector, raw, message, cause }` and
  never throws.
- **Signer-layer classification.** A signer refusal or fault is reported as
  `SignerDenied` / `SignerError` **before** any contract-revert decoding, so a policy
  violation is no longer presented as a chain revert.
- **`metaTxDeadlineFor(client, ttlSeconds)`.** Returns the *duration* to pass as the
  **on-chain** `createMetaTxParams` view / account-wrapper `deadline`, corrected for
  latest-block drift. Typed `MetaTxDeadlineDuration`. The off-chain
  `MetaTransactionBuilder.createMetaTxParams` takes an **absolute** unix timestamp
  instead — do not pass `metaTxDeadlineFor` into the Builder.
- **Inner transaction status.** `assertInnerSuccess`, `readInnerOutcomes`,
  `waitForTransactionAndAssertInner`, `InnerTransactionFailedError`,
  `ENGINE_BLOX_EVENTS_ABI`, `TX_STATUS_NAMES`, `txStatusName`; plus
  `BaseStateMachine.waitForTransactionAndAssertInner()` and `.readInnerOutcomes()`.
  A mined transaction is not a successful one: `EngineBlox` catches an inner revert,
  records `TxStatus.FAILED`, and the outer receipt still reports `success`.
- **`ERROR_SIGNATURES` completed** against every shipped ABI: `GrantNotRevocable`,
  `MetaTxPaymentMismatchStoredTx`, `MetaTxRecordMismatchStoredTx`,
  `SafeERC20FailedOperation`, and the OpenZeppelin `InvalidInitialization`,
  `NotInitializing`, `ReentrancyGuardReentrantCall`, `FailedDeployment`.

### Added — public provisioning

- CopyBlox factory wrapper (`cloneBlox`, `clonesOf` with on-chain index or `BloxCloned` log fallback), account shape gate (`isAccountBlox` / `inspectAccountBlox` / `assertOwnedAccount`), gas envelope helpers (`MAX_TX_GAS`, `GAS_ENVELOPE`, `assertCloneGasEstimate`), and official-address resolvers (`resolveOfficialNetwork`, `assertNetworkIsOfficial`, `getOfficialAddress`).

### Fixed

- `extractErrorData` no longer returns the first hex run found in an error message.
  On a write failure that was the `from` address, which then decoded as
  `ReadableText` garbage in place of the real error. Revert data is now located by
  walking `cause` / `originalError` / `errorData` / `raw` / `data.data` and accepting
  only selector-plus-whole-32-byte-word payloads — a 20-byte address can never match.
- `decodeRevertReason` refuses address-shaped input outright, and no longer falls back
  to reading ABI-shaped revert bytes as ASCII. Unnamed errors are reported as unknown
  with their bytes intact rather than as an invented message.

### Changed

- `EnhancedViemError` (thrown by the contract wrappers) carries additional structured
  fields — `kind`, `errorName`, `args`, `selector`, `raw`, `signerFailure` — alongside
  the existing `message` / `userMessage` / `contractError`. No field was removed, but
  the *text* of `message` and `userMessage` now differs for signer-layer failures and
  for reverts that previously decoded as `ReadableText`. Branch on `errorName`, not on
  message wording.

## [Unreleased]

## [1.0.0](https://github.com/PracticalParticle/Bloxchain-Protocol/releases/tag/sdk-v1.0.0) - 2026-06-03

First **stable** documented release on npm (`latest`). TypeScript SDK for Bloxchain contract interaction (Viem).

**Peer dependency:** `@bloxchain/contracts` `^1.0.0`.

### Added

- add CannotModifyProtected error to ABI files ([38c7be9](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/38c7be97264784c1343c2685c18381c8417cf29d))
- add DefinitionNotIDefinition error handling to TypeScript utilities ([31aeca5](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/31aeca54b1cabc76741f4ccb18141b97fef24405))
- add deployment configurations ([2fd432b](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/2fd432bd4dbfdda3fcadcc0c6b544f759e729de8))
- add EthReceived event to ABI for logging ETH transfers ([bffa510](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/bffa5101238f55afd6899f373de84b03922e3c57))
- add getHooks function to multiple contracts for enhanced hook management ([1453fbe](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/1453fbe4dd21613aa6f40f19cadeae40eb281cb2))
- add getWalletsInRole method to BaseStateMachine for role-based wallet retrieval ([5333fac](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/5333fac91c0ebbe25967ea349f3cd89ea0f61a5b))
- add InvalidPayment error to SharedValidation and update related TypeScript interfaces ([313411c](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/313411c06cba851feb38b6428e3b6d3ce2041e33))
- add new encoding functions for role and guard management in ABI files ([55f59cf](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/55f59cf388813f3175964ec01d4dfe9e64a6dbb2))
- add new error types for meta-transaction handling and payment validation ([d3ce2a1](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/d3ce2a149efa193fc46a154c538248c5ae19e162))
- add NotInitialized error handling to SharedValidation and TypeScript SDK ([0065907](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/0065907bf160b2a2c19fbbc9fd4dd79d1e096b4b))
- add role and guard configuration action data encoders ([6db31fd](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/6db31fd99bdbf8372cd6a47c430a237035012adc))
- clarify EIP-712 signing process for meta-transactions in EngineBlox library ([6a02b97](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/6a02b97188d30a5e94694dcd516b1222af5e9e91))
- enhance encodeAddFunctionToRole to use flat parameters for ABI decoding ([2cd7e59](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/2cd7e5924a33aad3b831d167bd1767d6bb8d23f5))
- enhance error handling and test coverage in guard-controller and fuzz testing ([8754d2f](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/8754d2ff0ec8485fdce6303eea7b418ce4995c7b))
- enhance error handling in contract-errors.ts and update documentation ([dba5165](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/dba5165a054a189408a9d3d10d95f6b38fd1a394))
- enhance guard-controller and RBAC tests with improved schema handling and error reporting ([e7369e1](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/e7369e1aa3474cef19a7f70fe9851bc4927de8ef))
- enhance guard-controller tests with schema pre-checks and improved error handling ([b298043](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/b298043b14de723dfdb9266ffade47891810c271))
- enhance ownership transfer logic and documentation in SecureOwnable contract ([b6ac4bb](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/b6ac4bbe9b360a7d2c51d84b6bafdebd99fb81b2))
- enhance payment validation and documentation in transaction handling ([06a9ee1](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/06a9ee19089fb190ea0191714a870616facb33a4))
- enhance README and test configurations for improved clarity and consistency ([4dca1db](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/4dca1db4c2834b5acce747f5d815f366ad801f8c))
- enhance typed-data signing validation in MetaTransactionSigner ([c617c59](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/c617c5939ff816a514474642be9f83d9049a4b32))
- expand error handling in contract-errors.ts with new error types ([ffc93ea](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/ffc93ead69a5633f20adaca9ac3e5136f9d14ea5))
- implement meta-transaction handler validation in BaseStateMachine ([5b2c8bf](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/5b2c8bfded5c5525ed8d15f80bf4f19f1cf7c53c))
- integrate definition contract calls for execution parameters ([cba4efe](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/cba4efe85d33b1ecd3a957720df5b9ecad96aa8d))
- introduce bounded returndata handling in EngineBlox library ([af9ab57](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/af9ab57a2d51f497185bd9a9ac6f7532b05b2717))
- introduce ContractFunctionMustBeProtected error for enhanced function protection ([e04a672](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/e04a6723ccebe499a23715432510032a447aa5db))
- introduce CONTROLLER_CONFIG_OPERATION and enhance GuardController functionality ([4eef1c8](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/4eef1c89226ea2d969b71ba6d88d2587434966d3))
- introduce executeWithPayment function for enhanced transaction handling ([719c9f1](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/719c9f1d97a8a53c73db9b7f15a52050dfb5fc44))
- refine EIP-712 message hashing for meta-transactions in EngineBlox library ([3f27b9e](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/3f27b9e0e51c4ce2662510233e5189a4b0f55975))
- standardize EIP-712 type hashes and signing process in EngineBlox library ([d79d293](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/d79d293eb0dbae775e7223f1d87a8c9845015c66))
- update deployment scripts and add new wallet creation functionality ([0e54b06](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/0e54b0635f794fd707ebff186c5ac7fc4beafafd))
- update EngineBlox ABI and GuardController definitions for new payment selectors ([7658827](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/76588270597593c0a024d99a7ee5f6e6ad969da3))
- update transaction handling to return txId across multiple contracts ([9fb529f](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/9fb529f192bc93c3b61bf034570e76cf5152ee14))

### Fixed

- add validation for non-negative gas limit in BaseStateMachine ([124ec65](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/124ec654801054929f5badd2e8a4380a0b5b7020))
- correct chainId assignment in MetaTransactionSigner class ([fe3bb37](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/fe3bb379ba7a75255ad3fa15482f87204d3b6119))
- enhance gas option type handling in TransactionOptions interface ([8553caf](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/8553cafebb254d20799046074c4dba5f43f551ab))
- improve gas limit handling in BaseStateMachine ([3e475ee](https://github.com/PracticalParticle/Bloxchain-Protocol/commit/3e475eed0bfe7eb998bc89a3cef1a3c27ffea89b))

### Note

Prior `1.0.0-alpha.N` publishes were experimental and are not listed in this changelog.
