import type { Address, Hex, PublicClient, TransactionReceipt } from 'viem';
import { explainError, type ExplainedError } from './errors.js';
import { readInnerOutcomes, type InnerTxOutcome } from './tx-inner-status.js';
import { TxStatus } from '../types/lib.index.js';
import { withProtocolErrors } from './viem-error-handler.js';

/**
 * What happened to a mined transaction, by hash.
 *
 * - `reverted`: the outer transaction reverted. `error` is the replayed revert, decoded.
 * - `inner-failed`: the outer transaction mined `success`, but a governed record inside it was
 *   written `FAILED` (the engine caught the inner revert). `innerFailures` holds those records,
 *   each with its decoded `failure`.
 * - `success`: mined and no inner record failed.
 */
export interface TransactionExplanation {
  hash: Hex;
  outcome: 'reverted' | 'inner-failed' | 'success';
  receipt: TransactionReceipt;
  /** Decoded outer revert (`reverted` only). Absent when the replay did not reproduce it. */
  error?: ExplainedError;
  /** Every governed record the receipt reports, decoded. */
  innerOutcomes: InnerTxOutcome[];
  /** The `FAILED` records among {@link innerOutcomes}. */
  innerFailures: InnerTxOutcome[];
  /** One line for a log. */
  summary: string;
}

export interface ExplainTransactionOptions {
  /**
   * ABI to decode against. Protocol errors (`ALL_ERROR_ABI`) are always added, so this is only
   * needed for a **target's** own errors (an inner call into your contract).
   */
  abi?: readonly unknown[];
  /** Only read inner records emitted by this address (default: every address in the receipt). */
  address?: Address;
}

/**
 * Decode a mined transaction's failure from its hash: the outer revert name, or the inner
 * records the engine caught and wrote `FAILED`.
 *
 * A reverted transaction's receipt carries no revert data, so the outer revert is recovered by
 * replaying the transaction as an `eth_call` against the state **before** its block. That is the
 * same state the transaction saw unless an earlier transaction in the same block changed it, so a
 * replay that succeeds leaves `error` undefined rather than guessing. A decoded replay revert is
 * labeled as an **approximate** reason in `summary`; use an execution trace when an exact
 * on-chain failure reason is required.
 *
 * ```ts
 * const why = await explainTransaction(publicClient, hash);
 * if (why.outcome !== 'success') console.error(why.summary); // e.g. "reverted: SignerNotAuthorized(0x...)"
 * ```
 *
 * @param client Public client on the transaction's chain
 * @param hash Transaction hash
 */
export async function explainTransaction(
  client: PublicClient,
  hash: Hex,
  options: ExplainTransactionOptions = {}
): Promise<TransactionExplanation> {
  const abi = withProtocolErrors(options.abi as readonly unknown[] | undefined) as readonly unknown[];
  const receipt = await client.getTransactionReceipt({ hash });

  if (receipt.status !== 'success') {
    const tx = await client.getTransaction({ hash });
    let error: ExplainedError | undefined;
    try {
      await client.call({
        account: tx.from,
        to: tx.to ?? undefined,
        data: tx.input,
        value: tx.value,
        gas: tx.gas,
        blockNumber: receipt.blockNumber > 0n ? receipt.blockNumber - 1n : receipt.blockNumber,
      });
    } catch (replayError) {
      const explained = explainError(replayError, { abi });
      // Only treat a decoded contract revert as the transaction's revert reason.
      // Transport / unknown replay failures are reported separately so the summary
      // does not present an RPC glitch as on-chain revert text.
      if (explained.kind === 'revert') {
        // Parent-block eth_call can differ from the mined tx when an earlier tx in the
        // same block changed state — treat as an approximate replay reason, not confirmed.
        error = explained;
      } else {
        const detail =
          explained.message && explained.message !== explained.errorName
            ? `${explained.errorName}: ${explained.message}`
            : explained.errorName;
        return {
          hash,
          outcome: 'reverted',
          receipt,
          error: explained,
          innerOutcomes: [],
          innerFailures: [],
          summary: `reverted: approximate replay failed (${explained.kind}) — ${detail}`,
        };
      }
    }
    const why = error
      ? `${error.errorName}${error.message && error.message !== error.errorName ? ` — ${error.message}` : ''}`
      : 'the replay against the parent block did not revert (state changed within the block?)';
    return {
      hash,
      outcome: 'reverted',
      receipt,
      error,
      innerOutcomes: [],
      innerFailures: [],
      summary: error
        ? `reverted: approximate replay reason — ${why} (use an execution trace for an exact failure reason)`
        : `reverted: ${why}`,
    };
  }

  const innerOutcomes = readInnerOutcomes(receipt, { abi, address: options.address });
  const innerFailures = innerOutcomes.filter((o) => o.status === TxStatus.FAILED);
  if (innerFailures.length > 0) {
    const detail = innerFailures
      .map((f) => `tx ${f.txId.toString()} ${f.failure ? f.failure.message : `revert data ${f.result ?? '(none)'}`}`)
      .join('; ');
    return {
      hash,
      outcome: 'inner-failed',
      receipt,
      innerOutcomes,
      innerFailures,
      summary: `mined, but the work inside failed: ${detail}`,
    };
  }

  return {
    hash,
    outcome: 'success',
    receipt,
    innerOutcomes,
    innerFailures,
    summary: `success (${innerOutcomes.length} governed record(s))`,
  };
}
