import { Address, Hex } from 'viem';
// import { TransactionResult, TransactionOptions } from './base.index.js';
import { TxRecord, MetaTransaction, MetaTxParams } from './lib.index.js';
import { TxAction } from '../types/lib.index.js';
import { FunctionSchema } from '../types/definition.index.js';

/**
 * Interface for BaseStateMachine contract events
 */
export interface TransactionRequestedEvent {
  txId: bigint;
  requester: Address;
  operationType: Hex;
  releaseTime: bigint;
}

export interface TransactionApprovedEvent {
  txId: bigint;
  operationType: Hex;
  approver: Address;
}

export interface TransactionCancelledEvent {
  txId: bigint;
  operationType: Hex;
  canceller: Address;
}

export interface TransactionExecutedEvent {
  txId: bigint;
  operationType: Hex;
  success: boolean;
}

/**
 * Interface for BaseStateMachine contract state
 */
export interface BaseStateMachineState {
  initialized: boolean;
  txCounter: bigint;
  timeLockPeriodSec: bigint;
  supportedOperationTypes: Hex[];
  supportedRoles: Hex[];
  supportedFunctions: Hex[];
}

/**
 * Interface for BaseStateMachine contract methods
 */
export interface IBaseStateMachine {
  // Meta-transaction utilities
  createMetaTxParams(
    handlerContract: Address,
    handlerSelector: Hex,
    action: TxAction,
    deadline: bigint,
    maxGasPrice: bigint,
    signer: Address
  ): Promise<MetaTxParams>;

  generateUnsignedMetaTransactionForNew(
    requester: Address,
    target: Address,
    value: bigint,
    gasLimit: bigint,
    operationType: Hex,
    executionSelector: Hex,
    executionParams: Hex,
    metaTxParams: MetaTxParams
  ): Promise<MetaTransaction>;

  generateUnsignedMetaTransactionForExisting(
    txId: bigint,
    metaTxParams: MetaTxParams
  ): Promise<MetaTransaction>;

  // State queries
  getTransactionHistory(fromTxId: bigint, toTxId: bigint, readAs?: Address): Promise<TxRecord[]>;
  getTransaction(txId: bigint, readAs?: Address): Promise<TxRecord>;
  getPendingTransactions(readAs?: Address): Promise<bigint[]>;

  // Role and permission queries
  getRole(roleHash: Hex, readAs?: Address): Promise<{
    roleName: string;
    roleHashReturn: Hex;
    maxWallets: bigint;
    walletCount: bigint;
    isProtected: boolean;
  }>;
  hasRole(roleHash: Hex, wallet: Address): Promise<boolean>;
  getWalletRoles(wallet: Address, readAs?: Address): Promise<Hex[]>;
  getAuthorizedWallets(roleHash: Hex, readAs?: Address): Promise<Address[]>;
  getFunctionSchema(functionSelector: Hex, readAs?: Address): Promise<FunctionSchema>;
  getActiveRolePermissions(roleHash: Hex, readAs?: Address): Promise<any[]>;
  getSignerNonce(signer: Address, readAs?: Address): Promise<bigint>;

  // System state queries
  getSupportedOperationTypes(readAs?: Address): Promise<Hex[]>;
  getSupportedRoles(readAs?: Address): Promise<Hex[]>;
  getSupportedFunctions(readAs?: Address): Promise<Hex[]>;
  getTimeLockPeriodSec(): Promise<bigint>;
  /** EIP-712 domain version of this account (`1.1.0` on L5a mints; `1.0.0` when `protocolVersion()` is missing). */
  protocolVersion(): Promise<string>;
  initialized(): Promise<boolean>;

  // System role query functions
  owner(): Promise<Address>;
  getBroadcasters(): Promise<Address[]>;
  getRecovery(): Promise<Address>;

  // Interface support
  supportsInterface(interfaceId: Hex): Promise<boolean>;
}
