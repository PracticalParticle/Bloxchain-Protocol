/**
 * TestAccount contract ABI — the published artifact, reachable without transcription.
 *
 * ```ts
 * import { testAccountAbi } from '@bloxchain/sdk/abi/TestAccount';
 * ```
 *
 * The same bytes are also reachable as raw JSON via
 * `@bloxchain/sdk/abi/TestAccount.abi.json`, and from the typed barrel
 * `@bloxchain/sdk/abi`.
 */
import type { Abi } from 'viem';
import abiJson from '../abi/TestAccount.abi.json' with { type: 'json' };

/** TestAccount contract ABI (full, as published in `abi/TestAccount.abi.json`). */
export const testAccountAbi = abiJson as Abi;

/** TestAccount ABI entries for custom errors only (for viem `decodeErrorResult`). */
export const testAccountErrorAbi = testAccountAbi.filter(
  (item): item is Extract<Abi[number], { type: 'error' }> => item.type === 'error'
);

/** TestAccount ABI entries for events only (for viem `decodeEventLog` / `parseEventLogs`). */
export const testAccountEventAbi = testAccountAbi.filter(
  (item): item is Extract<Abi[number], { type: 'event' }> => item.type === 'event'
);

export default testAccountAbi;
