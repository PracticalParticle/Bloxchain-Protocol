# Meta-Transactions Guide

## Overview

The Meta-Transaction system provides a standardized way to create and sign meta-transactions for the Bloxchain system. This utility leverages the contract's own EIP-712 message hash generation to ensure signature compatibility and avoid JavaScript replication issues.

## Key Features

- **Contract-Based Message Hash Generation**: Uses the contract's `generateUnsignedMetaTransactionForNew/ForExisting` functions
- **Type-Safe Implementation**: Full TypeScript support with proper type definitions
- **Automatic Signature Verification**: Built-in signature verification and validation
- **Support for Multiple Actions**: Request, approve, and cancel operations
- **Comprehensive Error Handling**: Detailed error messages and validation
- **Flexible Workflows**: Support for programmatic, frontend wallet, and hybrid integration patterns

## Architecture

### **Three-Step Process**
1. **Create Unsigned Meta-Transaction**: Contract generates EIP-712 message hash
2. **Sign Message Hash**: Either programmatically or via external wallet
3. **Verify & Complete**: Verify signature and return complete meta-transaction

### Core Components

1. **MetaTransactionSigner**: Main class for creating and signing meta-transactions
2. **MetaTransactionBuilder**: Helper class for creating parameter structures
3. **Type Definitions**: Comprehensive TypeScript interfaces for all structures

### Security Model

The signing process follows these security principles:

1. **Contract-First Approach**: Message hash generation is delegated to the contract
2. **EIP-712 Compliance**: Full compliance with EIP-712 standard
3. **Signature Verification**: Automatic verification of generated signatures
4. **Permission Validation**: Contract-level permission checking
5. **Entrypoint binding**: On-chain verification requires `MetaTxParams.handlerSelector` to equal the selector of the **actual** public function used to submit the meta-transaction, and `handlerContract` to equal the verifying account address (same as the EIP-712 `verifyingContract`). Do not sign one handler and submit through a different sibling wrapper.
6. **Raw digest signing**: The contract’s `message` field is the final EIP-712 digest (`\x19\x01` ‖ domain ‖ structHash). Wallets must **not** use `personal_sign` or Viem `signMessage` on that 32-byte value—both wrap the payload with the EIP-191 “Ethereum signed message” prefix, so `ecrecover` on-chain will fail. Use `signTypedData` with the same domain/types as `EngineBlox` (see `signMetaTransactionWithWallet` in `metaTransaction.tsx`), or a direct hash-signing API such as `sign({ hash: digest })` for backend keys. There is **no ERC-1271** path: `verifySignature` requires a 65-byte ECDSA signature whose recovered address equals `metaTx.params.signer`. A contract owner can still send **direct** transactions as `msg.sender`; it cannot authorize owner-signed meta-tx the way a Safe validates signatures. Use an EOA (or equivalent ECDSA identity) as the meta-tx signer.
7. **Per-signer sequential nonce (replay control):** On-chain, `MetaTxParams.nonce` must equal the current **`getSignerNonce(signer)`** for that signer; after a successful meta path the contract increments **only that signer’s** nonce. **Different signers** have **independent** nonce counters, so meta-transactions from distinct signers do not serialize each other. For a **single** signer, relayers must **submit in order**—parallel unrelated intents from the same address without coordination would break replay semantics. On protocol `1.1.0`, a **`SIGN_META_REQUEST_AND_APPROVE`** signature binds the intent and the signer nonce (not a ledger id), so two **different** signers can each land a request-and-approve in the same block.
8. **`txId` in `SIGN_META_REQUEST_AND_APPROVE`:** On protocol **`1.1.0`**, the request-and-approve digest signs **`txRecord.txId = 0`**. The contract verifies the signature (`txId` must be 0, plus nonce, deadline, signer role) **before** creating the record, consumes the nonce, then assigns the ledger id `txCounter + 1` when the record is created and executes. A non-zero signed `txId` reverts `TransactionIdMismatch(0, txId)`. `generateUnsignedForNewMetaTx` returns `txId = 0`; read the real id from the result record or the `TransactionEvent` log (`txIdFromReceipt`), never from the preview. Approve / cancel of an **existing** transaction sign the **real** `txId` (so a signature for one pending transaction cannot be used on another with identical params). Accounts that use domain version **`1.0.0`** (no `protocolVersion()` selector) bind request-and-approve to the predicted `txCounter + 1` at signing time; any other request that creates a record first invalidates that signature (`InvalidSignature`)—observe `txCounter` just before signing, use short deadlines, or use request then meta-approve. Two different authorized signers who sign the **same** intent on `1.1.0` produce **two** executions; products that need co-sign semantics should de-duplicate at the app layer. See [Mixed fleet](#mixed-fleet-protocolversion).
9. **No owner-driven signature invalidation:** The protocol does not provide a global "revoke all pending signatures" mechanism. Signed-but-unsubmitted meta-transactions remain valid until their **deadline** expires or the **signer's nonce** is consumed (by submitting any valid meta-tx for that signer). To invalidate a leaked signature: (a) submit a cheap no-op meta-tx to advance the signer's nonce past the leaked one, (b) rotate the signer off the role via RBAC batch, or (c) wait for deadline. A blanket "owner revoke bitmap" would be a protocol-level addition.

## Workflow Patterns

### **Pattern 1: Programmatic Signing (Backend/Node.js)**

```typescript
import { MetaTransactionSigner, MetaTransactionBuilder } from '@bloxchain/sdk';
import type { Address, Hex } from 'viem';

// Option A — Wallet client (e.g. server HSM / browser wallet passed in): EIP-712 typed data via the SDK
const signerWithWallet = new MetaTransactionSigner(
  publicClient,
  walletClient,
  contractAddress,
  chain
);

const unsignedMetaTx = await signerWithWallet.createUnsignedMetaTransactionForNew(
  txParams,
  metaTxParams
);

const signedMetaTx = await signerWithWallet.signMetaTransactionWithWallet(unsignedMetaTx);

// Option B — Known private key: sign the contract digest directly (no EIP-191 prefix)
const signer = new MetaTransactionSigner(publicClient, undefined, contractAddress, chain);
const unsigned = await signer.createUnsignedMetaTransactionForNew(txParams, metaTxParams);
const signedWithKey = await signer.signMetaTransaction(
  unsigned,
  signerAddress as Address,
  privateKey as Hex
);

// Or one-shot with private key
const signedOneShot = await signer.createSignedMetaTransactionForNew(
  txParams,
  metaTxParams,
  signerAddress as Address,
  privateKey as Hex
);
```

### **Pattern 2: Frontend Wallet Integration**

Give the signer the user's wallet client and let the SDK sign the EIP-712 **typed data**
(`eth_signTypedData_v4`). The wallet shows the structured request, and the digest it signs is the
one the contract recovers. Never use `signMessage` / `personal_sign` on `unsignedMetaTx.message`:
both add the EIP-191 prefix, so the signature recovers a different address and the call reverts
`InvalidSignature`.

```typescript
import { MetaTransactionSigner } from '@bloxchain/sdk';
import { createWalletClient, custom, type Address } from 'viem';

const walletClient = createWalletClient({
  account: userAddress as Address,
  chain,
  transport: custom(window.ethereum)
});

const signer = new MetaTransactionSigner(publicClient, walletClient, contractAddress, chain);
const unsignedMetaTx = await signer.createUnsignedMetaTransactionForNew(txParams, metaTxParams);
const signedMetaTx = await signer.signMetaTransactionWithWallet(unsignedMetaTx); // typed data, verified locally
```

### **Pattern 3: Hybrid Approach (Frontend + Backend)**

When the signature is produced somewhere the SDK does not control (another wallet library, a
remote signer, a policy engine), hand it the exact typed-data payload and attach the result:

```typescript
import { MetaTransactionSigner } from '@bloxchain/sdk';
import { createWalletClient, custom, type Address, type Hex } from 'viem';

// Frontend: create the unsigned meta-transaction and sign its typed data
const signer = new MetaTransactionSigner(publicClient, undefined, contractAddress, chain);
const unsignedMetaTx = await signer.createUnsignedMetaTransactionForNew(txParams, metaTxParams);
const typedData = await signer.buildTypedData(unsignedMetaTx); // the account's own domain version

const walletClient = createWalletClient({
  account: userAddress as Address,
  chain,
  transport: custom(window.ethereum)
});
const signature = await walletClient.signTypedData({ account: userAddress as Address, ...typedData } as any);

// Send { unsignedMetaTx, signature } to the backend. The structs carry bigints:
// serialize them as strings (JSON.stringify cannot encode bigint) and revive them on the server.

// Backend: attach and verify (recovers the signer from the contract digest), then submit
const backendSigner = new MetaTransactionSigner(publicClient, undefined, contractAddress, chain);
const signedMetaTx = await backendSigner.createSignedMetaTransactionWithSignature(
  unsignedMetaTx,
  signature as Hex
);
```

## Usage Examples

### **Basic Setup**

```typescript
import { MetaTransactionSigner, MetaTransactionBuilder, TxAction } from '@bloxchain/sdk';
import type { Address, Hex } from 'viem';

// Initialize the signer
const signer = new MetaTransactionSigner(
  publicClient,
  walletClient,
  contractAddress,
  chain
);
```

### **Creating a New Meta-Transaction**

`executionParams` are the call's ABI-encoded arguments **without** the 4-byte selector; the
selector goes in `executionSelector`. The 2.x `TxParams` has no execution type or execution
options.

```typescript
import { encodeAbiParameters } from 'viem';
import { SECURITY_FUNCTION_SELECTORS, OPERATION_TYPES } from '@bloxchain/sdk';

// Example: a governed call whose arguments are (address newRecovery)
const executionParams = encodeAbiParameters([{ type: 'address' }], [newRecoveryAddress]);

const txParams = MetaTransactionBuilder.createTxParams(
  requesterAddress,
  contractAddress,   // target
  0n,                // value
  200_000n,          // inner gasLimit (what the engine forwards to the call)
  OPERATION_TYPES.RECOVERY_UPDATE,                                // operationType of the selector's schema
  SECURITY_FUNCTION_SELECTORS.UPDATE_RECOVERY_SELECTOR,           // executionSelector
  executionParams
);

// Deadline: use **one** of these — do not mix them for the same signature.
// 1) Offline builder (below): `latest.timestamp + ahead + ttl` with `ahead` capped.
//    Unbounded `max(wall, latest) + ttl` is unsafe (a fast client clock can stretch
//    the window arbitrarily). This sample keeps the same shape but caps `ahead` at
//    120s as a stale-lag budget: a wall clock 60s ahead extends validity by 60s;
//    the cap allows at most 120s beyond `latest + ttl`. Do not add `metaTxDeadlineFor`
//    on top of that absolute timestamp.
// 2) `account.createMetaTxParams`: pass `await metaTxDeadlineFor(client, ttl)` as a
//    *duration* only when the **chain** is stale and wall time is trusted (on-demand
//    idle). `metaTxDeadlineFor` embeds the full wall−latest drift — a fast client
//    clock extends validity the same way. Do not add another block's timestamp
//    yourself, and do not re-call `metaTxDeadlineFor` against a later block for the
//    same signature.
// On-chain `createMetaTxParams` still sets **nonce to 0**; `generateUnsignedMetaTransactionForNew`
// (or the MetaTransactionSigner unsigned helpers) fills the signer's current nonce later.
//   const metaTxParams = await account.createMetaTxParams(contractAddress, handlerSelector,
//     TxAction.SIGN_META_REQUEST_AND_APPROVE, await metaTxDeadlineFor(publicClient, 600), maxGasPrice, signerAddress)
const latest = await publicClient.getBlock();
const wall = BigInt(Math.floor(Date.now() / 1000));
const ahead = wall > latest.timestamp ? wall - latest.timestamp : 0n;
if (ahead > 120n) {
  // Do not fall through to path (2) unless wall is trusted and the chain is idle —
  // metaTxDeadlineFor would embed this same unbounded drift. Prefer fixing the
  // client clock or waiting for a fresh block.
  throw new Error(`wall clock is ${ahead}s ahead of latest block; refuse offline absolute deadline`);
}
const absoluteDeadline = latest.timestamp + ahead + 600n; // ttl once; ahead ≤ 120s stale lag only
const metaTxParams = MetaTransactionBuilder.createMetaTxParams(
  contractAddress,
  handlerSelector,   // the exact function that will submit this meta-tx
  TxAction.SIGN_META_REQUEST_AND_APPROVE,
  absoluteDeadline,  // latest (+ small stale lag) + ttl
  maxGasPrice,       // 0n = no cap
  signerAddress,
  BigInt(chain.id)
);

// Create and sign: wallet client (typed data) ...
const unsigned = await signer.createUnsignedMetaTransactionForNew(txParams, metaTxParams);
const signedMetaTx = await signer.signMetaTransactionWithWallet(unsigned);
// ... or a local key (raw digest, no EIP-191 prefix):
// await signer.createSignedMetaTransactionForNew(txParams, metaTxParams, signerAddress, privateKey)
```

### **Approving an Existing Transaction**

```typescript
// Create meta-transaction parameters for approval
const metaTxParams = MetaTransactionBuilder.createMetaTxParams(
  contractAddress,
  handlerSelector,
  TxAction.SIGN_META_APPROVE,
  absoluteDeadline,
  maxGasPrice,
  signerAddress,
  BigInt(chain.id)
);

const signedMetaTx = await signer.createSignedMetaTransactionForExisting(
  existingTxId,
  metaTxParams,
  signerAddress as Address,
  privateKey as Hex
);
```

### **Canceling a Transaction**

```typescript
// Create meta-transaction parameters for cancellation
const metaTxParams = MetaTransactionBuilder.createMetaTxParams(
  contractAddress,
  handlerSelector,
  TxAction.SIGN_META_CANCEL,
  absoluteDeadline,
  maxGasPrice,
  signerAddress,
  BigInt(chain.id)
);

const signedMetaTx = await signer.createSignedMetaTransactionForExisting(
  txIdToCancel,
  metaTxParams,
  signerAddress as Address,
  privateKey as Hex
);
```

### **Frontend Wallet Integration Example**

See also [Guard Controller](./guard-controller.md) for the same typed-data signing on a full config flow.

```typescript
import { useState } from 'react';
import { MetaTransactionSigner, MetaTransactionBuilder, TxAction, type MetaTransaction } from '@bloxchain/sdk';
import { createWalletClient, custom, type Address } from 'viem';

// React component example
const MetaTransactionComponent = () => {
  const [signedMetaTx, setSignedMetaTx] = useState<MetaTransaction | null>(null);

  const signWithWallet = async () => {
    try {
      const walletClient = createWalletClient({
        account: userAddress as Address,
        chain,
        transport: custom(window.ethereum)
      });
      const signer = new MetaTransactionSigner(publicClient, walletClient, contractAddress, chain);

      const txParams = MetaTransactionBuilder.createTxParams(
        userAddress,
        targetAddress,
        0n,
        200_000n,
        operationType,
        executionSelector,
        executionParams
      );
      const metaTxParams = MetaTransactionBuilder.createMetaTxParams(
        contractAddress,
        handlerSelector,
        TxAction.SIGN_META_REQUEST_AND_APPROVE,
        absoluteDeadline,
        maxGasPrice,
        userAddress,
        BigInt(chain.id)
      );

      const unsigned = await signer.createUnsignedMetaTransactionForNew(txParams, metaTxParams);
      setSignedMetaTx(await signer.signMetaTransactionWithWallet(unsigned)); // EIP-712 typed data
    } catch (error) {
      console.error('Signing failed:', error);
    }
  };

  return (
    <div>
      <button onClick={signWithWallet}>Sign with Wallet</button>
      {signedMetaTx && <div>Meta-transaction ready for submission!</div>}
    </div>
  );
};
```

### **Backend Service Example**

```typescript
// Backend service for meta-transaction processing
class MetaTransactionService {
  private signer: MetaTransactionSigner;

  constructor(publicClient: PublicClient, walletClient: WalletClient, contractAddress: Address, chain: Chain) {
    this.signer = new MetaTransactionSigner(publicClient, walletClient, contractAddress, chain);
  }

  async processMetaTransactionRequest(request: MetaTransactionRequest) {
    const signedMetaTx = await this.signer.createSignedMetaTransactionForNew(
      request.txParams,
      request.metaTxParams,
      request.signerAddress,
      request.privateKey
    );

    // Submit to contract
    return await this.submitToContract(signedMetaTx);
  }

  async verifyExternalSignature(unsignedMetaTx: MetaTransaction, signature: Hex) {
    // Verify external signature from frontend
    return await this.signer.createSignedMetaTransactionWithSignature(
      unsignedMetaTx,
      signature
    );
  }
}
```

## Transaction Actions

The system supports the following transaction actions:

| Action | Description | Use Case |
|--------|-------------|----------|
| `SIGN_META_REQUEST_AND_APPROVE` | Request and immediately approve a new transaction | Single-step operations |
| `SIGN_META_APPROVE` | Approve an existing pending transaction | Multi-step approval process |
| `SIGN_META_CANCEL` | Cancel an existing pending transaction | Emergency cancellation |

## Execution Parameters

2.x has no execution types. A `TxParams` names the call directly:

- `executionSelector`: the 4-byte selector the account calls on `target` (it must have a
  registered function schema; `NATIVE_TRANSFER_SELECTOR` for a plain value transfer).
- `executionParams`: the ABI-encoded arguments **without** the selector
  (`encodeAbiParameters(...)`, or `encodeFunctionData(...)` with the first 4 bytes removed).
- `operationType`: the operation type of that selector's schema
  (`(await account.getFunctionSchema(selector)).operationType`).

```typescript
import { encodeFunctionData, erc20Abi } from 'viem';

const data = encodeFunctionData({ abi: erc20Abi, functionName: 'transfer', args: [to, amount] });
const executionSelector = data.slice(0, 10) as Hex;
const executionParams = `0x${data.slice(10)}` as Hex;
```

## API Reference

### **Core Methods**

#### `createUnsignedMetaTransactionForNew(txParams, metaTxParams)`
Creates an unsigned meta-transaction for a new operation.
- **No wallet client required**
- **Returns**: `MetaTransaction` with contract-generated message hash
- **Use case**: Frontend wallet integration, hybrid workflows

#### `createUnsignedMetaTransactionForExisting(txId, metaTxParams)`
Creates an unsigned meta-transaction for an existing operation.
- **No wallet client required**
- **Returns**: `MetaTransaction` with contract-generated message hash
- **Use case**: Approving/canceling existing transactions

#### `signMetaTransactionWithWallet(unsignedMetaTx)`
Signs using the configured `walletClient` and `signTypedData` with the SDK’s `META_TX_DOMAIN` / `META_TX_TYPES` (must match `EngineBlox` on-chain).
- **Requires** `walletClient` with an active account
- **Returns**: Complete signed `MetaTransaction`
- **Use case**: Browser or server wallet without exporting the private key

#### `signMetaTransaction(unsignedMetaTx, signerAddress, privateKey)`
Signs the contract-returned digest with `account.sign({ hash })` (raw digest; no EIP-191 prefix).
- **Requires** the signer’s private key
- **Returns**: Complete signed `MetaTransaction`
- **Use case**: Backend automation, tests, custodial signers

#### `createSignedMetaTransactionWithSignature(unsignedMetaTx, signature)`
Creates a signed meta-transaction with an external signature.
- **No wallet client required**
- **Returns**: Complete signed `MetaTransaction`
- **Use case**: Frontend wallet integration

### **Convenience Methods**

#### `createSignedMetaTransactionForNew(txParams, metaTxParams, signerAddress, privateKey)`
Combines unsigned creation and private-key signing for new operations.

#### `createSignedMetaTransactionForExisting(txId, metaTxParams, signerAddress, privateKey)`
Combines unsigned creation and private-key signing for existing operations.

### MetaTransactionSigner Class

#### Constructor

```typescript
constructor(
  client: PublicClient,
  walletClient: WalletClient | undefined,
  contractAddress: Address,
  chain: Chain
)
```

#### Methods

- `signMetaTransactionWithWallet(unsignedMetaTx): Promise<MetaTransaction>`
- `signMetaTransaction(unsignedMetaTx, signerAddress, privateKey): Promise<MetaTransaction>`
- `createSignedMetaTransactionForNew(txParams, metaTxParams, signerAddress, privateKey): Promise<MetaTransaction>`
- `createSignedMetaTransactionForExisting(txId, metaTxParams, signerAddress, privateKey): Promise<MetaTransaction>`

### MetaTransactionBuilder Class

#### Static Methods

- `createMetaTxParams(handlerContract, handlerSelector, action, deadline, maxGasPrice, signer, chainId, nonce?): MetaTxParams` (absolute `deadline`; `nonce` defaults to `0n` and the account's generator stamps the signer's current nonce)
- `createTxParams(requester, target, value, gasLimit, operationType, executionSelector, executionParams): TxParams`

## Contract Integration Points

### **EngineBlox.sol Functions Used**
1. `generateUnsignedForNewMetaTx()` - Creates unsigned meta-transaction for new operations
2. `generateUnsignedForExistingMetaTx()` - Creates unsigned meta-transaction for existing operations
3. `generateMessageHash()` - Generates EIP-712 message hash (called internally by above functions)
4. `createMetaTxParams()` - Helper function for creating meta-transaction parameters

### **EIP-712 Implementation**
The contract implements EIP-712 with:
- **Domain**: `Bloxchain`, version = the account's protocol version (the linked `EngineBlox.VERSION`, e.g. `1.1.0`; accounts without `protocolVersion()` use `1.0.0`)
- **Chain ID**: Current blockchain chain ID
- **Verifying Contract**: The contract address
- **Type Hash**: Complex nested structure for MetaTransaction

### Mixed fleet (`protocolVersion`)
Accounts minted from a `1.1.0` implementation expose `protocolVersion()` (on `BaseStateMachine`), which returns `"1.1.0"`. Accounts that do not implement that selector use domain version `"1.0.0"`. Clients resolve the domain version **per account**:

```text
version = account.protocolVersion()   // e.g. "1.1.0"
          on missing selector / revert / ""  -> "1.0.0"
request-and-approve txId = (version == "1.0.0") ? predicted txCounter + 1 : 0
approve / cancel txId    = the real pending txId (every generation)
```

The SDK does this for you: `MetaTransactionSigner` resolves and caches the account's version (`getProtocolVersion()`) and signs typed data with it, and the account's own helper supplies the right `txId`. For off-chain builders the SDK exports `resolveProtocolVersion(client, account)`, `requestAndApproveTxIdFor(version, predictedTxId)` and `txIdFromReceipt(receipt, { address })` (the ledger id after a request-and-approve submit). A wrong domain version fails closed (`InvalidSignature`); it never moves funds. `protocolVersion` is not part of the `IBaseStateMachine` ERC-165 interface, so interface ids stay the same across generations that share that interface.

### **Signature Verification Flow**
1. Contract generates the EIP-712 digest (`message`) using its own implementation.
2. The client signs that digest **without** an extra EIP-191 wrapper: SDK `signMetaTransactionWithWallet` (typed data matching the contract), or `sign({ hash })` for local keys. Viem `signMessage` adds the EIP-191 prefix, including when `message` is `{ raw: digest }`, so it does not sign this digest.
3. The SDK verifies locally in `createSignedMetaTransactionWithSignature` / `signMetaTransaction` paths before returning.
4. The contract recovers the signer from the same digest during execution.

## Security Considerations

### Message Hash Generation

The utility uses the contract's own EIP-712 message hash generation to ensure:

1. **Exact Compliance**: Perfect alignment with on-chain implementation
2. **No Replication Issues**: Avoids JavaScript implementation differences
3. **Future Compatibility**: Automatically adapts to contract updates

### Signature Verification

All signatures are automatically verified:

1. **Message Hash Validation**: Ensures the message hash is valid
2. **Signer Recovery**: Recovers the signer address from the signature
3. **Address Matching**: Verifies the recovered address matches the expected signer

### Permission Validation

The contract performs additional validation:

1. **Role-Based Access**: Checks if the signer has appropriate roles
2. **Function Permissions**: Validates function-specific permissions
3. **Action Authorization**: Ensures the action is allowed for the function

## Error Handling

The utility provides comprehensive error handling:

```typescript
try {
  const signedMetaTx = await signer.createSignedMetaTransactionForNew(
    txParams,
    metaTxParams,
    signerAddress as Address,
    privateKey as Hex
  );
} catch (error) {
  if (error.message.includes('walletClient is required')) {
    // Pass a walletClient, or sign signer.buildTypedData(unsigned) elsewhere and attach it with
    // createSignedMetaTransactionWithSignature
  } else if (error.message.includes('Contract call failed')) {
    // Handle contract interaction errors
  } else if (error.message.includes('Signature verification failed')) {
    // Handle signature verification errors
  }
}
```

## Best Practices

### Parameter Validation

Always validate parameters before creating meta-transactions:

```typescript
// Validate addresses
if (!isAddress(requesterAddress)) {
  throw new Error('Invalid requester address');
}

// Validate deadlines (matches on-chain `validateMetaTxDeadline`: valid while `block.timestamp <= deadline`)
if (deadline < BigInt(Math.floor(Date.now() / 1000))) {
  throw new Error('Deadline is in the past');
}

// Validate gas limits
if (gasLimit <= 0n) {
  throw new Error('Gas limit must be positive');
}
```

### Error Handling

Implement comprehensive error handling:

```typescript
try {
  const signedMetaTx = await signer.createSignedMetaTransactionForNew(
    txParams,
    metaTxParams,
    signerAddress as Address,
    privateKey as Hex
  );

  // Success handling
  console.log('Meta-transaction created successfully');
  
} catch (error) {
  // Error handling
  console.error('Meta-transaction creation failed:', error.message);
  
  // Retry logic or user notification
  if (error.message.includes('nonce')) {
    // Handle nonce issues
  }
}
```

### Gas Optimization

Optimize gas usage:

```typescript
// Use appropriate gas limits
const gasLimit = await estimateGasForOperation();

// Set reasonable max gas prices
const maxGasPrice = parseEther('0.0001'); // 100 gwei

// Size governed writes per action and network, with outer headroom over the signed gasLimit
// (batchGas / withOuterHeadroom / governedWriteGas; see the API reference)
```

## Troubleshooting

### Invalid signature / wrong signer (EIP-191 vs raw digest)

If the SDK throws **Signature verification failed** or the contract reverts on meta-tx submit:

- **Wrong:** `personal_sign` (or any API that applies the EIP-191 “Ethereum signed message” prefix) on `unsignedMetaTx.message`. The contract hashes `\x19\x01` ‖ domain ‖ structHash **once**; adding the text-message prefix produces a different digest.
- **Also wrong:** Viem `walletClient.signMessage({ message: { raw: unsignedMetaTx.message } })`. The `raw` form still applies the EIP-191 prefix; it only skips UTF-8 encoding of the payload.
- **Right:** SDK `signMetaTransactionWithWallet(unsignedMetaTx)` with a wallet client (EIP-712 typed data), or `walletClient.signTypedData(await signer.buildTypedData(unsignedMetaTx))` plus `createSignedMetaTransactionWithSignature` for an external signer, or `signMetaTransaction` / `sign({ hash })` on the raw digest for local keys.

Full flow examples: [Guard Controller](./guard-controller.md) (typed-data signing).

### Common Issues

1. **Wallet client missing**: Required for `signMetaTransactionWithWallet`; with only an EIP-1193 provider, wrap it in `createWalletClient({ transport: custom(provider) })`, or sign `signer.buildTypedData(unsigned)` with `eth_signTypedData_v4` and attach it with `createSignedMetaTransactionWithSignature`.
2. **Contract address invalid**: Verify the contract address is correct
3. **Signature verification failed**: Confirm the signing API above; confirm `params.signer` matches the account that signed
4. **Permission denied**: Verify the signer has appropriate roles
5. **Deadline expired**: Ensure the deadline is in the future

### Debug Information

Enable debug logging:

```typescript
// The utility provides detailed console logging
console.log('🔐 Creating signed meta-transaction...');
console.log('📝 Contract-generated message hash:', messageHash);
console.log('✍️ Signature created:', signature);
console.log('✅ Signature verified successfully');
```

## Integration with Bloxchain System

### Contract Integration

The utility integrates with the Bloxchain system through:

1. **SecureOwnable Contract**: Uses the contract's meta-transaction functions
2. **EngineBlox Library**: Leverages the library's EIP-712 implementation
3. **Dynamic RBAC**: Integrates with the role-based access control system

### Workflow Integration

Meta-transactions integrate into the Bloxchain workflow:

1. **Request Phase**: Create and sign meta-transaction for new operations
2. **Approval Phase**: Sign meta-transactions to approve pending operations
3. **Execution Phase**: Contract executes the operation after verification
4. **Completion Phase**: Transaction status is updated based on execution result

## Benefits of Separated Workflow

### **Flexibility**
- **Frontend Integration**: Support for MetaMask, WalletConnect, etc.
- **Backend Processing**: Programmatic signing for automated flows
- **Hybrid Approaches**: Combine frontend UX with backend security

### **Security**
- **Contract-First**: Message hash generation always uses contract
- **Signature Verification**: Automatic verification before completion
- **Type Safety**: Full TypeScript support throughout

### **Developer Experience**
- **Simple API**: Clear separation of concerns
- **Multiple Patterns**: Support for different integration needs
- **Error Handling**: Clean error propagation and handling

## Migration Guide

### **From Previous Version**

```typescript
// Older docs used { from: signerAddress } — the API requires an explicit private key for
// createSignedMetaTransactionForNew / signMetaTransaction, or a wallet client for signMetaTransactionWithWallet.

// Private key path (unchanged shape; parameters were clarified in docs)
const signedPk = await signer.createSignedMetaTransactionForNew(
  txParams,
  metaTxParams,
  signerAddress as Address,
  privateKey as Hex
);

// Separated workflow (private key)
const unsignedMetaTx = await signer.createUnsignedMetaTransactionForNew(txParams, metaTxParams);
const signedSeparated = await signer.signMetaTransaction(
  unsignedMetaTx,
  signerAddress as Address,
  privateKey as Hex
);

// Wallet client: typed data via SDK (no private key)
const signedWallet = await signerWithWallet.signMetaTransactionWithWallet(unsignedMetaTx);
```

## File Structure

The meta-transaction utilities are organized in a dedicated folder:

```
sdk/typescript/utils/metaTx/
├── metaTransaction.tsx   # MetaTransactionSigner, EIP-712 helpers, BaseStateMachine ABI usage
└── (ABI imported from ../../abi/BaseStateMachine.abi.json)
```

### Benefits of This Structure

1. **Clean Separation**: Meta-transaction utilities are isolated
2. **External ABI**: ABI is separate from code logic
3. **Focused Scope**: Only meta-transaction related functionality
4. **Maintainability**: Easy to update ABI without touching code
5. **Reusable ABI**: ABI can be used by other tools/utilities

## Production Readiness

### ✅ **Code Quality**
- [x] No console logs or debug output
- [x] Clean error handling
- [x] Proper TypeScript types
- [x] No linting errors
- [x] Minimal API surface

### ✅ **Security**
- [x] Contract-based message hash generation
- [x] Automatic signature verification
- [x] Type-safe parameter validation
- [x] EIP-712 compliance

### ✅ **Compatibility**
- [x] Function names match contract
- [x] ABI definitions correct
- [x] Data structures aligned
- [x] Parameter types compatible

### ✅ **Usability**
- [x] Simple API for common use cases
- [x] Builder pattern for parameter creation
- [x] Support for both new and existing transactions
- [x] Clear error messages

## Conclusion

The Meta-Transaction system provides a robust, secure, and easy-to-use solution for creating and signing meta-transactions in the Bloxchain system. By leveraging the contract's own EIP-712 implementation, it ensures perfect compatibility and eliminates common JavaScript replication issues.

The new architecture provides the same functionality while enabling new integration patterns for frontend wallets and hybrid workflows, making it suitable for both backend automation and frontend user interactions.
