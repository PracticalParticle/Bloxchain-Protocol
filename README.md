<p align="center">
  <img src="./docs/assets/logo-lockup-dark.svg" alt="Bloxchain" width="100%">
</p>

<p align="center">
  <a href="https://opensource.org/licenses/MPL-2.0"><img src="https://img.shields.io/badge/License-MPL--2.0-blue.svg" alt="License: MPL-2.0"></a>
  <a href="./audits/nethermind/Nethermind-Bloxchain-Core-NM_0828.pdf"><img src="./docs/assets/badge-audit-nethermind.svg" alt="Audited by Nethermind"></a>
  <a href="https://scorecard.dev/viewer/?uri=github.com/PracticalParticle/Bloxchain-Protocol"><img src="https://api.scorecard.dev/projects/github.com/PracticalParticle/Bloxchain-Protocol/badge" alt="OpenSSF Scorecard"></a>
  <a href="https://www.npmjs.com/package/@bloxchain/sdk"><img src="https://img.shields.io/npm/v/@bloxchain/sdk.svg" alt="npm"></a>
  <a href="https://github.com/PracticalParticle/Bloxchain-Protocol/actions/workflows/particle-ci.yml"><img src="https://github.com/PracticalParticle/Bloxchain-Protocol/actions/workflows/particle-ci.yml/badge.svg" alt="CI"></a>
  <a href="https://docs.bloxchain.app"><img src="https://img.shields.io/badge/docs-bloxchain.app-yellow" alt="Docs"></a>
  <a href="#official-createx-catalog"><img src="https://img.shields.io/badge/CreateX-10_live_%2B_6_testnets-purple.svg" alt="CreateX catalog: 10 live and 6 testnets"></a>
</p>

# Bloxchain Protocol

**Programmable governance for secure blockchain execution.**

Open-source composable framework for building governed accounts and infrastructure for on-chain applications.

Enforce who may act, where funds can go, and which actions must wait for review instead of finishing right away — without building that governance layer from scratch.

## Why Bloxchain

Pick a path:

| I am… | Start here |
|-------|------------|
| Deploying a governed account | [Deploy a governed account](#deploy-a-governed-account) · [supported networks](#official-createx-catalog) |
| Integrating from a product (TypeScript) | [Integrate with the SDK](#integrate-with-the-sdk) · [Getting started](./docs/getting-started.md) |
| Building smart contracts (Solidity) | [What you can build](#what-you-can-build) · [`@bloxchain/contracts`](https://www.npmjs.com/package/@bloxchain/contracts) |
| Reviewing security | [Nethermind report](./audits/nethermind/) · [AUDIT.md](./contracts/core/AUDIT.md) · [Architecture](#architecture) |
| Evaluating for an organization | [Watch overview](https://www.youtube.com/watch?v=mQFC_rRirQY) · [docs.bloxchain.app](https://docs.bloxchain.app) · [Particle CS](https://particlecs.com/) |

The optional hosted app ([bloxchain.app](https://bloxchain.app)) uses the same on-chain rules. The open protocol does not require it.

<p align="center">
  <a href="https://www.youtube.com/watch?v=mQFC_rRirQY"><img src="https://img.youtube.com/vi/mQFC_rRirQY/hqdefault.jpg" alt="Watch: What is Bloxchain (overview)" width="480"></a>
</p>

<p align="center">
  <a href="https://www.youtube.com/watch?v=mQFC_rRirQY"><strong>Watch overview (~2 min)</strong></a> — signing starts a process; the account enforces the rules on-chain.
</p>

## Quick start
### Deploy a governed account

Deploy a **governed account** (ownership, roles, and execution rules) on any [supported network](#official-createx-catalog). **BasicFactory** mints **BasicAccount**. The time-lock is **1 to 90 days** (default 1 day).

1. **Safest.** Use [bloxchain.app](https://bloxchain.app). Your wallet confirms the transaction. This script never sees a private key.
2. **Guided, on your machine.** From a clone of this repository:

```bash
npm run create-account
```

Pick a network by number. The chain id comes from that list. Each later question explains itself: who may submit approved operations, who may start an ownership transfer, how many days a direct approval waits, and whether the account address is new or deterministic. A deterministic address uses an index and a 32-byte salt. The same key, index, and salt land on the same address on every supported network. The script prints that address and waits for **yes** before it sends.

Put the signing key in a gitignored `.env.deployment` as `DEPLOY_PRIVATE_KEY` only. That is the recommended local method. A key typed at the prompt is visible and can be stored in shell history. The key pays the fee and becomes the owner. Use a key that holds only the fee for this deployment. `DEPLOY_RPC_URL` is optional. It is used only when it is a node for the network you picked. Otherwise the script uses a built-in public connection, or asks for a node URL.

3. **Developer, non-interactive.** `CREATE_ACCOUNT_USE_DEFAULTS=1 npm run create-account` reads `DEPLOY_PRIVATE_KEY`, `DEPLOY_RPC_URL`, and `DEPLOY_NETWORK_NAME` from `.env.deployment`. Time-lock stays in seconds (`BLOX_TIMELOCK_SECONDS`). Deterministic: add `CREATE_ACCOUNT_DETERMINISTIC=1` (`CREATE_ACCOUNT_INDEX` and `CREATE_ACCOUNT_SALT` optional).

See [Account pattern](./docs/account-pattern.md) · [shared addresses](#official-createx-catalog).

The 1-second **AccountBlox** template and **CopyBlox** stay out of the guided menu. Developers on Sepolia can set `CREATE_ACCOUNT_EXPERIMENTAL=1` (with `DEPLOY_NETWORK_NAME=sepolia` when running non-interactive). That path is outside the audited core and **must not** be used in production (open factory: any owner, caller-chosen recovery; see [Getting Started §10](./docs/getting-started.md#10-experimental-copyblox--accountblox-on-sepolia)).

### Build smart contracts

**Package consumption** (Node.js **>=18.20.5**):

```bash
npm install @bloxchain/contracts
```

**Build from this repository** (Node.js **>=22.12.0**):

```bash
git clone https://github.com/PracticalParticle/Bloxchain-Protocol.git
cd Bloxchain-Protocol
npm install
npm run compile:foundry
npm run test:foundry
```

For live deployments, pin exact package versions and use the official mint path. [VERSIONING](./docs/VERSIONING.md).

## Architecture

A shared on-chain rules engine holds operation state. Optional ownership, roles, and execution controls compose into a full **governed account**. Most apps use a **subset**. **BasicFactory** mints **BasicAccount**. Teaching samples under `contracts/examples/` are learning evidence only — not for live value.

<p align="center">
  <img src="./docs/assets/protocol-composition-dark.svg" alt="How the protocol fits together: shared rules engine, on-chain state, optional ownership roles and guards, full governed account, and educational sample applications" width="920">
</p>

Full diagrams: [Architecture](./docs/bloxchain-architecture.md) · [State machine](./docs/state-machine-engine.md) · [Technical overview](./TECHNICAL_OVERVIEW.md) · [Account pattern](./docs/account-pattern.md)

<details>
<summary><strong>Named components and composition</strong></summary>

**Composition:** EngineBlox → BaseStateMachine → optional SecureOwnable / RuntimeRBAC / GuardController → Account. Most apps use a subset. BasicFactory mints BasicAccount. Teaching samples (vaults, payments, tokens, Safe) under `contracts/examples/` sit below Account as learning evidence — not for live value.

```mermaid
graph TB
  EB["EngineBlox"]
  BSM["BaseStateMachine"]
  SO["SecureOwnable"]
  RBAC["RuntimeRBAC"]
  GC["GuardController"]
  ACC["Account"]
  EB --> BSM
  BSM --> SO
  BSM --> RBAC
  BSM --> GC
  SO --> ACC
  RBAC --> ACC
  GC --> ACC
```

</details>

<details>
<summary><strong>Architecture guarantees (protocol engineers)</strong></summary>

The audited core (`contracts/core/`) is a **library architecture**, not a single monolithic app:

1. **Single mutation surface.** `SecureOperationState` is mutated only by **EngineBlox** (linked via `DELEGATECALL`).
2. **Distinct authorization actions.** Direct approval can enforce a delay. Meta-transaction approval separates signing from submission and does not inherit that delay. Effective separation depends on wallet-to-role assignments.
3. **Defense in depth.** Redundant gates on handler vs execution selectors, permissions, and tx status run before external calls.

</details>

## What you can build

Compose only what you need. The Account pattern wires ownership, roles, and execution controls. Most apps use a **subset**. See [Account pattern](./docs/account-pattern.md) and [State abstraction vs account abstraction](./docs/state-abstraction-vs-account-abstraction.md).

| I want to build… | In plain terms | Path |
|------------------|----------------|------|
| Governed smart account / treasury | Full account stack with roles and execution rules | [`BasicAccount`](./contracts/account/BasicAccount.sol) · [`BasicFactory`](./contracts/factory/BasicFactory.sol) · `create-account` |

Live mint is **BasicFactory → BasicAccount** (or your own reviewed extension).

For a deeper look at Protocol capabilities and use cases, see the educational samples under [`contracts/examples/`](./contracts/examples/) ([README](./contracts/examples/README.md)). They are teaching references for local and lab learning — **not** ready products, **outside** the Nethermind core audit, and **must not** be used to hold value on live networks.

## Integrate with the SDK

Pin exact versions. The catalog file ships in `@bloxchain/contracts`.

```bash
npm install @bloxchain/sdk @bloxchain/contracts viem
```

A BasicAccount clone is one address. Point `SecureOwnable`, `RuntimeRBAC`, and `GuardController` at it. There is no separate BasicAccount client. Create the viem `publicClient`, `walletClient`, and `chain` as in [Getting started](./docs/getting-started.md#2-initialize-clients).

```typescript
import official from '@bloxchain/contracts/official-deployed-addresses.json' with { type: 'json' };
import {
  BasicFactory,
  SecureOwnable,
  resolveOfficialNetwork,
  getOfficialBasicMint,
  basicFactorySendGasLimit,
} from '@bloxchain/sdk';

const network = resolveOfficialNetwork(official, chainId);
const { factory: factoryAddress } = getOfficialBasicMint(network);

const factory = new BasicFactory(
  publicClient,
  walletClient,
  factoryAddress,
  chain,
  basicFactorySendGasLimit(network)
);
const minted = await factory.cloneBlox(
  {
    initialOwner: ownerAddress,
    broadcaster: broadcasterAddress,
    recovery: recoveryAddress,
    timeLockPeriodSec: 86_400n, // 1 day; allowed range is 1 to 90 days
  },
  { from: ownerAddress }, // must equal initialOwner
);
const account = factory.cloneAddressFromReceipt(await minted.wait());

const secureOwnable = new SecureOwnable(publicClient, walletClient, account, chain);
await secureOwnable.owner();
await secureOwnable.getTimeLockPeriodSec();
```

To use an account you already deployed with [bloxchain.app](https://bloxchain.app) or `npm run create-account`, skip the mint and pass that address to `SecureOwnable`.

[Provisioning an account](./docs/getting-started.md#1-the-official-factory-basicfactory--basicaccount) (including the deterministic mint) · [Meta-transactions](./docs/meta-transactions.md) · [Examples](./docs/examples-basic.md)

## Deployments

### Official CreateX catalog

Integrators mint with **BasicFactory** → **BasicAccount**. CreateX salts and `bytecodeHash none` make the six infrastructure addresses **identical on every supported network** below. Machine-readable source (ships with `@bloxchain/contracts`): [`official-deployed-addresses.json`](./official-deployed-addresses.json) (format `bloxchain-official-addresses/2`).

Bloxchain supports **10 live networks** and **6 testnets**. The six infrastructure addresses are the same on every one of them.

### Shared catalog addresses

Same address on every network in the tables below. Explorer links use Ethereum mainnet.

| Contract | Address |
|----------|---------|
| EngineBlox | [`0xb1fde79830ee7f748022922d07b3f19042ee6526`](https://etherscan.io/address/0xb1fde79830ee7f748022922d07b3f19042ee6526) |
| SecureOwnableDefinitions | [`0xeb6ca70bb64d1f87bb708460868c9b19f6987ed6`](https://etherscan.io/address/0xeb6ca70bb64d1f87bb708460868c9b19f6987ed6) |
| RuntimeRBACDefinitions | [`0x55ff61c065025e4a521532f1366981805230f988`](https://etherscan.io/address/0x55ff61c065025e4a521532f1366981805230f988) |
| GuardControllerDefinitions | [`0x8e8f6c8a11161214fdf04c702981bcd8b78f2fe0`](https://etherscan.io/address/0x8e8f6c8a11161214fdf04c702981bcd8b78f2fe0) |
| BasicAccount | [`0x234c0a76399456832a74fb29de3c78d13c22e182`](https://etherscan.io/address/0x234c0a76399456832a74fb29de3c78d13c22e182) |
| BasicFactory | [`0x6b6e4fb86ab52728d983d1a316ad9d8b48513215`](https://etherscan.io/address/0x6b6e4fb86ab52728d983d1a316ad9d8b48513215) |

CreateX factory (called, never vendored): [`0xba5Ed099633D3B313e4D5F7bdc1305d3c28ba5Ed`](https://github.com/pcaversaccio/createx).

### Mainnets

| Network | Chain ID | Explorer |
|---------|---------:|----------|
| Ethereum | 1 | [etherscan.io](https://etherscan.io) |
| Base | 8453 | [basescan.org](https://basescan.org) |
| Optimism | 10 | [optimistic.etherscan.io](https://optimistic.etherscan.io) |
| Arbitrum One | 42161 | [arbiscan.io](https://arbiscan.io) |
| Polygon PoS | 137 | [polygonscan.com](https://polygonscan.com) |
| BNB Smart Chain | 56 | [bscscan.com](https://bscscan.com) |
| Avalanche C-Chain | 43114 | [snowtrace.io](https://snowtrace.io) |
| Arc | 5042 | [mainnet.arcscan.app](https://mainnet.arcscan.app) |
| Robinhood | 4663 | [explorer.chain.robinhood.com](https://explorer.chain.robinhood.com) |
| Monad | 143 | [monadscan.com](https://monadscan.com) |

Polygon PoS mints need a higher gas limit than the other networks. `create-account` sends that mint with a gas limit of 20,000,000. The other networks use 16,777,216.

### Testnets

| Network | Chain ID | Explorer |
|---------|---------:|----------|
| Sepolia | 11155111 | [sepolia.etherscan.io](https://sepolia.etherscan.io) |
| Base Sepolia | 84532 | [sepolia.basescan.org](https://sepolia.basescan.org) |
| Optimism Sepolia | 11155420 | [sepolia-optimism.etherscan.io](https://sepolia-optimism.etherscan.io) |
| Arbitrum Sepolia | 421614 | [sepolia.arbiscan.io](https://sepolia.arbiscan.io) |
| Arc Testnet | 5042002 | [testnet.arcscan.app](https://testnet.arcscan.app) |
| Robinhood Testnet | 46630 | [explorer.testnet.chain.robinhood.com](https://explorer.testnet.chain.robinhood.com) |

Polygon PoS, BNB Smart Chain, Avalanche C-Chain, and Monad are mainnet-only in this catalog.

### Experimental developer path (Sepolia)

**AccountBlox** and **CopyBlox** are example contracts for **developer / test** work on Sepolia.
**Do not use them in production.** Production mint is BasicFactory → BasicAccount.

- **AccountBlox.** Account-pattern template with a **1-second** time-lock floor.
- **CopyBlox.** Open factory that can clone any standard `IBaseStateMachine` blox (including AccountBlox) for **any** named owner, with caller-chosen recovery and timelock. That openness is intentional for lab mint-for-another-entity flows; BasicFactory is deliberately more restrictive (self-owner only). For the documented Sepolia deployment (`supports.clonesOf: false`), enumerate clones from **`BloxCloned` logs**. Use on-chain `clonesOf` only when `supports.clonesOf` is true. Either way the index is not proof of custody — verify `owner()` and recovery before funding.

**BasicAccount** uses a **1-day** floor. **BasicFactory** clones BasicAccount only. These example addresses are under `networks.sepolia.developerTools` in the JSON file. Their bytecode is **not** in `@bloxchain/contracts` artifacts. ABIs ship with `@bloxchain/sdk` (`accountBloxAbi`; raw `CopyBlox.abi.json` under `@bloxchain/sdk/abi/`). There is no CopyBlox client in the SDK. These examples are outside the Nethermind core audit. The guided `create-account` menu does not offer this path. From a Protocol checkout, set `CREATE_ACCOUNT_EXPERIMENTAL=1` and select Sepolia. Details: [Getting Started §10](./docs/getting-started.md#10-experimental-copyblox--accountblox-on-sepolia).

| Contract | Address |
|----------|---------|
| AccountBlox (experimental) | [`0x783eb64d7d5de55f6913f9cb42ef5a4c402884c0`](https://sepolia.etherscan.io/address/0x783eb64d7d5de55f6913f9cb42ef5a4c402884c0) |
| CopyBlox (experimental) | [`0x928a2bd6c13e4f48a0850d2171a8d79b29959fc7`](https://sepolia.etherscan.io/address/0x928a2bd6c13e4f48a0850d2171a8d79b29959fc7) |

### Other networks

A private chain, or a public chain that is not in the tables above, is outside the supported catalog. You can deploy the contracts from this repository onto that chain yourself and point your integration at the addresses you deployed. A local deploy does not add that chain to the published catalog. Record the addresses in your own project.

## Security

- **Audit scope:** [`contracts/core/`](./contracts/core/) — [Nethermind NM_0828](./audits/nethermind/Nethermind-Bloxchain-Core-NM_0828.pdf) · [AUDIT.md](./contracts/core/AUDIT.md). Examples are out of scope, including the Sepolia AccountBlox / CopyBlox developer path (open factory trust model is intentional; not for production).
- **Reporting:** [SECURITY.md](./SECURITY.md) only.
- **Model notes:** Direct approval can enforce a delay. Meta-transaction approval separates signing from submission and does **not** inherit that delay. See [WHITEPAPER.md](./WHITEPAPER.md#33-direct-delay-and-meta-authorization-are-different-policies).

<details>
<summary><strong>FAQ — organizations</strong></summary>

**What is Bloxchain in one sentence?**
Programmable governance for secure blockchain execution — an open-source protocol for governed accounts and on-chain application infrastructure, with the same on-chain rules as the optional hosted app. Prefer video? [Watch overview (~2 min)](https://www.youtube.com/watch?v=mQFC_rRirQY).

**How do sensitive operations work?**
Typical sensitive work follows **request → on hold → review → approve or cancel**: during the hold the team can review and cancel; approve after the wait. Who may request, approve, or cancel, and what may run (including where funds can go), are set on the account. Pending or signed work under the account can be reviewed and stopped before it settles — by a wait, by who must sign or submit, or both; **not every action uses the same window**.

**Can we deploy a governed account on mainnet?**
Yes. BasicFactory and BasicAccount each keep their own address on all [10 live networks and 6 testnets](#official-createx-catalog), including Ethereum mainnet.

**What is bloxchain.app?**
An optional hosted app for operating governed accounts in the browser. It follows the same on-chain rules as a self-hosted integration. See [docs.bloxchain.app](https://docs.bloxchain.app) and [Particle CS](https://particlecs.com/).

**What was audited?**
The protocol **core framework**. The example apps are a separate tree. [Nethermind NM_0828](./audits/nethermind/) · [AUDIT.md](./contracts/core/AUDIT.md).

</details>

<details>
<summary><strong>FAQ — developers</strong></summary>

**Is this only for smart accounts?**
Governed accounts are the integrator path. Vaults, tokens, and Safe integrations compose subsets of the core. See [what you can build](#what-you-can-build).

**How is this different from ERC-4337 / smart wallets?**
Operation-level governed workflows on-chain. [State abstraction vs account abstraction](./docs/state-abstraction-vs-account-abstraction.md).

**Are meta-transactions timelocked?**
The core meta-transaction approval path does not apply the direct-approval delay. Direct approval enforces `releaseTime`. Meta approval uses separately permissioned signing and submission. See the [technical paper](./WHITEPAPER.md#33-direct-delay-and-meta-authorization-are-different-policies).

**How is this different from OpenZeppelin AccessControl + Timelock?**
Unified transaction lifecycle (request, approve, sign, execute), guarded external execution, function schemas, and a single audited **EngineBlox** state machine.

**Can I contribute to `contracts/core/` or open a pull request?**
Feedback via [Issues](https://github.com/PracticalParticle/Bloxchain-Protocol/issues) and [Discussions](https://github.com/PracticalParticle/Bloxchain-Protocol/discussions). Particle builds and merges, including the audited core. Fork freely under MPL. Unsolicited PRs are closed automatically; a maintainer can invite a patch (`maintainer-invited`). See [CONTRIBUTING.md](./CONTRIBUTING.md#contribution-policy).

</details>

## Documentation

| Topic | Link |
|-------|------|
| Public docs | [docs.bloxchain.app](https://docs.bloxchain.app) |
| Protocol technical thesis | [WHITEPAPER.md](./WHITEPAPER.md) |
| Account pattern | [docs/account-pattern.md](./docs/account-pattern.md) |
| Getting started (SDK) | [docs/getting-started.md](./docs/getting-started.md) |
| API reference | [docs/api-reference.md](./docs/api-reference.md) |
| Core audit policy | [contracts/core/AUDIT.md](./contracts/core/AUDIT.md) |

## Development

```bash
npm run compile:foundry          # add :size for 24KB check
npm run build:artifacts          # publishable artifacts (ABI + bytecode) into artifacts/
npm run verify:package-consumption   # packed @bloxchain/contracts installs with artifacts + addresses
npm run validate:official-addresses  # schema-check the published address file
npm run provision:account -- --offline   # reference provisioner, no chain needed
npm run test:foundry
npm run test:foundry:fuzz        # 37 suites, 309 tests — see test/foundry/docs/
npm run test:e2e                 # SDK sanity on remote_evm
npm run docgen
```

See [CONTRIBUTING.md](./CONTRIBUTING.md) for the full command matrix.

## Contributing

**Feedback via Issues and Discussions. Particle builds and merges. Fork freely under MPL. Unsolicited PRs are closed.**

- **Feedback:** bugs and actionable requests → [Issues](https://github.com/PracticalParticle/Bloxchain-Protocol/issues); questions and ideas → [Discussions](https://github.com/PracticalParticle/Bloxchain-Protocol/discussions). Best-effort triage, no SLA.
- **Pull requests:** opened by the Particle CS team, or by invitation (`maintainer-invited` label). Unsolicited fork PRs are closed automatically. The audited core (`contracts/core/`) is maintained by Particle CS only.
- **Security:** [SECURITY.md](./SECURITY.md) only.

Policy, invite path, and DCO sign-off for commits that land: [CONTRIBUTING.md](./CONTRIBUTING.md#contribution-policy). [Code of Conduct](./CODE_OF_CONDUCT.md).

## License

**MPL-2.0.** [LICENSE](./LICENSE). `contracts/examples/` use per-file licenses (typically MIT).

## Support

[GitHub Issues](https://github.com/PracticalParticle/Bloxchain-Protocol/issues) · [Discussions](https://github.com/PracticalParticle/Bloxchain-Protocol/discussions) · [Particle CS](https://particlecs.com/)

<details>
<summary><strong>Star History</strong></summary>

[![Star History Chart](https://api.star-history.com/svg?repos=PracticalParticle/Bloxchain-Protocol&type=Date)](https://star-history.com/#PracticalParticle/Bloxchain-Protocol&Date)

</details>

---

Created by [Particle Crypto Security](https://particlecs.com/) · Copyright © 2026 Particle Crypto Security
