# Getting Started with Bloxchain – Account Pattern

This guide shows the **simplest way** to start using the Bloxchain protocol: by connecting to an **Account‑based contract** that already combines all core components (`SecureOwnable`, `RuntimeRBAC`, `GuardController`) behind a single address.

For a deeper explanation of the pattern itself, see the [Account Pattern doc](./account-pattern.md).

## 📋 **Prerequisites**

- Node.js 18.20.5+ (package consumption; building this repository needs 22.12+)
- TypeScript 5.3+ (JSON import attributes: `import ... with { type: 'json' }`)
- npm or yarn
- Basic knowledge of Ethereum and smart contracts

Pin **`@bloxchain/sdk`** and optionally **`@bloxchain/contracts`** to exact versions in production. See [Versioning & releases](./VERSIONING.md) for how npm semver relates to on-chain `EngineBlox.VERSION`.

## 🚀 **Installation**

```bash
npm install @bloxchain/contracts @bloxchain/sdk viem

# Or with yarn
yarn add @bloxchain/contracts @bloxchain/sdk viem
```

> **ESM only.** `@bloxchain/sdk` is a native ES module (`"type": "module"`) with no CommonJS
> build: `import { ... } from '@bloxchain/sdk'` works, `require('@bloxchain/sdk')` does not. In a
> CommonJS project, load it with `await import('@bloxchain/sdk')` or switch the package to ESM.
> The entry point is the package root (`@bloxchain/sdk`, plus `@bloxchain/sdk/abi` for ABIs);
> there is no `@bloxchain/sdk/typescript` path.

Those two packages are enough to operate an account, and to **create** one on a network that
declares the official factory. You do not need to clone or compile this repository:

| Package | What you get |
|---------|--------------|
| `@bloxchain/sdk` | Typed wrappers (including the official `BasicFactory` client), every ABI (`BasicFactory`, `BasicAccount`, …), encoders, meta-transaction signing, the account shape gate |
| `@bloxchain/contracts` | `artifacts/*.json` (ABI **and** bytecode, link references, compiler settings) for BasicAccount, BasicFactory, EngineBlox and definition libraries; `official-deployed-addresses.json`; Solidity under `core/`, `account/`, and `factory/` |

The **official mint is `BasicFactory` → `BasicAccount`**. `CopyBlox` and `TestAccount` are
teaching samples under `contracts/examples/`: not in the npm package and not in the official
address catalog. See [Provisioning an account](#-provisioning-an-account-from-npm-alone) and
[§10](#10-example-contracts-self-deploy).

```typescript
// Official mint ABIs ship with the SDK
import { basicFactoryAbi, basicAccountAbi } from '@bloxchain/sdk/abi';
// Compiled artifacts, no solc in your build
import engine from '@bloxchain/contracts/artifacts/EngineBlox.json' with { type: 'json' };
import official from '@bloxchain/contracts/official-deployed-addresses.json' with { type: 'json' };
```

`artifacts/manifest.json` records a sha256 per artifact plus the compiler configuration
they were built with, so you can pin what you consumed.

## 🔧 **Basic Setup (Account-Based Contract)**

### 1. **Import Required Dependencies**

```typescript
import {
  SecureOwnable,
  RuntimeRBAC,
  GuardController,
} from '@bloxchain/sdk';
import { createPublicClient, createWalletClient, http } from 'viem';
import { sepolia } from 'viem/chains';
import { privateKeyToAccount } from 'viem/accounts';
```

### 2. **Initialize Clients**

```typescript
const rpcUrl = process.env.RPC_URL!;           // e.g. https://sepolia.infura.io/v3/...
const privateKey = process.env.PRIVATE_KEY!;   // never hardcode; use env vars

const account = privateKeyToAccount(privateKey);

// Public client for reads
const publicClient = createPublicClient({
  chain: sepolia,
  transport: http(rpcUrl),
});

// Wallet client for writes
const walletClient = createWalletClient({
  account,
  chain: sepolia,
  transport: http(rpcUrl),
});
```

### 3. **Connect to an Account-Based Contract**

Point the wrappers at an account you own: a `BasicAccount` clone minted through the official
`BasicFactory` (see [Provisioning an account](#-provisioning-an-account-from-npm-alone)). Gate the address with `assertOwnedAccount`
first. Never operate a template or implementation address as an account.

```typescript
import { assertOwnedAccount } from '@bloxchain/sdk';

const accountAddress = '0x...'; // your clone
await assertOwnedAccount(publicClient, accountAddress, account.address);

// All three wrappers point to the SAME address
const secureOwnable = new SecureOwnable(publicClient, walletClient, accountAddress, sepolia);
const runtimeRBAC = new RuntimeRBAC(publicClient, walletClient, accountAddress, sepolia);
const guardController = new GuardController(publicClient, walletClient, accountAddress, sepolia);
```

#### Read-only clients (`readAs`)

A dashboard, indexer or agent that only **reads** has no wallet, but most account views are
role-gated (`getWalletRoles`, `getActiveRolePermissions`, `getTransaction`,
`getFunctionWhitelistTargets`, ...). Without a sender the node calls them from `address(0)` and
the account reverts `NoPermission(0x0)`. Name a role holder as the read sender instead:

```typescript
import { RuntimeRBAC, GuardController } from '@bloxchain/sdk';

const ownerAddress = '0x...'; // any wallet that holds a role on the account

// No wallet client: reads go out as eth_call { from: ownerAddress }
const reader = new RuntimeRBAC(publicClient, undefined, accountAddress, sepolia, ownerAddress);
const roles = await reader.getWalletRoles(ownerAddress);

// The same for the guard views; or set it later / per call
const guardReader = new GuardController(publicClient, undefined, accountAddress, sepolia);
guardReader.setReadSender(ownerAddress);
const targets = await guardReader.getFunctionWhitelistTargets('0xa9059cbb');
```

`readAs` only picks the `from` of an `eth_call`: it grants nothing, signs nothing and cannot write.
Keeping the views role-gated is deliberate; the reader must name a real role holder. See
[Integrator checklist §3](./integrator-checklist.md#3-a-read-only-client-needs-a-readas-sender).

Resolve published addresses (libraries, and the official factory once declared) from
`official-deployed-addresses.json`, which ships with `@bloxchain/contracts`. Do not use the
git-ignored lab file `deployed-addresses.json` for public setup.

### Definition library addresses (public testnets)

Integrators need deployed **definition libraries** for execution-param helpers
(`updateRecoveryExecutionParams`, batch encoders, schema refresh).

**Read them from `official-deployed-addresses.json`**, which ships with
`@bloxchain/contracts` and holds the addresses a human release owner has declared official,
per network:

```typescript
import official from '@bloxchain/contracts/official-deployed-addresses.json' with { type: 'json' };
import { resolveOfficialNetwork, getOfficialAddress } from '@bloxchain/sdk';

const sepolia = resolveOfficialNetwork(official, 11155111);
const gcd = getOfficialAddress(sepolia, 'GuardControllerDefinitions');
const rbd = getOfficialAddress(sepolia, 'RuntimeRBACDefinitions');
const sod = getOfficialAddress(sepolia, 'SecureOwnableDefinitions');
```

`getOfficialAddress` throws rather than returning null for a contract that is not declared
on that network, because quietly falling back to some other address is the failure this
file exists to prevent.

> **`official-deployed-addresses.json` is not `deployed-addresses.json`.** The deployment
> scripts in this repository write `deployed-addresses.json` for whatever network they were
> pointed at, including local and lab chains. It is git-ignored, it is never published, and
> it is not a source of truth for an integrator. Only the official file is.

For local protocol development against `deployed-addresses.json`, the keys map to env vars:

| `deployed-addresses.json` key | Env variable |
|-------------------------------|--------------|
| `SecureOwnableDefinitions` | `SECURE_OWNABLE_DEFINITIONS_ADDRESS` |
| `RuntimeRBACDefinitions` | `RUNTIME_RBAC_DEFINITIONS_ADDRESS` |
| `GuardControllerDefinitions` | `GUARD_CONTROLLER_DEFINITIONS_ADDRESS` |
| `GuardControllerDefinitions` | `DEFINITION_CONTRACT_ADDRESS` (alias for single schema-refresh address) |

Pass either source's addresses to SDK helpers such as
`updateRecoveryExecutionParams(client, sod, newRecovery)`.

---

## 🏗 **Provisioning an account from npm alone**

The official mint is **`BasicFactory` → `BasicAccount`**. It needs
`@bloxchain/sdk`, an RPC URL, the `BasicFactory` address for the network, and an **owner
wallet that sends the mint itself** and pays for it (a direct EOA call: see
[Gas and Transaction Limits](./gas-and-transaction-limits.md)).

> **Declaration status.** The CreateX catalog (`bloxchain-official-addresses/2`) declares one
> shared `BasicFactory` / `BasicAccount` address book for 10 live networks and 6 testnets, listed in
> [`official-deployed-addresses.json`](../official-deployed-addresses.json). Use
> `getOfficialBasicMint(network)`.

Working reference for the locks and idempotency rules below:
**`scripts/sanity-sdk/provision-account.ts`** (`npm run provision:account`). It is idempotent and
safe to re-run; `--offline` validates configuration without a chain and `--dry-run` checks every
lock against a chain without sending anything. Prefer `getOfficialBasicMint` for new mints; the
three locks and the idempotency rules apply unchanged to a `BasicAccount` clone.

### 1. The official factory: BasicFactory → BasicAccount

`BasicFactory.cloneBlox` creates an EIP-1167 minimal proxy of the one `BasicAccount` the factory
is pinned to and runs `initialize` on it **in the same transaction**, so there is never a live,
uninitialized account at a public address. A failed `initialize` reverts the mint.

```typescript
import type { Address } from 'viem';
import official from '@bloxchain/contracts/official-deployed-addresses.json' with { type: 'json' };
import {
  BasicFactory,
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
  ownerWallet,
  factoryAddress,
  chain,
  basicFactorySendGasLimit(network)
);

const result = await factory.cloneBlox(
  {
    initialOwner: ownerAddress,
    broadcaster: broadcasterAddress,
    recovery: recoveryAddress,
    timeLockPeriodSec: 86_400n, // BasicAccount: 1 day to 90 days
  },
  { from: ownerAddress }, // must be initialOwner; gas defaults to basicFactorySendGasLimit(network)
);

const receipt = await result.wait();
const account = factory.cloneAddressFromReceipt(receipt); // Address | null
if (!account) throw new Error('no BloxCloned event in the mint receipt');
```

For an address you can compute before minting, use `cloneBloxDeterministic` with `predictClone`
([§9](#deterministic-mint-same-address-on-every-matched-network)).

**Official pattern: self-owner mint.** Both mints revert
`RestrictedOwner(caller, owner)` unless `initialOwner == msg.sender`. The wallet that sends the
mint becomes the owner; broadcaster and recovery may still be other (helper) wallets. Minting an
account *for someone else* is a legitimate pattern, but it is out of scope for this pin: a
mint that names a third-party owner while the minter keeps a helper role is a social-engineering
surface the official factory closes. A relayer or sponsor cannot mint for you here. The SDK
wrapper refuses a mismatched `options.from` / `initialOwner` before any RPC call.

### 2. Operating the BasicAccount clone

A `BasicAccount` clone is an Account-pattern blox (`SecureOwnable` + `RuntimeRBAC` +
`GuardController` behind one address). Operate it with the same SDK wrappers as any account,
pointed at the clone. There is no separate `BasicAccount` client; the ABI ships as
`basicAccountAbi` (`@bloxchain/sdk/abi` or `@bloxchain/sdk/abi/BasicAccount`).

```typescript
import { SecureOwnable, RuntimeRBAC, GuardController, assertOwnedAccount } from '@bloxchain/sdk';

await assertOwnedAccount(publicClient, account, ownerAddress); // shape gate + owner
if (!(await factory.isClone(account))) throw new Error('not minted by this factory');

const secureOwnable = new SecureOwnable(publicClient, walletClient, account, chain);
const runtimeRBAC = new RuntimeRBAC(publicClient, walletClient, account, chain);
const guardController = new GuardController(publicClient, walletClient, account, chain);
```

`BasicAccount` differs from the `TestAccount` example template in its rules, not its surface:
the timelock is bounded to 1 day through 90 days, and the implementation's own initializer is
locked so the pinned implementation cannot be claimed.

**Owner-signed meta-transactions use ECDSA only.** On-chain verification is `ecrecover` of a
65-byte signature (see [Meta-Transactions](./meta-transactions.md)). A contract can still be
`owner()` and operate the account with **direct** calls (`msg.sender` is the contract). It
cannot satisfy those owner-signed meta-tx flows via ERC-1271. If you need the owner-signs /
broadcaster-submits path, the owner (and any meta-tx signer) must be an address that recovers
as itself — typically an EOA. A separate recovery EOA can still move ownership.

**Do not pay a fresh clone with `transfer` or `send`.** The clone is an EIP-1167 proxy: receiving
ETH `DELEGATECALL`s the implementation. A cold implementation access costs more than the 2,300-gas
stipend, so `address.transfer` / `send` fail until the implementation is warm. Use
`call{value: amount}("")` with enough gas (or an access list / a touch of the
implementation earlier in the **same** transaction — a prior transaction does not
leave the implementation warm). The ETH is not taken; the paying call reverts or
returns false.

### 3. Finding the accounts an owner already has

An owner can hold **more than one** account. `BasicFactory` has no on-chain `clonesOf` index:

- **Deterministic mints.** Walk `predictClone({ deployer: owner, initialOwner: owner, index })`
  for `index = 0n, 1n, 2n, …` and keep the addresses where `isClone` is true. This finds every
  account minted under the default convention (consecutive indexes, zero salt).
- **Nonce mints, or certainty.** Scan the factory's `BloxCloned(original, clone, initialOwner)`
  logs filtered on the `initialOwner` topic. Pass the factory's deployment block as `fromBlock`,
  because public providers refuse wide ranges.

Taking "the latest `BloxCloned` log" strands every earlier account the owner holds, including
ones with balances or pending time-locked transfers.

### 4. The shape gate: never adopt an address unchecked

Before you point a session, a signing policy or a user's passbook at an address, check
that it is actually an account **and** that the caller owns it:

```typescript
import { isAccount, inspectAccount, assertOwnedAccount } from '@bloxchain/sdk';

await isAccount(publicClient, candidate);                    // boolean
await inspectAccount(publicClient, candidate);               // which check failed, and why
await assertOwnedAccount(publicClient, candidate, ownerAddress); // throws unless owned
```

The gate is `getCode` + `owner()` + `initialized()` + ERC-165 **`ISecureOwnable`**, and
every part earns its place. Measured against four real contracts:

| Address | `getCode` | `owner()` | `initialized()` | `IBaseStateMachine` | `ISecureOwnable` |
|---|---|---|---|---|---|
| An account clone | 20,853 B | the owner | `true` | `true` | `true` |
| An EOA | none | reverts | reverts | reverts | reverts |
| A plain ERC-20 | 2,771 B | reverts | reverts | `false` | `false` |
| **`CopyBlox` example factory** | 11,684 B | reverts | `false` | **`true`** | **`false`** |

The `CopyBlox` example (an open factory under `contracts/examples/`) answers
`IBaseStateMachine` because it **is** one. A gate built on that check alone loads that factory
as if it were an account. `BasicFactory` is not a state machine: it
answers ERC-165 `IEventForwarder`, has no `owner()`, and never answers `ISecureOwnable`, so the
gate rejects it at the owner check.

### 5. Known limitation: the mint fits the cap only as a direct EOA call (M-1)

On cap-era networks the mint needs about 16.67M gas available against the `2^24` cap, so only the
owner's **EOA calling `BasicFactory` directly** fits; build the factory with
`BasicFactory.fromOfficialNetwork` so it sends the catalog limit. Why, the send rules, and the
raised-tx-gas exception: [Gas and Transaction Limits](./gas-and-transaction-limits.md).

### 6. Network requirements for the official stack (I-1)

Before `BasicAccount` / `BasicFactory` can be declared on a network, it must meet these
minimums:

- **Cancun-level EVM.** Both contracts use transient storage (EIP-1153) and `MCOPY`
  (EIP-5656). A pre-Cancun chain cannot run them.
- **Same addresses everywhere.** `BasicAccount` links `EngineBlox` and the three definition
  libraries (`SecureOwnableDefinitions`, `RuntimeRBACDefinitions`,
  `GuardControllerDefinitions`) as external libraries, so its bytecode, and therefore its
  deterministic address, depends on where those libraries live. `BasicFactory` is pinned to
  that `BasicAccount`, and every predicted clone address depends on both. Deploy the libraries,
  `BasicAccount` and `BasicFactory` at the **same addresses on every network** (CreateX), or
  `predictClone` gives a different address per chain.
- **Standard CREATE2 and EIP-1167 semantics**, which address prediction assumes.
- **A per-transaction gas limit of at least about 16.7M** (see [Gas and Transaction Limits](./gas-and-transaction-limits.md)).

### 7. The three locks

A fresh account is a **vault**: it exists, it is owned, and it will refuse everything.
Three things must be true before the first `requestAndApproveExecution` succeeds.

| Lock | What it does | What its absence looks like |
|---|---|---|
| **1. `initialize`** | Sets owner, broadcaster, recovery, time lock | The clone factory does this atomically with the clone |
| **2. Guard batch** | Registers schemas and **whitelists the target** for its selector | `TargetNotWhitelisted` |
| **3. Role batch** | **Grants a role an action** on the execution selector and the handler | `NoPermission(caller)` |

**Whitelist is not permission**, and this is the step that surprises people.
`initialize` already registers the `transfer(address,uint256)` schema with all nine
actions supported, so `getFunctionSchema(0xa9059cbb)` looks complete. But
`getActiveRolePermissions` shows **no role holding any action on that selector**, and
`requestAndApproveExecution` checks the *execution* selector. Whitelisting the token and
stopping there yields `NoPermission`. Locks 2 and 3 are both required.

Lock 3 needs **both halves** of the pair:

- OWNER: `SIGN_META_REQUEST_AND_APPROVE`
- BROADCASTER: `EXECUTE_META_REQUEST_AND_APPROVE`

with `handlerForSelectors` naming the handler the call arrives through
(`REQUEST_AND_APPROVE_EXECUTION_SELECTOR` for the built-in schemas). A selector you
**register yourself** is different: `GuardController._registerGuardedFunction` sets
`enforceHandlerRelations: true` with a self-reference, so a grant on a self-registered
selector must name **that selector itself** or the batch reverts
`HandlerForSelectorMismatch`.

Configuring the guard and role sides is covered in
[Guard Controller](./guard-controller.md) and [Runtime RBAC](./runtime-rbac.md).

### 8. Keep provisioning idempotent

Provisioning gets run more than once against the same account, so write it to converge
rather than to apply:

- **Read back before sending.** Whitelist membership (`getFunctionWhitelistTargets`),
  grants (`getActiveRolePermissions`) and balances. A repeat run should send nothing.
- **Version the desired role set.** Keep a `ROLE_SET_VERSION` next to it and bump it when
  the set changes, so a deployment can be asked which set an account is on.
- **Change a grant with REMOVE + ADD in one batch.** A second `addFunctionToRole` for the
  same `(role, selector)` reverts `ResourceAlreadyExists`.
- **A mined receipt is not a result.** A config batch can mine `success`, burn 2 M gas and
  grant nothing. Read the record back and check its inner `TxStatus` is `COMPLETED`.
- **Registry views are permissioned.** A reader built with no wallet client sends
  `from = 0x0` and is refused `NoPermission(0x0)`. Build readers with a wallet client.
- **`createMetaTxParams` takes a duration, not a timestamp.** The contract adds
  `block.timestamp`. On a chain that mines on demand, also correct for the drift between
  wall clock and the latest block, or the deadline is already past when the transaction
  mines while `eth_call` still passes.

### 9. The official mint: BasicFactory → BasicAccount

Integrators mint with **BasicFactory → BasicAccount**. It is the only mint the official address
catalog declares.

| | Official mint |
|---|---|
| Account | `BasicAccount` (`contracts/account/`), 1-day floor, 90-day ceiling, implementation initializer locked |
| Factory | `BasicFactory` (`contracts/factory/`), a pinned minter: clones **one** implementation, fixed in its constructor |
| SDK / wiring | `BasicFactory` in `@bloxchain/sdk`; addresses from `getOfficialBasicMint(network)` |
| Who may mint | Anyone, **for themselves only**: `msg.sender` must equal `initialOwner`. The mint must be a **direct EOA** call to the factory ([gas limits](./gas-and-transaction-limits.md)) |
| What may be minted | Only the blox pinned at construction (`BasicAccount`) |
| How the address is chosen | New address each call (`cloneBlox`), or a deterministic address (`cloneBloxDeterministic`, `CREATE2`) with `predictClone` |
| Governance on the factory | None: no owner, no roles, no timelock, no whitelist. Another account is another mint from the same factory |
| License | MPL-2.0 |

`BasicFactory.cloneBlox(initialOwner, broadcaster, recovery, timeLockPeriodSec)` clones
`implementation()` and runs `initialize` on the clone in the same transaction (clone, register,
initialize, `BloxCloned`); a failed initialize reverts the mint. **Send either mint with the
network's catalog gas limit**, never an estimate: `BasicFactory.fromOfficialNetwork` does this
(see [Gas and Transaction Limits](./gas-and-transaction-limits.md)).

#### Deterministic mint: same address on every matched network

`cloneBloxDeterministic(initialOwner, broadcaster, recovery, timeLockPeriodSec, index, salt)`
mints at a `CREATE2` address you can compute first with
`predictClone(deployer, initialOwner, index, salt)`. The salt is exactly:

```text
create2Salt = keccak256(abi.encode(minter, initialOwner, index, salt))
clone       = CREATE2(factory, create2Salt, EIP-1167(implementation))
```

`minter` is `msg.sender` on the mint (`deployer` on the view). Nothing else is hashed: not the
broadcaster, recovery or timelock, not the chain id, not the factory address, no version tag.
Because a mint only succeeds when `msg.sender == initialOwner`, pass the owner
as `deployer` too: any other `deployer` predicts an address this factory will never mint. The
formula itself is unchanged and still hashes both.

What that promises, and what it does not:

- **The key is the minter, and the minter is the owner.** The same address needs the same
  minter (= owner), `index` and `salt`, on a network where the factory and its pinned
  implementation sit at the same addresses (I-1). Mint from a chain-stable EOA. A relayer or a
  different wallet cannot mint for you at all.
- **Roles and timelock can differ per chain.** They are `initialize` arguments, not address
  inputs. Two clones at the same address on two chains have the same broadcaster, recovery and
  timelock only if the minter passed the same values on both.
- **A repeat on the same chain reverts** `ItemAlreadyExists(address)`. A failed `initialize`
  reverts the whole mint and leaves the address free.
- **Default convention:** `salt = bytes32(0)` and `index = 0, 1, 2, …` per owner.
  Use a non-zero salt only when you need a second, independent address space.

```typescript
import { BasicFactory, basicFactorySendGasLimit } from '@bloxchain/sdk';

const factory = new BasicFactory(
  publicClient,
  walletClient,
  factoryAddress,
  chain,
  basicFactorySendGasLimit(network)
);
const inputs = { deployer: owner, initialOwner: owner, index: 0n }; // self-owner; salt defaults to 0x00…00

const predicted = await factory.predictClone(inputs); // or BasicFactory.computeCloneAddress(factoryAddress, implementation, inputs)
const tx = await factory.cloneBloxDeterministic(
  { initialOwner: owner, broadcaster, recovery, timeLockPeriodSec: 86_400n, index: 0n },
  { from: owner }, // must be initialOwner, sent directly by that EOA; options.gas overrides the network send limit
);
```

The factory vets the pin **once, in its constructor**: the implementation must answer ERC-165
`IBaseStateMachine`. A failed call or a false answer reverts the deployment, including an
address without code. `TestAccount`, `CopyBlox`, and `BasicAccount` all pass, because each is
a blox. This is not a bytecode proof. Neither mint repeats the check. The clone's own
`initialize` still enforces that pin's rules, so a `BasicAccount` clone keeps the 1-day to
90-day timelock. The factory is not an account: it answers ERC-165
`IEventForwarder`, has no `owner()`, and never answers `ISecureOwnable`, so the shape gate
rejects it at the owner check ([§4](#4-the-shape-gate-never-adopt-an-address-unchecked)). Only
its own clones may call `forwardTxEvent`.

**Lineage, not bytecode.** `isClone(address)` on a `BasicFactory` means that address was
minted **by that factory**. It does not mean every copy of `BasicAccount` on the chain came
from it: anyone can deploy or clone the same implementation by another path (including
`CopyBlox`). Check `isClone` on the factory address you trust.

**Status.** The CreateX catalog declares `BasicAccount` / `BasicFactory` on 10 live networks and 6 testnets
in `official-deployed-addresses.json` (format `/2`). The SDK ships their ABIs. Read the
pair with `getOfficialBasicMint`. The Nethermind core audit (NM_0828) covers `contracts/core/`.
`BasicAccount` and `BasicFactory` sit outside that report.

### 10. Example contracts (self-deploy)

Everything under `contracts/examples/` (including the `TestAccount` template with a 1-second
time-lock floor and the open `CopyBlox` factory) is a **teaching sample**: not a product, not in
`@bloxchain/contracts`, not in the official address catalog, outside the core audit, and not for
live value. If you need one for local or lab work, compile it from this repository and deploy
your own copy. See [`contracts/examples/README.md`](../contracts/examples/README.md).

---

## 📖 **Common Tasks with an Account**

### 1. **Inspect Ownership & Security State**

```typescript
// SecureOwnable – core security state
const owner = await secureOwnable.owner();
const broadcasters = await secureOwnable.getBroadcasters();
const recovery = await secureOwnable.getRecovery();
const timeLockPeriod = await secureOwnable.getTimeLockPeriodSec();

console.log({ owner, broadcasters, recovery, timeLockPeriod });

// RuntimeRBAC – roles and permissions
const supportedRoles = await runtimeRBAC.getSupportedRoles();
const firstRole = supportedRoles[0];
const roleInfo = await runtimeRBAC.getRole(firstRole);

console.log('First role info:', roleInfo);
```

### 2. **Perform a Secure Ownership Transfer**

```typescript
// 1) Owner (or recovery) requests a transfer (new owner is encoded in the state machine)
const txRequest = await secureOwnable.transferOwnershipRequest({
  from: account.address,
});

await publicClient.waitForTransactionReceipt({ hash: txRequest.hash });

// 2) After the timelock expires, approve the pending transaction (txId from BaseStateMachine.getPendingTransactions / getTransaction)
const baseStateMachine = new BaseStateMachine(publicClient, walletClient, accountAddress, sepolia);
const pendingTxIds = await baseStateMachine.getPendingTransactions();
const txId = pendingTxIds[0];

const txApprove = await secureOwnable.transferOwnershipDelayedApproval(txId, {
  from: account.address,
});

await publicClient.waitForTransactionReceipt({ hash: txApprove.hash });
```

### 3. **First governed action: one allowed, one rejected**

A governed ERC-20 `transfer` on a `BasicAccount`, owner-signed and broadcaster-submitted
(the request-and-approve meta-transaction path). It needs locks 2 and 3 from
[§7](#7-the-three-locks): the token whitelisted for `transfer(address,uint256)`, and the
OWNER / BROADCASTER grant pair on that selector.

#### Governed flow walkthrough (runnable)

[`scripts/sanity-sdk/provision-account.ts`](https://github.com/PracticalParticle/Bloxchain-Protocol/blob/main/scripts/sanity-sdk/provision-account.ts)
is the reference for the whole setup, written against the public SDK surface only. Run it, then
read it: it takes an owner from nothing to an account whose first governed transfer succeeds.

1. **Mint or adopt.** Finds the owner's clone at `--index` (or mints one with `--clone` through the
   official `BasicFactory`), or adopts `--account` after the shape gate (`assertOwnedAccount`).
2. **Guard batch.** Whitelists `--token` for `transfer(address,uint256)`
   (`ADD_TARGET_TO_WHITELIST`). Skipped when already whitelisted.
3. **Role batch.** Grants the action on the execution selector **and** the handler, for the
   signing role and the broadcaster (`grantFlow` does the same planning in your own code). Each
   batch is sized with `batchGas`, submitted with `withOuterHeadroom`, and checked for a `FAILED`
   inner record.
4. **Read back.** Every lock is read before anything is sent, so a second run sends nothing.

From a checkout of **this repository** (`git clone`, `npm install`, a `.env` with `RPC_URL`,
`OWNER_PRIVATE_KEY`, `BROADCASTER_PRIVATE_KEY`):

```bash
npm run provision:account -- --offline                                  # validate config, no RPC
npm run provision:account -- --chain sepolia --account 0x... --dry-run  # read chain, print the plan
npm run provision:account -- --chain sepolia --account 0x... --token 0x...   # apply
```

Without `--token` the whitelist is skipped; without `--account` the provisioner may pick the
wrong clone. The script is not shipped in the npm packages; with only the packages installed,
follow the [public walkthrough](https://docs.bloxchain.app/get-started/sdk-first-governed-action)
or copy the script's steps.

**Probe before you send.** `flowReadiness` reads the schema, the whitelist and the grants in one
call and names every missing row, so a half-configured account fails here instead of on chain.
Supply the allowlisted token first (same address you passed to the provisioner / guard batch):

```typescript
import {
  EngineBlox,
  TxAction,
  flowReadiness,
  formatFlowReadiness,
} from '@bloxchain/sdk';
import type { Address } from 'viem';

const tokenAddress = process.env.TOKEN_ADDRESS as Address | undefined; // must be whitelisted for transfer
if (!tokenAddress) throw new Error('TOKEN_ADDRESS is required');

const readiness = await flowReadiness(guardController, {
  selector: EngineBlox.ERC20_TRANSFER_SELECTOR,
  targets: [tokenAddress],
  roles: [
    { role: EngineBlox.OWNER_ROLE, actions: [TxAction.SIGN_META_REQUEST_AND_APPROVE] },
    { role: EngineBlox.BROADCASTER_ROLE, actions: [TxAction.EXECUTE_META_REQUEST_AND_APPROVE] },
  ],
  accountAddress,
});
if (!readiness.open) throw new Error(formatFlowReadiness(readiness));
```

**Sign as the owner, submit as the broadcaster.** Build each wallet the same way as
[§2](#2-initialize-clients) (this example stays on `sepolia`); the addresses must match the
account's owner and broadcaster roles:

```typescript
import { createWalletClient, encodeFunctionData, erc20Abi, http, keccak256, toBytes, type Address, type Hex } from 'viem';
import { privateKeyToAccount } from 'viem/accounts';
import { sepolia } from 'viem/chains';
import { MetaTransactionSigner, GUARD_CONTROLLER_FUNCTION_SELECTORS, type TransactionOptions } from '@bloxchain/sdk';

const ownerKey = process.env.OWNER_PRIVATE_KEY;
const broadcasterKey = process.env.BROADCASTER_PRIVATE_KEY;
if (!ownerKey) throw new Error('OWNER_PRIVATE_KEY is required');
if (!broadcasterKey) throw new Error('BROADCASTER_PRIVATE_KEY is required');

const ownerAccount = privateKeyToAccount(ownerKey as Hex);
const broadcasterAccount = privateKeyToAccount(broadcasterKey as Hex);
const ownerAddress = ownerAccount.address;
const broadcasterAddress = broadcasterAccount.address;
const ownerWallet = createWalletClient({
  account: ownerAccount,
  chain: sepolia,
  transport: http(rpcUrl),
});
const broadcasterWallet = createWalletClient({
  account: broadcasterAccount,
  chain: sepolia,
  transport: http(rpcUrl),
});

const recipient = (process.env.RECIPIENT_ADDRESS as Address | undefined) ?? broadcasterAddress;
const otherToken = process.env.OTHER_TOKEN_ADDRESS as Address | undefined; // nonzero, not on the whitelist
if (!otherToken) throw new Error('OTHER_TOKEN_ADDRESS is required');

async function governedTransfer(token: Address, to: Address, amount: bigint, opts: Partial<TransactionOptions> = {}) {
  const calldata = encodeFunctionData({ abi: erc20Abi, functionName: 'transfer', args: [to, amount] });
  const metaTxParams = await guardController.createMetaTxParams(
    accountAddress,
    GUARD_CONTROLLER_FUNCTION_SELECTORS.REQUEST_AND_APPROVE_EXECUTION_SELECTOR,
    TxAction.SIGN_META_REQUEST_AND_APPROVE,
    3600n, // deadline is a duration in seconds; the contract adds block.timestamp
    0n,
    ownerAddress,
  );
  const unsigned = await guardController.generateUnsignedMetaTransactionForNew(
    ownerAddress,
    token,
    0n,
    300_000n,
    keccak256(toBytes('ERC20_TRANSFER')),       // operation type of the built-in transfer schema
    EngineBlox.ERC20_TRANSFER_SELECTOR,
    `0x${calldata.slice(10)}` as Hex,           // arguments only, without the selector
    metaTxParams,
  );
  const signed = await new MetaTransactionSigner(publicClient, ownerWallet, accountAddress, sepolia)
    .signMetaTransactionWithWallet(unsigned);   // signs the contract's EIP-712 digest, never EIP-191
  const asBroadcaster = new GuardController(publicClient, broadcasterWallet, accountAddress, sepolia);
  return asBroadcaster.requestAndApproveExecution(signed, { ...opts, from: broadcasterAddress });
}

const allowed = await governedTransfer(tokenAddress, recipient, 1n);
await guardController.waitForTransactionAndAssertInner(allowed); // throws if any inner record is FAILED
await governedTransfer(otherToken, recipient, 1n);               // throws TargetNotWhitelisted before broadcast
```

A mined outer receipt is not a result. `waitForTransactionAndAssertInner` throws when an
inner record is `FAILED` (or when the outer receipt reverts); it does **not** require a
`COMPLETED` record — a receipt with no terminal workflow logs also passes
([§8](#8-keep-provisioning-idempotent)). To require success, call `readInnerOutcomes` on the
receipt and check that at least one outcome is `COMPLETED`. That status means the target call
did not revert — for ERC-20 `transfer`, also check the returndata (or a balance / `Transfer`
event) before treating tokens as moved; a token that returns `false` without reverting can
still leave a `COMPLETED` record. A signer with no grant is refused `NoPermission(signer)` the
same way an unlisted token is refused `TargetNotWhitelisted`.

#### Prove a refusal on chain (mined refusal)

By default every write simulates first (`simulationMode: 'strict'`), so the refused call above
throws **before** broadcast and leaves nothing on chain. When you need the refusal itself as
evidence (an audit trail, a demo, a test that the guard holds on a live network), skip the
pre-flight and give an explicit gas limit, since a node cannot estimate a call that reverts.
Then decode it from the hash:

```typescript
import { explainTransaction } from '@bloxchain/sdk';

const refused = await governedTransfer(otherToken, recipient, 1n, {
  simulationMode: 'skip', // send without the eth_call pre-flight
  gas: 500_000n,          // required: estimation fails on a reverting call
});
const receipt = await refused.wait(); // receipt must exist before explainTransaction can read it
// Prefer the mined receipt's hash (replacement txs can differ from refused.hash).
const why = await explainTransaction(publicClient, receipt.transactionHash, {
  address: accountAddress,
});
// why.outcome === 'reverted', why.error?.errorName === 'TargetNotWhitelisted'
console.log(why.summary);
```

`explainTransaction` replays an outer revert against the parent block to name it, and reports
`inner-failed` when the outer transaction mined but the governed call inside it was recorded
`FAILED`. A refusal costs the broadcaster the gas used; keep it to deliberate proofs.

> **No review window on this path.** Request-and-approve meta-transactions do **not** wait for
> the time lock ([why](../WHITEPAPER.md#33-direct-delay-and-meta-authorization-are-different-policies)).
> Whoever holds the signing grant can move funds immediately, bounded only by the whitelist and
> the broadcaster. Before you give that grant to an automated signer (an agent or a bot key),
> keep its whitelist to the exact targets it needs, or route it through the time-locked path
> (`executeWithTimeLock`, then approve after `releaseTime`) so a human can cancel.
>
> **Meta-approve does not wait either.** On the time-locked path only the **direct** approve
> checks `releaseTime`. A meta-transaction approve (`SIGN_META_APPROVE`) is checked for role,
> deadline and nonce, so a role holding `SIGN_META_APPROVE` on that selector can approve right
> after the request. If the delay is your review window, do not grant `SIGN_META_APPROVE` there;
> `flowReadiness` lists such a grant under `warnings`.

Approvals, cancellations and the time-locked path follow the component docs:
[GuardController](./guard-controller.md) and [Meta-Transactions](./meta-transactions.md). Every
revert on the way, with the batch that fixes it, is in
[Five things the revert will teach you](./five-things-the-revert-will-teach-you.md).

---

## Deployment and initialization

Account‑style contracts use OpenZeppelin **Initializable** semantics: there is **no constructor state** on the implementation; a single correct **`initialize(...)`** (or your product’s chained initializer) must run on the **proxy** (or minimal proxy). Treat **initialization as part of deployment**: the address end users call should not appear as a **public, uninitialized** proxy across block boundaries—wire **`initialize` in the same transaction** that creates the proxy (factory, proxy constructor `_data`, or equivalent), then rely on ownership, RBAC, and guards.

### **1. Recommended: factory / cloner pattern**

To avoid “forgot to call `initialize`” or wrong ordering when spinning up many instances, prefer a **factory** that creates the proxy and calls `initialize` **in the same transaction**. The official account factory is **`BasicFactory`** (`contracts/factory/BasicFactory.sol`), pinned to `BasicAccount`: see [Provisioning an account from npm alone](#-provisioning-an-account-from-npm-alone) for the supported flow. It:

- Validates the pinned implementation implements **`IBaseStateMachine`**, once, in its constructor.
- **`Clones.clone`** (EIP‑1167, or `cloneDeterministic` for the CREATE2 mint) then **`call`s** `initialize` on the new clone.
- If initialization **reverts**, the whole transaction **reverts**—you do not end up with a live, uninitialized clone from that path.

For your **own** blox types, the example **`CopyBlox`** (`contracts/examples/applications/CopyBlox/CopyBlox.sol`) is a **lab reference** for an open factory that clones any `IBaseStateMachine` and initializes it atomically (including mint-for-another-owner). Argument order differs by call: `initialize` / `_initializeBaseStateMachine` take `initialOwner`, `broadcaster`, `recovery`, `timeLockPeriodSec`, and `eventForwarder`; `CopyBlox.cloneBlox` takes `bloxAddress`, then `initialOwner`, `broadcaster`, `recovery`, and `timeLockPeriodSec`, and sets `eventForwarder` to the CopyBlox address internally. Always follow the concrete contract’s initializer signature. Do **not** deploy CopyBlox itself for production users; prefer a pinned factory in the style of **BasicFactory**, or your own factory with the trust model you need. CopyBlox is not published at any official address; compile and deploy your own copy for lab work ([§10](#10-example-contracts-self-deploy)).

### **2. Proxy deploy runbook (atomic `initialize`)**

If you deploy transparent / UUPS / ERC‑1967–style proxies yourself, you still must avoid a **live, public proxy that is uninitialized** between transactions. Prefer **one atomic transaction** that both **creates** the proxy and **runs `initialize`**—for example:

- OpenZeppelin **proxy constructors** that accept **`_data`**: supply ABI‑encoded **`initialize(...)`** calldata so the proxy’s constructor performs the initializer delegatecall before the deployment transaction ends.
- A **proxy factory** (or deployer helper) whose single entrypoint **`deploy`s** the proxy and **`call`s** `initialize` on the new address in the **same transaction** (any revert aborts the whole deploy; no orphan uninitialized proxy from that path).

Explicit runbook:

1. Deploy **implementation** (never call user‑facing `initialize` on the implementation in production unless you mean to brick or document a pattern—follow OZ guidance).
2. Create the **proxy** using a pattern where **`initialize`** runs **in the same transaction** as proxy creation, with owner, broadcaster, recovery, timelock, and `eventForwarder` (match your concrete contract’s arity and order). Do **not** rely on a follow‑up transaction to initialize a proxy that is already callable at its deployed address.
3. **Only after** that atomic creation+initialization transaction succeeds, run smoke‑reads on the **proxy**: **`owner()`**, **`getRecovery()`**, **`getTimeLockPeriodSec()`**, and verify **`eventForwarder`** matches your intent—before funding, granting roles, or sending production traffic.

More detail: [Best Practices — Deployment](./best-practices.md) (initializer subsection under Deployment) and [Account Pattern](./account-pattern.md).

---

## 🔒 **Security Basics**

Keep these minimum practices in your integration:

```typescript
// 1) Environment-based secrets
const PRIVATE_KEY = process.env.PRIVATE_KEY;
if (!PRIVATE_KEY) throw new Error('PRIVATE_KEY env var is required');

// 2) Simple address validation
const isAddress = (value: string) => /^0x[a-fA-F0-9]{40}$/.test(value);

// 3) Error handling around writes
try {
  const result = await secureOwnable.transferOwnershipRequest({ from: account.address });
  console.log('Tx hash:', result.hash);
} catch (error) {
  console.error('Tx failed:', error);
}
```

For a full set of recommendations, see [Best Practices](./best-practices.md).

---

## 🧪 **Protocol development (internal test chain)**

The repo includes **internal** scripts for running sanity tests against a local JSON-RPC node (often called `remote_evm` in `deployed-addresses.json`). This is **not** part of the published protocol surface integrators should rely on.

For protocol maintainers only:

1. Copy `env.example` to `.env` (or run `npm run generate:sanity-env -- --out .env` after an internal deploy).
2. Deploy the internal test stack: `npm run deploy:remote-evm:test`
3. Run Foundry: `npm run test:foundry`; optional SDK sanity: `npm run test:sanity-sdk:core`

Integrators should use **public testnets** (e.g. sepolia) and addresses from `official-deployed-addresses.json` with the SDK — not `deployed-addresses.json`, and not hard-coded role or wallet profiles from sanity tooling.

---

## 📚 **Next Steps**

1. Learn more about the [Account Pattern](./account-pattern.md) and how it composes the core components.
2. Explore component‑level docs:
   - [SecureOwnable](./secure-ownable.md)
   - [RuntimeRBAC](./runtime-rbac.md)
   - [GuardController](./guard-controller.md)
3. Dive into architecture:
   - [Bloxchain Architecture](./bloxchain-architecture.md)
   - [State Machine Engine](./state-machine-engine.md)
   - [Core Contract Graph](./core-contract-graph.md)
4. Look at end‑to‑end flows in [Basic Examples](./examples-basic.md).

For detailed API signatures, see the [API Reference](./api-reference.md).

