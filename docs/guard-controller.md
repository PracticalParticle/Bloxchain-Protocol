# GuardController Contract Integration

The `GuardController` class provides type-safe access to Bloxchain GuardController contracts for execution control, target whitelisting, and function schema management.

## 🎯 **Overview**

GuardController extends BaseStateMachine with execution control features:
- **Generic contract delegation** with full EngineBlox workflows
- **Target whitelist management** via batch configuration
- **Function schema registration** for runtime function management
- **Time-locked execution** with approval workflows
- **Meta-transaction support** for all operations
- **Native token transfer** support

## 🚀 **Quick Start**

```typescript
import { GuardController } from '@bloxchain/sdk' // ESM-only package: import, not require
import { createPublicClient, createWalletClient, http } from 'viem'
import { privateKeyToAccount } from 'viem/accounts'
import { mainnet } from 'viem/chains'

// Initialize clients
const publicClient = createPublicClient({
  chain: mainnet,
  transport: http()
})

const walletClient = createWalletClient({
  account: privateKeyToAccount('0x...'),
  chain: mainnet,
  transport: http()
})

// Create GuardController instance
const guardController = new GuardController(
  publicClient,
  walletClient,
  '0x...', // contract address
  mainnet
)
```

## 📖 **Core Features**

### **1. Execution Functions**

#### **Request Time-Locked Execution**
```typescript
const txHash = await guardController.executeWithTimeLock(
  targetAddress,
  0n, // value (recommended default for standard function calls)
  '0xa9059cbb', // function selector (transfer)
  executionParams, // encoded params
  500000n, // gas limit
  operationType,
  { from: ownerAddress }
)
```

#### **Approve Time-Locked Transaction**
```typescript
const txHash = await guardController.approveTimeLockExecution(
  txId,
  { from: approverAddress }
)
```

> **`releaseTime` is enforced on this path only.** `approveTimeLockExecution` calls `validateReleaseTime` and
> reverts **`BeforeReleaseTime(releaseTime, currentTime)`** before the delay elapses.
> **`approveTimeLockExecutionWithMetaTx` does not** — by design, the meta-tx path lets authorized signers
> approve without waiting. So the timelock bounds the direct path; holders of the meta-approve pair can
> collapse it to zero. The pair is always two roles, because one grant may not hold both a meta-*sign* and a
> meta-*execute* action for the same selector (**`ConflictingMetaTxPermissions`**). See
> [Meta-approve is not the timelock](./five-things-the-revert-will-teach-you.md#meta-approve-is-not-the-timelock).

#### **Request and Approve in One Step (Meta-Transaction)**
```typescript
const txHash = await guardController.requestAndApproveExecution(
  metaTx,
  { from: broadcasterAddress }
)
```

### **2. Guard Configuration Batch**

GuardController uses batch configuration for whitelist management and function schema registration.

#### **Guard Configuration Actions**

```typescript
import { GuardConfigActionType } from '@bloxchain/sdk'

enum GuardConfigActionType {
  ADD_TARGET_TO_WHITELIST,
  REMOVE_TARGET_FROM_WHITELIST,
  REGISTER_FUNCTION,
  UNREGISTER_FUNCTION
}
```

#### **Register Function Schema**

`transfer(address,uint256)` and native transfer are registered by `initialize`; registering them
again reverts `ResourceAlreadyExists`. Register **your own** selectors, and whitelist their target in
the same batch:

```typescript
import { toFunctionSelector } from 'viem'
import {
  MetaTransactionSigner,
  GuardConfigActionType,
  TxAction,
  guardConfigBatchExecutionParams,
  encodeRegisterFunction,
  encodeAddTargetToWhitelist,
  GUARD_CONTROLLER_FUNCTION_SELECTORS,
  GUARD_CONTROLLER_OPERATION_TYPES,
  batchGas,
  withOuterHeadroom,
  metaTxDeadlineFor
} from '@bloxchain/sdk'

// GuardControllerDefinitions address: getOfficialAddress(network, 'GuardControllerDefinitions')
// on an official network, or your own deployment. The encoders below are offline.
const DEPOSIT = toFunctionSelector('deposit(uint256)')
const actions = [
  {
    actionType: GuardConfigActionType.REGISTER_FUNCTION,
    data: encodeRegisterFunction(publicClient, guardDefinitions, 'deposit(uint256)', 'VAULT_DEPOSIT', [
      TxAction.EXECUTE_TIME_DELAY_REQUEST,
      TxAction.EXECUTE_TIME_DELAY_APPROVE,
      TxAction.SIGN_META_REQUEST_AND_APPROVE,
      TxAction.EXECUTE_META_REQUEST_AND_APPROVE
    ])
  },
  {
    actionType: GuardConfigActionType.ADD_TARGET_TO_WHITELIST,
    data: encodeAddTargetToWhitelist(publicClient, guardDefinitions, DEPOSIT, vaultAddress)
  }
]
const executionParams = guardConfigBatchExecutionParams(publicClient, guardDefinitions, actions)

// Size per action, scaled for the network (the 1M GAS_ENVELOPE.guardConfigBatch fits one action only)
const gasLimit = batchGas('guardConfig', actions.length, { network })

const metaTxParams = await guardController.createMetaTxParams(
  accountAddress,
  GUARD_CONTROLLER_FUNCTION_SELECTORS.GUARD_CONFIG_BATCH_META_SELECTOR,
  TxAction.SIGN_META_REQUEST_AND_APPROVE,
  await metaTxDeadlineFor(publicClient, 3600), // a duration, not a timestamp
  0n, // no max gas price
  ownerAddress
)

const signer = new MetaTransactionSigner(publicClient, ownerWalletClient, accountAddress, chain)
const unsigned = await signer.createUnsignedMetaTransactionForNew(
  {
    requester: ownerAddress,
    target: accountAddress, // config batches run on the account itself
    value: 0n,
    gasLimit,
    operationType: GUARD_CONTROLLER_OPERATION_TYPES.CONTROLLER_CONFIG_BATCH,
    executionSelector: GUARD_CONTROLLER_FUNCTION_SELECTORS.GUARD_CONFIG_BATCH_EXECUTE_SELECTOR,
    executionParams
  },
  metaTxParams
)
// Sign the EIP-712 typed data. The engine recovers the raw EIP-712 digest, so never use
// signMessage / personal_sign here: they add the EIP-191 prefix and the call reverts InvalidSignature.
const signed = await signer.signMetaTransactionWithWallet(unsigned)

// Broadcaster submits. Outer gas carries headroom over the signed inner gasLimit, and
// assertInner makes wait() throw if the batch was recorded FAILED inside a successful receipt.
const result = await guardController.guardConfigBatchRequestAndApprove(signed, {
  from: broadcasterAddress,
  gas: withOuterHeadroom(gasLimit),
  assertInner: true
})
await result.wait()
```

A self-registered selector also needs **role grants on both the execution selector and the handler**
before anyone can use it; see `grantFlow` in [Runtime RBAC](./runtime-rbac.md#grant-a-governed-flow-both-halves).

#### **Add Target to Whitelist**

```typescript
import { EngineBlox, GuardConfigActionType, encodeAddTargetToWhitelist } from '@bloxchain/sdk'

const addWhitelistAction = {
  actionType: GuardConfigActionType.ADD_TARGET_TO_WHITELIST,
  data: encodeAddTargetToWhitelist(publicClient, guardDefinitions, EngineBlox.ERC20_TRANSFER_SELECTOR, tokenAddress)
}
// Batch it, sign and submit exactly as in "Register Function Schema" above.
```

Do not include `ADD_TARGET_TO_WHITELIST` under `NATIVE_TRANSFER_SELECTOR`: native destinations are not
whitelist-gated and the action reverts `NotSupported`, failing the whole batch.

### **3. Whitelist Management**

#### **Get Function Whitelist Targets**
```typescript
const targets = await guardController.getFunctionWhitelistTargets('0xa9059cbb') // function selector
console.log('Whitelisted targets:', targets)
```

**Note**: The whitelist is per-function-selector. Multiple functions can have different whitelists.

**Pending transactions and delisting:** Approval and execution paths re-validate the stored execution target against the whitelist (native-transfer destinations excepted — they are not whitelist-gated). **`txCancellation` / `_cancelTransaction` do not re-check the whitelist**, so an authorized caller can cancel a pending tx after its target was delisted without re-adding the target. If you **`REMOVE_TARGET_FROM_WHITELIST`** while matching txs are still **PENDING**, **approve / execute** (and other finalize paths that call `_validateTargetWhitelist`) revert until that target is whitelisted again. **Operational mitigation for approve/execute:** (1) clear or cancel pendings **before** delisting, or (2) temporarily **`ADD_TARGET_TO_WHITELIST`** the same target, run the approve/execute path to completion, then remove the target again.

**Pending transactions and `UNREGISTER_FUNCTION`:** Unregistering removes the execution selector from the supported-function set. Pending txs that still reference that selector then fail **`_validateTargetWhitelist`** with **`ResourceNotFound`** on cancel/complete until the function is **registered again** (`registerFunction`) and whitelist policy is restored as needed. Prefer **no pending txs** for that selector before unregister, or use **re-register → cancel/complete → unregister**.

### **4. Function Schema Management**

Function schema registration is now handled by GuardController (moved from RuntimeRBAC).

#### **Get Function Schema**
```typescript
const schema = await guardController.getFunctionSchema('0xa9059cbb')
// Reverts if the function is not registered. Check supported functions via getSupportedFunctions() if needed.
console.log('Function schema:', { ...schema })
```
```typescript
const schema = await guardController.getFunctionSchema('0xa9059cbb')
console.log('Function schema:', {
  signature: schema.functionSignature,
  functionSelector: schema.functionSelector,
  operationType: schema.operationType,
  operationName: schema.operationName,
  supportedActionsBitmap: schema.supportedActionsBitmap,
  isProtected: schema.isProtected,
  handlerForSelectors: schema.handlerForSelectors
})
// To get supported actions as an array, use EngineBlox.convertBitmapToActions(schema.supportedActionsBitmap)
```

### **Policy targets: whitelist a gate, not the raw call**

The guard answers three questions about a governed call: is `target` whitelisted for this
`executionSelector`, does the role hold the action on the execution selector and its handler, and
does the signature (role, nonce, deadline, gas price) check out. It does **not** read the call's
**arguments**. There are no amount caps, recipient lists or spender rules in core, by design:
argument policy belongs in a contract you control, not in the engine.

So the whitelist row is the whole policy for that selector:

- Whitelisting a token for `transfer(address,uint256)` lets the signing role send **any amount to
  any address** the token accepts.
- Whitelisting a token for `approve(address,uint256)` is worse: one call grants an arbitrary spender
  an arbitrary allowance, and the spender then moves funds with `transferFrom` **outside** the
  account: no record, no whitelist, no time lock, no cancel. Do not whitelist raw `approve` for a
  signer you would not trust with the whole balance.

When a signer (an agent, a bot key, a delegate) should have **bounded** authority, put the bounds
in a small gate contract and whitelist the gate instead of the token:

```solidity
// Teaching sketch, not audited. The account is the only caller; the gate holds a budget.
contract PaymentGate {
    address public immutable account;   // the Blox account that calls pay()
    IERC20 public immutable token;
    uint256 public immutable maxPerCall;
    mapping(address => bool) public allowedRecipient; // set at deploy or by the account

    function pay(address to, uint256 amount) external {
        require(msg.sender == account, "only account");
        require(allowedRecipient[to] && amount <= maxPerCall, "policy");
        token.transfer(to, amount);     // spends the gate's own balance, never the account's
    }
}
```

Then, with the steps already on this page:

1. **Register** `pay(address,uint256)` (`REGISTER_FUNCTION`) and **whitelist the gate** for it
   (`ADD_TARGET_TO_WHITELIST`); do not whitelist the token for the bounded signer.
2. **Grant the flow** on the gate selector only (`grantFlow`, both halves) to the bounded role.
3. **Fund the gate** from the account on a path a human reviews: the time-locked path with
   `EXECUTE_TIME_DELAY_*` held by the owner, and no `SIGN_META_APPROVE` on that selector for the
   bounded role (meta-approve does not wait for `releaseTime`).

The gate's budget under the gate's rules bounds what that **selector** can spend. Until a bounded
flow also rejects nonzero **attached payments** on-chain, a signer who can submit a meta-transaction
can still move account funds through attached payouts to recipients and tokens on the
`ATTACHED_PAYMENT_RECIPIENT_SELECTOR` / `ERC20_TRANSFER_SELECTOR` whitelists. Those lists are
**global per selector**, not per role — keep them empty on a bounded account, require the bounded
path to reject attached payments, or obtain human approval of the whole transaction. Do not treat
signer-specific grants on the payment selectors as a safeguard, and do not treat the gate budget as
the signer's worst case while those lists allow payouts. The same gate shape fits other targets: a
swap router wrapper that fixes the pair and slippage, or a spender gate that approves an exact
amount to one known contract and resets it after use.

## 🔄 **Complete Workflow Example**

### **Setup: Whitelist the Target and Grant the Flow**

For an ERC-20 transfer (built-in schema) the account needs, in this order: the token whitelisted
for `transfer(address,uint256)` (guard batch), then the signer and broadcaster roles granted the
action on **both** the execution selector and the handler (role batch). Whitelist is not
permission: either missing still refuses. The [Getting Started walkthrough](./getting-started.md#governed-flow-walkthrough-runnable)
runs these steps end to end.

```typescript
import { EngineBlox, CORE_ROLE_HASHES, grantFlow, flowGrantActions, metaRequestAndApproveFlow } from '@bloxchain/sdk'

// 1. Guard batch: whitelist the token (see "Add Target to Whitelist")
// 2. Role batch: owner signs, broadcaster executes. OWNER_ROLE and BROADCASTER_ROLE already hold
//    the handler grant from initialize, so the reader-aware grantFlow only adds what is missing.
const plans = await grantFlow(
  metaRequestAndApproveFlow(EngineBlox.ERC20_TRANSFER_SELECTOR, {
    signerRole: CORE_ROLE_HASHES.OWNER_ROLE,
    broadcasterRole: CORE_ROLE_HASHES.BROADCASTER_ROLE
  }),
  { reader: runtimeRBAC } // a RuntimeRBAC built with readAs: a role holder
)
const roleActions = flowGrantActions(plans) // submit as a role config batch
```

### **Execute: Call Whitelisted Function**

```typescript
import { encodeFunctionData, erc20Abi } from 'viem'
import {
  MetaTransactionSigner,
  EngineBlox,
  GUARD_CONTROLLER_FUNCTION_SELECTORS,
  TxAction,
  metaTxDeadlineFor,
  governedWriteGas
} from '@bloxchain/sdk'

// executionParams are the call's arguments without the selector
const transferParams = `0x${encodeFunctionData({
  abi: erc20Abi,
  functionName: 'transfer',
  args: [recipientAddress, amount]
}).slice(10)}` as const

const metaTxParams = await guardController.createMetaTxParams(
  accountAddress,
  GUARD_CONTROLLER_FUNCTION_SELECTORS.REQUEST_AND_APPROVE_EXECUTION_SELECTOR,
  TxAction.SIGN_META_REQUEST_AND_APPROVE,
  await metaTxDeadlineFor(publicClient, 600),
  0n,
  ownerAddress
)

const innerGasLimit = 120_000n // the token call itself
// The schema registered by initialize carries the operation type (keccak256("ERC20_TRANSFER"))
const { operationType } = await guardController.getFunctionSchema(EngineBlox.ERC20_TRANSFER_SELECTOR)
const signer = new MetaTransactionSigner(publicClient, ownerWalletClient, accountAddress, chain)
const unsigned = await signer.createUnsignedMetaTransactionForNew(
  {
    requester: ownerAddress,
    target: tokenAddress,
    value: 0n,
    gasLimit: innerGasLimit,
    operationType,
    executionSelector: EngineBlox.ERC20_TRANSFER_SELECTOR,
    executionParams: transferParams
  },
  metaTxParams
)
// Sign the EIP-712 typed data. The engine recovers the raw EIP-712 digest, so never use
// signMessage / personal_sign here: they add the EIP-191 prefix and the call reverts InvalidSignature.
const signed = await signer.signMetaTransactionWithWallet(unsigned)

const result = await guardController.requestAndApproveExecution(signed, {
  from: broadcasterAddress,
  gas: governedWriteGas('requestAndApprove', innerGasLimit, { network }),
  assertInner: true // a mined receipt is not a result
})
await result.wait()
```

## 📡 **Event Monitoring**

### **Listen for Guard Configuration Events**

Contracts emit **`ComponentEvent(bytes4 functionSelector, bytes data)`**. For guard config, filter by the executeGuardConfigBatch selector and decode `data` as `(GuardConfigActionType, bytes4 functionSelector, address target)`. See [generated contract API](./core/).

```typescript
const unwatch = publicClient.watchContractEvent({
  address: contractAddress,
  abi: guardController.abi,
  eventName: 'ComponentEvent',
  onLogs: (logs) => {
    logs.forEach(log => {
      if (log.args.functionSelector === executeGuardConfigBatchSelector) {
        const decoded = decodeAbiParameters(/* ... */, log.args.data)
        console.log('Guard config:', decoded)
      }
    })
  }
})
unwatch()
```

## 🛡️ **Security Features**

### **1. Whitelist Validation**

> **Scope: the guard checks `(target, selector)` — and nothing else.** It does **not** decode calldata, so it
> sees neither the amount nor a router's inner `bytes[]`. Whitelisting a token for `transfer(address,uint256)`
> permits *any* amount to *any* recipient the call names; whitelisting a router permits every command its
> `execute` can carry. **A whitelist is not a spend limit** — do not describe it as one to a user or an
> auditor. Amount- and destination-aware enforcement is separate protocol work, not a guard configuration.
> See [What the guard does not see](./five-things-the-revert-will-teach-you.md#what-the-guard-does-not-see).

For **external** contract targets, the address must be on the per-function-selector whitelist (unless the engine rule below applies):

```typescript
const targets = await guardController.getFunctionWhitelistTargets(functionSelector)
if (!targets.includes(targetAddress)) {
  throw new Error('Target not whitelisted for this function')
}
```

**`target == address(this)` (engine vs `GuardController`):**

- **`EngineBlox._validateTargetWhitelist`:** Once the **execution selector** is registered, **`TxParams.target == address(this)`** is **always allowed** and **does not** require `address(this)` to appear in `functionTargetWhitelist[executionSelector]`. That supports **internal / composed** execution (macros, vault logic on the same contract) without bloating every whitelist with the state machine’s own address. **RBAC** (who may request/approve/execute) still applies; the whitelist is not the only control plane.
- **Native-transfer destinations are open:** For **`NATIVE_TRANSFER_SELECTOR`**, the engine checks the destination is non-zero and the selector is registered, then returns — there is **no** destination whitelist. Execution still uses empty calldata (no function selector or arguments are forwarded), but the destination is invoked with `call{value}` like any other ETH send: if the destination is a contract, its **`receive` / `fallback` runs with the account as `msg.sender`** (including for a zero-value transfer). When **`gasLimit` is `0`**, the engine requests the remaining gas for that call (`gasleft()`), subject to the EVM’s **63/64** forwarding cap (EIP-150); prefer a **positive `gasLimit`** when paying contracts so the stipend is an explicit upper bound. A role grant for native transfer therefore means the holder may pay **any** non-zero address and may trigger that address’s receive/fallback — control who may send via RBAC, not via a destination list. **`ADD_TARGET_TO_WHITELIST`** under `NATIVE_TRANSFER_SELECTOR` reverts **`NotSupported`**; **`REMOVE_TARGET_FROM_WHITELIST`** still works to clear stale rows, and any leftover rows are ignored.
- **Attached payouts:** Recipient and ERC20 token contracts are still validated under **`ATTACHED_PAYMENT_RECIPIENT_SELECTOR`** / **`ERC20_TRANSFER_SELECTOR`** when amounts are non-zero.
- **`GuardController` public entrypoints:** In addition to the engine, **`_validateNotInternalFunction`** blocks **`target == address(this)`** unless the **execution selector** is an allowed **system macro** selector (e.g. native transfer–class flows). So arbitrary “call any internal selector on self” is **not** exposed through the standard `GuardController` execute paths, while the engine’s whitelist rule remains as documented above for other integrations.

**Attached payments (`executeWithPayment`):** payout policy uses two extra whitelist keys (registered when GuardController definitions load—same `ADD_TARGET_TO_WHITELIST` batch flow). Base-only state machines that use attached payments without GuardController must register these schemas separately (see `PaymentTestHelper` in tests). The core engine reverts (`ResourceNotFound`) if whitelist validation runs for a selector that is not yet in the supported-function set—there is no silent skip.

| Selector (see `EngineBlox` SDK / Solidity) | What to whitelist |
|---------------------------------------------|-------------------|
| `ATTACHED_PAYMENT_RECIPIENT_SELECTOR` | `payment.recipient` for native and ERC20 attached payouts |
| `ERC20_TRANSFER_SELECTOR` (`transfer(address,uint256)`) | `payment.erc20TokenAddress` — token contracts the vault may pay out via `safeTransfer` |

**ERC20 token model (attached payouts):** The engine transfers the **nominal** `erc20TokenAmount` via `safeTransfer` and does **not** verify recipient **credits** against balance deltas. **Fee-on-transfer, deflationary, rebasing, or otherwise non-standard ERC20 tokens are not supported** for attached payments—use conventional tokens only, or you risk accounting mismatch and disputes.

Primary execution still uses `TxParams.target` whitelisted under the **execution** function selector (e.g. mint). `NATIVE_TRANSFER_SELECTOR` is the exception: its destination is not whitelist-gated (see above).

### **2. Function Schema Protection**

Protected function schemas cannot be unregistered:

```typescript
const schema = await guardController.getFunctionSchema(functionSelector)
if (schema.isProtected) {
  console.log('This function schema is protected')
}
// schema is the full FunctionSchema (functionSignature, functionSelector, operationType, operationName, supportedActionsBitmap, isProtected, handlerForSelectors)
```

### **3. Role-Based Permissions**

Combine with RuntimeRBAC for role-based access control. A governed call checks the action on the
execution selector **and** on the handler it is submitted through; `missingFlowGrants` names the
half that is missing (the contract's `NoPermission` / `SignerNotAuthorized` carry only the wallet):

```typescript
import { RuntimeRBAC, missingFlowGrants, TxAction } from '@bloxchain/sdk'

const reader = new RuntimeRBAC(publicClient, undefined, accountAddress, chain, ownerAddress) // readAs: a role holder
const check = await missingFlowGrants(reader, signerAddress, {
  executionSelector: functionSelector,
  action: TxAction.SIGN_META_REQUEST_AND_APPROVE
})
if (check.missing.length > 0) throw new Error(check.message)
```

## 🔧 **Advanced Usage**

### **Native Token Transfers**

GuardController supports native token (ETH) transfers:

```typescript
// Use special selector for native transfers
const NATIVE_TRANSFER_SELECTOR = '0xd8cb519d' // bytes4(keccak256("__bloxchain_native_transfer__()"))

const metaTx = await guardController.generateUnsignedMetaTransactionForNew(
  signerAddress,
  recipientAddress,
  ethAmount, // value to send
  100000n, // gas limit
  GUARD_CONTROLLER_OPERATION_TYPES.NATIVE_TRANSFER,
  NATIVE_TRANSFER_SELECTOR,
  '0x', // empty params for native transfer
  metaTxParams
)

// Sign and execute
```

`recipientAddress` does **not** need a whitelist entry: native-transfer destinations are open (non-zero only), and adding one under `NATIVE_TRANSFER_SELECTOR` reverts `NotSupported`. RBAC on the selector still decides who may request, approve, or sign. Do not pass native payees as `targets` to `flowReadiness` — it reads the generic whitelist and would report them as missing.

Set a **positive `gasLimit`** in the example above when the recipient is a contract (the sample `100000n` is a starting point — size it for that destination’s receive/fallback). Leaving `gasLimit` at `0` requests the remaining gas for the call (`gasleft()`), subject to the EVM’s **63/64** forwarding cap (EIP-150).

> Design note: `NATIVE_TRANSFER_SELECTOR` is a convenience path for ETH-only transfers (empty params). Empty calldata does **not** mean “no code runs”: contract recipients still execute `receive` / `fallback`.
> Non-native selectors may still intentionally forward ETH to payable targets for edge-case workflows; default practice is to keep `value = 0` for standard function calls.

**Guard-config batches and native destinations (`1.1.0`):** Do **not** include `ADD_TARGET_TO_WHITELIST` under `NATIVE_TRANSFER_SELECTOR` in setup or migration batches aimed at `1.1.0` accounts — that action reverts `NotSupported` and **fails the whole batch**, so other valid actions in the same batch (for example adding an ERC-20 token to a different selector’s list) are rolled back too. Drop native-destination ADD rows; keep REMOVEs only if you are clearing stale `1.0.0` rows. Deployed `1.0.0` accounts still use a destination whitelist for native transfers.

### **Time-Locked Operations**

For operations requiring additional security:

> **Meta-approve does not wait.** The time lock applies to the **direct** approve below. A
> meta-transaction approve (`approveTimeLockExecutionWithMetaTx`, `SIGN_META_APPROVE`) is checked
> for the signer's role, deadline and nonce, but **not** for `releaseTime`: a role that holds
> `SIGN_META_APPROVE` on this selector can approve immediately after the request. If the delay is
> your review window, do not grant `SIGN_META_APPROVE` on that selector. `flowReadiness` lists such a
> grant under `warnings`.

```typescript
import { txIdFromReceipt } from '@bloxchain/sdk'

// Step 1: Request time-locked execution
const request = await guardController.executeWithTimeLock(
  targetAddress,
  value,
  functionSelector,
  params,
  gasLimit,
  operationType,
  { from: requesterAddress }
)

// Read the transaction ID from the receipt's TransactionEvent
const receipt = await request.wait()
const txId = txIdFromReceipt(receipt, { address: accountAddress })
if (txId === undefined) {
  throw new Error('No single TransactionEvent txId in receipt; check address filter or logs')
}

// Step 2: Wait for timelock period to expire
// ... wait ...

// Step 3: Approve execution (only when txId is known)
await guardController.approveTimeLockExecution(
  txId,
  { from: approverAddress }
)
```

## 🧪 **Testing**

### **Unit Testing**

```typescript
import { describe, it, expect } from 'vitest'

describe('GuardController', () => {
  it('should return whitelisted targets', async () => {
    const targets = await guardController.getFunctionWhitelistTargets(functionSelector)
    expect(Array.isArray(targets)).toBe(true)
  })

  it('should check function schema', async () => {
    const schema = await guardController.getFunctionSchema(functionSelector)
    expect(schema).toBeDefined()
  })
})
```

### **Integration Testing**

```typescript
describe('GuardController Integration', () => {
  it('should complete full execution workflow', async () => {
    // Register function
    const registerAction = {
      actionType: GuardConfigActionType.REGISTER_FUNCTION,
      data: encodeAbiParameters(/* ... */)
    }

    await guardController.guardConfigBatchRequestAndApprove(metaTx, { from: broadcaster })

    // Verify function registered
    const schema = await guardController.getFunctionSchema(functionSelector)
    expect(schema.functionSelector).toBe(functionSelector)

    // Add target to whitelist
    const whitelistAction = {
      actionType: GuardConfigActionType.ADD_TARGET_TO_WHITELIST,
      data: encodeAbiParameters(/* ... */)
    }

    await guardController.guardConfigBatchRequestAndApprove(metaTx, { from: broadcaster })

    // Execute function
    const txHash = await guardController.requestAndApproveExecution(executionMetaTx, { from: broadcaster })
    expect(txHash).toBeTruthy()
  })
})
```

## 🚨 **Common Issues**

### **Issue: "Target not whitelisted"**
**Solution**: Add the target to the whitelist using `ADD_TARGET_TO_WHITELIST` action in a guard config batch.

### **Issue: "Function schema not found"**
**Solution**: Register the function schema using `REGISTER_FUNCTION` action via GuardController (not RuntimeRBAC).

### **Issue: A configured-looking account still reverts**
**Solution**: Check all three prerequisites in one call with **`flowReadiness`** — schema registered, target whitelisted, and a role holding the right actions on the execution selector. It fails closed (`open` is true only if every row holds) and names what is missing. See [Probe the flow before you send it](./five-things-the-revert-will-teach-you.md#probe-the-flow-before-you-send-it).

### **Issue: "Transaction execution failed"**
**Solution**: Ensure:
1. Function schema is registered
2. Target is whitelisted for the function
3. Caller has appropriate role permissions (via RuntimeRBAC)
4. Gas limit is sufficient (a `gasLimit` of **0** in `TxParams` means "forward all remaining gas" — equivalent to `gasleft()`. Set a positive value for a strict upper bound.)

### **Issue: "Handler selector mismatch"**
**Solution**: `HandlerForSelectorMismatch` has two sources. At **grant** time, `addFunctionToRole` rejects a `handlerForSelectors` entry the schema does not list — a selector you registered at runtime must **self-reference**, because `_registerGuardedFunction` hard-codes `enforceHandlerRelations: true` with `handlerForSelectors: [self]`. At **call** time, `_validateExecutionAndHandlerPermissions` requires the execution selector to appear in the *handler's* schema `handlerForSelectors` when that schema is strict. Use `resolveHandlerForSelectors(guardController, selector)` to derive the grant value from the schema instead of guessing; see [Five things the revert will teach you](./five-things-the-revert-will-teach-you.md#2-a-selector-you-registered-yourself-must-self-reference).

### **Issue: OWNER cannot call `executeWithPayment`**
**Solution**: Default `GuardControllerDefinitions` registers the **schema** for `executeWithPayment` (`EXECUTE_WITH_PAYMENT_SELECTOR` in `contracts/core/execution/lib/definitions/GuardControllerDefinitions.sol`) but intentionally **does not** grant an `OWNER_ROLE` `FunctionPermission` for it—the permission surface is kept minimal out of the box.

**You cannot fix this with guard-config:** `getGuardConfigActionSpecs()` / `GuardConfigActionType` only cover whitelist add/remove, `REGISTER_FUNCTION`, and `UNREGISTER_FUNCTION`—there is no guard-config action to attach a selector to a role.

**Add the grant via RBAC (role-config) after init:** use `roleConfigBatchRequestAndApprove` → `executeRoleConfigBatch` with `RoleConfigActionType.ADD_FUNCTION_TO_ROLE`, following the encoders and **batch ordering constraints** in `contracts/core/access/lib/definitions/RuntimeRBACDefinitions.sol`, and satisfy **schema / handler rules** from `GuardControllerDefinitions.sol` (e.g. `handlerForSelectors` for `executeWithPayment` must match what `addFunctionToRole` enforces against that schema).

### **Issue: `NATIVE_TRANSFER_SELECTOR` not found / native ETH flows revert**
**Solution**: `GuardControllerDefinitions` already registers the `NATIVE_TRANSFER_SELECTOR` pseudo-schema (plus `ATTACHED_PAYMENT_RECIPIENT_SELECTOR` and `ERC20_TRANSFER_SELECTOR`). If your contract inherits from a **base-only** state machine **without** loading `GuardControllerDefinitions`, you must register these schemas manually via a guard-config or definition bundle.

### **Issue: Unregistered function still has whitelist entries / hooks**
**Solution**: `EngineBlox.unregisterFunction` removes the schema and supported-function membership but does **not** sweep `functionTargetWhitelist` or `functionTargetHooks` for that selector. Stale rows are inert while the selector is absent (whitelist checks revert `ResourceNotFound`), but they **reappear** if the selector is re-registered. Clear whitelist rows explicitly with `REMOVE_TARGET_FROM_WHITELIST` before or after unregistering (hook rows are reserved storage that core never calls; only an extension exposing `clearHook` can remove them).

### **Issue: Payment failure rolls back the entire execution**
**Solution**: This is **intentional all-or-nothing** atomicity. If the main call succeeds but `executeAttachedPayment` reverts (e.g. insufficient balance, whitelist mismatch), the whole approval/execute transaction reverts including the main effect. Ensure payment prerequisites (balance, whitelist) are met before submitting.

## 📚 **Related Documentation**

- [Five things the revert will teach you](./five-things-the-revert-will-teach-you.md) - Whitelist vs permission, the self-handler rule, meta-approve vs timelock, and what the guard does not see
- [RuntimeRBAC Guide](./runtime-rbac.md) - Role and permission management
- [API Reference](./api-reference.md) - Complete API documentation
- [State Machine Engine](./state-machine-engine.md) - State machine architecture
- [Best Practices](./best-practices.md) - Development guidelines

---
