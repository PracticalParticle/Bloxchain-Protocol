/**
 * SPEC-2026-0202 R6 — the mint pre-flight runs at the send gas (dual regime).
 *
 * `BasicFactory.sendMint` must give `simulateContract` the same `gas` it later sends:
 * `options.gas`, else the constructor `sendGasLimit` (`basicFactorySendGasLimit(network)` from
 * the catalog), else the EIP-7825 cap. Without it, a raised-tx-gas net (Glamsterdam Sepolia,
 * mint ~76.7M) false-negatives the pre-flight on RPCs whose default `eth_call` gas is lower
 * (SPEC-2026-0201 T4 F1). There is no chain-id branch: the limit comes only from the caller.
 *
 * **Offline.** A recording fake `PublicClient` / `WalletClient`; no RPC.
 */

import type { Address, Chain, Hash, PublicClient, WalletClient } from 'viem';
import { BasicFactory, GAS_ENVELOPE } from '../../../sdk/typescript/index.js';
import type { SurfaceTestResult } from './package-exports-tests.ts';

const OWNER = '0x00000000000000000000000000000000000000aa' as Address;
const OTHER = '0x00000000000000000000000000000000000000bb' as Address;
const FACTORY = '0x00000000000000000000000000000000000000f1' as Address;
const HASH = `0x${'11'.repeat(32)}` as Hash;
const RAISED = 100_000_000n;
const ROLES = { initialOwner: OWNER, broadcaster: OTHER, recovery: OTHER, timeLockPeriodSec: 86_400n };

interface Recorded {
  simulate: Array<Record<string, unknown>>;
  write: Array<Record<string, unknown>>;
}

function fakes(opts: { simulateThrows?: boolean } = {}): {
  rec: Recorded;
  client: PublicClient;
  wallet: WalletClient;
} {
  const rec: Recorded = { simulate: [], write: [] };
  const client = {
    async simulateContract(req: Record<string, unknown>) {
      rec.simulate.push(req);
      if (opts.simulateThrows) throw new Error('eth_call reverted (fake)');
      return { result: OWNER, request: req };
    },
    async waitForTransactionReceipt() {
      return { status: 'success', logs: [] };
    },
  } as unknown as PublicClient;
  const wallet = {
    account: { address: OWNER, type: 'local' },
    async writeContract(req: Record<string, unknown>) {
      rec.write.push(req);
      return HASH;
    },
  } as unknown as WalletClient;
  return { rec, client, wallet };
}

const CHAIN = { id: 11155111 } as Chain;
const CAP_CHAIN = { id: 421614 } as Chain;
const DET = { ...ROLES, index: 2n };

export async function runMintGasTests(): Promise<SurfaceTestResult[]> {
  const results: SurfaceTestResult[] = [];
  const add = (name: string, passed: boolean, detail?: string) => {
    results.push({ name, passed, detail });
    console.log(`  ${passed ? '✅' : '❌'} ${name}${detail ? ` — ${detail}` : ''}`);
  };
  const g = (r: Record<string, unknown> | undefined) => (r ? String(r.gas) : 'no call');

  // Raised regime: constructor sendGasLimit (catalog) reaches the pre-flight and the send.
  {
    const { rec, client, wallet } = fakes();
    await new BasicFactory(client, wallet, FACTORY, CHAIN, RAISED).cloneBloxDeterministic(DET, { from: OWNER });
    add('raised: simulate receives constructor sendGasLimit', rec.simulate[0]?.gas === RAISED, g(rec.simulate[0]));
    add('raised: write sends the same gas', rec.write[0]?.gas === RAISED, g(rec.write[0]));
  }

  // Cap regime: no constructor limit → EIP-7825 envelope on both legs. Same code, other chain.
  {
    const { rec, client, wallet } = fakes();
    await new BasicFactory(client, wallet, FACTORY, CAP_CHAIN).cloneBlox(ROLES, { from: OWNER });
    const cap = GAS_ENVELOPE.cloneSendGasLimit;
    add('cap: simulate receives the EIP-7825 envelope', rec.simulate[0]?.gas === cap, g(rec.simulate[0]));
    add('cap: write sends the same gas', rec.write[0]?.gas === cap, g(rec.write[0]));
  }

  // No chain-id special case: the same limit on a "Sepolia" chain object without a constructor
  // limit stays at the cap (the catalog, not the chain id, raises it).
  {
    const { rec, client, wallet } = fakes();
    await new BasicFactory(client, wallet, FACTORY, CHAIN).cloneBloxDeterministic(DET, { from: OWNER });
    add(
      'no chain-id branch: chain 11155111 without sendGasLimit stays at the cap',
      rec.simulate[0]?.gas === GAS_ENVELOPE.cloneSendGasLimit,
      g(rec.simulate[0])
    );
  }

  // options.gas wins over the constructor limit on both legs.
  {
    const { rec, client, wallet } = fakes();
    await new BasicFactory(client, wallet, FACTORY, CHAIN, RAISED).cloneBloxDeterministic(DET, {
      from: OWNER,
      gas: 90_000_000,
    });
    add('options.gas: simulate uses the override', rec.simulate[0]?.gas === 90_000_000n, g(rec.simulate[0]));
    add('options.gas: write uses the override', rec.write[0]?.gas === 90_000_000n, g(rec.write[0]));
  }

  // Default strict: a failed pre-flight throws and nothing is sent.
  {
    const { rec, client, wallet } = fakes({ simulateThrows: true });
    let threw = false;
    try {
      await new BasicFactory(client, wallet, FACTORY, CHAIN, RAISED).cloneBloxDeterministic(DET, { from: OWNER });
    } catch {
      threw = true;
    }
    add('default strict: failed pre-flight throws, no send', threw && rec.write.length === 0);
  }

  // Escape hatch only: skip sends at the same gas without simulating.
  {
    const { rec, client, wallet } = fakes();
    await new BasicFactory(client, wallet, FACTORY, CHAIN, RAISED).cloneBloxDeterministic(DET, {
      from: OWNER,
      simulationMode: 'skip',
    });
    add(
      'skip: no pre-flight, send keeps catalog gas',
      rec.simulate.length === 0 && rec.write[0]?.gas === RAISED,
      g(rec.write[0])
    );
  }

  return results;
}
