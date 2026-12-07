# API Reference

Complete reference for Bloxchain TypeScript SDK classes and methods. Contract source of truth: Solidity in `contracts/core/`. See [TECHNICAL_OVERVIEW.md](../TECHNICAL_OVERVIEW.md) and [contracts/core/AUDIT.md](../contracts/core/AUDIT.md).

> Integrating from outside the repo? Start with the [Integrator Checklist](./integrator-checklist.md) - ABIs, EIP-712 constants, error unwrapping, deadline semantics, and the inner-status check, each with the workaround it replaces.

## 📚 **Core Classes**

### **SecureOwnable**

The `SecureOwnable` class provides type-safe access to SecureOwnable contracts.

#### **Constructor**

```typescript
constructor(
  client: PublicClient,
  walletClient?: WalletClient,
  contractAddress: Address,
  chain: Chain
)
```

**Parameters:**
- `client`: Viem public client for read operations
- `walletClient`: Optional wallet client for write operations
- `contractAddress`: Address of the deployed contract
- `chain`: Chain configuration

#### **Read Methods**

##### `owner(): Promise<Address>`
Returns the current owner of the contract.

```typescript
const owner = await secureOwnable.owner()
```

##### `getTimeLockPeriodSec(): Promise<bigint>`
Returns the time lock period in seconds.

```typescript
const period = await secureOwnable.getTimeLockPeriodSec()
```

##### `getBroadcasters(): Promise<Address[]>`
Returns all broadcaster addresses for the broadcaster role.

```typescript
const broadcasters = await secureOwnable.getBroadcasters()
```

##### `getRecovery(): Promise<Address>`
Returns the recovery address.

```typescript
const recovery = await secureOwnable.getRecovery()
```

##### `initialized(): Promise<boolean>`
Returns whether the contract is initialized.

```typescript
const isInit = await secureOwnable.initialized()
```

#### **Write Methods**

##### `transferOwnershipRequest(options?: TransactionOptions): Promise<TransactionResult>`
Requests a time-delayed transfer of the **owner** role to the **recovery address at request time** (snapshotted in the pending tx). Rotating recovery later does not change that stored beneficiary. See the **Ownership transfer vs recovery** section in the [SecureOwnable guide](./secure-ownable.md).

```typescript
const result = await secureOwnable.transferOwnershipRequest({ from: account.address })
```

##### `transferOwnershipDelayedApproval(txId: bigint, options?: TransactionOptions): Promise<TransactionResult>`
Approves a pending ownership transfer after the time lock. Callable by **current** owner or **current** recovery; execution still assigns owner to the address snapshotted at request time (may differ from `getRecovery()` at approval time).

##### `updateBroadcasterRequest(newBroadcaster: Address, currentBroadcaster: Address, options?: TransactionOptions): Promise<TransactionResult>`
Requests a broadcaster update by address pair: replace (`currentBroadcaster` → `newBroadcaster`), add (`currentBroadcaster` = zero), or revoke (`newBroadcaster` = zero).

```typescript
const [current] = await secureOwnable.getBroadcasters()
const result = await secureOwnable.updateBroadcasterRequest(
  '0x...', // new broadcaster (or zero to revoke)
  current, // existing broadcaster (or zero to add)
  { from: account.address }
)
```

##### `updateRecoveryRequestAndApprove(metaTx: MetaTransaction, options?: TransactionOptions): Promise<TransactionResult>`
Requests and approves a recovery update using a signed meta-transaction (owner signs, broadcaster submits).

##### `updateTimeLockRequestAndApprove(metaTx: MetaTransaction, options?: TransactionOptions): Promise<TransactionResult>`
Requests and approves a time lock period update using a signed meta-transaction.

### **RuntimeRBAC**

The `RuntimeRBAC` class provides type-safe access to RuntimeRBAC contracts. It extends `BaseStateMachine` and provides batch-based role configuration.

#### **Constructor**

```typescript
constructor(
  client: PublicClient,
  walletClient?: WalletClient,
  contractAddress: Address,
  chain: Chain
)
```

#### **Read Methods**

##### `getRole(roleHash: Hex): Promise<Role>`
Gets role information by hash. Return shape includes `roleName`, `roleHash` (or `roleHashReturn`), `maxWallets`, `walletCount`, `isProtected`.

##### `hasRole(roleHash: Hex, wallet: Address): Promise<boolean>`
Checks if a wallet has a specific role.

```typescript
const hasRole = await runtimeRBAC.hasRole('0x...', '0x...')
```

##### `getAuthorizedWallets(roleHash: Hex): Promise<Address[]>`
Gets all authorized wallets for a role.

```typescript
const wallets = await runtimeRBAC.getAuthorizedWallets('0x...')
```

##### `getWalletRoles(wallet: Address): Promise<Hex[]>`
Gets all roles assigned to a wallet.

```typescript
const roles = await runtimeRBAC.getWalletRoles('0x...')
```

##### `getSupportedRoles(): Promise<Hex[]>`
Returns the list of supported roles.

```typescript
const roles = await runtimeRBAC.getSupportedRoles()
```

##### `getFunctionSchema(functionSelector: Hex): Promise<FunctionSchema>`
Gets function schema information.

```typescript
const schema = await runtimeRBAC.getFunctionSchema('0xa9059cbb')
```

#### **Write Methods**

##### `roleConfigBatchRequestAndApprove(metaTx: MetaTransaction, options?: TransactionOptions): Promise<TransactionResult>`
Requests and approves a RBAC configuration batch using a meta-transaction.

```typescript
const txHash = await runtimeRBAC.roleConfigBatchRequestAndApprove(
  metaTx,
  { from: account.address }
)
```

##### `roleConfigBatchExecutionParams(definitionAddress: Address, actions: RoleConfigAction[]): Promise<Hex>`
Calls the deployed RuntimeRBACDefinitions contract to build execution params (single source of truth with Solidity).

```typescript
const definitionAddress = deployedAddresses.sepolia.RuntimeRBACDefinitions.address; // from deployed-addresses.json for your chain
const executionParams = await runtimeRBAC.roleConfigBatchExecutionParams(definitionAddress, actions);
// Or use definition helper: import { roleConfigBatchExecutionParams } from '@bloxchain/sdk'; const executionParams = await roleConfigBatchExecutionParams(client, definitionAddress, actions);
```



## 📦 **Package Entry Points**

| Specifier | Contents |
|-----------|----------|
| `@bloxchain/sdk` | Contract wrappers (including the official `BasicFactory`), meta-tx helpers, EIP-712 constants, error and inner-status utilities |
| `@bloxchain/sdk/abi` | Typed ABI barrel — `basicFactoryAbi`, `basicAccountAbi`, `erc20Abi`, …, plus `ABIS` and `ALL_ERROR_ABI` |
| `@bloxchain/sdk/abi/<Name>` | One contract's ABI as an ES module (`@bloxchain/sdk/abi/BasicFactory`) |
| `@bloxchain/sdk/abi/<Name>.abi.json` | The raw JSON file, for tools that want it |

```typescript
import { basicFactoryAbi } from '@bloxchain/sdk/abi/BasicFactory';
import { ABIS, ALL_ERROR_ABI } from '@bloxchain/sdk/abi';
```

`<Name>` is any of: `TestAccount`, `BareBlox`, `BaseStateMachine`, `BasicAccount`, `BasicFactory`,
`EngineBlox`, `ERC20`, `GuardController`, `GuardControllerDefinitions`,
`IDefinition`, `RoleBlox`, `RuntimeRBAC`, `RuntimeRBACDefinitions`, `SecureBlox`,
`SecureOwnable`, `SecureOwnableDefinitions`. Each module also exports
`<name>ErrorAbi` and `<name>EventAbi` filters. `BasicFactory` and `BasicAccount` are the
official mint pair. `TestAccount` is the ABI of the example template under
`contracts/examples/` (no official deployment); there is no CopyBlox client in this package.

## 🏭 **Factories: BasicFactory**

The official mint is **`BasicFactory` → `BasicAccount`**. The `CopyBlox` example factory has
no client in `@bloxchain/sdk` and no official deployment.

### **BasicFactory**

```typescript
// Default: factory address and the network's mint gas limit from the catalog
BasicFactory.fromOfficialNetwork(client: PublicClient, walletClient: WalletClient | undefined, network: ResolvedOfficialNetwork, chain: Chain)

// Manual: you supply the address and the limit
new BasicFactory(client: PublicClient, walletClient: WalletClient | undefined, factoryAddress: Address, chain: Chain, sendGasLimit?: bigint)
```

| Method | Purpose |
|--------|---------|
| `cloneBlox(params: BasicCloneParams, options)` | New address each call. Mints the pinned `BasicAccount`. `options.from` must equal `params.initialOwner` |
| `cloneBloxDeterministic(params: BasicDeterministicCloneParams, options)` | `CREATE2` mint at `predictClone(from, initialOwner, index, salt)`; same self-owner rule |
| `predictClone(inputs: BasicCloneAddressInputs)` | Deterministic address, read from the factory |
| `BasicFactory.computeCloneAddress(factory, implementation, inputs)` / `BasicFactory.create2Salt(inputs)` | Offline twins, no RPC |
| `cloneAddressFromReceipt(receipt)` | The clone address from `BloxCloned`, or `null` |
| `implementation()` / `isClone(address)` | The pin, and lineage of this factory only |

Both mints throw before any RPC call when `options.from !== params.initialOwner`. Gas is
`options.gas` when set, otherwise the constructor `sendGasLimit` (what `fromOfficialNetwork` passes:
`basicFactorySendGasLimit(network)`), otherwise `16777216`. Networks that raise the per-transaction
gas limit publish far more than `2^24` (one testnet's mint uses ~76.7M), so build the client with
`fromOfficialNetwork` unless you have a reason not to; `factory.sendGasLimit` shows what it will send.
A failed initialize surfaces as `OperationFailed()`; the wrapper names it and lists the usual causes
(send limit too low, an RPC whose `eth_call` gas cap is below the send limit, timelock out of range). **Known limitation (M-1):** the mint fits
the EIP-7825 cap only as a **direct EOA call** (about 16.67M needed against 2^24); contract
callers (smart-contract wallets, ERC-4337, forwarders, multicalls) are unsupported on
cap-enforcing networks until relief such as Glamsterdam is live. See
[Getting Started](./getting-started.md#5-known-limitation-the-mint-fits-the-cap-only-as-a-direct-eoa-call-m-1).

Operate the `BasicAccount` clone with `SecureOwnable`, `RuntimeRBAC` and `GuardController`
pointed at the clone address; its ABI is `basicAccountAbi`.

### **Official addresses**

| Export | Purpose |
|--------|---------|
| `getOfficialBasicMint(network)` | `{ factory, implementation, sendGasLimit }` from the shared CreateX catalog. Throws `OfficialContractNotDeclaredError` when either is missing or pending; never falls back to CopyBlox |
| `basicFactorySendGasLimit(network)` | `BasicFactory.gas.sendWithGasLimit` for that network, or `16777216` when the row has none. Pass it as the factory's `sendGasLimit` |
| `OFFICIAL_MINT_CONTRACTS` | `{ factory: 'BasicFactory', implementation: 'BasicAccount' }` |
| `getOfficialAddress(network, name)` | Any one declared row; throws rather than returning null |

`getOfficialBasicMint` reads the shared CreateX catalog on every declared network. Example
contracts (`CopyBlox`, `TestAccount`) are never catalogued.

## 🔑 **Reading permissioned views (`readAs`)**

Role-gated views (`getWalletRoles`, `getAuthorizedWallets`, `getActiveRolePermissions`,
`getSupportedRoles`, `getTransaction`, `getFunctionWhitelistTargets`, …) require the
caller to hold a role. A wrapper built without a wallet client sends no `from`, the
contract sees `address(0)`, and the call reverts `NoPermission(0x0)`.

```typescript
// At construction (optional 5th argument on every core wrapper)
const reader = new RuntimeRBAC(publicClient, undefined, account, chain, ownerAddress);

// Or later, or per call
reader.setReadSender(ownerAddress);
await reader.getWalletRoles(wallet, ownerAddress);
```

| Method | Effect |
|--------|--------|
| `setReadSender(address?)` | Sets (or clears) the `from` for reads; returns `this` |
| `getReadSender()` | The address reads are currently sent as |
| `<view>(…, readAs?)` | Per-call override, highest precedence |

Resolution order: per-call `readAs` → `setReadSender` → wallet client account → no
sender. The zero address is refused. `readAs` chooses an `eth_call` `from`; it grants
nothing and cannot be used to write.

## ✍️ **EIP-712 meta-transaction constants**

```typescript
import {
  META_TX_DOMAIN, META_TX_DOMAIN_NAME, META_TX_PRIMARY_TYPE,
  META_TX_TYPES, META_TX_TYPED_DATA_TYPES_AS_SIGNED, EIP712_DOMAIN_TYPE,
  buildTypedDataMessage, buildMetaTxTypedData, metaTxDeadlineFor,
} from '@bloxchain/sdk';
```

| Export | Use |
|--------|-----|
| `META_TX_TYPES` | Pass to viem's `signTypedData` — viem adds `EIP712Domain` itself |
| `META_TX_TYPED_DATA_TYPES_AS_SIGNED` | The set *as a signer sees it*; use for signer-policy conditions and eth-sig-util `TypedMessage` |
| `buildTypedDataMessage(metaTx)` | The EIP-712 message object |
| `buildMetaTxTypedData(metaTx, verifyingContract, chainId?)` | Domain + types + primaryType + message in one call |
| `metaTxDeadlineFor(client, ttlSeconds)` | Duration to pass as `deadline` (see below) |
| `withMetaTxNonce(unsigned, nonce, verifyingContract, domainVersion?)` | Re-target an unsigned meta-tx at an explicit signer nonce; recomputes the EIP-712 digest |
| `waitForSignerNonce(client, account, signer, atLeast, opts?)` | Poll `getSignerNonce` until it reaches `atLeast` |

### Signer nonces are per signer and strictly sequential

The engine accepts a meta-transaction only when its `nonce` equals the signer's current
on-chain nonce, and the account's generator always stamps that current value. To sign step 2 of
a setup before step 1 is mined, pass `{ nonce: current + 1n }` to
`MetaTransactionSigner.createUnsignedMetaTransactionForNew` / `ForExisting` (or the
`createSigned*` variants, or call `signer.withNonce(unsigned, n)`); submit them in nonce order.
Any signature that consumes a nonce first kills every other signature at that nonce, so parallel
workers need **different signers** (one nonce lane each), not shared ones. Between sequential steps
on a load-balanced RPC, `waitForSignerNonce` stops a lagging node from handing out a stale nonce.

### `deadline` is a duration

`createMetaTxParams(..., deadline, ...)` takes **seconds of validity**; the contract
stores `block.timestamp + deadline`, read from the *latest block*. On a chain that
mines on demand, that timestamp freezes between transactions while wall-clock time
runs on, so a naive TTL produces meta-transactions that are born expired.
`metaTxDeadlineFor` returns `drift + ttl` and degrades to exactly `ttl` on a chain
with scheduled blocks.

## ⛓️ **Inner transaction status**

A mined transaction is not a successful one: `EngineBlox` catches an inner revert,
records `TxStatus.FAILED`, and the outer receipt still says `success` — after
charging for the gas.

```typescript
const res = await account.roleConfigBatchRequestAndApprove(metaTx, { from: broadcaster });
const receipt = await account.waitForTransactionAndAssertInner(res);
```

| Export | Use |
|--------|-----|
| `assertInnerSuccess(receipt, opts)` | Throw `InnerTransactionFailedError` if a record is `FAILED` |
| `readInnerOutcomes(receipt, opts)` | Non-throwing: every terminal record, failures decoded |
| `waitForTransactionAndAssertInner(client, hash, opts)` | Wait, then assert |
| `explainTransaction(client, hash, opts?)` | By hash: `reverted` (outer revert replayed against the parent block and decoded), `inner-failed` (records written `FAILED`), or `success` |
| `ENGINE_BLOX_EVENTS_ABI` | `TransactionEvent` / `TxExecutionResult` — declared on the library, so absent from a Blox's own ABI |
| `TX_STATUS_NAMES`, `txStatusName(status)` | Name a `TxStatus` value |

Options: `address` (scope to one Blox), `abi` (decode the inner revert — pass the
**target's** ABI or `ALL_ERROR_ABI`), `failOnCancelled` (off by default).

Or let the write do it: `{ assertInner: true }` in the write's options makes `result.wait()` throw
`InnerTransactionFailedError` on a `FAILED` record. Use it on every governed write and config batch
whose failure you would not inspect yourself. It stays off by default so a deliberate refusal can be
mined and read.

## 🧪 **Simulation, gas estimation, and `MAX_TX_GAS`**

`simulationMode` proves the call would not revert against the latest block. It does
**not** size gas, and it is not a promise about the block you land in.

| Question | Mechanism |
|----------|-----------|
| Will it revert? | `simulateContract` via `simulationMode` (`'strict'` default, `'warn-only'`, `'skip'`) |
| How much gas? | `eth_estimateGas` — see the state-override note below |
| What is the ceiling? | On networks where EIP-7825 is active: `MAX_TX_GAS` = `2 ** 24` = 16,777,216; otherwise the target network's effective transaction gas limit |

Public nodes answer `eth_estimateGas` with *"insufficient funds"* instead of a number
when the sender cannot cover `gas × price + value`. Give it a notional balance for
the estimate only:

```typescript
const gas = await publicClient.estimateContractGas({
  address: accountAddress, abi: testAccountAbi, functionName: 'executeGuarded',
  args, account: caller,
  stateOverride: [{ address: caller, balance: parseEther('10') }],
});
```

Where EIP-7825 is active, it caps any single transaction at `2 ** 24` gas regardless
of the block gas limit; elsewhere use the target network's published transaction gas
cap. This bites on configuration batches, not single calls: split a batch that
estimates near the cap rather than having it rejected outright. The `gasLimit` in
`TxParams` is a cap the guard forwards to the inner call, not a price — but it still
counts toward the outer transaction's limit.

For the account mint, gas **used** (~16.14M) is not the limit a sender needs (~16.67M,
because of 63/64 forwarding inside `initialize`). Under the cap only a direct EOA call to
`BasicFactory` fits; see the M-1 note under [Factories](#-factories-basicfactory).

### Sizing governed writes and config batches

`GAS_ENVELOPE.guardConfigBatch` (1M) and `roleConfigBatch` (2M) fit a **one-action** guard batch
and a one-to-three-action role batch on a cap-era network. They are not sizing rules. Size per
action, scale for the network, and give the outer transaction headroom over the signed inner
`gasLimit`:

```typescript
import { batchGas, withOuterHeadroom, maxActionsPerBatch } from '@bloxchain/sdk';

const inner = batchGas('roleConfig', actions.length, { network }); // sign this as gasLimit
// ... build and sign the role batch with gasLimit: inner ...
await rbac.roleConfigBatchRequestAndApprove(metaTx, {
  from: broadcaster,
  gas: withOuterHeadroom(inner), // inner x 64/63 + engine bookkeeping
  assertInner: true,
});
```

| Export | Use |
|--------|-----|
| `batchGas(path, actions, { network?, scale?, cap? })` | Inner `gasLimit` for a batch: `(base + actions x perAction) x scale`. Throws `MaxTxGasExceededError` when it does not fit one transaction |
| `maxActionsPerBatch(path, opts)` | Largest batch that fits the network cap with headroom; chunk bigger ones |
| `withOuterHeadroom(innerGasLimit)` | Outer `gas` so the inner call can receive its full limit (EIP-150 63/64) |
| `governedWriteGas(path, innerGasLimit, opts)` | Outer `gas` for a single governed call (`requestAndApprove`, `timeLockRequest`, `approveOrCancel`) |
| `networkGasScale(network)` | How much a network reprices protocol work: its catalog mint measurement over the cap-era mint. No chain-id branches |
| `networkMaxTxGas(network)` | The network's declared per-transaction cap, else `2^24` |
| `GAS_ENVELOPE.perPath` | The cap-era `base` / `perAction` figures behind `batchGas` |

Cap-era measurements behind the figures: a six-action guard batch ~2.9M, an eight-action role
batch ~3.4M. On a network whose mint costs ~4.8x the cap-era figure, the same batches cost
roughly 4-5x as much; `networkGasScale` reads that ratio from the catalog.

Meta-transaction writes also check the outer gas against the signed inner `gasLimit`
(`TransactionOptions.outerGas`): `'warn'` (default) logs when an explicit `gas` would starve the
inner call; `'floor'` raises it (or replaces the node estimate) to `withOuterHeadroom(gasLimit)`
plus engine work; `'off'` skips the check.

## 🧭 **Configuration Helpers**

### **`flowReadiness`**

##### `flowReadiness(account: FlowReadinessReader, options: FlowReadinessOptions): Promise<FlowReadiness>`

Answers "is this governed flow open on this account?" in one call, by reading the three things a guarded call
needs: the **function schema** for the execution selector, the **target whitelist** for that selector, and the
**role grants** on it. View calls only — nothing is simulated or sent.

```typescript
import { flowReadiness, formatFlowReadiness, TxAction } from '@bloxchain/sdk';

const readiness = await flowReadiness(guardController, {
  selector: TRANSFER_SELECTOR,
  targets: [tokenAddress],
  roles: [
    { role: OWNER_ROLE, actions: [TxAction.SIGN_META_REQUEST_AND_APPROVE] },
    { role: BROADCASTER_ROLE, actions: [TxAction.EXECUTE_META_REQUEST_AND_APPROVE] }
  ]
});

if (!readiness.open) throw new Error(formatFlowReadiness(readiness));
```

**Options**

| Field | Type | Notes |
|-------|------|-------|
| `selector` | `Hex` | The **execution** selector the flow calls |
| `targets` | `Address[]` | Every target the flow calls through that selector. Must be non-empty |
| `roles` | `(Hex \| { role, actions })[]` | Roles that must hold the flow. Name the `actions` — a bare hash accepts any grant on the selector. Must be non-empty |
| `accountAddress` | `Address?` | The account's own address, so a self-call target (always allowed on chain) reads as satisfied |

**Result**

| Field | Type | Notes |
|-------|------|-------|
| `open` | `boolean` | **True only if every row holds.** A missing row, a read that reverted, or an empty `targets` / `roles` list forces `false` |
| `schema` | `SchemaReadinessRow` | Registration plus `enforceHandlerRelations`, `isGrantRevocable`, `supportedActions`, `handlerForSelectors` |
| `whitelisted` | `WhitelistReadinessRow[]` | One row per target |
| `grants` | `GrantReadinessRow[]` | One row per role: granted actions, missing actions, handler wiring |
| `missing` | `string[]` | Human-readable name of every row that did not hold |
| `errors` | `string[]` | Reads that could not be completed. Non-empty always forces `open === false` |

> The underlying reads are gated by `_validateAnyRole()` on chain. A reader built with
> `walletClient: undefined` sends `from = 0x0` and every read reverts `NoPermission(0x0)`, which is reported in
> `errors` — never as "not configured".

##### `formatFlowReadiness(readiness: FlowReadiness): string`
Renders the result as a short multi-line report, naming every row that did not hold.

### **`resolveHandlerForSelectors`**

##### `resolveHandlerForSelectors(reader, functionSelector: Hex, explicit?: readonly Hex[]): Promise<Hex[]>`

Reads the function schema and returns the `handlerForSelectors` a grant on that selector must carry — the only
way to get it right for every selector, since a runtime-registered selector must **self-reference** while some
built-in schemas point at a different handler. When `explicit` is supplied it is validated rather than
replaced, so a wrong value throws here instead of reverting `HandlerForSelectorMismatch` on chain.

```typescript
import { encodeAddFunctionToRole, resolveHandlerForSelectors } from '@bloxchain/sdk';

const handlerForSelectors = await resolveHandlerForSelectors(guardController, mySelector);
const data = encodeAddFunctionToRole(publicClient, rbacDefinitions, MANAGER_ROLE, {
  functionSelector: mySelector,
  grantedActionsBitmap: 1 << TxAction.SIGN_META_REQUEST_AND_APPROVE,
  handlerForSelectors
});
```

`encodeAddFunctionToRole` also accepts an **omitted** `handlerForSelectors`, defaulting it to
`[functionSelector]` — correct for every selector registered at runtime via `REGISTER_FUNCTION`.

### **`grantFlow` and `missingFlowGrants`**

A governed call checks the action on **two** selectors: the execution selector (the function the
account calls, e.g. ERC-20 `transfer`) and the handler selector (the entry point it was submitted
through, e.g. `requestAndApproveExecution`). A meta-transaction signer is checked the same way.
Missing either half reverts `NoPermission(caller)` / `SignerNotAuthorized(signer)`, and neither error
names the selector.

```typescript
import { grantFlow, flowGrantActions, metaRequestAndApproveFlow, missingFlowGrants, roleHash, TxAction, EngineBlox } from '@bloxchain/sdk';

// One role: both halves for a flow
const plans = await grantFlow(
  { role: roleHash('TREASURY_AGENT'), executionSelector: EngineBlox.ERC20_TRANSFER_SELECTOR,
    actions: [TxAction.SIGN_META_REQUEST_AND_APPROVE] },
  { reader: rbac } // optional: derive handlerForSelectors from the schema, skip halves already held
);
const actions = flowGrantActions(plans); // put in one role config batch

// Signer and broadcaster sides of a one-signature meta flow
const both = await grantFlow(metaRequestAndApproveFlow(EngineBlox.ERC20_TRANSFER_SELECTOR, {
  signerRole: roleHash('TREASURY_AGENT'), broadcasterRole: CORE_ROLE_HASHES.BROADCASTER_ROLE,
}));

// After a refusal: which selector is missing?
const check = await missingFlowGrants(rbac, signer, {
  executionSelector: EngineBlox.ERC20_TRANSFER_SELECTOR, action: TxAction.SIGN_META_REQUEST_AND_APPROVE,
});
console.log(check.message); // "... is missing SIGN_META_REQUEST_AND_APPROVE on 0xde0df793 (handler selector)"
```

With a `reader`, `grantFlow` throws instead of re-granting a selector the role already holds with
**different** actions: changing a grant is a remove plus an add, and some built-in grants cannot be
removed. The default `handlerSelector` is `requestAndApproveExecution`.

## 📝 **Types & Interfaces**

### **Core Types**

```typescript
type Address = `0x${string}`
type Hash = `0x${string}`


type OperationType = 
  | 'OWNERSHIP_TRANSFER'
  | 'BROADCASTER_UPDATE'
  | 'RECOVERY_UPDATE'
  | 'TIMELOCK_UPDATE'
  | 'ROLE_EDITING_TOGGLE'
  | 'CUSTOM'

type TxAction = 
  | 'EXECUTE_TIME_DELAY_REQUEST'
  | 'EXECUTE_TIME_DELAY_APPROVE'
  | 'EXECUTE_TIME_DELAY_CANCEL'
  | 'SIGN_META_REQUEST_AND_APPROVE'
  | 'SIGN_META_APPROVE'
  | 'SIGN_META_CANCEL'
  | 'EXECUTE_META_REQUEST_AND_APPROVE'
  | 'EXECUTE_META_APPROVE'
  | 'EXECUTE_META_CANCEL'

// Role hashes: 32-byte keccak256 of the name, as on chain.
ROLES.OWNER_ROLE === CORE_ROLE_HASHES.OWNER_ROLE // true
roleHash('TREASURY_AGENT')                        // hash of a role created with CREATE_ROLE

// TxStatus is a numeric enum matching EngineBlox.sol; `TX_STATUS_NAMES` names the values.
const TxStatus = {
  UNDEFINED: 0, PENDING: 1, EXECUTING: 2, PROCESSING_PAYMENT: 3,
  CANCELLED: 4, COMPLETED: 5, FAILED: 6,
} as const
```



## 🔧 **Transaction Options**

```typescript
interface TransactionOptions {
  from: Address                                   // sender; must match the wallet client's account or be passed through
  gas?: number | bigint | string                  // explicit limit; omit to let the node estimate
  gasPrice?: string | bigint                      // max fee per gas (EIP-1559), wei
  value?: string
  simulationMode?: 'strict' | 'warn-only' | 'skip' // pre-flight eth_call; 'strict' (default) throws before broadcast
  outerGas?: 'warn' | 'floor' | 'off'             // meta-tx writes: outer gas vs signed inner gasLimit (default 'warn')
  assertInner?: boolean                           // result.wait() throws on a FAILED inner record
}
```

## 📊 **Error handling**

```typescript
import { explainError } from '@bloxchain/sdk';
import { ALL_ERROR_ABI } from '@bloxchain/sdk/abi';

try {
  await account.transferOwnershipRequest({ from: owner });
} catch (e) {
  const why = explainError(e, { abi: ALL_ERROR_ABI });
  switch (why.errorName) {
    case 'BeforeReleaseTime': /* still in timelock */ break;
    case 'NoPermission':      /* caller holds no role */ break;
    case 'SignerDenied':      /* the signer refused; nothing was broadcast */ break;
    default: console.error(why.message, why.raw);
  }
}
```

```typescript
interface ExplainedError {
  kind: 'revert' | 'signer' | 'transport' | 'unknown'
  errorName: string                 // switch on this, never on `message`
  args: Record<string, unknown>
  selector?: `0x${string}`
  raw?: `0x${string}`               // revert bytes, untouched
  message: string
  cause: unknown
}
```

`explainError` never throws. It asks the **signer** layer first — a remote signer's
refusal arrives wrapped as the cause of a contract error, and guessing a revert for
it sends you to the wrong dashboard — then decodes the revert, then classifies
transport failures.

| Export | Use |
|--------|-----|
| `explainError(error, { abi, ignoreSelectors })` | One structured answer |
| `extractRevertData(error, opts)` | Walk `cause` / `originalError` for the raw revert bytes |
| `decodeRevert(data, abi?)` | Decode bytes: ABI first, then `Error(string)` / `Panic`, then the curated table |
| `classifySignerError(error)` | `SignerDenied` or `SignerError`, or `undefined` if the chain reverted |
| `isRevertNamed(explained, name)` | Narrow to one protocol error |
| `ERROR_SIGNATURES`, `ERROR_DECODE_TYPES` | The curated selector tables |

Do **not** infer broadcast or gas usage from `errorName` alone. A named protocol revert
and an `RpcError` can both appear during simulation / preflight (`eth_call`,
`estimateGas`, wallet dry-run) *or* after a send — `explainError` classifies the
failure layer, not whether a transaction was mined.

| Lifecycle | How to tell | Broadcast / gas |
|-----------|-------------|-----------------|
| Signer refused before send | `kind: 'signer'` (`SignerDenied` / `SignerError`) | Never broadcast; no gas |
| Chain / simulation revert | `kind: 'revert'` (named custom error, or `Unknown` **with** `raw`) | Often preflight only — gas only if a receipt shows the tx was mined and reverted |
| Transport / RPC failure | `kind: 'transport'` (`RpcError`) | Do not infer inclusion or gas |
| Unclassified | `kind: 'unknown'` (`Unknown` **without** `raw`) | Do not infer inclusion or gas |

Two things the unwrap will not do: read a 20-byte address as text, or read structured
revert bytes as ASCII. An error it cannot name is reported as `Unknown`. `raw` is
attached **only** when unnamed revert bytes were extracted for an undecodable
revert (`kind: 'revert'`); transport and generic unknown results do not include `raw`.

The wrappers themselves throw a `BloxchainContractError`: a real `Error` (with `cause` and a
stack) carrying the same facts as `errorName`, `args`, `selector`, `raw`, `kind`, and
`signerFailure`. Reads and writes decode against the wrapper ABI **plus** every protocol error
(`withProtocolErrors(abi)`), so library errors that revert through an account
(`SignerNotAuthorized`, `TargetNotWhitelisted`, `NoPermission`, ...) keep their names, including
selector-only payloads such as `OperationFailed()`. For a transaction that already mined, use
`explainTransaction(client, hash)`.

## 🎯 **Usage Examples**

### **Basic Contract Interaction**

```typescript
import { SecureOwnable } from '@bloxchain/sdk'
import { createPublicClient, http } from 'viem'
import { mainnet } from 'viem/chains'

const client = createPublicClient({
  chain: mainnet,
  transport: http()
})

const secureOwnable = new SecureOwnable(
  client,
  undefined,
  '0x...',
  mainnet
)

// Read operations
const owner = await secureOwnable.owner()
const timeLock = await secureOwnable.getTimeLockPeriodSec()

console.log('Owner:', owner)
console.log('Time lock period:', timeLock)
```

---

**Need more details?** Check out the specific guides:
- [Integrator Checklist](./integrator-checklist.md)
- [SecureOwnable Guide](./secure-ownable.md)
- [RuntimeRBAC Guide](./runtime-rbac.md)
