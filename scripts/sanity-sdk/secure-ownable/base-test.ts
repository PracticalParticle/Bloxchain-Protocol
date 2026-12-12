/**
 * Base Test Class for SecureOwnable SDK Tests
 * Provides SecureOwnable-specific functionality
 */

import { Address, Hex } from 'viem';
import { SecureOwnable } from '../../../sdk/typescript/contracts/core/SecureOwnable.tsx';
import { BaseSDKTest, TestWallet } from '../base/BaseSDKTest.ts';
import { getContractAddressFromArtifacts, getDefinitionAddress, getDeployedAddress } from '../base/test-helpers.ts';
import { getTestConfig } from '../base/test-config.ts';
import { MetaTransactionSigner } from '../../../sdk/typescript/utils/metaTx/metaTransaction.tsx';
import { MetaTransaction, MetaTxParams } from '../../../sdk/typescript/interfaces/lib.index.tsx';
import { TxAction } from '../../../sdk/typescript/types/lib.index.tsx';
import { FUNCTION_SELECTORS, OPERATION_TYPES } from '../../../sdk/typescript/types/core.security.index.tsx';
import { extractErrorInfo } from '../../../sdk/typescript/utils/contract-errors.ts';
import { explainTransaction } from '../../../sdk/typescript/utils/explain-transaction.ts';
import { enhanceViemError } from '../../../sdk/typescript/utils/viem-error-handler.ts';
import { ABIS } from '../../../sdk/typescript/abi.ts';

/** Extract raw revert data from a viem/contract error for decoding. */
function getRevertDataFromError(error: any): string | null {
  const data = error?.data ?? error?.cause?.data ?? error?.cause?.cause?.data;
  if (typeof data === 'string' && data.startsWith('0x')) return data;
  if (data?.data && typeof data.data === 'string' && data.data.startsWith('0x')) return data.data;
  const msg = (error?.message ?? error?.cause?.message ?? '').toString();
  const hexMatch = msg.match(/0x[a-fA-F0-9]{8,}/);
  return hexMatch ? hexMatch[0] : null;
}

export interface SecureOwnableRoles {
  owner: Address;
  broadcaster: Address;
  recovery: Address;
}

export abstract class BaseSecureOwnableTest extends BaseSDKTest {
  protected secureOwnable: SecureOwnable | null = null;
  /** Deployed SecureOwnableDefinitions library address (for execution params) */
  protected secureOwnableDefinitionsAddress: Address | null = null;
  protected roles: SecureOwnableRoles = {
    owner: '0x' as Address,
    broadcaster: '0x' as Address,
    recovery: '0x' as Address,
  };
  protected roleWallets: Record<string, TestWallet> = {};
  protected metaTxSigner: MetaTransactionSigner | null = null;

  constructor(testName: string) {
    super(testName);
  }

  /**
   * Get contract address from artifacts (TestAccount is the single account contract)
   */
  protected async getContractAddress(): Promise<Address | null> {
    return getContractAddressFromArtifacts('TestAccount');
  }

  /**
   * Get contract address from environment
   */
  protected getContractAddressFromEnv(): Address | null {
    const address = getTestConfig().contractAddresses.testAccount;
    if (address) {
      return address as Address;
    }
    const fromDeployed = getDeployedAddress('TestAccount');
    if (fromDeployed) {
      console.log(`📋 Using TestAccount from deployed-addresses.json: ${fromDeployed}`);
      return fromDeployed;
    }
    throw new Error('TESTACCOUNT_ADDRESS not set and deployed-addresses.json has no TestAccount for current network');
  }

  /**
   * Initialize SecureOwnable SDK instance
   */
  protected async initializeSDK(): Promise<void> {
    if (!this.contractAddress) {
      throw new Error('Contract address not set');
    }

    this.secureOwnableDefinitionsAddress = await getDefinitionAddress('SecureOwnableDefinitions');

    // Create a wallet client for the owner (default)
    const walletClient = this.createWalletClient('wallet1');

    this.secureOwnable = new SecureOwnable(
      this.publicClient,
      walletClient,
      this.contractAddress,
      this.chain
    );

    console.log('✅ SecureOwnable SDK initialized');
  }

  /**
   * Discover role assignments from contract
   */
  protected async discoverRoleAssignments(): Promise<void> {
    if (!this.secureOwnable) {
      throw new Error('SecureOwnable SDK not initialized');
    }

    try {
      this.roles.owner = await this.secureOwnable.owner();
      const broadcasters = await this.secureOwnable.getBroadcasters();
      if (!broadcasters || broadcasters.length === 0) {
        throw new Error('No broadcasters configured on contract');
      }
      this.roles.broadcaster = broadcasters[0]; // Use primary broadcaster
      this.roles.recovery = await this.secureOwnable.getRecovery();

      console.log('📋 DISCOVERED ROLE ASSIGNMENTS:');
      console.log(`  👑 Owner: ${this.roles.owner}`);
      console.log(`  📡 Broadcaster: ${this.roles.broadcaster}`);
      console.log(`  🛡️ Recovery: ${this.roles.recovery}`);

      // Map roles to available wallets
      for (const [walletName, wallet] of Object.entries(this.wallets)) {
        if (wallet.address.toLowerCase() === this.roles.owner.toLowerCase()) {
          this.roleWallets.owner = wallet;
          console.log(`  🔑 Owner role served by: ${walletName} (${wallet.address})`);
        }
        if (wallet.address.toLowerCase() === this.roles.broadcaster.toLowerCase()) {
          this.roleWallets.broadcaster = wallet;
          console.log(`  🔑 Broadcaster role served by: ${walletName} (${wallet.address})`);
        }
        if (wallet.address.toLowerCase() === this.roles.recovery.toLowerCase()) {
          this.roleWallets.recovery = wallet;
          console.log(`  🔑 Recovery role served by: ${walletName} (${wallet.address})`);
        }
      }
    } catch (error: any) {
      const addr = this.contractAddress ?? 'unknown';
      let hint = `Contract at ${addr} reverted when calling owner() or getBroadcasters/getRecovery. Ensure TestAccount is deployed and initialized for this network (see deployed-addresses.json).`;
      const revertData = getRevertDataFromError(error);
      if (revertData) {
        const { userMessage, error: decoded } = extractErrorInfo(revertData);
        if (decoded?.name) {
          console.error(`  📋 Revert decoded: ${decoded.name}${decoded.params ? ` ${JSON.stringify(decoded.params)}` : ''}`);
          hint = `${userMessage}. ${hint}`;
        }
      }
      console.error('❌ Failed to discover role assignments:', error?.message ?? error);
      throw new Error(`Role discovery failed: ${hint}`);
    }
  }

  /**
   * Get wallet for a specific role
   */
  protected getRoleWallet(roleName: 'owner' | 'broadcaster' | 'recovery'): TestWallet {
    const wallet = this.roleWallets[roleName.toLowerCase()];
    if (!wallet) {
      throw new Error(`No wallet found for role: ${roleName}`);
    }
    return wallet;
  }

  /**
   * Create SecureOwnable instance with specific wallet
   */
  protected createSecureOwnableWithWallet(walletName: string): SecureOwnable {
    if (!this.contractAddress) {
      throw new Error('Contract address not set');
    }

    const walletClient = this.createWalletClient(walletName);
    return new SecureOwnable(
      this.publicClient,
      walletClient,
      this.contractAddress,
      this.chain
    );
  }

  protected getWalletNameByAddress(address: Address): string {
    return Object.keys(this.wallets).find(
      (k) => this.wallets[k].address.toLowerCase() === address.toLowerCase()
    ) || 'wallet1';
  }

  /**
   * Read pending transactions using whichever currently-mapped role wallet has permission.
   * Role mappings can drift during long stateful runs, so avoid assuming wallet1 can always read.
   */
  protected async getPendingTransactionsWithAccess(): Promise<bigint[]> {
    const candidates: SecureOwnable[] = [];
    if (this.secureOwnable) {
      candidates.push(this.secureOwnable);
    }

    const roleOrder: Array<'owner' | 'recovery' | 'broadcaster'> = ['owner', 'recovery', 'broadcaster'];
    for (const role of roleOrder) {
      const wallet = this.roleWallets[role];
      if (!wallet) continue;
      const walletName = this.getWalletNameByAddress(wallet.address);
      candidates.push(this.createSecureOwnableWithWallet(walletName));
    }

    let lastError: any;
    for (const client of candidates) {
      try {
        return await client.getPendingTransactions();
      } catch (error: any) {
        lastError = error;
      }
    }

    throw lastError ?? new Error('Unable to read pending transactions with available wallets');
  }

  /**
   * Name a write/simulate failure for sanity logs (custom error when present).
   */
  protected async formatSecureOwnableFailure(error: unknown, txHash?: Hex): Promise<string> {
    const asAny = error as any;
    try {
      const enhanced = await enhanceViemError(asAny, ABIS.SecureOwnable as any[]);
      if (enhanced?.name && enhanced.name !== 'Error') {
        return `${enhanced.name}: ${enhanced.message}`;
      }
      if (enhanced?.message) return enhanced.message;
    } catch {
      // fall through to selector / hash decode
    }
    const revertData = getRevertDataFromError(asAny);
    if (revertData) {
      const info = extractErrorInfo(revertData);
      if (info.isKnownError && info.error?.name) {
        return `${info.error.name}: ${info.userMessage}`;
      }
      if (info.userMessage) return info.userMessage;
    }
    if (txHash) {
      try {
        const why = await explainTransaction(this.publicClient, txHash, {
          abi: ABIS.SecureOwnable as readonly unknown[],
          address: this.contractAddress ?? undefined,
        });
        return why.summary;
      } catch {
        // fall through
      }
    }
    return asAny?.shortMessage ?? asAny?.message ?? String(error);
  }

  /**
   * Cancel leftover ownership / broadcaster pending requests on a shared TestAccount.
   * Recovery and timelock are request-and-approve (no lingering pending lane), but an open
   * ownership or broadcaster request still blocks later suites via PendingSecureRequest.
   */
  protected async ensureCleanSecureOwnableFixture(): Promise<void> {
    console.log('\n🧹 ENSURE CLEAN SECUREOWNABLE FIXTURE');
    console.log('------------------------------------');

    if (!this.secureOwnable) {
      throw new Error('SecureOwnable SDK not initialized');
    }

    // Refresh roles — shared fixtures drift after prior suites.
    await this.discoverRoleAssignments();

    let pendingTxs: bigint[];
    try {
      pendingTxs = await this.getPendingTransactionsWithAccess();
    } catch (error: any) {
      const detail = await this.formatSecureOwnableFailure(error);
      console.log(`⚠️  Could not list pending transactions: ${detail}`);
      return;
    }

    if (pendingTxs.length === 0) {
      console.log('✅ No pending secure requests');
      return;
    }

    console.log(`📋 Found ${pendingTxs.length} pending transaction(s) to clear`);

    for (const txId of pendingTxs) {
      try {
        const tx = await this.secureOwnable.getTransaction(txId);
        const operationType = (tx.params?.operationType ?? '').toString().toLowerCase();
        console.log(`📋 Cancelling tx ${txId} (op=${operationType || 'unknown'})`);
        await this.waitForTimelockWithTxId(txId);

        if (operationType === OPERATION_TYPES.OWNERSHIP_TRANSFER.toLowerCase()) {
          const recoveryWallet = this.getRoleWallet('recovery');
          const recoveryName = this.getWalletNameByAddress(recoveryWallet.address);
          const cancelResult = await this.createSecureOwnableWithWallet(recoveryName).transferOwnershipCancellation(
            txId,
            this.getTxOptions(recoveryWallet.address)
          );
          await cancelResult.wait();
        } else if (operationType === OPERATION_TYPES.BROADCASTER_UPDATE.toLowerCase()) {
          const ownerWallet = this.getRoleWallet('owner');
          const ownerName = this.getWalletNameByAddress(ownerWallet.address);
          const cancelResult = await this.createSecureOwnableWithWallet(ownerName).updateBroadcasterCancellation(
            txId,
            this.getTxOptions(ownerWallet.address)
          );
          await cancelResult.wait();
        } else {
          console.log(`⚠️  No cancel path for operation ${operationType || '(empty)'} on tx ${txId}; leaving it`);
          continue;
        }

        console.log(`✅ Cancelled tx ${txId}`);
      } catch (error: any) {
        const detail = await this.formatSecureOwnableFailure(error);
        console.log(`⚠️  Failed to cancel tx ${txId}: ${detail}`);
      }
    }

    const remaining = await this.getPendingTransactionsWithAccess().catch(() => [] as bigint[]);
    if (remaining.length === 0) {
      console.log('✅ Fixture pending list is empty');
    } else {
      console.log(`⚠️  ${remaining.length} pending transaction(s) remain after cleanup: ${remaining.join(', ')}`);
    }
  }

  /**
   * Override initialize to include SDK initialization
   */
  async initialize(): Promise<void> {
    await super.initialize();
    await this.initializeSDK();
    await this.discoverRoleAssignments();
    await this.initializeMetaTxSigner();
  }

  /**
   * Initialize MetaTransactionSigner for EIP-712 signing
   */
  protected async initializeMetaTxSigner(): Promise<void> {
    if (!this.contractAddress) {
      throw new Error('Contract address not set');
    }

    // Use a wallet client for signing (owner wallet by default)
    const ownerWallet = this.getRoleWallet('owner');
    const ownerWalletName = Object.keys(this.wallets).find(
      (k) => this.wallets[k].address.toLowerCase() === ownerWallet.address.toLowerCase()
    ) || 'wallet1';
    
    const walletClient = this.createWalletClient(ownerWalletName);
    this.metaTxSigner = new MetaTransactionSigner(
      this.publicClient,
      walletClient,
      this.contractAddress,
      this.chain
    );
  }

  /**
   * Create meta-transaction parameters for a function
   * The contract's createMetaTxParams method handles nonce and chainId automatically
   */
  protected async createMetaTxParams(
    handlerSelector: Hex,
    action: TxAction,
    signerAddress: Address,
    deadlineSeconds: number = 3600
  ): Promise<MetaTxParams> {
    if (!this.secureOwnable) {
      throw new Error('SecureOwnable SDK not initialized');
    }

    // Contract expects deadline as seconds to add to current timestamp, not absolute timestamp
    const deadline = BigInt(deadlineSeconds);
    const maxGasPrice = BigInt(0);

    // The contract's createMetaTxParams method automatically handles nonce, chainId, and deadline calculation
    return await this.secureOwnable.createMetaTxParams(
      this.contractAddress!,
      handlerSelector,
      action,
      deadline,
      maxGasPrice,
      signerAddress
    );
  }

  /**
   * Create and sign a meta-transaction for an existing transaction
   */
  protected async createSignedMetaTxForExisting(
    txId: bigint,
    handlerSelector: Hex,
    action: TxAction,
    signerWalletName: string
  ): Promise<MetaTransaction> {
    if (!this.metaTxSigner) {
      throw new Error('MetaTransactionSigner not initialized');
    }

    const signerWallet = this.wallets[signerWalletName];
    if (!signerWallet) {
      throw new Error(`Wallet not found: ${signerWalletName}`);
    }

    // Verify transaction exists and is pending before generating meta-transaction
    console.log(`    🔍 Verifying transaction ${txId} is still pending before generating meta-transaction...`);
    try {
      const txBeforeMeta = await this.secureOwnable!.getTransaction(txId);
      console.log(`    📋 Transaction ${txId} status: ${txBeforeMeta.status} (${Number(txBeforeMeta.status) === 1 ? 'PENDING' : 'NOT PENDING'})`);
      if (Number(txBeforeMeta.status) !== 1) {
        throw new Error(`Transaction ${txId} is no longer pending (status: ${txBeforeMeta.status}). Cannot generate meta-transaction.`);
      }
      console.log(`    ✅ Transaction ${txId} confirmed as pending`);
    } catch (verifyError: any) {
      console.log(`    ❌ Transaction verification failed: ${verifyError.message}`);
      throw new Error(`Cannot generate meta-transaction: Transaction ${txId} verification failed: ${verifyError.message}`);
    }

    // Create meta-tx params
    console.log(`    📋 Creating meta-transaction parameters...`);
    console.log(`       Handler Selector: ${handlerSelector}`);
    console.log(`       Action: ${action}`);
    console.log(`       Signer: ${signerWallet.address}`);
    
    const metaTxParams = await this.createMetaTxParams(
      handlerSelector,
      action,
      signerWallet.address
    );
    
    console.log(`    ✅ Meta-transaction parameters created:`);
    console.log(`       Nonce: ${metaTxParams.nonce}`);
    console.log(`       Chain ID: ${metaTxParams.chainId}`);
    console.log(`       Deadline: ${metaTxParams.deadline}`);

    // Generate unsigned meta-transaction
    console.log(`    📋 Generating unsigned meta-transaction for transaction ${txId}...`);
    const unsignedMetaTx = await this.metaTxSigner.createUnsignedMetaTransactionForExisting(
      txId,
      metaTxParams
    );
    console.log(`    ✅ Unsigned meta-transaction generated`);

    // Sign the meta-transaction using private key (for remote Ganache compatibility)
    const signedMetaTx = await this.metaTxSigner.signMetaTransaction(
      unsignedMetaTx,
      signerWallet.address,
      signerWallet.privateKey
    );

    // Create fullMetaTx object matching sanity test structure
    const fullMetaTx = {
      txRecord: signedMetaTx.txRecord,
      params: signedMetaTx.params,
      message: signedMetaTx.message,
      signature: signedMetaTx.signature,
      data: signedMetaTx.data
    };

    return fullMetaTx;
  }

  /**
   * Wait for timelock with transaction ID
   */
  protected async waitForTimelockWithTxId(txId: bigint): Promise<boolean> {
    console.log(`⏳ WAITING FOR TIMELOCK: Transaction ${txId}`);
    console.log('-'.repeat(40));

    try {
      if (!this.secureOwnable) {
        throw new Error('SecureOwnable SDK not initialized');
      }

      // Get transaction details
      const tx = await this.secureOwnable.getTransaction(txId);
      const releaseTime = Number(tx.releaseTime);
      const currentBlock = await this.publicClient.getBlock({ blockTag: 'latest' });
      const currentBlockchainTime = Number(currentBlock.timestamp);

      console.log(`  📋 Transaction ID: ${txId}`);
      console.log(`  🕐 Release time: ${new Date(releaseTime * 1000).toLocaleString()}`);
      console.log(`  🕐 Current blockchain time: ${new Date(currentBlockchainTime * 1000).toLocaleString()}`);

      const waitTime = releaseTime - currentBlockchainTime;

      if (waitTime <= 0) {
        console.log(`  ✅ Timelock already expired!`);
        return true;
      }

      console.log(`  ⏰ Need to wait ${waitTime} seconds for timelock to expire`);
      const success = await this.advanceBlockchainTime(waitTime + 2); // Add 2 seconds buffer

      if (success) {
        // Verify timelock has expired
        const newBlock = await this.publicClient.getBlock({ blockTag: 'latest' });
        const newBlockchainTime = Number(newBlock.timestamp);
        console.log(`  🕐 New blockchain time: ${new Date(newBlockchainTime * 1000).toLocaleString()}`);

        if (newBlockchainTime >= releaseTime) {
          console.log(`  ✅ Timelock has expired!`);
          return true;
        }
      }

      // Fallback for RPCs that do not support evm_increaseTime/evm_mine:
      // wait wall-clock time, then let next state-changing tx mine a fresh block.
      const waitMs = Math.max(0, (releaseTime - Math.floor(Date.now() / 1000) + 1) * 1000);
      if (waitMs > 0) {
        console.log(`  ⏳ Waiting ${Math.ceil(waitMs / 1000)}s real time for releaseTime...`);
        await new Promise((resolve) => setTimeout(resolve, waitMs));
      }
      // Try to mine one block so latest block.timestamp catches up after real-time wait.
      try {
        await this.publicClient.request({ method: 'evm_mine' });
      } catch {
        // Some RPCs don't expose evm_mine; next write tx will mine naturally.
      }
      let finalBlock = await this.publicClient.getBlock({ blockTag: 'latest' });
      let finalTime = Number(finalBlock.timestamp);
      for (let i = 0; i < 3 && finalTime < releaseTime; i++) {
        await new Promise((resolve) => setTimeout(resolve, 1000));
        try {
          await this.publicClient.request({ method: 'evm_mine' });
        } catch {
          // ignore
        }
        finalBlock = await this.publicClient.getBlock({ blockTag: 'latest' });
        finalTime = Number(finalBlock.timestamp);
      }
      if (finalTime >= releaseTime) {
        console.log(`  ✅ Timelock reached by wall-clock progression`);
        return true;
      }
      // Last resort: wait a little extra and proceed. On networks without debug time
      // methods, the next write tx often mines with fresh wall-clock timestamp.
      await new Promise((resolve) => setTimeout(resolve, 2000));
      console.log(`  ⚠️  Timelock not reached yet after fallback wait; proceeding with extra delay`);
      return true;
    } catch (error: any) {
      console.log(`  ❌ Error waiting for timelock: ${error.message}`);
      return false;
    }
  }

  /**
   * Map high-level SecureOwnable operation names to their EngineBlox operationType hashes.
   * Mirrors the CJS SecureOwnable base test helper so shared tests can use a single helper.
   */
  protected getOperationType(
    operationName: 'OWNERSHIP_TRANSFER' | 'BROADCASTER_UPDATE' | 'RECOVERY_UPDATE' | 'TIMELOCK_UPDATE'
  ): Hex {
    const map: Record<string, Hex> = {
      OWNERSHIP_TRANSFER: '0xb23d8fa2f62c8a954db45521d1249908693b29ffd3d2dab6348898c4198996b2' as Hex,
      BROADCASTER_UPDATE: '0xae23396f8eb008d2f5f9673f91ccf20bf248201a6e0dbeaf46c421777ad8dc5b' as Hex,
      RECOVERY_UPDATE: '0x032398090b003ba6aff30213cf16b7307ece6fbd6d969286006538a576526983' as Hex,
      TIMELOCK_UPDATE: '0x06e0fdee0e8a4d2e629ae3d26c7bc6342072096facbcbe06d204d6051d97c50f' as Hex
    };
    const value = map[operationName];
    if (!value) {
      throw new Error(`Unknown operation type: ${operationName}`);
    }
    return value;
  }
}

