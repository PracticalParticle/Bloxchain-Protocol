import { Address, Hash, TransactionReceipt } from 'viem';
import type { GasCatalogNetwork } from '../utils/gas.js';

/**
 * Represents the result of a blockchain transaction, providing both immediate hash
 * and the ability to wait for confirmation
 */
export interface TransactionResult {
    /** The transaction hash returned immediately after submission */
    hash: Hash;
    /** Function to wait for transaction confirmation and get the receipt */
    wait: () => Promise<TransactionReceipt>;
  }
  
// Common transaction options interface used across all contracts
export interface TransactionOptions {
  from: Address;
  gas?: number | bigint | string;
  /** Max fee per gas (EIP-1559) in wei. Prefer bigint; string must be a non-negative integer. */
  gasPrice?: string | bigint;
  value?: string;
  /**
   * Controls how pre-flight simulation (eth_call) is handled before sending a write transaction.
   * - 'strict' (default): simulation must succeed or the write is aborted.
   * - 'warn-only': log simulation failures and still send the transaction.
   * - 'skip': skip simulation entirely and send the transaction directly.
   */
  simulationMode?: 'strict' | 'warn-only' | 'skip';
  /**
   * Outer gas check for meta-transaction writes, against the inner call's signed `gasLimit`.
   *
   * The engine forwards the inner call with 63/64 of the gas left (EIP-150) and records an inner
   * out-of-gas as `FAILED` while the outer transaction still succeeds. An outer `gas` close to the
   * inner `gasLimit`, or a node estimate that converged on that caught-failure branch, produces
   * exactly that: a mined `success` that did nothing.
   * - `'warn'` (default): log when an explicit `gas` is below `withOuterHeadroom(gasLimit)`.
   * - `'floor'`: send at least `withOuterHeadroom(gasLimit)` plus the engine's own work, raising an
   *   explicit `gas` that is lower and replacing the node estimate when `gas` is omitted.
   * - `'off'`: no check.
   */
  outerGas?: 'warn' | 'floor' | 'off';
  /**
   * When true, `result.wait()` also asserts the **inner** outcome: it throws
   * `InnerTransactionFailedError` when a governed record in the receipt was written `FAILED`
   * (the outer receipt says `success` for a caught inner revert), and throws when the outer
   * transaction reverted. Recommended for every governed write and config batch; the default
   * stays `false` so a caller can inspect a mined refusal itself.
   *
   * Applies to state-machine writes (`SecureOwnable` / `RuntimeRBAC` / `GuardController`).
   * Factory mint helpers (`BasicFactory.cloneBlox*`) ignore this flag and always wait for a
   * raw receipt — there is no Engine inner TxRecord on that path.
   */
  assertInner?: boolean;
  /**
   * Catalog network for `outerGas: 'floor'` scaling and the per-transaction cap check
   * (same shape as `{ network }` on `batchGas` / `governedWriteGas`). When omitted, the
   * floor uses the cap-era scale and `MAX_TX_GAS`.
   */
  gasNetwork?: GasCatalogNetwork;
}