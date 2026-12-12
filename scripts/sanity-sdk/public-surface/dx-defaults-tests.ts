/**
 * Builder DX defaults — offline checks for the gas, role-hash, error, grant, nonce and
 * inner-outcome defaults an integrator gets from `@bloxchain/sdk` without reading the guides.
 *
 * - Role hashes: `ROLES.*` are the on-chain 32-byte hashes (equal to `CORE_ROLE_HASHES`).
 * - Official mint: `BasicFactory.fromOfficialNetwork` sends with the network's catalog limit.
 * - Batch gas: per-action sizing scaled by the catalog, never the one-action envelope.
 * - Errors: wrappers throw real `Error`s that name library reverts; reads no longer swallow them.
 * - Flow grants: both the execution and the handler selector are granted.
 * - Nonce: an explicit nonce re-derives the EIP-712 digest a wallet would sign.
 * - Inner outcome: outer gas headroom over a signed inner gasLimit; `assertInner` on `wait()`.
 *
 * **Offline.** Fake clients only; no RPC.
 */

import fs from 'fs';
import path from 'path';
import { fileURLToPath } from 'url';
import {
  decodeAbiParameters,
  encodeAbiParameters,
  encodeEventTopics,
  hashTypedData,
  parseAbiParameters,
  toFunctionSelector,
  zeroAddress,
  type Address,
  type Chain,
  type Hash,
  type Hex,
  type PublicClient,
  type WalletClient,
} from 'viem';
import { privateKeyToAccount } from 'viem/accounts';
import {
  ROLES,
  CORE_ROLE_HASHES,
  roleHash,
  BasicFactory,
  GAS_ENVELOPE,
  MAX_TX_GAS,
  GAS_SCALE_UNIT,
  resolveOfficialNetwork,
  getOfficialBasicMint,
  networkGasScale,
  batchGas,
  governedWriteGas,
  maxActionsPerBatch,
  withOuterHeadroom,
  MaxTxGasExceededError,
  enhanceViemError,
  BloxchainContractError,
  GuardController,
  RuntimeRBAC,
  ABIS,
  explainTransaction,
  grantFlow,
  flowGrantActions,
  metaRequestAndApproveFlow,
  missingFlowGrants,
  TxAction,
  EngineBlox,
  GUARD_CONTROLLER_FUNCTION_SELECTORS,
  RoleConfigActionType,
  withMetaTxNonce,
  buildMetaTxTypedData,
  META_TX_TYPES,
  ENGINE_BLOX_EVENTS_ABI,
  TxStatus,
  InnerTransactionFailedError,
  flowReadiness,
  formatFlowReadiness,
  createBitmapFromActions,
} from '../../../sdk/typescript/index.js';
import type { MetaTransaction } from '../../../sdk/typescript/index.js';
import type { SurfaceTestResult } from './package-exports-tests.ts';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const OFFICIAL = JSON.parse(
  fs.readFileSync(path.resolve(__dirname, '../../../official-deployed-addresses.json'), 'utf8')
);

const OWNER = '0x00000000000000000000000000000000000000aa' as Address;
const OTHER = '0x00000000000000000000000000000000000000bb' as Address;
const ACCOUNT = '0x000000000000000000000000000000000000ba51' as Address;
const HASH = `0x${'11'.repeat(32)}` as Hash;
const CHAIN = { id: 11155111 } as Chain;
const HANDLER = GUARD_CONTROLLER_FUNCTION_SELECTORS.REQUEST_AND_APPROVE_EXECUTION_SELECTOR as Hex;
const TRANSFER = EngineBlox.ERC20_TRANSFER_SELECTOR as Hex;

function revertError(data: Hex, message = 'execution reverted'): Error {
  const err = new Error(message) as Error & { data?: Hex; cause?: unknown };
  err.cause = { data };
  (err as any).data = data;
  return err;
}

function encodeError(signature: string, types: string[] = [], values: unknown[] = []): Hex {
  const selector = toFunctionSelector(signature);
  if (types.length === 0) return selector as Hex;
  const args = encodeAbiParameters(
    types.map((t) => ({ type: t })),
    values as any
  );
  return `${selector}${args.slice(2)}` as Hex;
}

function fixtureMetaTx(gasLimit = 1_000_000n, nonce = 3n): MetaTransaction {
  return {
    txRecord: {
      txId: 0n,
      releaseTime: 0n,
      status: 0,
      params: {
        requester: OWNER,
        target: ACCOUNT,
        value: 0n,
        gasLimit,
        operationType: `0x${'11'.repeat(32)}` as Hex,
        executionSelector: TRANSFER,
        executionParams: '0x1234' as Hex,
      },
      message: `0x${'00'.repeat(32)}` as Hex,
      resultHash: `0x${'00'.repeat(32)}` as Hex,
      payment: {
        recipient: zeroAddress,
        nativeTokenAmount: 0n,
        erc20TokenAddress: zeroAddress,
        erc20TokenAmount: 0n,
      },
    },
    params: {
      chainId: 31337n,
      nonce,
      handlerContract: ACCOUNT,
      handlerSelector: HANDLER,
      action: TxAction.SIGN_META_REQUEST_AND_APPROVE,
      deadline: 1_900_000_000n,
      maxGasPrice: 0n,
      signer: OWNER,
    },
    message: `0x${'22'.repeat(32)}` as Hex,
    signature: '0x' as Hex,
    data: '0x' as Hex,
  } as MetaTransaction;
}

function recordingClients(opts: { simulateError?: Error; readError?: Error; receiptLogs?: any[] } = {}) {
  const rec = { simulate: [] as any[], write: [] as any[] };
  const client = {
    async simulateContract(req: any) {
      rec.simulate.push(req);
      if (opts.simulateError) throw opts.simulateError;
      return { result: OWNER, request: req };
    },
    async readContract() {
      if (opts.readError) throw opts.readError;
      return [];
    },
    async waitForTransactionReceipt({ hash }: { hash: Hash }) {
      return { status: 'success', transactionHash: hash, logs: opts.receiptLogs ?? [] };
    },
  } as unknown as PublicClient;
  const wallet = {
    account: { address: OWNER, type: 'local' },
    async writeContract(req: any) {
      rec.write.push(req);
      return HASH;
    },
  } as unknown as WalletClient;
  return { rec, client, wallet };
}

function failedRecordLogs(address: Address): any[] {
  const topics = encodeEventTopics({
    abi: ENGINE_BLOX_EVENTS_ABI,
    eventName: 'TransactionEvent',
    args: { txId: 9n, functionHash: TRANSFER, requester: OWNER },
  });
  const data = encodeAbiParameters(
    [{ type: 'uint8' }, { type: 'address' }, { type: 'bytes32' }, { type: 'bytes32' }],
    [TxStatus.FAILED, ACCOUNT, `0x${'33'.repeat(32)}` as Hex, `0x${'00'.repeat(32)}` as Hex]
  );
  return [{ address, topics, data }];
}

export async function runDxDefaultsTests(): Promise<SurfaceTestResult[]> {
  const results: SurfaceTestResult[] = [];
  const add = (name: string, passed: boolean, detail?: string) => {
    results.push({ name, passed, detail });
    console.log(`  ${passed ? '✅' : '❌'} ${name}${detail ? ` — ${detail}` : ''}`);
  };

  // ---------------- Role hashes ----------------
  for (const key of ['OWNER_ROLE', 'BROADCASTER_ROLE', 'RECOVERY_ROLE'] as const) {
    const value = ROLES[key];
    add(
      `ROLES.${key} is a 32-byte hash equal to CORE_ROLE_HASHES.${key}`,
      /^0x[0-9a-f]{64}$/.test(value) && value === CORE_ROLE_HASHES[key],
      `${value.length} chars`
    );
  }
  add('roleHash(name) matches ROLES', roleHash('OWNER_ROLE') === ROLES.OWNER_ROLE);

  // ---------------- Official mint gas ----------------
  const sepolia = resolveOfficialNetwork(OFFICIAL, 11155111);
  const baseSepolia = resolveOfficialNetwork(OFFICIAL, 84532);
  const declared = BigInt(OFFICIAL.networks.sepolia.gas.BasicFactory.sendWithGasLimit);
  add(
    'getOfficialBasicMint carries the network send limit (raised-gas network)',
    getOfficialBasicMint(sepolia).sendGasLimit === declared,
    String(getOfficialBasicMint(sepolia).sendGasLimit)
  );
  add(
    'getOfficialBasicMint falls back to the EIP-7825 cap where none is published',
    getOfficialBasicMint(baseSepolia).sendGasLimit === GAS_ENVELOPE.cloneSendGasLimit
  );
  {
    const { rec, client, wallet } = recordingClients();
    const factory = BasicFactory.fromOfficialNetwork(client, wallet, sepolia, CHAIN);
    await factory.cloneBlox(
      { initialOwner: OWNER, broadcaster: OTHER, recovery: OTHER, timeLockPeriodSec: 86_400n },
      { from: OWNER }
    );
    add(
      'fromOfficialNetwork: pre-flight and send use the catalog limit by default',
      rec.simulate[0]?.gas === declared && rec.write[0]?.gas === declared,
      `${String(rec.simulate[0]?.gas)} / ${String(rec.write[0]?.gas)}`
    );
    add(
      'fromOfficialNetwork: factory address is the declared official one',
      factory.address === getOfficialBasicMint(sepolia).factory
    );
    let chainMismatch = false;
    try {
      BasicFactory.fromOfficialNetwork(client, wallet, sepolia, { id: 1 } as Chain);
    } catch (e: any) {
      chainMismatch =
        /chainId/.test(e?.message ?? '') &&
        String(e?.message ?? '').includes(String(sepolia.chainId)) &&
        String(e?.message ?? '').includes('1');
    }
    add('fromOfficialNetwork rejects a chain.id that does not match the network', chainMismatch);
  }
  {
    const { client, wallet } = recordingClients({ simulateError: revertError(encodeError('OperationFailed()')) });
    let caught: any;
    try {
      await BasicFactory.fromOfficialNetwork(client, wallet, sepolia, CHAIN).cloneBlox(
        { initialOwner: OWNER, broadcaster: OTHER, recovery: OTHER, timeLockPeriodSec: 86_400n },
        { from: OWNER }
      );
    } catch (e) {
      caught = e;
    }
    add(
      'mint OperationFailed() is named and explained (gas limit, eth_call cap, timelock)',
      caught instanceof Error &&
        caught.errorName === 'OperationFailed' &&
        /fromOfficialNetwork/.test(caught.message) &&
        /eth_call gas cap/.test(caught.message),
      caught?.errorName
    );
  }

  // ---------------- Batch gas ----------------
  {
    let zeroScaleThrows = false;
    try {
      batchGas('roleConfig', 1, { scale: 0n });
    } catch (e: any) {
      zeroScaleThrows = /scale must be a positive/.test(e?.message ?? '');
    }
    add('batchGas rejects a non-positive scale override', zeroScaleThrows);

    const six = batchGas('guardConfig', 6);
    add('guardConfig x6 (cap-era) covers the measured ~2.94M', six >= 2_935_687n, String(six));
    add('envelope guardConfigBatch is below a measured 4-action batch (documented as 1-action only)',
      GAS_ENVELOPE.guardConfigBatch < 1_740_000n);
    const eightRoles = batchGas('roleConfig', 8);
    add('roleConfig x8 (cap-era) covers the measured ~3.4M', eightRoles >= 3_400_000n, String(eightRoles));
    const scale = networkGasScale(sepolia);
    add(
      'networkGasScale reads the catalog mint ratio (raised-gas network > 4x)',
      scale > 4n * GAS_SCALE_UNIT && scale < 5n * GAS_SCALE_UNIT,
      `${Number(scale) / Number(GAS_SCALE_UNIT)}x`
    );
    const capScale = networkGasScale(baseSepolia);
    add('networkGasScale stays ~1.0x on a network using the shared cap-era row',
      capScale >= GAS_SCALE_UNIT && capScale < (GAS_SCALE_UNIT * 105n) / 100n,
      `${Number(capScale) / Number(GAS_SCALE_UNIT)}x`);
    add('networkGasScale is exactly 1.0x with no measurement', networkGasScale(undefined) === GAS_SCALE_UNIT);
    const twelve = batchGas('roleConfig', 12, { network: sepolia });
    add('roleConfig x12 on the raised-gas network covers the measured ~20.68M', twelve >= 20_680_000n, String(twelve));
    const guardTwo = batchGas('guardConfig', 2, { network: sepolia });
    add('guardConfig x2 on the raised-gas network covers the measured ~5.71M', guardTwo >= 5_710_000n, String(guardTwo));
    const maxRole = maxActionsPerBatch('roleConfig');
    let overThrows = false;
    try {
      batchGas('roleConfig', maxRole + 1);
    } catch (e) {
      overThrows = e instanceof MaxTxGasExceededError;
    }
    add(
      'maxActionsPerBatch is the largest batch that fits 2^24 under the floor envelope',
      governedWriteGas('roleConfig', batchGas('roleConfig', maxRole)) <= MAX_TX_GAS && overThrows,
      `${maxRole} role actions`
    );
    add('withOuterHeadroom reserves 64/63 of the inner limit', withOuterHeadroom(6_300_000n) >= 6_400_000n);
    add('governedWriteGas adds engine work on top of the inner limit',
      governedWriteGas('requestAndApprove', 100_000n) > withOuterHeadroom(100_000n));
  }

  // ---------------- Errors ----------------
  {
    const signerData = encodeError('SignerNotAuthorized(address)', ['address'], [OWNER]);
    const e = await enhanceViemError(revertError(signerData), ABIS.GuardController as any);
    add(
      'enhanceViemError returns an Error subclass naming a library revert absent from the wrapper ABI',
      e instanceof Error && e instanceof BloxchainContractError && e.errorName === 'SignerNotAuthorized',
      e.errorName
    );
    const sel = await enhanceViemError(revertError(encodeError('OperationFailed()')), [] as any);
    add('selector-only revert payloads are named', sel.errorName === 'OperationFailed', sel.errorName);

    const noPerm = encodeError('NoPermission(address)', ['address'], [zeroAddress]);
    const { client } = recordingClients({ readError: revertError(noPerm) });
    let caught: any;
    try {
      await new RuntimeRBAC(client, undefined, ACCOUNT, CHAIN).getWalletRoles(OWNER);
    } catch (err) {
      caught = err;
    }
    add(
      'read path throws the decoded revert (not the swallowed original)',
      caught instanceof Error && caught.errorName === 'NoPermission',
      caught?.errorName
    );

    const replayData = encodeError('TargetNotWhitelisted(address,bytes4)', ['address', 'bytes4'], [OTHER, TRANSFER]);
    const txClient = {
      async getTransactionReceipt() {
        return { status: 'reverted', blockNumber: 10n, logs: [] };
      },
      async getTransaction() {
        return { from: OWNER, to: ACCOUNT, input: '0x', value: 0n, gas: 1_000_000n };
      },
      async call(req: any) {
        if (req.blockNumber !== 9n) throw new Error('replay must target the parent block');
        throw revertError(replayData);
      },
    } as unknown as PublicClient;
    const why = await explainTransaction(txClient, HASH);
    add(
      'explainTransaction decodes a reverted transaction by hash (replay at the parent block)',
      why.outcome === 'reverted' &&
        why.error?.errorName === 'TargetNotWhitelisted' &&
        /approximate replay/.test(why.summary),
      why.summary
    );
    const innerClient = {
      async getTransactionReceipt() {
        return { status: 'success', blockNumber: 10n, logs: failedRecordLogs(ACCOUNT), transactionHash: HASH };
      },
    } as unknown as PublicClient;
    const inner = await explainTransaction(innerClient, HASH);
    add('explainTransaction reports a caught inner failure', inner.outcome === 'inner-failed', inner.summary);
  }

  // ---------------- Flow grants ----------------
  {
    const role = roleHash('TREASURY_AGENT');
    const [plan] = await grantFlow({ role, executionSelector: TRANSFER, actions: [TxAction.SIGN_META_REQUEST_AND_APPROVE] });
    const selectors = plan.actions.map((a) => {
      const [, perm] = decodeAbiParameters(parseAbiParameters('bytes32, (bytes4, uint16, bytes4[])'), a.data as Hex) as any;
      return (perm[0] as string).toLowerCase();
    });
    add(
      'grantFlow writes both the execution and the handler selector',
      plan.actions.length === 2 &&
        plan.actions.every((a) => a.actionType === RoleConfigActionType.ADD_FUNCTION_TO_ROLE) &&
        selectors.includes(TRANSFER.toLowerCase()) &&
        selectors.includes(HANDLER.toLowerCase()),
      selectors.join(', ')
    );

    const bit = 1 << TxAction.SIGN_META_REQUEST_AND_APPROVE;
    const reader = {
      async getFunctionSchema(selector: Hex) {
        // A runtime-registered execution selector: strict, self-referencing.
        if (selector.toLowerCase() === TRANSFER.toLowerCase()) {
          return { enforceHandlerRelations: true, handlerForSelectors: [TRANSFER] };
        }
        return { enforceHandlerRelations: false, handlerForSelectors: [HANDLER] };
      },
      async getActiveRolePermissions() {
        return [{ functionSelector: HANDLER, grantedActionsBitmap: bit }];
      },
    };
    const [withReader] = await grantFlow(
      { role, executionSelector: TRANSFER, actions: [TxAction.SIGN_META_REQUEST_AND_APPROVE] },
      { reader }
    );
    add(
      'grantFlow skips a half already held and self-references a runtime-registered selector',
      withReader.actions.length === 1 &&
        withReader.alreadyHeld.map((s) => s.toLowerCase()).includes(HANDLER.toLowerCase()) &&
        withReader.permissions[0].handlerForSelectors?.[0]?.toLowerCase() === TRANSFER.toLowerCase()
    );
    let partialThrows = false;
    try {
      await grantFlow(
        { role, executionSelector: TRANSFER, actions: [TxAction.SIGN_META_REQUEST_AND_APPROVE, TxAction.SIGN_META_APPROVE] },
        { reader }
      );
    } catch (e: any) {
      partialThrows = /REMOVE_FUNCTION_FROM_ROLE/.test(e?.message ?? '');
    }
    add('grantFlow refuses to silently re-grant a selector held with different actions', partialThrows);

    const sameSide = await grantFlow([
      { role, executionSelector: TRANSFER, actions: [TxAction.SIGN_META_REQUEST_AND_APPROVE] },
      { role, executionSelector: TRANSFER, actions: [TxAction.SIGN_META_APPROVE] },
    ]);
    const mergedBit =
      (1 << TxAction.SIGN_META_REQUEST_AND_APPROVE) | (1 << TxAction.SIGN_META_APPROVE);
    const sameSideEncoded = flowGrantActions(sameSide).map((a) => {
      const [, perm] = decodeAbiParameters(
        parseAbiParameters('bytes32, (bytes4, uint16, bytes4[])'),
        a.data as Hex
      ) as any;
      return Number(perm[1]);
    });
    add(
      'grantFlow merges same-side signer actions on one selector',
      flowGrantActions(sameSide).length === 2 &&
        sameSideEncoded.length === 2 &&
        sameSideEncoded.every((bit) => bit === mergedBit),
      sameSideEncoded.join(', ')
    );

    let incompatibleHandlers = false;
    try {
      await grantFlow([
        {
          role,
          executionSelector: TRANSFER,
          actions: [TxAction.SIGN_META_REQUEST_AND_APPROVE],
          executionHandlerForSelectors: [HANDLER],
        },
        {
          role,
          executionSelector: TRANSFER,
          actions: [TxAction.SIGN_META_APPROVE],
          executionHandlerForSelectors: [TRANSFER],
        },
      ]);
    } catch (e: any) {
      incompatibleHandlers = /incompatible handlerForSelectors/.test(e?.message ?? '');
    }
    add('grantFlow refuses to merge halves with incompatible handlerForSelectors', incompatibleHandlers);

    let mixedThrows = false;
    try {
      await grantFlow([
        { role, executionSelector: TRANSFER, actions: [TxAction.SIGN_META_REQUEST_AND_APPROVE] },
        { role, executionSelector: TRANSFER, actions: [TxAction.EXECUTE_META_REQUEST_AND_APPROVE] },
      ]);
    } catch (e: any) {
      mixedThrows = /mix sign and execute/.test(e?.message ?? '') && /TREASURY_AGENT|0x/.test(e?.message ?? '');
    }
    add('grantFlow refuses to merge sign and execute actions onto one role', mixedThrows);

    let initialMixedThrows = false;
    try {
      await grantFlow({
        role,
        executionSelector: TRANSFER,
        actions: [TxAction.SIGN_META_REQUEST_AND_APPROVE, TxAction.EXECUTE_META_REQUEST_AND_APPROVE],
      });
    } catch (e: any) {
      initialMixedThrows = /mixes sign and execute/.test(e?.message ?? '');
    }
    add('grantFlow refuses an initial bitmap that mixes meta-sign and meta-execute', initialMixedThrows);

    const signPlusTimeDelay = await grantFlow({
      role,
      executionSelector: TRANSFER,
      actions: [TxAction.SIGN_META_REQUEST_AND_APPROVE, TxAction.EXECUTE_TIME_DELAY_REQUEST],
    });
    add(
      'grantFlow allows meta-sign with time-delay execute bits on one grant',
      flowGrantActions(signPlusTimeDelay).length === 2
    );

    const specs = metaRequestAndApproveFlow(TRANSFER, {
      signerRole: roleHash('TREASURY_AGENT'),
      broadcasterRole: CORE_ROLE_HASHES.BROADCASTER_ROLE,
    });
    const plans = await grantFlow(specs);
    add('metaRequestAndApproveFlow + grantFlow: signer and broadcaster, both halves each',
      flowGrantActions(plans).length === 4);

    const check = await missingFlowGrants(
      {
        async getWalletRoles() {
          return [role];
        },
        async getActiveRolePermissions() {
          return [{ functionSelector: TRANSFER, grantedActionsBitmap: bit }];
        },
      },
      OWNER,
      { executionSelector: TRANSFER, action: TxAction.SIGN_META_REQUEST_AND_APPROVE }
    );
    add(
      'missingFlowGrants names the missing handler selector',
      check.executionHeld && !check.handlerHeld && check.missing.length === 1 &&
        check.missing[0].toLowerCase() === HANDLER.toLowerCase(),
      check.message
    );
  }

  // ---------------- Readiness: meta-approve skips releaseTime ----------------
  {
    const token = '0x00000000000000000000000000000000000000aa' as Address;
    const timeDelayed = createBitmapFromActions([
      TxAction.EXECUTE_TIME_DELAY_REQUEST,
      TxAction.EXECUTE_TIME_DELAY_APPROVE,
      TxAction.SIGN_META_APPROVE,
      TxAction.EXECUTE_META_APPROVE,
    ]);
    const readerWith = (granted: TxAction[]) => ({
      getFunctionSchema: async () => ({
        functionSignature: 'transfer(address,uint256)',
        functionSelector: EngineBlox.ERC20_TRANSFER_SELECTOR,
        operationType: '0x' + '11'.repeat(32),
        operationName: 'ERC20_TRANSFER',
        supportedActionsBitmap: timeDelayed,
        enforceHandlerRelations: false,
        isProtected: false,
        isGrantRevocable: true,
        handlerForSelectors: [EngineBlox.ERC20_TRANSFER_SELECTOR],
      }) as any,
      getFunctionWhitelistTargets: async () => [token],
      getActiveRolePermissions: async () => [{
        functionSelector: EngineBlox.ERC20_TRANSFER_SELECTOR,
        grantedActionsBitmap: createBitmapFromActions(granted),
        handlerForSelectors: [EngineBlox.ERC20_TRANSFER_SELECTOR],
      }] as any,
    });
    const opts = { selector: EngineBlox.ERC20_TRANSFER_SELECTOR as Hex, targets: [token], roles: [CORE_ROLE_HASHES.OWNER_ROLE as Hex] };
    const warned = await flowReadiness(readerWith([TxAction.EXECUTE_TIME_DELAY_APPROVE, TxAction.SIGN_META_APPROVE]), opts);
    add('flowReadiness warns when a role holds SIGN_META_APPROVE on a time-delayed selector (open unchanged)',
      warned.open === true && warned.warnings.length === 1 && /releaseTime/.test(warned.warnings[0])
        && formatFlowReadiness(warned).includes('~ meta-approve'));
    const quiet = await flowReadiness(readerWith([TxAction.EXECUTE_TIME_DELAY_APPROVE]), opts);
    add('flowReadiness has no warning without SIGN_META_APPROVE', quiet.open === true && quiet.warnings.length === 0);
  }

  // ---------------- Nonce override ----------------
  {
    const unsigned = fixtureMetaTx(200_000n, 3n);
    const next = withMetaTxNonce(unsigned, 4n, ACCOUNT, EngineBlox.VERSION);
    const typed = buildMetaTxTypedData(next, ACCOUNT, next.params.chainId, EngineBlox.VERSION);
    const expected = hashTypedData({
      domain: typed.domain,
      types: META_TX_TYPES as any,
      primaryType: 'MetaTransaction',
      message: typed.message as any,
    });
    add('withMetaTxNonce sets the nonce and re-derives the EIP-712 digest',
      next.params.nonce === 4n && next.message === expected && next.message !== unsigned.message);

    // The digest is what a wallet signing the typed data produces: recover from a typed-data signature.
    const account = privateKeyToAccount(`0x${'42'.repeat(32)}`);
    const signerTx = withMetaTxNonce(
      { ...unsigned, params: { ...unsigned.params, signer: account.address } } as MetaTransaction,
      5n,
      ACCOUNT
    );
    const t = buildMetaTxTypedData(signerTx, ACCOUNT);
    const sig = await account.signTypedData({
      domain: t.domain,
      types: META_TX_TYPES as any,
      primaryType: 'MetaTransaction',
      message: t.message as any,
    });
    const { recoverAddress } = await import('viem');
    const recovered = await recoverAddress({ hash: signerTx.message, signature: sig });
    add('a typed-data signature at the overridden nonce recovers against the re-derived digest',
      recovered.toLowerCase() === account.address.toLowerCase());
  }

  // ---------------- Outer headroom and inner assert ----------------
  {
    const metaTx = { ...fixtureMetaTx(1_000_000n), signature: `0x${'55'.repeat(65)}` as Hex } as MetaTransaction;
    const { rec, client, wallet } = recordingClients();
    const gc = new GuardController(client, wallet, ACCOUNT, CHAIN);
    await gc.requestAndApproveExecution(metaTx, { from: OWNER, gas: 1_000_000n, outerGas: 'floor', simulationMode: 'skip' });
    const sent = rec.write[0]?.gas as bigint;
    add("outerGas 'floor' raises to governedWriteGas for the path",
      sent >= governedWriteGas('requestAndApprove', 1_000_000n), String(sent));

    const warnings: string[] = [];
    const original = console.warn;
    console.warn = (...a: unknown[]) => warnings.push(a.join(' '));
    try {
      await gc.requestAndApproveExecution(metaTx, { from: OWNER, gas: 1_000_000n, simulationMode: 'skip' });
    } finally {
      console.warn = original;
    }
    add('default outerGas warns when outer gas starves the inner call',
      warnings.some((w) => /withOuterHeadroom/.test(w)) && (rec.write[1]?.gas as bigint) === 1_000_000n);

    const failing = recordingClients({ receiptLogs: failedRecordLogs(ACCOUNT) });
    const gc2 = new GuardController(failing.client, failing.wallet, ACCOUNT, CHAIN);
    const res = await gc2.requestAndApproveExecution(metaTx, {
      from: OWNER,
      gas: withOuterHeadroom(1_000_000n) + 800_000n,
      simulationMode: 'skip',
      assertInner: true,
    });
    let threw = false;
    try {
      await res.wait();
    } catch (e) {
      threw = e instanceof InnerTransactionFailedError;
    }
    add('assertInner: wait() throws on a FAILED record inside a successful receipt', threw);

    const plain = await gc2.requestAndApproveExecution(metaTx, {
      from: OWNER,
      gas: withOuterHeadroom(1_000_000n) + 800_000n,
      simulationMode: 'skip',
    });
    const receipt = await plain.wait();
    add('without assertInner, wait() still returns the receipt (mined refusals stay inspectable)',
      receipt.status === 'success');
  }

  return results;
}
