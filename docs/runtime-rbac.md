# RuntimeRBAC Contract Integration

The `RuntimeRBAC` class provides type-safe access to Bloxchain RuntimeRBAC contracts with dynamic role-based access control and flexible permission management.

## 🎯 **Overview**

RuntimeRBAC extends BaseStateMachine with advanced role management:
- **Dynamic role creation** and management via batch configuration
- **Flexible permission system** with function-level access control
- **Meta-transaction support** for role operations
- **Event-driven role updates** for external monitoring

**Note**: Function schema registration has been moved to GuardController for better architectural separation. RuntimeRBAC focuses on role and permission management, while GuardController handles execution control and function schema management.

## 🚀 **Quick Start**

```typescript
import { RuntimeRBAC } from '@bloxchain/sdk' // ESM-only package: import, not require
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

// Create RuntimeRBAC instance
const runtimeRBAC = new RuntimeRBAC(
  publicClient,
  walletClient,
  '0x...', // contract address
  mainnet
)
```

## 📖 **Core Features**

### **1. Role Management**

#### **Get Role Information**
```typescript
const role = await runtimeRBAC.getRole('0x...') // role hash
console.log('Role info:', {
  name: role.roleName,
  hash: role.roleHash,
  maxWallets: role.maxWallets,
  walletCount: role.walletCount,
  isProtected: role.isProtected
})
```

#### **Check Account Role**
```typescript
const hasRole = await runtimeRBAC.hasRole(
  '0x...', // role hash
  '0x...'  // account address
)
console.log('Account has role:', hasRole)
```

#### **Get Authorized Wallets in Role**
```typescript
const wallets = await runtimeRBAC.getAuthorizedWallets('0x...') // role hash
console.log('Authorized wallets in role:', wallets)
```

#### **Get Roles for Wallet**
```typescript
const roles = await runtimeRBAC.getWalletRoles('0x...') // wallet address
console.log('Roles for wallet:', roles)
// Returns array of role hashes assigned to the wallet
// Uses reverse index for efficient O(n) lookup where n = wallet's role count
```

#### **Get Supported Roles**
```typescript
const roles = await runtimeRBAC.getSupportedRoles()
console.log('Supported roles:', roles)
```

### **2. Function Schema Management**

#### **Get Function Schema**
```typescript
const schema = await runtimeRBAC.getFunctionSchema('0xa9059cbb') // function selector
console.log('Function schema:', {
  signature: schema.functionSignature,
  selector: schema.functionSelector,
  operationType: schema.operationType,
  operationName: schema.operationName,
  supportedActionsBitmap: schema.supportedActionsBitmap,
  isProtected: schema.isProtected,
  handlerForSelectors: schema.handlerForSelectors
})
// Supported actions as array: EngineBlox.convertBitmapToActions(schema.supportedActionsBitmap)
```

#### **Get Supported Functions**
```typescript
const functions = await runtimeRBAC.getSupportedFunctions()
console.log('Supported functions:', functions)
```

### **3. Permission Management**

#### **Get Active Role Permissions**
```typescript
const permissions = await runtimeRBAC.getActiveRolePermissions('0x...') // role hash
permissions.forEach(permission => {
  console.log('Permission:', {
    functionSelector: permission.functionSelector,
    grantedActionsBitmap: permission.grantedActionsBitmap,
    handlerForSelectors: permission.handlerForSelectors
  })
})
```

#### **Check Action Permission**

A governed call needs the action on the execution selector **and** on the handler it is submitted
through. `missingFlowGrants` checks both and names the missing half (reads are role-gated, so the
reader needs a `readAs` role holder):

```typescript
import { missingFlowGrants, TxAction, EngineBlox } from '@bloxchain/sdk'

const check = await missingFlowGrants(runtimeRBAC, walletAddress, {
  executionSelector: EngineBlox.ERC20_TRANSFER_SELECTOR,
  action: TxAction.SIGN_META_REQUEST_AND_APPROVE
  // handlerSelector defaults to requestAndApproveExecution
})
// missingFlowGrants only covers this wallet's grants on the two selectors — not the
// broadcaster half or the target whitelist. Say "grants present," not "ready."
console.log(check.missing.length === 0 ? 'checked grants present' : check.message)
// flowReadiness(account, { selector, targets, roles }) probes **one** execution selector
// (schema + whitelist + grants). It is not full dual-selector meta-tx readiness by itself —
// keep a missingFlowGrants (or second flowReadiness) check for the handler selector too.
```

#### **Handler vs execution selectors (how `EngineBlox` enforces wiring)**

Role permissions store a **`handlerForSelectors`** array on each **`FunctionPermission`**. On-chain behavior is split as follows (see `contracts/core/lib/EngineBlox.sol`):

1. **Grant time (`addFunctionToRole`):** `_validateHandlerForSelectors` checks that every entry in the permission’s `handlerForSelectors` is allowed by the **function schema** for that **`functionSelector`** when the schema has **`enforceHandlerRelations`** (strict mode). This does **not** re-run on every `hasActionPermission` read.

2. **Runtime permission (`hasActionPermission` / `roleHasActionPermission`):** Only whether the wallet’s roles include the **`functionSelector`** and the **`TxAction`** bitmap. The stored **`handlerForSelectors`** list on the role is **not** consulted again on each call.

3. **Meta / dual-selector paths (`_validateExecutionAndHandlerPermissions`):** Requires **`hasActionPermission`** for both **`executionSelector`** and **`handlerSelector`**. If the **handler** function schema has **`enforceHandlerRelations`**, the engine also requires **`executionSelector`** to appear in **`functions[handlerSelector].handlerForSelectors`** — a **global** handler→execution graph on the **schema**, independent of which role row granted access.

4. **Flexible schemas:** If **`enforceHandlerRelations`** is false for a schema, that global pairing check is skipped by design. The **`@custom:security OPERATIONAL MODES`** discussion (strict vs flexible handler wiring) lives on **`EngineBlox.registerFunction`** in `contracts/core/lib/EngineBlox.sol`—that is the schema-registration entry point (this repository does not expose a separate `registerFunctionSchema` symbol). When wiring roles, whitelists, and meta-tx flows in production, follow the **action ordering and batch constraints** in `contracts/core/access/lib/definitions/RuntimeRBACDefinitions.sol` (role-config / meta) and `contracts/core/execution/lib/definitions/GuardControllerDefinitions.sol` (guard-config / macros) so schemas, grants, and calls stay consistent.

## 🔄 **Batch Configuration Workflow**

RuntimeRBAC uses batch configuration for all role and function management operations. This allows multiple changes to be applied atomically via meta-transactions.

### **Role Configuration Actions**

The batch system supports the following action types:

```typescript
enum RoleConfigActionType {
  CREATE_ROLE,
  REMOVE_ROLE,
  ADD_WALLET,
  REVOKE_WALLET,
  ADD_FUNCTION_TO_ROLE,
  REMOVE_FUNCTION_FROM_ROLE
}
```

- [GuardController documentation](./guard-controller.md) for function schema management.

### **Create Role via Batch**

`CREATE_ROLE` takes a name and a wallet limit only. Wallets and function grants are separate
actions, and a batch applies them in order, so one batch can create the role, add its wallet and
grant it a flow:

```typescript
import {
  MetaTransactionSigner,
  RoleConfigActionType,
  TxAction,
  EngineBlox,
  CORE_ROLE_HASHES,
  RUNTIME_RBAC_FUNCTION_SELECTORS,
  RUNTIME_RBAC_OPERATION_TYPES,
  roleHash,
  encodeCreateRole,
  encodeAddWallet,
  grantFlow,
  flowGrantActions,
  metaRequestAndApproveFlow,
  roleConfigBatchExecutionParams,
  batchGas,
  withOuterHeadroom,
  metaTxDeadlineFor
} from '@bloxchain/sdk'

// RuntimeRBACDefinitions address: getOfficialAddress(network, 'RuntimeRBACDefinitions') on an
// official network, or your own deployment. The encoders below are offline.
const TREASURY = roleHash('TreasuryManager') // keccak256 of the name, as on chain

// Whitelisting the token for transfer does **not** constrain arguments: the agent can
// authorize any amount to any recipient the token accepts. For bounded authority, whitelist
// a gate selector instead — see [Policy targets](./guard-controller.md#policy-targets-whitelist-a-gate-not-the-raw-call).
const flowPlans = await grantFlow(
  metaRequestAndApproveFlow(EngineBlox.ERC20_TRANSFER_SELECTOR, {
    signerRole: TREASURY,
    broadcasterRole: CORE_ROLE_HASHES.BROADCASTER_ROLE
  }),
  { reader: runtimeRBAC } // skips halves BROADCASTER_ROLE already holds
)

const actions = [
  { actionType: RoleConfigActionType.CREATE_ROLE, data: encodeCreateRole(publicClient, rbacDefinitions, 'TreasuryManager', 5n) },
  { actionType: RoleConfigActionType.ADD_WALLET, data: encodeAddWallet(publicClient, rbacDefinitions, TREASURY, agentAddress) },
  ...flowGrantActions(flowPlans)
]

const gasLimit = batchGas('roleConfig', actions.length, { network }) // per action, network-scaled

const metaTxParams = await runtimeRBAC.createMetaTxParams(
  accountAddress,
  RUNTIME_RBAC_FUNCTION_SELECTORS.ROLE_CONFIG_BATCH_META_SELECTOR,
  TxAction.SIGN_META_REQUEST_AND_APPROVE,
  await metaTxDeadlineFor(publicClient, 3600), // a duration, not a timestamp
  0n, // no max gas price
  ownerAddress
)

const signer = new MetaTransactionSigner(publicClient, ownerWalletClient, accountAddress, chain)
const unsigned = await signer.createUnsignedMetaTransactionForNew(
  {
    requester: ownerAddress,
    target: accountAddress,
    value: 0n,
    gasLimit,
    operationType: RUNTIME_RBAC_OPERATION_TYPES.ROLE_CONFIG_BATCH,
    executionSelector: RUNTIME_RBAC_FUNCTION_SELECTORS.ROLE_CONFIG_BATCH_EXECUTE_SELECTOR,
    executionParams: roleConfigBatchExecutionParams(publicClient, rbacDefinitions, actions)
  },
  metaTxParams
)
// Sign the EIP-712 typed data. The engine recovers the raw EIP-712 digest, so never use
// signMessage / personal_sign here: they add the EIP-191 prefix and the call reverts InvalidSignature.
const signed = await signer.signMetaTransactionWithWallet(unsigned)

// Execute via broadcaster
const result = await runtimeRBAC.roleConfigBatchRequestAndApprove(signed, {
  from: broadcasterAddress,
  gas: withOuterHeadroom(gasLimit),
  assertInner: true // throw if the batch was recorded FAILED inside a successful receipt
})
await result.wait()
```

#### **Grant a governed flow (both halves)**

`ADD_FUNCTION_TO_ROLE` on the execution selector alone is not enough. The engine checks the action
on the **execution selector** (for example ERC-20 `transfer`) **and** on the **handler selector** it
was submitted through (for example `requestAndApproveExecution`); missing either reverts
`NoPermission(caller)` or `SignerNotAuthorized(signer)`, and neither error names the selector.
`grantFlow` plans both `ADD_FUNCTION_TO_ROLE` actions per role; with a `reader` it derives
`handlerForSelectors` from the schema, skips halves the role already holds, and throws instead of
re-granting a selector the role holds with different actions. `missingFlowGrants` answers the
reverse question after a refusal. The target also has to be whitelisted (a guard batch):
whitelist is not permission, and either missing still refuses.

### **Add Wallet to Role via Batch**

```typescript
import { RoleConfigActionType, encodeAddWallet } from '@bloxchain/sdk'

const addWalletAction = {
  actionType: RoleConfigActionType.ADD_WALLET,
  data: encodeAddWallet(publicClient, rbacDefinitions, roleHashValue, walletAddress)
}

// Batch, sign and submit as in "Create Role via Batch"
```

### **Add Function Permission to Role via Batch**

**Note**: The function schema must be registered via GuardController before adding permissions.
For a flow someone will actually call, prefer `grantFlow` (both halves) over a single grant.

```typescript
import { RoleConfigActionType, TxAction, encodeAddFunctionToRole, resolveHandlerForSelectors, createBitmapFromActions } from '@bloxchain/sdk'

const addFunctionToRoleAction = {
  actionType: RoleConfigActionType.ADD_FUNCTION_TO_ROLE,
  data: encodeAddFunctionToRole(publicClient, rbacDefinitions, roleHashValue, {
    functionSelector: '0xa9059cbb', // transfer(address,uint256)
    grantedActionsBitmap: createBitmapFromActions([
      TxAction.EXECUTE_TIME_DELAY_REQUEST,
      TxAction.EXECUTE_TIME_DELAY_APPROVE,
      TxAction.EXECUTE_TIME_DELAY_CANCEL
    ]),
    // Self-reference for a runtime-registered selector; for built-ins read it from the schema
    handlerForSelectors: await resolveHandlerForSelectors(reader, '0xa9059cbb')
  })
}

// Batch, sign and submit as in "Create Role via Batch"
```

## 📡 **Event Monitoring**

### **Listen for Role Configuration Events**

Contracts emit **`ComponentEvent(bytes4 functionSelector, bytes data)`**. For RBAC config, filter by `executeRoleConfigBatch` selector and decode `data` as `(RoleConfigActionType, bytes32 roleHash, bytes4 functionSelector, address wallet)`. See [generated contract API](./core/) and NatSpec.

```typescript
const unwatch = publicClient.watchContractEvent({
  address: contractAddress,
  abi: runtimeRBAC.abi,
  eventName: 'ComponentEvent',
  onLogs: (logs) => {
    logs.forEach(log => {
      if (log.args.functionSelector === executeRoleConfigBatchSelector) {
        const decoded = decodeAbiParameters(/* ... */, log.args.data)
        console.log('Role config:', decoded)
      }
    })
  }
})
unwatch()
```

## 🛡️ **Security Features**

### **1. Role Protection**

Protected roles (OWNER_ROLE, BROADCASTER_ROLE, RECOVERY_ROLE) cannot be removed:

```typescript
const role = await runtimeRBAC.getRole(roleHash)
if (role.isProtected) {
  console.log('This role is protected and cannot be removed')
}
```

### **2. Wallet Limits**

Roles have maximum wallet limits:

```typescript
const role = await runtimeRBAC.getRole(roleHash)
const wallets = await runtimeRBAC.getAuthorizedWallets(roleHash)

if (wallets.length >= role.maxWallets) {
  throw new Error('Role has reached maximum wallet limit')
}
```

### **3. Function-Level Permissions**

Fine-grained permission control with action-level permissions:

```typescript
// Check a specific action on both the execution selector and its handler
const check = await missingFlowGrants(runtimeRBAC, account, {
  executionSelector: '0xa9059cbb', // transfer function selector
  handlerSelector: GUARD_CONTROLLER_FUNCTION_SELECTORS.EXECUTE_WITH_TIMELOCK_SELECTOR,
  action: TxAction.EXECUTE_TIME_DELAY_REQUEST
})

if (check.missing.length > 0) {
  throw new Error(check.message) // names the missing selector
}
```

### **4. Function Schema Protection**

Protected function schemas cannot be unregistered:

```typescript
const schema = await runtimeRBAC.getFunctionSchema(functionSelector)
if (schema.isProtected) {
  console.log('This function schema is protected and cannot be unregistered')
}
```

## 🔧 **Advanced Usage**

### **Batch Role Operations**

```typescript
import { RoleConfigActionType, roleHash, encodeCreateRole, encodeAddWallet, batchGas, maxActionsPerBatch } from '@bloxchain/sdk'

// Create multiple roles in a single batch
const actions = [
  { actionType: RoleConfigActionType.CREATE_ROLE, data: encodeCreateRole(publicClient, rbacDefinitions, 'ADMIN_ROLE', 3n) },
  { actionType: RoleConfigActionType.CREATE_ROLE, data: encodeCreateRole(publicClient, rbacDefinitions, 'MODERATOR_ROLE', 10n) },
  { actionType: RoleConfigActionType.ADD_WALLET, data: encodeAddWallet(publicClient, rbacDefinitions, roleHash('ADMIN_ROLE'), adminAddress) }
]

// Size it per action; chunk anything above maxActionsPerBatch('roleConfig', { network })
const gasLimit = batchGas('roleConfig', actions.length, { network })
// Execute via meta-transaction as in "Create Role via Batch"
```

### **Function Registration Workflow**

**Note**: Function schema registration is handled by GuardController. Use GuardController's `guardConfigBatchRequestAndApprove` with the `REGISTER_FUNCTION` action.

```typescript
import { GuardConfigActionType, TxAction, encodeRegisterFunction, grantFlow, flowGrantActions, metaRequestAndApproveFlow, CORE_ROLE_HASHES, roleHash } from '@bloxchain/sdk'
import { toFunctionSelector } from 'viem'

// Step 1: Register the function schema (guard batch, signed and submitted like a role batch)
const registerAction = {
  actionType: GuardConfigActionType.REGISTER_FUNCTION,
  data: encodeRegisterFunction(publicClient, guardDefinitions, 'withdraw(address,uint256)', 'WITHDRAW_OPERATION', [
    TxAction.SIGN_META_REQUEST_AND_APPROVE,
    TxAction.EXECUTE_META_REQUEST_AND_APPROVE
  ])
}
// Encode/sign `[registerAction]` into `signedGuardBatch` like
// [Register Function Schema](./guard-controller.md#register-function-schema)
// (`guardConfigBatchExecutionParams` + meta-tx), then submit:
const registerResult = await guardController.guardConfigBatchRequestAndApprove(signedGuardBatch, {
  from: broadcasterAddress,
  assertInner: true // runs inside wait(), not at submit
})
await registerResult.wait() // schema must be mined before grantFlow reads it

// Step 2: Grant the flow (role batch): signer and broadcaster, execution selector and handler
const plans = await grantFlow(
  metaRequestAndApproveFlow(toFunctionSelector('withdraw(address,uint256)'), {
    signerRole: roleHash('TreasuryManager'),
    broadcasterRole: CORE_ROLE_HASHES.BROADCASTER_ROLE
  }),
  { reader: runtimeRBAC }
)
const roleActions = flowGrantActions(plans)
// Encode/sign `roleActions` into `signedRoleBatch` as in [Create Role via Batch](#create-role-via-batch)
// (`roleConfigBatchExecutionParams` + meta-tx), then submit:
const roleResult = await runtimeRBAC.roleConfigBatchRequestAndApprove(signedRoleBatch, {
  from: broadcasterAddress,
  assertInner: true
})
await roleResult.wait()
```

## 🧪 **Testing**

### **Unit Testing**

```typescript
import { describe, it, expect } from 'vitest'

describe('RuntimeRBAC', () => {
  it('should return correct role information', async () => {
    const role = await runtimeRBAC.getRole(roleHash)
    expect(role.roleHash).toBe(roleHash)
    expect(role.maxWallets).toBeGreaterThan(0)
  })

  it('should check role membership', async () => {
    const hasRole = await runtimeRBAC.hasRole(roleHash, account)
    expect(typeof hasRole).toBe('boolean')
  })

  it('should get roles for wallet', async () => {
    const walletRoles = await runtimeRBAC.getWalletRoles(account)
    expect(Array.isArray(walletRoles)).toBe(true)
  })

  it('should get wallets in role', async () => {
    const wallets = await runtimeRBAC.getAuthorizedWallets(roleHash)
    expect(Array.isArray(wallets)).toBe(true)
  })
})
```

### **Integration Testing**

```typescript
describe('RuntimeRBAC Integration', () => {
  it('should complete role creation workflow', async () => {
    // Create role via batch
    const createAction = {
      actionType: RoleConfigActionType.CREATE_ROLE,
      data: encodeCreateRole(publicClient, rbacDefinitions, 'TEST_ROLE', 5n)
    }

    // Build and sign the batch as in "Create Role via Batch", then execute via broadcaster
    const result = await runtimeRBAC.roleConfigBatchRequestAndApprove(
      signedMetaTx,
      { from: broadcasterAddress, assertInner: true }
    )
    await result.wait()

    // Verify role exists
    const role = await runtimeRBAC.getRole(roleHash('TEST_ROLE'))
    expect(role.roleName).toBe('TEST_ROLE')
  })
})
```

## 🚨 **Common Issues**

### **Issue: "Role is protected"**
**Solution**: Protected roles (OWNER_ROLE, BROADCASTER_ROLE, RECOVERY_ROLE) cannot be removed. Use a different role or create a new one.

### **Issue: "Role has reached maximum wallet limit"**
**Solution**: Increase the role's wallet limit or revoke roles from other accounts before adding new ones.

### **Issue: "Function schema not found"**
**Solution**: Register the function schema via GuardController before adding it to a role. Use GuardController's `guardConfigBatchRequestAndApprove` with `REGISTER_FUNCTION` action.

### **Issue: "Insufficient permissions"**
**Solution**: Ensure the account has the required role and function permissions on **both** the execution selector and the handler selector used by the refused call. Pass that handler explicitly — for example a time-locked refusal:

```typescript
import { GUARD_CONTROLLER_FUNCTION_SELECTORS } from '@bloxchain/sdk'

const check = await missingFlowGrants(runtimeRBAC, walletAddress, {
  executionSelector,
  handlerSelector: GUARD_CONTROLLER_FUNCTION_SELECTORS.EXECUTE_WITH_TIMELOCK_SELECTOR,
  action: TxAction.EXECUTE_TIME_DELAY_REQUEST
})
console.log(check.message) // names which half is missing when check.missing.length > 0
```

Omitting `handlerSelector` defaults to `requestAndApproveExecution`, which is the wrong half for an `executeWithTimeLock` refusal. `grantFlow` plans the dual-selector fix once you know which handler to grant.

### **Issue: "Invalid role hash"**
**Solution**: Use the correct role hash. Generate it with `roleHash(roleName)` (`keccak256` of the UTF-8 name, as on chain).

### **Issue: "Handler selector mismatch"**
**Solution**: Ensure the **`handlerForSelectors`** array on the function permission is drawn from the **function schema's** own `handlerForSelectors` array — `addFunctionToRole` validates this whenever the schema sets **`enforceHandlerRelations`**, and reverts **`HandlerForSelectorMismatch(bytes4(0), <offending handler>)`** otherwise (the first argument is a placeholder; the second names the handler that was rejected).

The right value is **not** uniform, and `bytes4(0)` is never it:

- A selector **registered at runtime** via `REGISTER_FUNCTION` is created by `GuardController._registerGuardedFunction` with `enforceHandlerRelations: true` and `handlerForSelectors: [self]`, and the batch format `(string, string, TxAction[])` exposes no field to change either. Its grants must **self-reference**.
- Some **built-in** schemas also run strict mode but list a *different* handler — `roleConfigBatchRequestAndApprove` lists `[executeRoleConfigBatch]`. Self-referencing those reverts.
- **Flexible** schemas (`enforceHandlerRelations: false`) are not validated at grant time at all.

Let the SDK decide instead of guessing: **`encodeAddFunctionToRole`** defaults an omitted `handlerForSelectors` to `[functionSelector]` (correct for every runtime-registered selector), and **`resolveHandlerForSelectors(reader, selector)`** reads the schema and returns the right value for any selector — rejecting a wrong explicit value before it costs a transaction. See [Five things the revert will teach you](./five-things-the-revert-will-teach-you.md#2-a-selector-you-registered-yourself-must-self-reference).

### **Issue: `ResourceAlreadyExists` when adding a function to a role**
**Solution**: Re-adding the same selector with **`RoleConfigActionType.ADD_FUNCTION_TO_ROLE`** hits the same **`ResourceAlreadyExists`** revert as a direct **`addFunctionToRole`** would when the selector is already on the role. To change the stored permission bitmap or **`handlerForSelectors`**, include **`RoleConfigActionType.REMOVE_FUNCTION_FROM_ROLE`** in a **`roleConfigBatchRequestAndApprove` → `executeRoleConfigBatch`** flow first, then **`ADD_FUNCTION_TO_ROLE`** with the new values—the engine applies removal through that batch path; there is no supported separate public **`removeFunctionFromRole`** entrypoint for integrators. Note: for registered selectors, **`removeFunctionFromRole`** reverts with **`GrantNotRevocable`** when the schema's **`isGrantRevocable`** is false; when true, grants may be removed from protected roles (OWNER / BROADCASTER / RECOVERY) as well as custom roles.

## 📚 **Related Documentation**

- [Five things the revert will teach you](./five-things-the-revert-will-teach-you.md) - Guard/RBAC rules builders otherwise learn by revert, and `flowReadiness`
- [API Reference](./api-reference.md) - Complete API documentation
- [SecureOwnable Guide](./secure-ownable.md) - Base contract functionality
- [State Machine Engine](./state-machine-engine.md) - State machine architecture
- [Best Practices](./best-practices.md) - Development guidelines

---
