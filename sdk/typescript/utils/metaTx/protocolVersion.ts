import type { Address, PublicClient } from 'viem';
import { EngineBlox } from '../../lib/EngineBlox.js';

/**
 * Mixed-fleet protocol version resolution (SPEC-2026-0195, L5a).
 *
 * Accounts are immutable clones: each keeps the EngineBlox it was linked against.
 *
 * | Account generation | `protocolVersion()`   | EIP-712 domain `version` | Request-and-approve `txId` |
 * |--------------------|-----------------------|--------------------------|----------------------------|
 * | pre-L5a            | no selector (reverts) | `"1.0.0"`                | predicted `txCounter + 1`  |
 * | L5a mint           | `"1.1.0"`             | `"1.1.0"`                | sentinel `0`               |
 *
 * Approve / cancel of an existing transaction always sign the **real** `txId` on both generations.
 * A wrong domain version fails closed (`InvalidSignature`); it never moves funds.
 */

/** Domain version of every account minted before L5a (no `protocolVersion()` selector). */
export const PROTOCOL_VERSION_LEGACY = EngineBlox.LEGACY_VERSION;

/** Domain version of L5a mints: request-and-approve signs the `txId = 0` sentinel. */
export const PROTOCOL_VERSION_L5A = EngineBlox.VERSION;

/** Minimal ABI for `BaseStateMachine.protocolVersion()` (absent on pre-L5a accounts). */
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
 * Calls `protocolVersion()`. A missing selector (revert), empty return data or an empty string all mean a
 * pre-L5a account, so the result is {@link PROTOCOL_VERSION_LEGACY} (`"1.0.0"`). Any other failure (HTTP,
 * WebSocket, timeout, a misconfigured client) is rethrown: the account was not asked, so the SDK does not guess.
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
 * Whether request-and-approve on this domain version signs the `txId = 0` sentinel (L5a, `>= 1.1.0`).
 * Only `"1.0.0"` binds the predicted ledger id.
 */
export function usesRequestAndApproveSentinel(protocolVersion: string): boolean {
  return protocolVersion !== PROTOCOL_VERSION_LEGACY;
}

/**
 * The `txRecord.txId` to sign for a **new** request-and-approve meta-transaction.
 *
 * - `"1.0.0"`: the predicted ledger id (`txCounter + 1` at signing time; any interleaved request invalidates it).
 * - `"1.1.0"`+: `0n`. The ledger id is assigned at inclusion — read it from the receipt ({@link txIdFromReceipt}).
 *
 * Contract-built unsigned meta-transactions (`generateUnsignedMetaTransactionForNew`) already carry the right
 * value; use this only when building typed data off-chain.
 *
 * @param protocolVersion Resolved domain version ({@link resolveProtocolVersion})
 * @param predictedTxId Predicted next id; required for `"1.0.0"`
 */
export function requestAndApproveTxIdFor(protocolVersion: string, predictedTxId?: bigint): bigint {
  if (usesRequestAndApproveSentinel(protocolVersion)) return 0n;
  if (predictedTxId === undefined || predictedTxId <= 0n) {
    throw new Error(
      `requestAndApproveTxIdFor: protocol ${protocolVersion} binds the predicted txId; pass predictedTxId (> 0)`
    );
  }
  return predictedTxId;
}
