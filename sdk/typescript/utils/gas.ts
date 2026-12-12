import { PublicClient } from 'viem';

/**
 * Transaction gas ceilings and the measured envelope for account provisioning.
 *
 * The figures are measured on cap-era (EIP-7825) networks; helpers that take a catalog
 * `network` scale them for networks that declare more. Never derive a send limit from an
 * estimate or from gas used. See `docs/gas-and-transaction-limits.md`.
 */

/**
 * EIP-7825 per-transaction gas cap enforced by public networks (2^24 = 16,777,216).
 *
 * This is a **protocol** limit on a single transaction, and it is not the block gas
 * limit: a network can have a 60 M block and still refuse a 20 M transaction with
 * `transaction gas limit too high (cap: 16777216, tx: 20000000)`. A local or lab chain
 * that has not implemented EIP-7825 may accept more, which is exactly how a flow passes
 * in the lab and fails on Sepolia.
 */
export const MAX_TX_GAS = 16_777_216n;

/**
 * Measured gas envelope for obtaining a governed account.
 *
 * `cloneOfTestAccount` is the observed `gasUsed` for the example `CopyBlox.cloneBlox` against
 * the `TestAccount` template on Sepolia. Gas used is not the limit a sender needs (63/64
 * forwarding inside `initialize`), so treat the clone as a fixed-cost operation sent at `cloneSendGasLimit`,
 * never as something to pad by a percentage from an estimate.
 */
export const GAS_ENVELOPE = {
  /** Observed `gasUsed` for a CopyBlox example clone + initialize (TestAccount). Gas used, not a send limit. */
  cloneOfTestAccount: 16_183_550n,
  /** Send a clone (either factory) with this explicit limit: the cap itself, not an estimate. */
  cloneSendGasLimit: MAX_TX_GAS,
  /**
   * Fail loudly below this. An estimate under the floor means the estimator did not
   * actually price the clone (a public node answering "insufficient funds" without a
   * state override, or a stale cached estimate), not that the clone got cheaper.
   */
  cloneGasFloor: 15_000_000n,
  /**
   * Guard configuration batch with **one** action on a cap-era network. Not a sizing rule:
   * a batch of two or more actions runs out of gas here. Use {@link batchGas} (`'guardConfig'`).
   */
  guardConfigBatch: 1_000_000n,
  /**
   * Role configuration batch with **one to three** actions on a cap-era network. Not a sizing
   * rule: larger role batches run out of gas here. Use {@link batchGas} (`'roleConfig'`).
   */
  roleConfigBatch: 2_000_000n,
  /**
   * Per-path sizing for governed writes on a cap-era network (`n` = actions in the batch):
   * `base + n * perAction`. Measured against `BasicAccount` on Osaka-level chains, with headroom
   * for storage-heavy actions (schema registration, grants with several handlers). Scale with
   * {@link networkGasScale} on networks that reprice gas. Read it through {@link batchGas} /
   * {@link governedWriteGas}, which apply the scale and the cap.
   */
  perPath: {
    /** `guardConfigBatchRequestAndApprove`: whitelist entries and function registrations. */
    guardConfig: { base: 400_000n, perAction: 550_000n },
    /** `roleConfigBatchRequestAndApprove`: roles, wallets and grants (each grant is one action). */
    roleConfig: { base: 400_000n, perAction: 450_000n },
    /** `requestAndApproveExecution` (meta-tx, one call): engine work, on top of the inner call's own gas. */
    requestAndApprove: { base: 800_000n, perAction: 0n },
    /** `executeWithTimeLock` (direct request): engine work, on top of the inner call's own gas. */
    timeLockRequest: { base: 800_000n, perAction: 0n },
    /** Approve or cancel an existing request (direct or meta): engine work, on top of the inner call's own gas. */
    approveOrCancel: { base: 600_000n, perAction: 0n },
  },
  /**
   * Gas used by the official mint (`BasicFactory` -> `BasicAccount`) on a cap-era network.
   * {@link networkGasScale} divides a network's measured mint (`cloneBloxObserved`) by this to
   * learn how much that network reprices the same work.
   */
  officialMintBaseline: 16_137_707n,
} as const;

/** A governed write path {@link batchGas} / {@link governedWriteGas} can size. */
export type GovernedGasPath = keyof typeof GAS_ENVELOPE.perPath;

/** Fixed-point unit for {@link networkGasScale}: `10_000n` = 1.0x. */
export const GAS_SCALE_UNIT = 10_000n;

/** Fixed outer gas added on top of the 63/64 inner reserve: the engine's own bookkeeping after the call. */
export const OUTER_HEADROOM_FIXED = 250_000n;

/**
 * EngineBlox `MAX_BATCH_SIZE`: largest config batch the contract accepts.
 * {@link maxActionsPerBatch} never returns more than this even on raised-tx-gas nets.
 */
export const MAX_BATCH_SIZE = 200;

/** The catalog fields the gas helpers read (a `ResolvedOfficialNetwork` satisfies it). */
export interface GasCatalogNetwork {
  contracts?: Record<
    string,
    { gas?: { cloneBloxObserved?: number | null; maxTxGas?: number | null } | undefined } | undefined
  >;
}

/**
 * How much a network reprices protocol work relative to a cap-era network, from the catalog.
 *
 * `cloneBloxObserved / officialMintBaseline`, rounded **up**, floored at 1.0x, in units of
 * {@link GAS_SCALE_UNIT}. The mint is the one measurement the catalog publishes per network,
 * and it runs the same storage-heavy code as config batches, so its ratio carries over: a
 * network whose mint costs ~4.8x the cap-era figure needs ~4.8x for a role batch too. No chain
 * id is consulted; a network without a measurement scales by 1.0x.
 *
 * @param network A resolved catalog network (reads `contracts.BasicFactory.gas.cloneBloxObserved`)
 */
export function networkGasScale(network?: GasCatalogNetwork): bigint {
  const observed = network?.contracts?.BasicFactory?.gas?.cloneBloxObserved;
  if (typeof observed !== 'number' || !Number.isSafeInteger(observed) || observed <= 0) {
    return GAS_SCALE_UNIT;
  }
  const baseline = GAS_ENVELOPE.officialMintBaseline;
  const scaled = (BigInt(observed) * GAS_SCALE_UNIT + baseline - 1n) / baseline;
  return scaled > GAS_SCALE_UNIT ? scaled : GAS_SCALE_UNIT;
}

/** Per-transaction gas cap a catalog network declares (`BasicFactory.gas.maxTxGas`), else the EIP-7825 cap. */
export function networkMaxTxGas(network?: GasCatalogNetwork): bigint {
  const declared = network?.contracts?.BasicFactory?.gas?.maxTxGas;
  if (typeof declared === 'number' && Number.isSafeInteger(declared) && declared > 0) {
    return BigInt(declared);
  }
  return MAX_TX_GAS;
}

export interface BatchGasOptions {
  /**
   * A resolved catalog network: supplies the scale ({@link networkGasScale}) and the
   * per-transaction cap ({@link networkMaxTxGas}). Omit on a cap-era network you do not resolve.
   */
  network?: GasCatalogNetwork;
  /**
   * Override the scale, in {@link GAS_SCALE_UNIT} (e.g. `15_000n` = 1.5x). Wins over `network`.
   * Must be positive; `0n` or negative throws (never returns a zero inner limit).
   */
  scale?: bigint;
  /** Override the per-transaction cap. Wins over `network`. */
  cap?: bigint;
}

function resolveScale(options: BatchGasOptions): bigint {
  const scale = options.scale ?? networkGasScale(options.network);
  if (scale <= 0n) {
    throw new Error(
      `gas scale must be a positive integer in GAS_SCALE_UNIT (${GAS_SCALE_UNIT.toString()} = 1.0x); got ${scale.toString()}`
    );
  }
  return scale;
}

function ceilScale(gas: bigint, scale: bigint): bigint {
  if (scale <= 0n) {
    throw new Error(
      `gas scale must be a positive integer in GAS_SCALE_UNIT (${GAS_SCALE_UNIT.toString()} = 1.0x); got ${scale.toString()}`
    );
  }
  return (gas * scale + GAS_SCALE_UNIT - 1n) / GAS_SCALE_UNIT;
}

/**
 * Outer `gas` for a governed write whose inner call was signed with `innerGasLimit`.
 *
 * The engine forwards the inner call with `call{gas: gasLimit}`, which can only receive 63/64 of
 * the gas still available (EIP-150), and then writes the record. Sending outer `gas` equal to
 * the inner `gasLimit` runs the inner call short: it runs out of gas, the engine records it
 * `FAILED`, and the outer receipt still says `success`. This returns
 * `innerGasLimit * 64/63 + fixed` (rounded up), enough for the inner call to get its full limit.
 *
 * Pair it with `waitForTransactionAndAssertInner`, so a caught inner failure still throws.
 */
export function withOuterHeadroom(innerGasLimit: bigint, fixed: bigint = OUTER_HEADROOM_FIXED): bigint {
  if (innerGasLimit < 0n) throw new Error('withOuterHeadroom: innerGasLimit must be non-negative');
  return (innerGasLimit * 64n + 62n) / 63n + fixed;
}

/**
 * Inner `gasLimit` for a governed config batch: `(base + actions * perAction) * scale`.
 *
 * Sign this as the meta-transaction's `gasLimit`, and send the outer transaction with
 * {@link withOuterHeadroom} of it. The engine forwards the inner call with 63/64 of what is left,
 * so outer == inner runs the inner call short and records it `FAILED` inside a successful receipt.
 *
 * ```ts
 * const inner = batchGas('roleConfig', actions.length, { network });
 * // sign the batch with gasLimit: inner, then:
 * await rbac.roleConfigBatchRequestAndApprove(metaTx, { from: broadcaster, gas: withOuterHeadroom(inner) });
 * ```
 *
 * @param path Which governed write
 * @param actions Actions in the batch
 * @throws {MaxTxGasExceededError} when the batch (with outer headroom) does not fit one
 *   transaction on the network; split it into chunks of {@link maxActionsPerBatch}
 */
export function batchGas(path: GovernedGasPath, actions: number, options: BatchGasOptions = {}): bigint {
  if (!Number.isSafeInteger(actions) || actions < 0) {
    throw new Error(`batchGas: actions must be a non-negative integer (got ${String(actions)})`);
  }
  if (actions > MAX_BATCH_SIZE) {
    throw new Error(
      `batchGas: actions ${actions} exceeds EngineBlox.MAX_BATCH_SIZE (${MAX_BATCH_SIZE}); split the batch`
    );
  }
  const { base, perAction } = GAS_ENVELOPE.perPath[path];
  // Count-based sizing fits grants / whitelist / register actions. State-dependent role teardown
  // (REMOVE_ROLE) is not sized here — see docs/gas-and-transaction-limits.md.
  const scale = resolveScale(options);
  const gas = ceilScale(base + BigInt(actions) * perAction, scale);
  // Cap check uses the same outer envelope as `outerGas: 'floor'` ({@link governedWriteGas}).
  governedWriteGas(path, gas, options);
  return gas;
}

/**
 * Outer `gas` for a single governed call (`requestAndApprove`, `timeLockRequest`,
 * `approveOrCancel`): the inner call's `gasLimit` with {@link withOuterHeadroom}, plus the
 * engine's own work on that path, scaled for the network.
 *
 * @param path Which governed write
 * @param innerGasLimit The `gasLimit` signed into the request for the target call
 */
export function governedWriteGas(
  path: GovernedGasPath,
  innerGasLimit: bigint,
  options: BatchGasOptions = {}
): bigint {
  const scale = resolveScale(options);
  const cap = options.cap ?? networkMaxTxGas(options.network);
  const gas = withOuterHeadroom(innerGasLimit) + ceilScale(GAS_ENVELOPE.perPath[path].base, scale);
  assertUnderMaxTxGas(gas, `${path} with inner gasLimit ${innerGasLimit.toString()}`, cap);
  return gas;
}

/**
 * Largest batch on this path that fits one transaction on the network, outer headroom included.
 * Split bigger batches into chunks of this size. Returns `0` when not even an empty batch fits.
 */
export function maxActionsPerBatch(path: GovernedGasPath, options: BatchGasOptions = {}): number {
  const { base, perAction } = GAS_ENVELOPE.perPath[path];
  const scale = resolveScale(options);
  const cap = options.cap ?? networkMaxTxGas(options.network);
  const fits = (n: number) => {
    if (n > MAX_BATCH_SIZE) return false;
    const inner = ceilScale(base + BigInt(n) * perAction, scale);
    // Same outer envelope as `outerGas: 'floor'` / {@link governedWriteGas}.
    return withOuterHeadroom(inner) + ceilScale(GAS_ENVELOPE.perPath[path].base, scale) <= cap;
  };
  if (!fits(0)) return 0;
  if (perAction === 0n) return Math.min(1, MAX_BATCH_SIZE);
  let lo = 0;
  let hi = 1;
  while (fits(hi)) {
    lo = hi;
    if (hi >= MAX_BATCH_SIZE) return MAX_BATCH_SIZE;
    hi = Math.min(hi * 2, MAX_BATCH_SIZE + 1);
  }
  while (hi - lo > 1) {
    const mid = Math.floor((lo + hi) / 2);
    if (fits(mid)) lo = mid;
    else hi = mid;
  }
  return lo;
}

export class MaxTxGasExceededError extends Error {
  readonly gas: bigint;
  readonly cap: bigint;

  constructor(label: string, gas: bigint, cap: bigint) {
    super(
      `${label} needs ${gas.toString()} gas, over the EIP-7825 per-transaction cap of ${cap.toString()} (2^24). ` +
        'Public networks reject the transaction outright; the block gas limit is irrelevant here.'
    );
    this.name = 'MaxTxGasExceededError';
    this.gas = gas;
    this.cap = cap;
  }
}

export class GasFloorNotMetError extends Error {
  readonly gas: bigint;
  readonly floor: bigint;

  constructor(label: string, gas: bigint, floor: bigint) {
    super(
      `${label} was priced at ${gas.toString()} gas, below the floor of ${floor.toString()}. ` +
        'This is almost never a cheaper transaction: an estimator that cannot price the call ' +
        'returns a number that looks real. Re-estimate with a state override, or send the ' +
        'measured limit instead of an estimate.'
    );
    this.name = 'GasFloorNotMetError';
    this.gas = gas;
    this.floor = floor;
  }
}

/**
 * Throw when a gas amount is over the per-transaction cap.
 *
 * @param gas Gas limit or estimate about to be used
 * @param label What the gas is for, used in the message
 * @param cap Override the cap for a network that sets a different one
 */
export function assertUnderMaxTxGas(gas: bigint, label = 'transaction', cap = MAX_TX_GAS): void {
  if (gas > cap) throw new MaxTxGasExceededError(label, gas, cap);
}

/**
 * Check a gas estimate against both a floor and the per-transaction cap.
 *
 * An estimate that comes back **at** the cap is the shape of a failure, not a price: the
 * node clamped it. Treat it the same as being over the cap.
 *
 * Prefer {@link assertUnderMaxTxGas} alone for generic `IBaseStateMachine` templates whose
 * clone cost is not the measured TestAccount envelope. Pass an explicit `floor` (for
 * example {@link GAS_ENVELOPE.cloneGasFloor}) only when pricing that measured path.
 *
 * @param estimate Gas the estimator returned
 * @param floor Minimum credible gas for this operation
 * @param label What the gas is for, used in the message
 * @param cap Per-transaction cap
 */
export function assertGasEnvelope(
  estimate: bigint,
  floor: bigint,
  label = 'transaction',
  cap = MAX_TX_GAS
): void {
  if (estimate >= cap) {
    throw new MaxTxGasExceededError(
      `${label} (estimate came back at or over the cap, which is what a clamped estimate looks like)`,
      estimate,
      cap
    );
  }
  if (estimate < floor) throw new GasFloorNotMetError(label, estimate, floor);
}

/**
 * Cap-only check for a clone gas estimate, with an optional TestAccount-measured floor.
 *
 * When `floor` is omitted, only the EIP-7825 per-transaction cap is enforced — correct for
 * arbitrary `IBaseStateMachine` templates. Pass {@link GAS_ENVELOPE.cloneGasFloor} (or
 * another measured floor) when the template is the official TestAccount shape.
 */
export function assertCloneGasEstimate(
  estimate: bigint,
  options: { floor?: bigint; label?: string; cap?: bigint } = {}
): void {
  const label = options.label ?? 'cloneBlox';
  const cap = options.cap ?? MAX_TX_GAS;
  if (options.floor !== undefined) {
    assertGasEnvelope(estimate, options.floor, label, cap);
    return;
  }
  if (estimate >= cap) {
    throw new MaxTxGasExceededError(
      `${label} (estimate came back at or over the cap, which is what a clamped estimate looks like)`,
      estimate,
      cap
    );
  }
}

/**
 * Read the connected chain's block gas limit, for reporting only.
 *
 * Deliberately separate from {@link MAX_TX_GAS}: conflating the two is the mistake that
 * sent a 20 M transaction at a network that caps a transaction at 2^24.
 */
export async function getBlockGasLimit(client: PublicClient): Promise<bigint> {
  const block = await client.getBlock({ blockTag: 'latest' });
  return block.gasLimit;
}
