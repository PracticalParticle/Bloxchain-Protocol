import { 
  Address, 
  Hex, 
  PublicClient, 
  WalletClient, 
  Chain
} from 'viem';
import { 
  MetaTransaction, 
  TxRecord, 
  MetaTxParams, 
  TxParams,
  PaymentDetails
} from '../../interfaces/lib.index.js';
import { TxAction } from '../../types/lib.index.js';
import BaseStateMachineABI from '../../abi/BaseStateMachine.abi.json' with { type: 'json' };
import { EngineBlox } from '../../lib/EngineBlox.js';
import { resolveProtocolVersion } from './protocolVersion.js';

/**
 * EIP-712 signing uses a selective MetaTxRecord (txId, params, payment only) per EngineBlox.sol.
 * That is separate from ABI handler signatures in `types/meta-tx-signatures.ts` (full MetaTransaction
 * tuple for `bytes4` selectors such as `roleConfigBatchRequestAndApprove(...)`).
 */

/** EIP-712 domain `name` for every Bloxchain meta-transaction (matches `EngineBlox.PROTOCOL_NAME_HASH`). */
export const META_TX_DOMAIN_NAME = 'Bloxchain' as const;

/** EIP-712 `primaryType` for every Bloxchain meta-transaction. */
export const META_TX_PRIMARY_TYPE = 'MetaTransaction' as const;

/**
 * EIP-712 domain and types matching EngineBlox (selective MetaTxRecord: txId, params, payment only).
 * `version` is the **current mint generation** (`EngineBlox.VERSION`). Pre-L5a accounts verify against `1.0.0`:
 * resolve per account with `resolveProtocolVersion` before signing typed data (MetaTransactionSigner does this).
 */
export const META_TX_DOMAIN = {
  name: META_TX_DOMAIN_NAME,
  version: EngineBlox.VERSION,
  chainId: 0, // set per sign
  verifyingContract: '0x' as Address // set per sign
};

/**
 * The `EIP712Domain` type list for the four domain fields Bloxchain populates
 * (`name`, `version`, `chainId`, `verifyingContract`).
 *
 * viem derives this itself from the domain's present fields and does not ask you
 * for it — but signer *policies* do. Privy's `ethereum_typed_data_message`
 * condition, for example, matches on the exact `types` object it receives, which
 * is why {@link META_TX_TYPED_DATA_TYPES_AS_SIGNED} exists.
 */
export const EIP712_DOMAIN_TYPE = [
  { name: 'name', type: 'string' },
  { name: 'version', type: 'string' },
  { name: 'chainId', type: 'uint256' },
  { name: 'verifyingContract', type: 'address' }
] as const;

export const META_TX_TYPES = {
  MetaTransaction: [
    { name: 'txRecord', type: 'MetaTxRecord' },
    { name: 'params', type: 'MetaTxParams' },
    { name: 'data', type: 'bytes' }
  ],
  MetaTxRecord: [
    { name: 'txId', type: 'uint256' },
    { name: 'params', type: 'TxParams' },
    { name: 'payment', type: 'PaymentDetails' }
  ],
  TxParams: [
    { name: 'requester', type: 'address' },
    { name: 'target', type: 'address' },
    { name: 'value', type: 'uint256' },
    { name: 'gasLimit', type: 'uint256' },
    { name: 'operationType', type: 'bytes32' },
    { name: 'executionSelector', type: 'bytes4' },
    { name: 'executionParams', type: 'bytes' }
  ],
  MetaTxParams: [
    { name: 'chainId', type: 'uint256' },
    { name: 'nonce', type: 'uint256' },
    { name: 'handlerContract', type: 'address' },
    { name: 'handlerSelector', type: 'bytes4' },
    { name: 'action', type: 'uint8' },
    { name: 'deadline', type: 'uint256' },
    { name: 'maxGasPrice', type: 'uint256' },
    { name: 'signer', type: 'address' }
  ],
  PaymentDetails: [
    { name: 'recipient', type: 'address' },
    { name: 'nativeTokenAmount', type: 'uint256' },
    { name: 'erc20TokenAddress', type: 'address' },
    { name: 'erc20TokenAmount', type: 'uint256' }
  ]
} as const;

/**
 * The type set exactly as it reaches a signer.
 *
 * viem's `signTypedData` prepends `EIP712Domain` (derived from the domain's
 * present fields) before handing the request to the account, so this — not the
 * bare {@link META_TX_TYPES} list — is what an `eth_signTypedData_v4` request
 * actually carries.
 *
 * Use it wherever something matches on the request rather than producing it:
 *
 * - a signer **policy** condition that pins which typed data may be signed
 *   (Privy's `ethereum_typed_data_message` compares `types` exactly — the bare
 *   list without `EIP712Domain` matches nothing);
 * - a browser `signTypedData` call through a library that takes an
 *   eth-sig-util `TypedMessage`, which wants `EIP712Domain` in `types`.
 *
 * Pass {@link META_TX_TYPES} to viem itself; pass this to anything inspecting
 * the outgoing request.
 */
export const META_TX_TYPED_DATA_TYPES_AS_SIGNED = {
  EIP712Domain: EIP712_DOMAIN_TYPE,
  ...META_TX_TYPES
} as const;

/** EIP-712 message shape for MetaTransaction (for typed-data signing) */
export function buildTypedDataMessage(metaTx: MetaTransaction): Record<string, unknown> {
  const params = metaTx.txRecord.params;
  const payment = metaTx.txRecord.payment;
  const metaParams = metaTx.params;
  return {
    txRecord: {
      txId: metaTx.txRecord.txId,
      params: {
        requester: params.requester,
        target: params.target,
        value: params.value,
        gasLimit: params.gasLimit,
        operationType: params.operationType,
        executionSelector: params.executionSelector,
        executionParams: params.executionParams
      },
      payment: {
        recipient: payment.recipient,
        nativeTokenAmount: payment.nativeTokenAmount,
        erc20TokenAddress: payment.erc20TokenAddress,
        erc20TokenAmount: payment.erc20TokenAmount
      }
    },
    params: {
      chainId: metaParams.chainId,
      nonce: metaParams.nonce,
      handlerContract: metaParams.handlerContract,
      handlerSelector: metaParams.handlerSelector,
      action: Number(metaParams.action),
      deadline: metaParams.deadline,
      maxGasPrice: metaParams.maxGasPrice,
      signer: metaParams.signer
    },
    data: metaTx.data ?? ('0x' as Hex)
  };
}

/**
 * A meta-transaction validity window, in **seconds of duration** — not an
 * absolute Unix timestamp.
 *
 * Use this only with the **on-chain** `createMetaTxParams` view (and the
 * {@link BaseStateMachine} wrapper that calls it). That path stores
 * `block.timestamp + duration`. Prefer {@link metaTxDeadlineFor} to compute the
 * duration (it also corrects for latest-block drift).
 *
 * Do **not** pass a {@link MetaTxDeadlineDuration} into
 * {@link MetaTransactionBuilder.createMetaTxParams} — the Builder writes the
 * struct field verbatim, and `validateMetaTxDeadline` compares it to
 * `block.timestamp` as an **absolute** unix timestamp.
 */
export type MetaTxDeadlineDuration = bigint;

/**
 * A complete EIP-712 typed-data payload for a Bloxchain meta-transaction.
 *
 * `types` is the as-signed set (it includes `EIP712Domain`), so the object can
 * be handed straight to an eth-sig-util `TypedMessage` consumer or compared
 * against a signer-policy condition. viem tolerates the extra entry.
 */
export interface MetaTxTypedData {
  types: Record<string, ReadonlyArray<{ name: string; type: string }>>;
  primaryType: typeof META_TX_PRIMARY_TYPE;
  domain: {
    name: typeof META_TX_DOMAIN_NAME;
    version: string;
    chainId: number;
    verifyingContract: Address;
  };
  message: Record<string, unknown>;
}

/**
 * Build the whole typed-data payload for a meta-transaction: domain, types,
 * `primaryType` and message, in one call.
 *
 * This is what {@link MetaTransactionSigner.signMetaTransactionWithWallet}
 * signs, exposed so that an integrator can send the identical payload to a
 * remote signer, a browser wallet, or a policy check without rebuilding the
 * shape by hand.
 *
 * @param metaTx Unsigned meta-transaction (from `createUnsignedMetaTransationFor*`)
 * @param verifyingContract The account contract that will verify the signature —
 *        the same address the meta-tx is submitted to (`address(this)` on verify)
 * @param chainId Chain id; defaults to `metaTx.params.chainId`
 * @param domainVersion EIP-712 domain version of `verifyingContract`. Defaults to the current mint generation
 *        (`EngineBlox.VERSION`, `1.1.0`). For a fleet that may include pre-L5a accounts, pass
 *        `await resolveProtocolVersion(client, verifyingContract)` (`1.0.0` when `protocolVersion()` is missing);
 *        a wrong version produces a signature the account rejects.
 */
export function buildMetaTxTypedData(
  metaTx: MetaTransaction,
  verifyingContract: Address,
  chainId?: bigint | number,
  domainVersion: string = EngineBlox.VERSION
): MetaTxTypedData {
  return {
    types: META_TX_TYPED_DATA_TYPES_AS_SIGNED as unknown as MetaTxTypedData['types'],
    primaryType: META_TX_PRIMARY_TYPE,
    domain: {
      name: META_TX_DOMAIN_NAME,
      version: domainVersion,
      chainId: Number(chainId ?? metaTx.params.chainId),
      verifyingContract
    },
    message: buildTypedDataMessage(metaTx)
  };
}

/**
 * Compute the **duration** to pass as `createMetaTxParams(..., deadline, ...)`
 * so the resulting meta-transaction is valid for `ttlSeconds` of wall-clock time.
 *
 * `createMetaTxParams` takes a *duration*, not an absolute timestamp: the
 * contract returns `block.timestamp + duration`, evaluated on the **latest
 * block** because it is a view. On a chain that mines on demand rather than on a
 * schedule, the latest block's timestamp freezes between transactions while
 * wall-clock time keeps running. Sit idle for longer than the TTL and every
 * meta-transaction is born already expired: `eth_call` still passes (it replays
 * against the stale block) but the mined transaction reverts, because
 * `validateDeadline` compares against the *new* block's timestamp.
 *
 * So the duration returned here is the drift plus the window you asked for:
 * `stale + (now - stale) + ttl = now + ttl`.
 *
 * On a chain with scheduled blocks the drift is at most one block time and this
 * degrades to `ttlSeconds`, so it is always safe to use.
 *
 * ```ts
 * const deadline = await metaTxDeadlineFor(publicClient, 600n); // valid ~10 min
 * const params = await account.createMetaTxParams(
 *   handler, selector, TxAction.SIGN_META_REQUEST_AND_APPROVE,
 *   deadline, maxGasPrice, signer
 * );
 * ```
 *
 * @param client Public client used to read the latest block
 * @param ttlSeconds How long the meta-transaction should remain valid, in seconds
 * @returns Duration in seconds to pass as the `deadline` argument
 */
export async function metaTxDeadlineFor(
  client: PublicClient,
  ttlSeconds: bigint | number
): Promise<bigint> {
  const ttl = BigInt(ttlSeconds);
  if (ttl <= 0n) {
    throw new Error(`metaTxDeadlineFor: ttlSeconds must be positive (got ${ttl.toString()})`);
  }
  const latest = (await client.getBlock()).timestamp;
  const now = BigInt(Math.floor(Date.now() / 1000));
  const drift = now > latest ? now - latest : 0n;
  return drift + ttl;
}

/**
 * @title MetaTransactionSigner
 * @dev Standardized utility for creating and signing meta-transactions
 * 
 * This utility leverages the contract's own EIP-712 message hash generation
 * to avoid JavaScript replication issues and ensure signature compatibility.
 * 
 * Architecture:
 * - Step 1: Create unsigned meta-transaction (contract generates message hash)
 * - Step 2: Sign the message hash (programmatic or external wallet)
 * - Step 3: Verify signature and return complete meta-transaction
 * 
 * Key Features:
 * - Contract-based message hash generation
 * - Separated unsigned creation and signing steps
 * - Support for programmatic and frontend wallet signing
 * - Type-safe meta-transaction creation
 * - Automatic signature verification
 * - Support for both new and existing transactions
 * 
 * Security: Uses the contract's generateUnsignedForNewMetaTx/generateUnsignedForExistingMetaTx
 * functions to ensure exact EIP-712 compliance with the on-chain implementation.
 *
 * Mixed fleet (L5a): typed-data signing uses the account's own domain version, resolved once via
 * `protocolVersion()` (missing → `1.0.0`). The `txId` comes from the account's helper, so a `1.1.0` account
 * yields `txId = 0` for request-and-approve and a `1.0.0` account yields the predicted id, with no caller change.
 */
export class MetaTransactionSigner {
  private client: PublicClient;
  private walletClient?: WalletClient;
  private contractAddress: Address;
  private chain: Chain;
  private protocolVersion?: string;

  /**
   * @param protocolVersion Optional pre-resolved EIP-712 domain version of `contractAddress`. When omitted it is
   *        resolved lazily with {@link resolveProtocolVersion} on first typed-data signature and cached.
   */
  constructor(
    client: PublicClient,
    walletClient: WalletClient | undefined,
    contractAddress: Address,
    chain: Chain,
    protocolVersion?: string
  ) {
    this.client = client;
    this.walletClient = walletClient;
    this.contractAddress = contractAddress;
    this.chain = chain;
    this.protocolVersion = protocolVersion;
  }

  /**
   * @dev EIP-712 domain version of this account: `protocolVersion()` on L5a mints (`1.1.0`), `1.0.0` when the
   *      selector is missing (pre-L5a clone). Cached per signer instance.
   */
  async getProtocolVersion(): Promise<string> {
    if (this.protocolVersion === undefined) {
      this.protocolVersion = await resolveProtocolVersion(this.client, this.contractAddress);
    }
    return this.protocolVersion;
  }

  /**
   * @dev Full typed-data payload for `unsignedMetaTx` with this account's resolved domain version — the exact
   *      payload {@link signMetaTransactionWithWallet} signs (for remote signers, browser wallets, policy checks).
   */
  async buildTypedData(unsignedMetaTx: MetaTransaction): Promise<MetaTxTypedData> {
    return buildMetaTxTypedData(unsignedMetaTx, this.contractAddress, unsignedMetaTx.params.chainId, await this.getProtocolVersion());
  }

  /**
   * @dev Creates an unsigned meta-transaction for a new operation
   * @param txParams Transaction parameters
   * @param metaTxParams Meta-transaction parameters
   * @returns Unsigned meta-transaction ready for signing
   */
  async createUnsignedMetaTransactionForNew(
    txParams: TxParams,
    metaTxParams: MetaTxParams
  ): Promise<MetaTransaction> {
    // Call the private method which handles the contract call
    return await this.generateUnsignedMetaTransactionForNew(txParams, metaTxParams);
  }

  /**
   * @dev Creates an unsigned meta-transaction for an existing operation
   * @param txId Existing transaction ID
   * @param metaTxParams Meta-transaction parameters
   * @returns Unsigned meta-transaction ready for signing
   */
  async createUnsignedMetaTransactionForExisting(
    txId: bigint,
    metaTxParams: MetaTxParams
  ): Promise<MetaTransaction> {
    const result = await this.generateUnsignedMetaTransactionForExisting(txId, metaTxParams);
    
    // The contract returns a complete MetaTransaction with data field populated
    return {
      txRecord: result.txRecord,
      params: result.params,
      message: result.message,
      signature: result.signature as Hex,
      data: (result.data != null ? result.data : '0x') as Hex
    };
  }

  /**
   * @dev Signs an unsigned meta-transaction using a walletClient via EIP-712 typed data (eth_signTypedData_v4).
   *      Uses the canonical EIP-712 domain + types so the wallet-computed digest matches EngineBlox.generateMessageHash.
   * @param unsignedMetaTx Unsigned meta-transaction
   * @returns Complete signed meta-transaction
   */
  async signMetaTransactionWithWallet(unsignedMetaTx: MetaTransaction): Promise<MetaTransaction> {
    if (!this.walletClient) {
      throw new Error('MetaTransactionSigner: walletClient is required for typed-data signing');
    }

    const account = this.walletClient.account;
    if (!account) {
      throw new Error('MetaTransactionSigner: walletClient must have an active account for typed-data signing');
    }

    const domain = {
      ...META_TX_DOMAIN,
      version: await this.getProtocolVersion(),
      chainId: Number(unsignedMetaTx.params.chainId),
      verifyingContract: this.contractAddress
    };

    const message = buildTypedDataMessage(unsignedMetaTx);

    const signature = await this.walletClient.signTypedData({
      account,
      domain,
      primaryType: 'MetaTransaction',
      types: META_TX_TYPES,
      message
    } as any);

    // Verify signature matches expected signer using the same raw digest path as the contract
    await this.verifySignature(unsignedMetaTx.message as Hex, signature as Hex, unsignedMetaTx.params.signer);

    return {
      ...unsignedMetaTx,
      signature: signature as Hex
    };
  }

  /**
   * @dev Signs an unsigned meta-transaction using private key (standard EIP-712 digest; no personal_sign prefix).
   *      Uses the contract's message hash as the digest, so we sign the digest returned by the contract directly.
   * @param unsignedMetaTx Unsigned meta-transaction (message = EIP-712 digest from contract)
   * @param signerAddress Address of the signer
   * @param privateKey Private key for signing (required for remote Ganache)
   * @returns Complete signed meta-transaction
   */
  async signMetaTransaction(
    unsignedMetaTx: MetaTransaction,
    signerAddress: Address,
    privateKey: Hex
  ): Promise<MetaTransaction> {
    const { privateKeyToAccount } = await import('viem/accounts');
    const account = privateKeyToAccount(privateKey);

    const contractDigest = (typeof unsignedMetaTx.message === 'string'
      ? unsignedMetaTx.message
      : unsignedMetaTx.message) as Hex;

    const signature = await account.sign({ hash: contractDigest });

    const { recoverAddress } = await import('viem');
    const recoveredAddress = await recoverAddress({
      hash: contractDigest,
      signature
    });

    if (recoveredAddress.toLowerCase() !== signerAddress.toLowerCase()) {
      throw new Error('Signature verification failed');
    }

    return {
      ...unsignedMetaTx,
      signature
    };
  }

  /**
   * @dev Creates a signed meta-transaction with external signature (for frontend wallets)
   * @param unsignedMetaTx Unsigned meta-transaction
   * @param signature External signature from wallet
   * @returns Complete signed meta-transaction
   */
  async createSignedMetaTransactionWithSignature(
    unsignedMetaTx: MetaTransaction,
    signature: Hex
  ): Promise<MetaTransaction> {
    // Verify signature
    await this.verifySignature(unsignedMetaTx.message, signature, unsignedMetaTx.params.signer);

    // Return complete signed meta-transaction
    return {
      ...unsignedMetaTx,
      signature
    };
  }

  /**
   * @dev Creates a signed meta-transaction for a new operation (convenience method)
   * @param txParams Transaction parameters
   * @param metaTxParams Meta-transaction parameters
   * @param signerAddress Address of the signer
   * @param privateKey Private key for signing (required for remote Ganache)
   * @returns Complete signed meta-transaction
   */
  async createSignedMetaTransactionForNew(
    txParams: TxParams,
    metaTxParams: MetaTxParams,
    signerAddress: Address,
    privateKey: Hex
  ): Promise<MetaTransaction> {
    const unsignedMetaTx = await this.createUnsignedMetaTransactionForNew(txParams, metaTxParams);
    return await this.signMetaTransaction(unsignedMetaTx, signerAddress, privateKey);
  }

  /**
   * @dev Creates a signed meta-transaction for an existing transaction (convenience method)
   * @param txId Existing transaction ID
   * @param metaTxParams Meta-transaction parameters
   * @param signerAddress Address of the signer
   * @param privateKey Private key for signing (required for remote Ganache)
   * @returns Complete signed meta-transaction
   */
  async createSignedMetaTransactionForExisting(
    txId: bigint,
    metaTxParams: MetaTxParams,
    signerAddress: Address,
    privateKey: Hex
  ): Promise<MetaTransaction> {
    const unsignedMetaTx = await this.createUnsignedMetaTransactionForExisting(txId, metaTxParams);
    return await this.signMetaTransaction(unsignedMetaTx, signerAddress, privateKey);
  }

  /**
   * @dev Generates unsigned meta-transaction for new operation using contract
   * @param txParams Transaction parameters
   * @param metaTxParams Meta-transaction parameters
   * @returns Complete MetaTransaction from contract (with data field populated)
   */
  private async generateUnsignedMetaTransactionForNew(
    txParams: TxParams,
    metaTxParams: MetaTxParams
  ): Promise<MetaTransaction> {
    const result = await this.client.readContract({
      address: this.contractAddress,
      abi: this.getContractABI(),
      functionName: 'generateUnsignedMetaTransactionForNew',
      args: [
        txParams.requester,
        txParams.target,
        txParams.value,
        txParams.gasLimit,
        txParams.operationType,
        txParams.executionSelector,
        txParams.executionParams,
        metaTxParams
      ],
      // Include account for permission checks if wallet client is available
      account: this.walletClient?.account
    });

    // The contract returns a complete MetaTransaction struct
    // Extract all fields including data which is computed by prepareTransactionData
    const metaTx = result as any;
    
    if (!metaTx.message || metaTx.message === '0x0000000000000000000000000000000000000000000000000000000000000000') {
      throw new Error('Contract did not generate a valid message hash');
    }

    return {
      txRecord: metaTx.txRecord,
      params: metaTx.params,
      message: metaTx.message,
      signature: metaTx.signature as Hex,
      data: (metaTx.data != null ? metaTx.data : '0x') as Hex
    };
  }

  /**
   * @dev Generates unsigned meta-transaction for existing operation using contract
   * @param txId Transaction ID
   * @param metaTxParams Meta-transaction parameters
   * @returns Complete MetaTransaction from contract (with data field populated)
   */
  private async generateUnsignedMetaTransactionForExisting(
    txId: bigint,
    metaTxParams: MetaTxParams
  ): Promise<MetaTransaction> {
    const result = await this.client.readContract({
      address: this.contractAddress,
      abi: this.getContractABI(),
      functionName: 'generateUnsignedMetaTransactionForExisting',
      args: [txId, metaTxParams],
      // Include account for permission checks if wallet client is available
      account: this.walletClient?.account
    });

    // The contract returns a complete MetaTransaction struct
    // Extract all fields including data which is computed by prepareTransactionData
    const metaTx = result as any;
    
    if (!metaTx.message || metaTx.message === '0x0000000000000000000000000000000000000000000000000000000000000000') {
      throw new Error('Contract did not generate a valid message hash');
    }

    return {
      txRecord: metaTx.txRecord,
      params: metaTx.params,
      message: metaTx.message,
      signature: metaTx.signature as Hex,
      data: (metaTx.data != null ? metaTx.data : '0x') as Hex
    };
  }


  /**
   * @dev Verifies a signature against the EIP-712 message hash and expected signer (contract uses raw digest recovery).
   */
  private async verifySignature(
    messageHash: Hex,
    signature: Hex,
    expectedSigner: Address
  ): Promise<void> {
    const { recoverAddress } = await import('viem');
    const recoveredAddress = await recoverAddress({
      hash: messageHash,
      signature
    });

    if (recoveredAddress.toLowerCase() !== expectedSigner.toLowerCase()) {
      throw new Error('Signature verification failed');
    }
  }


  /**
   * @dev Gets the contract ABI for meta-transaction functions
   * Uses BaseStateMachine ABI to match the actual deployed contract
   * @returns Contract ABI
   */
  private getContractABI(): any[] {
    return BaseStateMachineABI as any[];
  }
}

/**
 * @dev Helper functions for creating meta-transaction parameters
 */
export class MetaTransactionBuilder {

  /**
   * @dev Creates meta-transaction parameters for **off-chain** signing.
   * @param handlerContract Verifying account address (must match EIP-712 `verifyingContract` / `address(this)` on verify)
   * @param handlerSelector Selector of the **exact** external function that will submit this meta-tx (must equal on-chain `msg.sig`)
   * @param action Transaction action
   * @param deadline Absolute unix timestamp after which the meta-tx expires.
   *        Written into `MetaTxParams.deadline` **verbatim** — this helper does
   *        **not** add `block.timestamp`. Do not pass {@link metaTxDeadlineFor}
   *        here (that returns a **duration** for the on-chain view). Use
   *        `chainTime + ttl` (as Extended / blox-ui do) or another absolute.
   * @param maxGasPrice Maximum gas price
   * @param signer Signer address
   * @param chainId Chain ID (optional, defaults to current chain)
   * @param nonce Nonce (optional, will be fetched from contract)
   * @returns Meta-transaction parameters
   */
  static createMetaTxParams(
    handlerContract: Address,
    handlerSelector: Hex,
    action: TxAction,
    deadline: bigint,
    maxGasPrice: bigint,
    signer: Address,
    chainId: bigint,
    nonce?: bigint
  ): MetaTxParams {
    return {
      chainId: chainId, // Default to mainnet
      nonce: nonce || 0n,
      handlerContract,
      handlerSelector,
      action,
      deadline,
      maxGasPrice,
      signer
    };
  }

  /**
   * @dev Creates transaction parameters
   * @param requester Requester address
   * @param target Target contract address
   * @param value Value to send
   * @param gasLimit Gas limit
   * @param operationType Operation type
   * @param executionSelector Execution selector (bytes4)
   * @param executionParams Execution parameters
   * @returns Transaction parameters
   */
  static createTxParams(
    requester: Address,
    target: Address,
    value: bigint,
    gasLimit: bigint,
    operationType: Hex,
    executionSelector: Hex,
    executionParams: Hex
  ): TxParams {
    return {
      requester,
      target,
      value,
      gasLimit,
      operationType,
      executionSelector,
      executionParams
    };
  }
}
