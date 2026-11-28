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
 * Walks the `cause` chain by error **name**, not `instanceof`: the client may come from a different viem copy
 * than the SDK (duplicate installs), and `instanceof BaseError` is false across copies.
 */
function isMissingSelectorError(err: unknown): boolean {
  let e: unknown = err;
  for (let depth = 0; e && depth < 16; depth++) {
    if (MISSING_SELECTOR_ERROR_NAMES.has((e as Error).name ?? '')) return true;
    e = (e as { cause?: unknown }).cause;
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
