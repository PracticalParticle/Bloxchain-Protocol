# Bloxchain Protocol TypeScript SDK

[![npm version](https://img.shields.io/npm/v/@bloxchain/sdk.svg)](https://www.npmjs.com/package/@bloxchain/sdk)
[![License: MPL-2.0](https://img.shields.io/badge/License-MPL--2.0-blue.svg)](https://opensource.org/licenses/MPL-2.0)
[![TypeScript](https://img.shields.io/badge/TypeScript-6.x-blue.svg)](https://www.typescriptlang.org/)
[![Node](https://img.shields.io/badge/Node-%3E%3D18.0.0-green.svg)](https://nodejs.org/)

A comprehensive TypeScript SDK for interacting with the Bloxchain Protocol smart contracts, providing type-safe interfaces for secure multi-phase operations, dynamic role-based access control, and state abstraction.

The SDK mirrors the Nethermind-audited core protocol (`contracts/core/`). Pin an exact package version and review release notes before upgrading.

## Requirements

- **Node.js**: >= 18.0.0
- **TypeScript**: 6.x (recommended)
- **Peer dependency**: `viem` ^2.49.4 (required; align with SDK dependency, currently `2.50.x`)
- **Optional peer**: `@bloxchain/contracts` ^2.0.0 (for Solidity/ABI alignment when building apps that use both)

## 🏗️ **Unique Architecture**

Bloxchain Protocol implements a **state machine architecture** with `SecureOperationState` as the core engine, providing:

- **Centralized State Management**: All security operations flow through a unified state machine
- **Multi-Phase Transaction Processing**: Time-locked operations with request/approval workflows
- **Dynamic Role-Based Access Control**: Flexible, hierarchical permission system
- **Meta-Transaction Support**: Gasless transactions and delegated execution
- **Event-Driven Architecture**: Comprehensive audit trails and external monitoring

## Features

- **SecureOwnable**: Multi-phase ownership management with time-locked operations
- **RuntimeRBAC**: Runtime role-based access control system with batch configuration
- **Definitions**: Dynamic interaction with any definition library implementing IDefinition
- **Guardian**: State abstraction with secure operations
- **Type Safety**: Full TypeScript support with comprehensive type definitions
- **Viem Integration**: Built on top of Viem for modern Ethereum development

## 📚 Documentation

Comprehensive documentation is available in the repository root [`docs/`](https://github.com/PracticalParticle/Bloxchain-Protocol/tree/main/docs) folder:

### **🏗️ Architecture & Design**
- **[Protocol Architecture](https://github.com/PracticalParticle/Bloxchain-Protocol/blob/main/docs/bloxchain-architecture.md)** - Bloxchain protocol overview and design principles
- **[State Machine Engine](https://github.com/PracticalParticle/Bloxchain-Protocol/blob/main/docs/state-machine-engine.md)** - SecureOperationState engine and state management
- **[Architecture Patterns](https://github.com/PracticalParticle/Bloxchain-Protocol/blob/main/docs/architecture-patterns.md)** - Design patterns and best practices

### **🚀 Getting Started**
- **[Getting Started](https://github.com/PracticalParticle/Bloxchain-Protocol/blob/main/docs/getting-started.md)** - Quick setup and basic usage
- **[API Reference](https://github.com/PracticalParticle/Bloxchain-Protocol/blob/main/docs/api-reference.md)** - Complete API documentation
- **[Integrator Checklist](https://github.com/PracticalParticle/Bloxchain-Protocol/blob/main/docs/integrator-checklist.md)** - Ten things an outside builder hits, and what the SDK gives you instead
- **[SecureOwnable Guide](https://github.com/PracticalParticle/Bloxchain-Protocol/blob/main/docs/secure-ownable.md)** - Ownership management
- **[RuntimeRBAC Guide](https://github.com/PracticalParticle/Bloxchain-Protocol/blob/main/docs/runtime-rbac.md)** - Role-based access control

### **🔍 Development Tools**
- **[Best Practices](https://github.com/PracticalParticle/Bloxchain-Protocol/blob/main/docs/best-practices.md)** - Development guidelines
- **[Examples](https://github.com/PracticalParticle/Bloxchain-Protocol/blob/main/docs/examples-basic.md)** - Practical code samples
- **[Types & Interfaces](https://github.com/PracticalParticle/Bloxchain-Protocol/blob/main/docs/types-interfaces.md)** - Type definitions

**📖 [View All Documentation](https://github.com/PracticalParticle/Bloxchain-Protocol/blob/main/docs/README.md)**

## Installation

```bash
# Install the SDK and its required peer dependency
npm install @bloxchain/sdk viem

# Optional: install contracts package when building apps that use both SDK and Solidity
npm install @bloxchain/contracts
```

To install from the repository (e.g. for development):

```bash
npm install https://github.com/PracticalParticle/Bloxchain-Protocol.git#main --save
```

### Node.js ESM (`"type": "module"`)

**ESM only.** There is no CommonJS build: use `import { ... } from '@bloxchain/sdk'` (or
`await import('@bloxchain/sdk')` from CommonJS); `require('@bloxchain/sdk')` fails. Import from the
package root (plus `@bloxchain/sdk/abi`); there is no `@bloxchain/sdk/typescript` path.

The published package is **native ESM**, built with TypeScript **`module` / `moduleResolution`: `NodeNext`**. All relative imports in `sdk/typescript` source use explicit **`.js`** extensions (and `with { type: 'json' }` for ABIs) so `tsc` output loads under Node without a bundler or post-build patches.

**Requires Node.js >= 18.20.5** (JSON import attributes). Node 18.0–18.19 will fail at runtime when loading `dist/`.

When adding or moving SDK files, follow the same import style (e.g. `from './SecureOwnable.js'`, not `from './SecureOwnable'`).

From the protocol repo, run `npm run release:prepare` before publish (includes SDK build, Node ESM import of `dist/`, and selector alignment vs Solidity). Then `npm run publish:contracts` or `npm run publish:sdk`.

### Public exports (stable integrator surface)

| Export | Purpose |
|--------|---------|
| `BasicFactory`, `BASIC_FACTORY_SELECTORS` | **Official mint** (BasicFactory → BasicAccount): `cloneBlox`, `cloneBloxDeterministic`, `predictClone`, `computeCloneAddress`, `isClone`, `implementation` |
| `getOfficialBasicMint`, `OFFICIAL_MINT_CONTRACTS` | Shared CreateX catalog `BasicFactory` / `BasicAccount` from `official-deployed-addresses.json`; throws if missing or pending (no CopyBlox fallback) |
| `SECURITY_FUNCTION_SELECTORS` | SecureOwnable function selectors (`FUNCTION_SELECTORS` in Solidity definitions) |
| `RUNTIME_RBAC_FUNCTION_SELECTORS` / `GUARD_CONTROLLER_FUNCTION_SELECTORS` | Batch, timelock, payment, and execute selectors (see `types/meta-tx-signatures.ts`) |
| `ENGINE_BLOX_META_TRANSACTION_PARAM` / `ENGINE_BLOX_META_TX_PARAMS` / `metaTxHandlerSignature` | Canonical MetaTransaction tuple strings and selector builders (aligned with `EngineBlox.sol`) |
| `INTERFACE_IDS` / `ComponentDetection` / `supportsInterface` | ERC-165 checks aligned with current `I*` interfaces (strict — no fallback selector) |
| `EngineBlox`, `Definitions` | Pure helpers and definition-library reads |
| `roleConfigBatchExecutionParams`, `guardConfigBatchExecutionParams`, encoders | Batch calldata builders |
| `updateRecoveryExecutionParams`, `updateTimeLockExecutionParams` | SecureOwnable execution params via deployed `SecureOwnableDefinitions` |
| `extractErrorInfo`, `enhanceViemError` | Revert decoding and Viem error enrichment |
| `explainError`, `extractRevertData`, `decodeRevert`, `classifySignerError` | Structured failure analysis — keeps the revert bytes, names signer refusals before contract reverts |
| `META_TX_DOMAIN`, `META_TX_TYPES`, `META_TX_TYPED_DATA_TYPES_AS_SIGNED`, `buildTypedDataMessage`, `buildMetaTxTypedData` | EIP-712 meta-transaction shape, including the `EIP712Domain`-prefixed set a signer policy matches on |
| `metaTxDeadlineFor(client, ttlSeconds)` | Duration for `createMetaTxParams`'s `deadline`, corrected for latest-block drift |
| `assertInnerSuccess`, `readInnerOutcomes`, `waitForTransactionAndAssertInner`, `ENGINE_BLOX_EVENTS_ABI` | A mined transaction is not a successful one — read the inner `TxStatus` back |
| `BaseStateMachine.setReadSender()` / `readAs` argument | Query role-gated views from a wallet-less client instead of being refused `NoPermission(0x0)` |
| `@bloxchain/sdk/abi` | Typed barrel: every shipped ABI, plus `ABIS` and `ALL_ERROR_ABI` |
| `@bloxchain/sdk/abi/<Name>` | One contract's ABI as an ES module (e.g. `@bloxchain/sdk/abi/BasicFactory`, `@bloxchain/sdk/abi/BasicAccount`) |
| `@bloxchain/sdk/abi/<Name>.abi.json` | The raw ABI JSON, for tools that want the file |

## Quick Start

```typescript
import { 
  SecureOwnable, 
  RuntimeRBAC,
  GuardController,
  Definitions,
  type Address,
  type PublicClient,
  type WalletClient,
  type Chain
} from '@bloxchain/sdk';

// Initialize clients (using your preferred provider)
const publicClient: PublicClient = createPublicClient({...});
const walletClient: WalletClient = createWalletClient({...});
const chain: Chain = mainnet; // or your target chain

// Initialize SDK classes
const secureOwnable = new SecureOwnable(
  publicClient,
  walletClient,
  contractAddress,
  chain
);

const runtimeRBAC = new RuntimeRBAC(
  publicClient,
  walletClient,
  contractAddress,
  chain
);

const definitions = new Definitions(
  publicClient,
  walletClient,
  definitionsAddress,
  chain
);
```

## Minting an account (official path)

The official mint is **`BasicFactory` → `BasicAccount`**. The **CopyBlox** / **TestAccount**
examples (open factory, 1-second floor) are **not** part of this SDK and have no official
deployment; compile them from the Protocol repository if you need them for lab work.

```typescript
import official from '@bloxchain/contracts/official-deployed-addresses.json' with { type: 'json' };
import {
  BasicFactory,
  SecureOwnable,
  RuntimeRBAC,
  GuardController,
  resolveOfficialNetwork,
  getOfficialBasicMint,
  basicFactorySendGasLimit,
} from '@bloxchain/sdk';

// Shared CreateX catalog — same BasicFactory address on every declared network.
const network = resolveOfficialNetwork(official, chain.id);
const { factory: factoryAddress } = getOfficialBasicMint(network);
const factory = new BasicFactory(
  publicClient,
  walletClient,
  factoryAddress,
  chain,
  basicFactorySendGasLimit(network)
);

// The sender must be the owner. The client refuses a mismatch before any RPC.
const inputs = { deployer: owner, initialOwner: owner, index: 0n };
const predicted = await factory.predictClone(inputs);
const tx = await factory.cloneBloxDeterministic(
  { initialOwner: owner, broadcaster, recovery, timeLockPeriodSec: 86_400n, index: 0n },
  { from: owner }, // gas: network sendWithGasLimit, else 16777216; options.gas overrides
);

// A BasicAccount clone is an Account-pattern blox: bind the existing wrappers to it.
const secureOwnable = new SecureOwnable(publicClient, walletClient, predicted, chain);
const runtimeRBAC = new RuntimeRBAC(publicClient, walletClient, predicted, chain);
const guardController = new GuardController(publicClient, walletClient, predicted, chain);
```

Known limits, documented in [Getting started](https://github.com/PracticalParticle/Bloxchain-Protocol/blob/main/docs/getting-started.md#-provisioning-an-account-from-npm-alone):

- **Gas:** pass `basicFactorySendGasLimit(network)` (or use `BasicFactory.fromOfficialNetwork`); under
  the `2^24` cap only a direct EOA call fits. See [Gas and Transaction Limits](https://github.com/PracticalParticle/Bloxchain-Protocol/blob/main/docs/gas-and-transaction-limits.md).
- **I-1, networks:** Cancun-level EVM, with `EngineBlox`, the definition libraries,
  `BasicAccount` and `BasicFactory` at the same addresses on every network.

## SecureOwnable Usage

### Ownership Management

```typescript
// Request ownership transfer
const txResult = await secureOwnable.transferOwnershipRequest({
  from: ownerAddress
});

// Approve after time lock period
const approvalResult = await secureOwnable.transferOwnershipDelayedApproval(
  txId,
  { from: ownerAddress }
);

// Cancel ownership transfer
const cancelResult = await secureOwnable.transferOwnershipCancellation(
  txId,
  { from: ownerAddress }
);
```

### Meta Transactions

```typescript
import { TxAction, metaTxDeadlineFor } from '@bloxchain/sdk';

// Create meta transaction parameters (action is required in 2.x; deadline is a duration)
const metaTxParams = await secureOwnable.createMetaTxParams(
  handlerContract,
  handlerSelector,
  TxAction.SIGN_META_REQUEST_AND_APPROVE,
  await metaTxDeadlineFor(publicClient, 600),
  maxGasPrice,
  signer
);

// Generate unsigned meta transaction (executionSelector + ABI-encoded executionParams)
const metaTx = await secureOwnable.generateUnsignedMetaTransactionForNew(
  requester,
  target,
  value,
  gasLimit,
  operationType,
  executionSelector,
  executionParams,
  metaTxParams
);
```

## RuntimeRBAC Usage

RuntimeRBAC uses batch-based configuration for all role management operations. See the [RuntimeRBAC Guide](https://github.com/PracticalParticle/Bloxchain-Protocol/blob/main/docs/runtime-rbac.md) for complete examples.

### Query Functions

```typescript
// Get role information
const role = await runtimeRBAC.getRole(roleHash);
console.log(role.roleName, role.maxWallets, role.isProtected);

// Check if wallet has role
const hasRole = await runtimeRBAC.hasRole(roleHash, walletAddress);

// Get authorized wallets in role
const wallets = await runtimeRBAC.getAuthorizedWallets(roleHash);

// Get roles for a wallet
const walletRoles = await runtimeRBAC.getWalletRoles(walletAddress);

// Get supported roles
const supportedRoles = await runtimeRBAC.getSupportedRoles();

// Get active role permissions
const permissions = await runtimeRBAC.getActiveRolePermissions(roleHash);
```

### Batch Configuration

All role management (create role, add wallet, add permissions, etc.) is done via batch operations. See the [RuntimeRBAC Guide](https://github.com/PracticalParticle/Bloxchain-Protocol/blob/main/docs/runtime-rbac.md) for detailed batch configuration examples.

## Definitions Usage

The `Definitions` class provides dynamic interaction with any definition library that implements the `IDefinition` interface. This allows you to query operation types, function schemas, role permissions, and workflow definitions from any compatible contract.

### Basic Usage

```typescript
// Initialize Definitions
const definitions = new Definitions(
  publicClient,
  walletClient,
  definitionsAddress,
  chain
);

// Get all operation types
const operationTypes = await definitions.getOperationTypes();
console.log('Available operations:', operationTypes);

// Get all function schemas
const functionSchemas = await definitions.getFunctionSchemas();
console.log('Function schemas:', functionSchemas);

// Get role permissions
const rolePermissions = await definitions.getRolePermissions();
console.log('Role permissions:', rolePermissions);
```

### Workflow Management

```typescript
// Get all operation workflows
const workflows = await definitions.getOperationWorkflows();
console.log('Available workflows:', workflows);

// Get workflow for specific operation
const operationType = '0x1234...'; // operation type hash
const workflow = await definitions.getWorkflowForOperation(operationType);
console.log('Workflow for operation:', workflow);

// Get all workflow paths
const paths = await definitions.getWorkflowPaths();
console.log('Available paths:', paths);
```

### Utility Functions

```typescript
// Find operation type by name
const operationType = await definitions.getOperationTypeByName('TRANSFER_OWNERSHIP');
console.log('Operation type hash:', operationType);

// Get function schema by selector
const functionSelector = '0xabcd...';
const schema = await definitions.getFunctionSchemaBySelector(functionSelector);
console.log('Function schema:', schema);

// Check role permission for function
const roleHash = '0xefgh...';
const hasPermission = await definitions.hasRolePermission(roleHash, functionSelector);
console.log('Has permission:', hasPermission);

// Get all roles that can execute a function
const allowedRoles = await definitions.getRolesForFunction(functionSelector);
console.log('Allowed roles:', allowedRoles);
```

### Configuration Management

```typescript
// Get current configuration
const config = definitions.getConfig();
console.log('Current config:', config);

// Update configuration
definitions.updateConfig({
  chainId: 137, // Polygon
  rpcUrl: 'https://polygon-rpc.com'
});
```

## Types and Constants

### Transaction Actions

```typescript
import { TxAction } from '@bloxchain/sdk';

// Available transaction actions
TxAction.EXECUTE_TIME_DELAY_REQUEST
TxAction.EXECUTE_TIME_DELAY_APPROVE
TxAction.EXECUTE_TIME_DELAY_CANCEL
TxAction.SIGN_META_REQUEST_AND_APPROVE
TxAction.SIGN_META_APPROVE
TxAction.SIGN_META_CANCEL
TxAction.EXECUTE_META_REQUEST_AND_APPROVE
TxAction.EXECUTE_META_APPROVE
TxAction.EXECUTE_META_CANCEL
```

### Execution parameters

2.x has no execution types. A governed call names its target, its 4-byte `executionSelector`, and
`executionParams` (the ABI-encoded arguments **without** the selector):

```typescript
import { MetaTransactionBuilder } from '@bloxchain/sdk';

const txParams = MetaTransactionBuilder.createTxParams(
  requester, target, value, gasLimit, operationType, executionSelector, executionParams
);
```

### Transaction Status

```typescript
import { TxStatus } from '@bloxchain/sdk';

TxStatus.UNDEFINED
TxStatus.PENDING
TxStatus.EXECUTING
TxStatus.PROCESSING_PAYMENT
TxStatus.CANCELLED
TxStatus.COMPLETED
TxStatus.FAILED
```

### TxRecord (state machine transactions)

The canonical TypeScript shape matches on-chain `EngineBlox.TxRecord`. The completion hash field is **`resultHash`** (bytes32; zero while pending):

```typescript
import type { TxRecord } from '@bloxchain/sdk';

const tx: TxRecord = await secureOwnable.getTransaction(txId);
console.log(tx.resultHash);
```

## Error Handling

All SDK methods throw errors for failed operations. Always wrap SDK calls in try-catch blocks:

```typescript
try {
  const result = await secureOwnable.transferOwnershipRequest({
    from: ownerAddress
  });
  console.log('Transaction successful:', result.hash);
} catch (error) {
  console.error('Transaction failed:', error);
}
```

## Security Considerations

- Always validate addresses and parameters before making transactions
- Use proper time-lock periods for critical operations
- Implement proper access control using RuntimeRBAC
- Monitor transaction status and handle failures appropriately
- Keep private keys secure and never expose them in client-side code

## Versioning and stability

This package follows [Semantic Versioning](https://semver.org/). Stable releases publish to npm **`latest`**; see [CHANGELOG.md](./CHANGELOG.md). Pin the exact version in production and review release notes before upgrading.

## Security

- **Vulnerability reporting**: Do not open public GitHub issues for security vulnerabilities. See the [Security Policy](https://github.com/PracticalParticle/Bloxchain-Protocol/blob/main/SECURITY.md) for reporting instructions (e.g. security@particlecs.com).
- **Audit status**: The SDK mirrors the audited **core** protocol (`contracts/core/`), not a separate Solidity audit. Nethermind report: [audits/nethermind](https://github.com/PracticalParticle/Bloxchain-Protocol/tree/main/audits/nethermind) ([PDF](https://github.com/PracticalParticle/Bloxchain-Protocol/blob/main/audits/nethermind/Nethermind-Bloxchain-Core-NM_0828.pdf)). Pin package versions and follow your own operational review before production use.

## Support and links

- **Documentation**: [SDK and protocol guides](https://github.com/PracticalParticle/Bloxchain-Protocol/tree/main/docs) in the repository `docs/` folder; [Bloxchain Protocol README](https://github.com/PracticalParticle/Bloxchain-Protocol#readme) for protocol details
- **Issues and feature requests**: [GitHub Issues](https://github.com/PracticalParticle/Bloxchain-Protocol/issues)
- **Homepage**: [bloxchain.app](https://bloxchain.app/)
- **Author**: [Particle Crypto Security](https://particlecs.com/)

## Repository

Part of [Bloxchain Protocol](https://github.com/PracticalParticle/Bloxchain-Protocol). For protocol architecture and contract documentation, see the main repository README.

## Contributing

When contributing to the SDK:

1. Follow TypeScript best practices
2. Add comprehensive type definitions
3. Include JSDoc comments for all public methods
4. Test all new functionality thoroughly
5. Update this README with new features

## License

MPL-2.0 (Mozilla Public License 2.0). This SDK is part of the Bloxchain Protocol. See the [LICENSE](https://github.com/PracticalParticle/Bloxchain-Protocol/blob/main/LICENSE) file in the main repository.
