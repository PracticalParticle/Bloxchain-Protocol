/**
 * Mixed-fleet protocol version — offline.
 *
 * An account with no `protocolVersion()` resolves to domain `1.0.0` and the predicted-txId
 * request-and-approve rule. An account whose `protocolVersion()` returns `"1.1.0"` resolves to
 * domain `1.1.0` and signs `txId = 0`.
 *
 * A real viem public client runs over a stub `custom` transport, so the resolver sees the same error
 * shapes it would see from a node (empty return data, revert, transport failure) without any RPC.
 */

import {
  createPublicClient,
  custom,
  encodeAbiParameters,
  HttpRequestError,
  type Address,
  type Hex,
  type PublicClient,
} from 'viem';
import {
  EngineBlox,
  MetaTransactionSigner,
  ContractValidations,
  PROTOCOL_VERSION_LEGACY,
  PROTOCOL_VERSION_CURRENT,
  resolveProtocolVersion,
  usesRequestAndApproveZeroTxId,
  requestAndApproveTxIdFor,
  buildMetaTxTypedData,
  txIdFromReceipt,
  ENGINE_BLOX_EVENTS_ABI,
} from '../../../sdk/typescript/index.js';
import type { MetaTransaction } from '../../../sdk/typescript/index.js';
import { encodeEventTopics, encodeAbiParameters as enc } from 'viem';
import type { SurfaceTestResult } from './package-exports-tests.ts';

const ACCOUNT = '0x00000000000000000000000000000000000000a1' as Address;
const SIGNER = '0x00000000000000000000000000000000000000b2' as Address;
const CHAIN_ID = 31337;

type CallBehavior =
  | 'zero-data'
  | 'revert'
  | 'revert-neg'
  | 'v110'
  | 'empty-string'
  | 'transport'
  | 'rpc-internal'
  | 'rpc-32603-revert'
  | 'rpc-32603-bare';

function stubClient(behavior: CallBehavior): PublicClient {
  return createPublicClient({
    transport: custom({
      async request({ method }: { method: string }) {
        if (method === 'eth_chainId') return `0x${CHAIN_ID.toString(16)}`;
        if (method === 'eth_gasPrice') return '0x1';
        if (method !== 'eth_call') throw new Error(`stub: unexpected ${method}`);
        switch (behavior) {
          case 'zero-data':
            return '0x';
          case 'revert':
            throw Object.assign(new Error('execution reverted'), { code: 3, data: '0x' });
          case 'revert-neg':
            // Some nodes surface eth_call reverts under a negative server code with revert text.
            throw Object.assign(new Error('execution reverted'), { code: -32000, data: '0x' });
          case 'v110':
            return encodeAbiParameters([{ type: 'string' }], ['1.1.0']);
          case 'empty-string':
            return encodeAbiParameters([{ type: 'string' }], ['']);
          case 'transport':
            throw new HttpRequestError({ url: 'http://stub.invalid', details: 'connection refused' });
          case 'rpc-internal': {
            // Node JSON-RPC -32603 wrapped under a ContractFunctionRevertedError name (duplicate-viem shape).
            // Cause message is *not* execution-revert evidence — must rethrow, not fall back to 1.0.0.
            const rpc = Object.assign(new Error('Internal error'), {
              name: 'RpcRequestError',
              code: -32603,
            });
            throw Object.assign(new Error('execution reverted'), {
              name: 'ContractFunctionRevertedError',
              cause: rpc,
            });
          }
          case 'rpc-32603-revert': {
            // InternalRpcError -32603 *with* execution-revert text on the same node → missing selector.
            const rpc = Object.assign(new Error('execution reverted'), {
              name: 'InternalRpcError',
              code: -32603,
            });
            throw Object.assign(new Error('execution reverted'), {
              name: 'ContractFunctionRevertedError',
              cause: rpc,
            });
          }
          case 'rpc-32603-bare':
            // Bare InternalRpcError -32603 without revert text → backend failure, rethrow.
            throw Object.assign(new Error('Internal error'), {
              name: 'InternalRpcError',
              code: -32603,
            });
        }
      },
    }),
  }) as PublicClient;
}

function raMetaTx(txId: bigint): MetaTransaction {
  return {
    txRecord: {
      txId,
      releaseTime: 0n,
      status: 1,
      params: {
        requester: SIGNER,
        target: '0x00000000000000000000000000000000000000c3' as Address,
        value: 0n,
        gasLimit: 0n,
        operationType: `0x${'11'.repeat(32)}` as Hex,
        executionSelector: '0xa9059cbb' as Hex,
        executionParams: '0x1234' as Hex,
      },
      message: `0x${'22'.repeat(32)}` as Hex,
      resultHash: `0x${'00'.repeat(32)}` as Hex,
      payment: {
        recipient: '0x0000000000000000000000000000000000000000' as Address,
        nativeTokenAmount: 0n,
        erc20TokenAddress: '0x0000000000000000000000000000000000000000' as Address,
        erc20TokenAmount: 0n,
      },
    },
    params: {
      chainId: BigInt(CHAIN_ID),
      nonce: 0n,
      handlerContract: ACCOUNT,
      handlerSelector: '0xdeadbeef' as Hex,
      action: 3, // SIGN_META_REQUEST_AND_APPROVE
      deadline: BigInt(Math.floor(Date.now() / 1000) + 600),
      maxGasPrice: 0n,
      signer: SIGNER,
    },
    message: `0x${'22'.repeat(32)}` as Hex,
    signature: `0x${'33'.repeat(65)}` as Hex,
    data: '0x' as Hex,
  };
}

class Captured extends Error {
  constructor(public payload: any) {
    super('captured');
  }
}

async function capturedDomainVersion(client: PublicClient, preResolved?: string): Promise<string | undefined> {
  const wallet: any = {
    account: { address: SIGNER, type: 'json-rpc' },
    signTypedData: async (payload: any) => {
      throw new Captured(payload);
    },
  };
  const signer = new MetaTransactionSigner(client, wallet, ACCOUNT, { id: CHAIN_ID } as any, preResolved);
  try {
    await signer.signMetaTransactionWithWallet(raMetaTx(0n));
  } catch (e) {
    if (e instanceof Captured) return e.payload.domain?.version;
    throw e;
  }
  return undefined;
}

async function rejects(fn: () => Promise<unknown>): Promise<string | undefined> {
  try {
    await fn();
    return undefined;
  } catch (e: any) {
    return e?.message ?? String(e);
  }
}

export async function runProtocolVersionTests(): Promise<SurfaceTestResult[]> {
  const results: SurfaceTestResult[] = [];
  const add = (name: string, passed: boolean, detail?: string) => {
    results.push({ name, passed, detail });
    console.log(`  ${passed ? '✅' : '❌'} ${name}${detail ? ` — ${detail}` : ''}`);
  };

  // --- constants ---
  add('EngineBlox.VERSION is 1.1.0', EngineBlox.VERSION === '1.1.0', EngineBlox.VERSION);
  add('EngineBlox.LEGACY_VERSION is 1.0.0', EngineBlox.LEGACY_VERSION === '1.0.0', EngineBlox.LEGACY_VERSION);
  add('PROTOCOL_VERSION_* mirror EngineBlox', PROTOCOL_VERSION_CURRENT === '1.1.0' && PROTOCOL_VERSION_LEGACY === '1.0.0');

  // --- resolution ---
  const v0 = await resolveProtocolVersion(stubClient('zero-data'), ACCOUNT);
  add('empty return data (no selector) resolves to 1.0.0', v0 === '1.0.0', v0);
  const vr = await resolveProtocolVersion(stubClient('revert'), ACCOUNT);
  add('revert (no selector) resolves to 1.0.0', vr === '1.0.0', vr);
  const vrNeg = await resolveProtocolVersion(stubClient('revert-neg'), ACCOUNT);
  add(
    'negative-code execution revert (no selector) resolves to 1.0.0',
    vrNeg === '1.0.0',
    vrNeg
  );
  const ve = await resolveProtocolVersion(stubClient('empty-string'), ACCOUNT);
  add('empty string resolves to 1.0.0', ve === '1.0.0', ve);
  const v1 = await resolveProtocolVersion(stubClient('v110'), ACCOUNT);
  add('protocolVersion() == "1.1.0" resolves to 1.1.0', v1 === '1.1.0', v1);
  const transportErr = await rejects(() => resolveProtocolVersion(stubClient('transport'), ACCOUNT));
  add('transport failure is rethrown, not guessed as 1.0.0', transportErr !== undefined, transportErr?.slice(0, 60));
  const rpcInternal = await rejects(() => resolveProtocolVersion(stubClient('rpc-internal'), ACCOUNT));
  add(
    'JSON-RPC internal error under ContractFunctionRevertedError is rethrown',
    rpcInternal !== undefined,
    rpcInternal?.slice(0, 80)
  );
  const rpc32603Revert = await resolveProtocolVersion(stubClient('rpc-32603-revert'), ACCOUNT);
  add(
    'InternalRpcError -32603 with execution-revert text resolves to 1.0.0',
    rpc32603Revert === '1.0.0',
    rpc32603Revert
  );
  const rpc32603Bare = await rejects(() => resolveProtocolVersion(stubClient('rpc-32603-bare'), ACCOUNT));
  add(
    'bare InternalRpcError -32603 without revert text is rethrown',
    rpc32603Bare !== undefined,
    rpc32603Bare?.slice(0, 80)
  );
  const misconfigured = await rejects(() => resolveProtocolVersion({} as PublicClient, ACCOUNT));
  add('a misconfigured client is rethrown, not guessed as 1.0.0', misconfigured !== undefined, misconfigured?.slice(0, 60));

  // --- txId policy ---
  add('1.1.0 request-and-approve uses txId 0', usesRequestAndApproveZeroTxId('1.1.0'));
  add('1.0.0 request-and-approve binds the predicted id', !usesRequestAndApproveZeroTxId('1.0.0'));
  add('requestAndApproveTxIdFor("1.1.0") === 0n', requestAndApproveTxIdFor('1.1.0', 9n) === 0n);
  add('requestAndApproveTxIdFor("1.0.0", 9n) === 9n', requestAndApproveTxIdFor('1.0.0', 9n) === 9n);
  const missingPredicted = await rejects(async () => requestAndApproveTxIdFor('1.0.0'));
  add('requestAndApproveTxIdFor("1.0.0") without a prediction throws', missingPredicted !== undefined);

  // --- signer domain per account ---
  const signedLegacy = await capturedDomainVersion(stubClient('zero-data'));
  add('MetaTransactionSigner signs domain 1.0.0 when protocolVersion is missing', signedLegacy === '1.0.0', signedLegacy);
  const signedCurrent = await capturedDomainVersion(stubClient('v110'));
  add('MetaTransactionSigner signs domain 1.1.0 when protocolVersion returns 1.1.0', signedCurrent === '1.1.0', signedCurrent);
  const signedPre = await capturedDomainVersion({} as PublicClient, '1.0.0');
  add('pre-resolved protocolVersion skips the read', signedPre === '1.0.0', signedPre);
  add(
    'buildMetaTxTypedData takes an explicit domain version',
    buildMetaTxTypedData(raMetaTx(0n), ACCOUNT, CHAIN_ID, '1.0.0').domain.version === '1.0.0' &&
      buildMetaTxTypedData(raMetaTx(0n), ACCOUNT).domain.version === EngineBlox.VERSION
  );

  // --- validation: txId 0 only for 1.1.0+ request-and-approve ---
  const v110 = new ContractValidations(stubClient('v110'));
  const v100 = new ContractValidations(stubClient('zero-data'));
  add('validate: 1.1.0 request-and-approve with txId 0 passes', (await rejects(() => v110.validateMetaTransaction(raMetaTx(0n)))) === undefined);
  const nonZeroOnCurrent = await rejects(() => v110.validateMetaTransaction(raMetaTx(5n)));
  add('validate: 1.1.0 request-and-approve with a non-zero txId is rejected', nonZeroOnCurrent !== undefined, nonZeroOnCurrent);
  const zeroOnLegacy = await rejects(() => v100.validateMetaTransaction(raMetaTx(0n)));
  add('validate: 1.0.0 request-and-approve with txId 0 is rejected', zeroOnLegacy !== undefined, zeroOnLegacy);
  add('validate: 1.0.0 request-and-approve with predicted txId passes', (await rejects(() => v100.validateMetaTransaction(raMetaTx(5n)))) === undefined);
  const approveMeta = raMetaTx(0n);
  approveMeta.params.action = 4; // SIGN_META_APPROVE: always a real id
  const approveZero = await rejects(() => v110.validateMetaTransaction(approveMeta, { protocolVersion: '1.1.0' }));
  add('validate: meta-approve with txId 0 is rejected on 1.1.0', approveZero !== undefined, approveZero);

  // --- receipt id (post-submit) ---
  const txEvent = (ENGINE_BLOX_EVENTS_ABI as readonly any[]).find((e) => e.name === 'TransactionEvent');
  const logFor = (address: Address, txId: bigint) => {
    const topics = encodeEventTopics({ abi: [txEvent], eventName: 'TransactionEvent', args: { txId, functionHash: '0x12345678', requester: SIGNER } as any });
    const nonIndexed = txEvent.inputs.filter((i: any) => !i.indexed);
    const values = nonIndexed.map((i: any) =>
      i.type === 'address' ? SIGNER : i.type.startsWith('bytes') ? `0x${'00'.repeat(Number(i.type.slice(5) || 32))}` : 0n
    );
    return { address, topics, data: enc(nonIndexed, values) };
  };
  const receipt = { logs: [logFor(ACCOUNT, 12n), logFor(ACCOUNT, 12n)] };
  add('txIdFromReceipt reads the ledger id', txIdFromReceipt(receipt as any, { address: ACCOUNT }) === 12n);
  add('txIdFromReceipt returns undefined without Blox logs', txIdFromReceipt({ logs: [] } as any) === undefined);
  const ambiguous = await rejects(async () =>
    txIdFromReceipt({ logs: [logFor(ACCOUNT, 1n), logFor(SIGNER, 2n)] } as any)
  );
  add('txIdFromReceipt refuses an ambiguous receipt without an address', ambiguous !== undefined);

  return results;
}
