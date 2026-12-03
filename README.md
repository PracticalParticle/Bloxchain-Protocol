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

- **Who may act** is a role on the account, not a key you hope stays safe. Requesting, approving, signing and submitting are separate steps you grant separately.
- **Where funds can go** is an on-chain allowlist of **call targets** per function — not of transfer recipients. A call to an unlisted contract reverts, whatever was signed. Native transfers may name any non-zero payee; ERC-20 `transfer` is gated on the **token contract**, not the `to` encoded in the call.
- **What must wait** is a time lock with a cancel window, set per account and enforced by the contract.

The same rules hold for people, services and AI agents: an automated signer gets exactly the steps you grant it and nothing more.

### Pick a path

| I am… | Start here |
|-------|------------|
| Deploying a governed account | [Deploy a governed account](#deploy-a-governed-account) · [supported networks](#official-createx-catalog) |
| Building from code, starting from nothing | [Your first governed action from code](https://docs.bloxchain.app/get-started/sdk-first-governed-action): mint, configure, one allowed and one rejected action |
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

Pick a network by number and follow the prompts. The script can mint a new address or a deterministic one, prints the predicted address before sending, and waits for **yes** before it broadcasts.

Put the signing key in a gitignored `.env.deployment` as `DEPLOY_PRIVATE_KEY`. `DEPLOY_RPC_URL` is optional. A key typed at the prompt is visible and can be stored in shell history, so the env file is the recommended local path.

3. **Developer, non-interactive.** `CREATE_ACCOUNT_USE_DEFAULTS=1 npm run create-account` reads deployment settings from `.env.deployment`.

Full flags, deterministic mint details, and deployment notes: [Getting started](./docs/getting-started.md) · [Account pattern](./docs/account-pattern.md) · [shared addresses](#official-createx-catalog).

`create-account` mints BasicAccount only. The example **TestAccount** template and **CopyBlox** factory have no published address; compile and deploy your own copy for lab work ([Getting Started §10](./docs/getting-started.md#10-example-contracts-self-deploy)).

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

**Composition:** EngineBlox → BaseStateMachine → optional SecureOwnable / RuntimeRBAC / GuardController → Account.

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

Every row below runs on the same official **BasicAccount**, minted by **BasicFactory**. What differs is the roles, allowlists and time lock you configure.

| I want to build… | In plain terms | Guide |
|------------------|----------------|-------|
| Governed smart account | One account, separate owner, broadcaster and recovery | [`BasicAccount`](./contracts/account/BasicAccount.sol) · [`BasicFactory`](./contracts/factory/BasicFactory.sol) · `create-account` |
| Team treasury | A requester proposes, an approver reviews, within the allowlists you configure | [Team treasury](https://docs.bloxchain.app/guides/team-treasury) |
| Agent with bounded rights | An agent key signs requests in a narrow role; people approve and submit | [Approve with an agent's help](https://docs.bloxchain.app/guides/agent-assisted-requests) |
| Governed calls to other contracts | The account calls only allowlisted contracts and functions | [Allowlisted contract calls](https://docs.bloxchain.app/guides/contract-calls) |

To learn the building blocks in isolation, see the teaching samples under [`contracts/examples/`](./contracts/examples/) ([README](./contracts/examples/README.md)): lab references only, outside the core audit, never for live value.

## Integrate with the SDK

Install the current major (**2**) of both packages and lock the versions you test. Major 2 matches today's official deployments (catalog `createx-v1.1.0`); an older major does not. The catalog file ships in `@bloxchain/contracts`.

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
  assertNetworkIsOfficial,
  getOfficialBasicMint,
  basicFactorySendGasLimit,
} from '@bloxchain/sdk';

const network = resolveOfficialNetwork(official, chainId);
assertNetworkIsOfficial(network);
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
if (!account) throw new Error('no BloxCloned event in the mint receipt');

const secureOwnable = new SecureOwnable(publicClient, walletClient, account, chain);
await secureOwnable.owner();
await secureOwnable.getTimeLockPeriodSec();
```

To use an account you already deployed with [bloxchain.app](https://bloxchain.app) or `npm run create-account`, skip the mint and pass that address to `SecureOwnable`.

**A fresh account refuses everything.** Before the first governed call, whitelist the target (guard batch) **and** grant the roles their steps (role batch): a whitelist is not a permission. `flowReadiness` checks both in one read and names what is missing. Walkthrough: [Your first governed action from code](https://docs.bloxchain.app/get-started/sdk-first-governed-action) · reference: [Getting started §3](./docs/getting-started.md#3-first-governed-action-one-allowed-one-rejected) · runnable: `npm run provision:account`.

> **Signed paths skip the time lock.** A meta-transaction that requests and approves in one signature executes immediately. Give an automated signer (agent or bot) a narrow role and a tight allowlist, or keep it on the time-locked path so a person can cancel.

[Provisioning an account](./docs/getting-started.md#1-the-official-factory-basicfactory--basicaccount) (including the deterministic mint) · [Meta-transactions](./docs/meta-transactions.md) · [Examples](./docs/examples-basic.md) · [Five things the revert will teach you](./docs/five-things-the-revert-will-teach-you.md)

## Deployments

### Official CreateX catalog

Integrators mint with **BasicFactory** → **BasicAccount**. Each supported network declares which CreateX catalog it uses in [`official-deployed-addresses.json`](./official-deployed-addresses.json) (format `bloxchain-official-addresses/2`, ships with `@bloxchain/contracts`). Addresses are identical across networks that share the same catalog id; they differ across catalog versions (current `createx-v1.1.0` vs archived `createx-v1`).

Bloxchain supports **10 live networks** and **6 testnets**. All networks in the tables below currently declare catalog **`createx-v1.1.0`**.

### Shared catalog addresses (`createx-v1.1.0`)

Same address on every network that declares `createx-v1.1.0` (all networks listed below). Explorer links use Ethereum mainnet.

| Contract | Address |
|----------|---------|
| EngineBlox | [`0x3500b5A7B73d691b32Cec7BB7346DC16E78808a3`](https://etherscan.io/address/0x3500b5A7B73d691b32Cec7BB7346DC16E78808a3) |
| SecureOwnableDefinitions | [`0x45Daf8A1ad56F9D6095Df38E562DDDcDBc2652e7`](https://etherscan.io/address/0x45Daf8A1ad56F9D6095Df38E562DDDcDBc2652e7) |
| RuntimeRBACDefinitions | [`0xeBF95EA80E5A5576f49b1458bAbbe5694E01C895`](https://etherscan.io/address/0xeBF95EA80E5A5576f49b1458bAbbe5694E01C895) |
| GuardControllerDefinitions | [`0xC3978841885f8C6f7B408B7264C63842d66D0b2C`](https://etherscan.io/address/0xC3978841885f8C6f7B408B7264C63842d66D0b2C) |
| BasicAccount | [`0xcD82b509a099B69e612eBC8c20bBe9f900b17402`](https://etherscan.io/address/0xcD82b509a099B69e612eBC8c20bBe9f900b17402) |
| BasicFactory | [`0xd0B7fb73518a6F02A06213c909EcB9F410C48Da8`](https://etherscan.io/address/0xd0B7fb73518a6F02A06213c909EcB9F410C48Da8) |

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

Some networks need a higher mint gas limit than the catalog default (16,777,216). Per-network `sendWithGasLimit` values live in [`official-deployed-addresses.json`](./official-deployed-addresses.json) (for example Polygon PoS 20,000,000; Arbitrum One / Arbitrum Sepolia / Monad 25,000,000). `create-account` uses the declared limit for that network.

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

### Example contracts

Contracts under [`contracts/examples/`](./contracts/examples/) (for example the `TestAccount` template and the `CopyBlox` factory) are teaching samples. They are not in the catalog above and not in `@bloxchain/contracts`. Compile and deploy your own copy if you need one for lab work.

### Other networks

A private chain, or a public chain that is not in the tables above, is outside the supported catalog. You can deploy the contracts from this repository onto that chain yourself and point your integration at the addresses you deployed. A local deploy does not add that chain to the published catalog. Record the addresses in your own project.

## Security

- **Audit scope:** [`contracts/core/`](./contracts/core/) — [Nethermind NM_0828](./audits/nethermind/Nethermind-Bloxchain-Core-NM_0828.pdf) · [AUDIT.md](./contracts/core/AUDIT.md). Examples under `contracts/examples/` (including TestAccount and CopyBlox) are out of scope and not for production.
- **Reporting:** [SECURITY.md](./SECURITY.md) only.
- **Model notes:** Direct approval can enforce a delay. Meta-transaction approval separates signing from submission and does **not** inherit that delay. See [WHITEPAPER.md](./WHITEPAPER.md#33-direct-delay-and-meta-authorization-are-different-policies).

<details>
<summary><strong>FAQ — organizations</strong></summary>

**What is Bloxchain in one sentence?**
Programmable governance for secure blockchain execution — an open-source protocol for governed accounts and on-chain application infrastructure, with the same on-chain rules as the optional hosted app. Prefer video? [Watch overview (~2 min)](https://www.youtube.com/watch?v=mQFC_rRirQY).

**How do sensitive operations work?**
Typical sensitive work follows **request → on hold → review → approve or cancel**: during the hold the team can review and cancel; approve after the wait. Who may request, approve, or cancel, and what may run (including where funds can go), are set on the account. Pending or signed work under the account can be reviewed and stopped before it settles — by a wait, by who must sign or submit, or both; **not every action uses the same window**.

**Can we deploy a governed account on mainnet?**
Yes. On every [supported network](#official-createx-catalog) that declares the current catalog (`createx-v1.1.0`), BasicFactory and BasicAccount keep the shared addresses in the table above — including Ethereum mainnet. Confirm the network’s catalog in [`official-deployed-addresses.json`](./official-deployed-addresses.json).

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
npm run test:foundry:fuzz        # fuzz and invariant suites, see test/foundry/docs/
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
