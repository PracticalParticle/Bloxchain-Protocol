import { keccak256, stringToBytes, type Hex } from 'viem';

/**
 * On-chain role hash for a role name: `keccak256(bytes(name))`, a 32-byte hex string.
 *
 * This is how `EngineBlox` derives `OWNER_ROLE`, `BROADCASTER_ROLE` and `RECOVERY_ROLE`, and how
 * `RuntimeRBAC` derives the hash of a role created with `CREATE_ROLE` from its name.
 *
 * ```ts
 * roleHash('OWNER_ROLE') === ROLES.OWNER_ROLE; // true
 * roleHash('TREASURY_SIGNER');                 // hash of a runtime role
 * ```
 */
export function roleHash(name: string): Hex {
  return keccak256(stringToBytes(name));
}

/**
 * Enums and constants for EngineBlox (match contracts/core/lib/EngineBlox.sol).
 */
export const TxStatus = {
  UNDEFINED: 0,
  PENDING: 1,
  EXECUTING: 2,
  PROCESSING_PAYMENT: 3,
  CANCELLED: 4,
  COMPLETED: 5,
  FAILED: 6,
} as const;

export type TxStatus = (typeof TxStatus)[keyof typeof TxStatus];

export const TxAction = {
  EXECUTE_TIME_DELAY_REQUEST: 0,
  EXECUTE_TIME_DELAY_APPROVE: 1,
  EXECUTE_TIME_DELAY_CANCEL: 2,
  SIGN_META_REQUEST_AND_APPROVE: 3,
  SIGN_META_APPROVE: 4,
  SIGN_META_CANCEL: 5,
  EXECUTE_META_REQUEST_AND_APPROVE: 6,
  EXECUTE_META_APPROVE: 7,
  EXECUTE_META_CANCEL: 8,
} as const;

export type TxAction = (typeof TxAction)[keyof typeof TxAction];

/**
 * Core role hashes (match EngineBlox OWNER_ROLE / BROADCASTER_ROLE / RECOVERY_ROLE).
 *
 * Each value is the 32-byte `keccak256` of the role name (`0x` + 64 hex characters), the same
 * value as `CORE_ROLE_HASHES` and as the constants on chain. Before 2.0.3 these values were
 * hex-encoded twice and matched no on-chain role.
 */
export const ROLES = {
  OWNER_ROLE: roleHash('OWNER_ROLE'),
  BROADCASTER_ROLE: roleHash('BROADCASTER_ROLE'),
  RECOVERY_ROLE: roleHash('RECOVERY_ROLE'),
} as const;

export type Role = (typeof ROLES)[keyof typeof ROLES];

/**
 * Event names (EngineBlox transaction lifecycle).
 */
export const EVENTS = {
  REQUESTED_TX: 'RequestedTx',
  TX_APPROVED: 'TxApproved',
  TX_CANCELLED: 'TxCancelled',
  TX_EXECUTED: 'TxExecuted',
} as const;

export type Event = (typeof EVENTS)[keyof typeof EVENTS];
