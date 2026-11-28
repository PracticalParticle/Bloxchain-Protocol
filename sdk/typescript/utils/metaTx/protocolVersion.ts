import type { Address, PublicClient } from 'viem';
import { EngineBlox } from '../../lib/EngineBlox.js';

/**
 * Per-account EIP-712 domain version for meta-transactions.
 *
 * Accounts are immutable: each keeps the EngineBlox it is linked against.
 *
 * | Account | `protocolVersion()` | EIP-712 domain `version` | Request-and-approve `txId` |
 * |---------|---------------------|--------------------------|----------------------------|
 * | No selector (revert / empty) | — | `"1.0.0"` | predicted `txCounter + 1` |
 * | Returns `"1.1.0"` | `"1.1.0"` | `"1.1.0"` | `0` (ledger id assigned when the record is created) |
 *
 * Approve / cancel of an existing transaction always sign the real `txId`.
 * A wrong domain version fails closed (`InvalidSignature`); it never moves funds.
 */

/** EIP-712 domain version for accounts that do not implement `protocolVersion()` (`"1.0.0"`). */
export const PROTOCOL_VERSION_LEGACY = EngineBlox.LEGACY_VERSION;

/** EIP-712 domain version of the current Engine mint generation (`EngineBlox.VERSION`, e.g. `"1.1.0"`). */
export const PROTOCOL_VERSION_CURRENT = EngineBlox.VERSION;

/** Minimal ABI for `BaseStateMachine.protocolVersion()` (absent on older accounts). */
export const PROTOCOL_VERSION_ABI = [
  {
    type: 'function',
    name: 'protocolVersion',
    inputs: [],
    outputs: [{ name: '', type: 'string' }],
    stateMutability: 'pure'
  }
] as const;

/**
 * Contract-level outcomes that mean "this account has no usable `protocolVersion()`": a revert (no selector,
 * no fallback), or empty return data (fallback that returns nothing, or no code at the address).
 */
const MISSING_SELECTOR_ERROR_NAMES = new Set([
  'ContractFunctionRevertedError',
  'ContractFunctionZeroDataError',
  'ExecutionRevertedError',
  'RawContractError',
  'AbiDecodingZeroDataError'
]);

/**
 * Transport / node backend failures. These must not be treated as "no selector" even when viem wraps them
 * under a `ContractFunction*` name (duplicate viem copies make `instanceof` unreliable across packages).
 */
const BACKEND_RPC_ERROR_NAMES = new Set([
  'HttpRequestError',
  'TimeoutError',
  'WebSocketRequestError',
  'RpcRequestError',
  'InternalRpcError',
  'ProviderRpcError',
  'LimitExceededRpcError',
  'ResourceUnavailableRpcError',
  'TransactionRejectedRpcError'
]);

/** JSON-RPC eth_call execution-revert code; anything else on an RpcRequestError is a backend failure. */
const ETH_CALL_EXECUTION_REVERTED = 3;

/** Providers sometimes attach execution-revert text to non-3 / negative JSON-RPC codes. */
const EXECUTION_REVERT_HINT = /execution reverted|evm execution error/i;

type ErrorNode = {
  name?: string;
  code?: unknown;
  cause?: unknown;
  data?: unknown;
  message?: unknown;
  details?: unknown;
  shortMessage?: unknown;
};

function walkErrorChain(err: unknown): ErrorNode[] {
  const nodes: ErrorNode[] = [];
  let e: unknown = err;
  for (let depth = 0; e && depth < 16; depth++) {
    nodes.push(e as ErrorNode);
    e = (e as ErrorNode).cause;
  }
  return nodes;
}

/** True when *this* node (not a parent) looks like an on-chain eth_call revert answer. */
function hasExecutionRevertEvidence(node: ErrorNode): boolean {
  for (const part of [node.message, node.details, node.shortMessage]) {
    if (typeof part === 'string' && EXECUTION_REVERT_HINT.test(part)) return true;
  }
  return false;
}

/**
 * True when the failure is a transport or JSON-RPC backend problem (timeout, -32603, HTTP, etc.),
 * not an on-chain execution answer for `protocolVersion()`.
 *
 * Numeric rejection (`code !== 3`, `code <= -32000`) runs only after checking this node's
 * message/details for execution-revert evidence — some nodes surface missing-selector reverts
 * under negative codes. `-32603` / other server codes without that evidence stay backend failures.
 */
function isBackendRpcFailure(err: unknown): boolean {
  for (const node of walkErrorChain(err)) {
    const name = node.name ?? '';
    const code = typeof node.code === 'number' ? node.code : Number(node.code);
    const revertEvidence = hasExecutionRevertEvidence(node);

    if (BACKEND_RPC_ERROR_NAMES.has(name)) {
      // eth_call revert is often an RpcRequestError with code 3, revert text, or data. Keep as contract answer.
      if (name === 'RpcRequestError') {
        if (code === ETH_CALL_EXECUTION_REVERTED || revertEvidence) continue;
        if (typeof node.data === 'string' || (node.data && typeof node.data === 'object')) continue;
        return true;
      }
      // Some nodes label eth_call reverts as InternalRpcError (-32603) with revert text on the same node.
      if (name === 'InternalRpcError' && revertEvidence) continue;
      // HTTP / timeout / bare InternalRpcError without revert evidence stay backend failures.
      return true;
    }
    // Bare JSON-RPC internal / server codes without a named viem class.
    if (Number.isFinite(code) && code <= -32000) {
      if (revertEvidence) continue;
      return true;
    }
  }
  return false;
}

/**
 * Walks the `cause` chain by error **name**, not `instanceof`: the client may come from a different viem copy
 * than the SDK (duplicate installs), and `instanceof BaseError` is false across copies.
 * Backend / transport failures are never classified as a missing selector.
 */
function isMissingSelectorError(err: unknown): boolean {
  if (isBackendRpcFailure(err)) return false;
  for (const node of walkErrorChain(err)) {
    if (MISSING_SELECTOR_ERROR_NAMES.has(node.name ?? '')) return true;
  }
  return false;
}

/**
 * Resolve the EIP-712 domain version an account verifies meta-transactions against.
 *
 * Calls `protocolVersion()`. A missing selector (revert), empty return data or an empty string all resolve to
 * {@link PROTOCOL_VERSION_LEGACY} (`"1.0.0"`). Any other failure (HTTP, WebSocket, timeout, a misconfigured client)
 * is rethrown: the account was not asked, so the SDK does not guess.
 *
 * @param client Public client on the account's chain
 * @param account Account (BaseStateMachine) address — the EIP-712 `verifyingContract`
 * @returns The domain version string, e.g. `"1.0.0"` or `"1.1.0"`
 */
export async function resolveProtocolVersion(client: PublicClient, account: Address): Promise<string> {
  try {
    const version = await client.readContract({
      address: account,
      abi: PROTOCOL_VERSION_ABI,
      functionName: 'protocolVersion'
    });
    return typeof version === 'string' && version.length > 0 ? version : PROTOCOL_VERSION_LEGACY;
  } catch (err) {
    if (isMissingSelectorError(err)) return PROTOCOL_VERSION_LEGACY;
    throw err;
  }
}

/**
 * Whether request-and-approve on this domain version signs `txId = 0`.
 * Only `"1.0.0"` binds the predicted ledger id (`txCounter + 1` at signing time).
 */
export function usesRequestAndApproveZeroTxId(protocolVersion: string): boolean {
  return protocolVersion !== PROTOCOL_VERSION_LEGACY;
}

/**
 * The `txRecord.txId` to sign for a **new** request-and-approve meta-transaction.
 *
 * - `"1.0.0"`: the predicted ledger id (`txCounter + 1` at signing time).
 * - `"1.1.0"` and later: `0n`. The ledger id is assigned when the record is created — read it from the receipt
 *   ({@link txIdFromReceipt}).
 *
 * Contract-built unsigned meta-transactions (`generateUnsignedMetaTransactionForNew`) already carry the right
 * value; use this only when building typed data off-chain.
 *
 * @param protocolVersion Resolved domain version ({@link resolveProtocolVersion})
 * @param predictedTxId Predicted next id; required for `"1.0.0"`
 */
export function requestAndApproveTxIdFor(protocolVersion: string, predictedTxId?: bigint): bigint {
  if (usesRequestAndApproveZeroTxId(protocolVersion)) return 0n;
  if (predictedTxId === undefined || predictedTxId <= 0n) {
    throw new Error(
      `requestAndApproveTxIdFor: protocol ${protocolVersion} binds the predicted txId; pass predictedTxId (> 0)`
    );
  }
  return predictedTxId;
}
