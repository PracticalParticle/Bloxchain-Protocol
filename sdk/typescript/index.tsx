// Bloxchain Protocol TypeScript SDK
// Main entry point for all SDK functionality

// Core Classes
export { default as BaseStateMachine } from './contracts/core/BaseStateMachine.js';
export { default as SecureOwnable } from './contracts/core/SecureOwnable.js';
export { default as RuntimeRBAC } from './contracts/core/RuntimeRBAC.js';
export { default as GuardController } from './contracts/core/GuardController.js';

// Official mint: BasicFactory → BasicAccount.
// New address: `cloneBlox`. Deterministic address: `cloneBloxDeterministic` + `predictClone`.
// sender == initialOwner. Direct-EOA mint only under the EIP-7825 cap (docs/gas-and-transaction-limits.md).
// Operate the BasicAccount clone with the SecureOwnable / RuntimeRBAC / GuardController wrappers.
// getOfficialBasicMint reads the shared CreateX catalog (format /2).
// Example contracts (CopyBlox, TestAccount) have no client here and no official deployment.
export { default as BasicFactory, BASIC_FACTORY_SELECTORS } from './contracts/factories/BasicFactory.js';
export type {
  BasicCloneParams,
  BasicDeterministicCloneParams,
  BasicCloneAddressInputs,
} from './contracts/factories/BasicFactory.js';

export { Definitions } from './lib/Definition.js';
export { EngineBlox } from './lib/EngineBlox.js';
export {
  updateRecoveryExecutionParams,
  updateTimeLockExecutionParams,
  roleConfigBatchExecutionParams,
  guardConfigBatchExecutionParams,
  getRoleConfigActionSpecs,
  encodeCreateRole,
  encodeRemoveRole,
  encodeAddWallet,
  encodeRevokeWallet,
  encodeAddFunctionToRole,
  encodeRemoveFunctionFromRole,
  resolveHandlerForSelectors,
  getGuardConfigActionSpecs,
  encodeAddTargetToWhitelist,
  encodeRemoveTargetFromWhitelist,
  encodeRegisterFunction,
  encodeUnregisterFunction
} from './lib/definitions/index.js';
export type { FunctionPermissionForEncoding, FunctionSchemaReader } from './lib/definitions/index.js';

// Flow grants: a governed call needs the action on the execution selector AND the handler selector.
export {
  grantFlow,
  flowGrantActions,
  metaRequestAndApproveFlow,
  missingFlowGrants,
  META_FLOW_ACTIONS
} from './lib/definitions/flow-grants.js';
export type {
  FlowGrantSpec,
  FlowGrantReader,
  FlowGrantPlan,
  FlowPermissionReader,
  FlowPermissionCheck
} from './lib/definitions/flow-grants.js';

// Interfaces
export * from './interfaces/base.index.js';
export * from './interfaces/base.state.machine.index.js';
export * from './interfaces/core.access.index.js';
export * from './interfaces/core.security.index.js';
export * from './interfaces/core.execution.index.js';
export * from './interfaces/lib.index.js';
export * from './interfaces/definition.index.js';

// Types and Constants
export { 
  RUNTIME_RBAC_FUNCTION_SELECTORS,
  RUNTIME_RBAC_OPERATION_TYPES,
  RoleConfigActionType
} from './types/core.access.index.js';
export type { RoleConfigAction } from './types/core.access.index.js';
export { OPERATION_TYPES, FUNCTION_SELECTORS as SECURITY_FUNCTION_SELECTORS } from './types/core.security.index.js';
export type { OperationType, FunctionSelector as SecurityFunctionSelector } from './types/core.security.index.js';
export {
  GUARD_CONTROLLER_FUNCTION_SELECTORS,
  GUARD_CONTROLLER_OPERATION_TYPES,
  GuardConfigActionType
} from './types/core.execution.index.js';
export type { GuardConfigAction } from './types/core.execution.index.js';
export * from './types/base.state.machine.index.js';
export * from './types/lib.index.js';
export * from './types/definition.index.js';
export {
  ENGINE_BLOX_META_TRANSACTION_PARAM,
  ENGINE_BLOX_META_TX_PARAMS,
  metaTxHandlerSignature
} from './types/meta-tx-signatures.js';
export * from './utils/bitmap.js';

// Utilities
export * from './utils/validations.js';
export * from './utils/erc20/erc20Token.js';
export { MetaTransactionSigner, MetaTransactionBuilder } from './utils/metaTx/metaTransaction.js';

// EIP-712 meta-transaction constants (public: build a signer-policy condition or a
// browser `signTypedData` call without re-deriving the shape the SDK signs).
export {
  META_TX_DOMAIN,
  META_TX_DOMAIN_NAME,
  META_TX_PRIMARY_TYPE,
  META_TX_TYPES,
  META_TX_TYPED_DATA_TYPES_AS_SIGNED,
  EIP712_DOMAIN_TYPE,
  buildTypedDataMessage,
  buildMetaTxTypedData,
  metaTxDeadlineFor,
  withMetaTxNonce,
  waitForSignerNonce
} from './utils/metaTx/metaTransaction.js';
export type {
  MetaTxTypedData,
  MetaTxDeadlineDuration,
  WaitForSignerNonceOptions
} from './utils/metaTx/metaTransaction.js';

// Per-account EIP-712 domain version and request-and-approve txId policy
// (`1.0.0` → predicted id; `1.1.0` → signed txId 0).
export {
  PROTOCOL_VERSION_LEGACY,
  PROTOCOL_VERSION_CURRENT,
  PROTOCOL_VERSION_ABI,
  resolveProtocolVersion,
  usesRequestAndApproveZeroTxId,
  requestAndApproveTxIdFor
} from './utils/metaTx/protocolVersion.js';

export * from './utils/contract-errors.js';
export {
  flowReadiness,
  formatFlowReadiness,
  txActionName
} from './utils/readiness.js';
export type {
  FlowReadiness,
  FlowReadinessReader,
  FlowReadinessOptions,
  FlowReadinessRoleInput,
  FlowReadinessRoleRequirement,
  SchemaReadinessRow,
  WhitelistReadinessRow,
  GrantReadinessRow
} from './utils/readiness.js';
export * from './utils/viem-error-handler.js';

// Structured failure analysis (revert bytes kept, signer refusals named).
export {
  explainError,
  extractRevertData,
  decodeRevert,
  classifySignerError,
  errorTextChain,
  isAddressShapedHex,
  isRevertNamed
} from './utils/errors.js';
export type {
  ExplainedError,
  ExplainErrorOptions,
  ExtractRevertDataOptions,
  DecodedRevert,
  SignerFailure,
  SignerErrorCode,
  FailureKind
} from './utils/errors.js';

// Inner transaction status — a mined transaction is not a successful one.
export {
  ENGINE_BLOX_EVENTS_ABI,
  TX_STATUS_NAMES,
  txStatusName,
  readInnerOutcomes,
  txIdFromReceipt,
  assertInnerSuccess,
  waitForTransactionAndAssertInner,
  InnerTransactionFailedError
} from './utils/tx-inner-status.js';
export type { InnerTxOutcome, InnerStatusAssertOptions } from './utils/tx-inner-status.js';

// Decode a mined transaction's failure from its hash (outer revert or caught inner failure).
export { explainTransaction } from './utils/explain-transaction.js';
export type { TransactionExplanation, ExplainTransactionOptions } from './utils/explain-transaction.js';

// ABIs — also reachable as `@bloxchain/sdk/abi` and `@bloxchain/sdk/abi/<Name>`.
export { ABIS, ALL_ERROR_ABI } from './abi.js';
export type { BloxchainAbiName } from './abi.js';
export {
  INTERFACE_IDS,
  ComponentDetection,
  supportsInterface,
} from './utils/interface-ids.js';

// The account shape gate: never adopt an address without it
export {
  isAccount,
  inspectAccount,
  assertOwnedAccount,
  isExpectedContractFailure,
  NotAnAccountError,
  AccountNotOwnedError,
} from './utils/account-gate.js';
export type { AccountInspection, AccountRejection } from './utils/account-gate.js';

// Gas envelope and the EIP-7825 per-transaction cap (docs/gas-and-transaction-limits.md)
export {
  MAX_TX_GAS,
  MAX_BATCH_SIZE,
  GAS_ENVELOPE,
  assertUnderMaxTxGas,
  assertGasEnvelope,
  assertCloneGasEstimate,
  getBlockGasLimit,
  MaxTxGasExceededError,
  GasFloorNotMetError,
  GAS_SCALE_UNIT,
  OUTER_HEADROOM_FIXED,
  networkGasScale,
  networkMaxTxGas,
  batchGas,
  governedWriteGas,
  maxActionsPerBatch,
  withOuterHeadroom,
} from './utils/gas.js';
export type { GovernedGasPath, BatchGasOptions, GasCatalogNetwork } from './utils/gas.js';

// official-deployed-addresses.json
export {
  OFFICIAL_ADDRESSES_FORMAT,
  resolveOfficialNetwork,
  assertNetworkIsOfficial,
  getOfficialAddress,
  getOfficialBasicMint,
  basicFactorySendGasLimit,
  OFFICIAL_MINT_CONTRACTS,
  pendingOfficialContracts,
  OfficialNetworkNotFoundError,
  OfficialContractNotDeclaredError,
  NetworkNotOfficialError,
} from './utils/official-addresses.js';
export type {
  OfficialAddressesFile,
  OfficialNetwork,
  ResolvedOfficialNetwork,
  OfficialContract,
  OfficialContractKind,
  OfficialGasNotes,
  OfficialStatus,
  OfficialBasicMint,
} from './utils/official-addresses.js';

// Re-export commonly used types from viem
export type { Address, Hex, PublicClient, WalletClient, Chain } from 'viem';
