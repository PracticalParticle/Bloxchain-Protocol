/**
 * Flow grants: the two role grants a governed call needs, written together.
 *
 * Every governed path checks the action **twice**: once on the execution selector (the
 * function the account will call, e.g. ERC-20 `transfer`) and once on the handler selector
 * (the account entry point the call is submitted through, e.g. `requestAndApproveExecution`).
 * A meta-transaction signer is checked the same way. Missing either half reverts
 * `NoPermission(caller)` or `SignerNotAuthorized(signer)`, and neither error names the selector.
 *
 * {@link grantFlow} builds both `ADD_FUNCTION_TO_ROLE` actions for one role; {@link missingFlowGrants}
 * reads which half a wallet is missing.
 */

import type { Address, Hex } from 'viem';
import { TxAction } from '../../types/lib.index.js';
import { RoleConfigActionType, type RoleConfigAction } from '../../types/core.access.index.js';
import { GUARD_CONTROLLER_FUNCTION_SELECTORS } from '../../types/core.execution.index.js';
import { createBitmapFromActions, getBitValue } from '../../utils/bitmap.js';
import {
  encodeAddFunctionToRole,
  resolveHandlerForSelectors,
  type FunctionPermissionForEncoding,
} from './RuntimeRBACDefinitions.js';

const ZERO_ADDRESS = '0x0000000000000000000000000000000000000000' as Address;

/** One role's side of a governed flow. */
export interface FlowGrantSpec {
  /** Role hash that receives both grants (`roleHash('MY_ROLE')`, `CORE_ROLE_HASHES.OWNER_ROLE`, ...). */
  role: Hex;
  /** The function the account will call: the governed operation (`EngineBlox.ERC20_TRANSFER_SELECTOR`, ...). */
  executionSelector: Hex;
  /**
   * The account entry point the flow is submitted through. Defaults to
   * `requestAndApproveExecution` (the one-signature meta-tx path).
   */
  handlerSelector?: Hex;
  /** Actions this role takes on the flow, granted on **both** selectors. */
  actions: readonly TxAction[];
  /**
   * `handlerForSelectors` for the execution-selector grant. Default: resolved from the schema when
   * a reader is passed, else `[handlerSelector]`. A selector registered at runtime
   * (`REGISTER_FUNCTION`) only accepts `[executionSelector]`; pass a reader to get that right.
   */
  executionHandlerForSelectors?: readonly Hex[];
  /** `handlerForSelectors` for the handler-selector grant. Default: from the schema, else `[handlerSelector]`. */
  handlerHandlerForSelectors?: readonly Hex[];
}

/** Reads {@link grantFlow} uses when given a reader. `RuntimeRBAC` / `GuardController` wrappers satisfy it. */
export interface FlowGrantReader {
  getFunctionSchema(functionSelector: Hex): Promise<{
    enforceHandlerRelations: boolean;
    handlerForSelectors: readonly Hex[];
  }>;
  getActiveRolePermissions(roleHash: Hex): Promise<readonly unknown[]>;
}

/** The two grants of a {@link FlowGrantSpec}, and which were skipped as already held. */
export interface FlowGrantPlan {
  role: Hex;
  executionSelector: Hex;
  handlerSelector: Hex;
  /** `ADD_FUNCTION_TO_ROLE` actions to put in a role config batch (0, 1 or 2 per spec). */
  actions: RoleConfigAction[];
  /** The permissions those actions encode, for review or logging. */
  permissions: FunctionPermissionForEncoding[];
  /** Selectors skipped because the role already holds every requested action there. */
  alreadyHeld: Hex[];
}

const norm = (h: string) => h.toLowerCase();

/** Sorted unique lowercase selectors — equality ignores order and duplicates. */
function handlerListKey(handlers: readonly Hex[]): string {
  return [...new Set(handlers.map(norm))].sort().join(',');
}

function sameHandlerLists(a: readonly Hex[] | undefined, b: readonly Hex[]): boolean {
  return handlerListKey(a ?? []) === handlerListKey(b);
}

/** Union of two handler lists, deduplicated (first-seen order preserved). */
function mergeHandlerLists(a: readonly Hex[], b: readonly Hex[]): Hex[] {
  const seen = new Set<string>();
  const out: Hex[] = [];
  for (const h of [...a, ...b]) {
    const key = norm(h);
    if (seen.has(key)) continue;
    seen.add(key);
    out.push(h);
  }
  return out;
}

/** Signer / broadcaster actions per meta-tx entry point. */
export const META_FLOW_ACTIONS = {
  requestAndApprove: {
    signer: [TxAction.SIGN_META_REQUEST_AND_APPROVE],
    broadcaster: [TxAction.EXECUTE_META_REQUEST_AND_APPROVE],
  },
  approve: {
    signer: [TxAction.SIGN_META_APPROVE],
    broadcaster: [TxAction.EXECUTE_META_APPROVE],
  },
  cancel: {
    signer: [TxAction.SIGN_META_CANCEL],
    broadcaster: [TxAction.EXECUTE_META_CANCEL],
  },
} as const;

/**
 * Both sides of a one-signature governed call (`requestAndApproveExecution`): the role that
 * **signs** and the role that **broadcasts**. Pass the result to {@link grantFlow}.
 *
 * ```ts
 * const specs = metaRequestAndApproveFlow(EngineBlox.ERC20_TRANSFER_SELECTOR, {
 *   signerRole: roleHash('TREASURY_AGENT'),
 *   broadcasterRole: CORE_ROLE_HASHES.BROADCASTER_ROLE,
 * });
 * const plan = await grantFlow(specs, { reader: rbac });
 * ```
 */
export function metaRequestAndApproveFlow(
  executionSelector: Hex,
  roles: { signerRole: Hex; broadcasterRole: Hex }
): FlowGrantSpec[] {
  const handlerSelector = GUARD_CONTROLLER_FUNCTION_SELECTORS.REQUEST_AND_APPROVE_EXECUTION_SELECTOR as Hex;
  return [
    { role: roles.signerRole, executionSelector, handlerSelector, actions: META_FLOW_ACTIONS.requestAndApprove.signer },
    {
      role: roles.broadcasterRole,
      executionSelector,
      handlerSelector,
      actions: META_FLOW_ACTIONS.requestAndApprove.broadcaster,
    },
  ];
}

async function resolveHalf(
  reader: FlowGrantReader | undefined,
  selector: Hex,
  handlerSelector: Hex,
  explicit: readonly Hex[] | undefined
): Promise<Hex[]> {
  if (reader) {
    return resolveHandlerForSelectors(reader, selector, explicit);
  }
  if (explicit && explicit.length > 0) return [...explicit];
  return [handlerSelector];
}

interface HeldPermission {
  functionSelector?: string;
  grantedActionsBitmap?: number | bigint;
}

interface PlannedHalf {
  bitmap: number;
  permission: FunctionPermissionForEncoding;
  action: RoleConfigAction;
}

/** Meta-tx **sign** action bits (must not share a grant with meta-execute bits). */
const SIGN_ACTION_BITS =
  (1 << TxAction.SIGN_META_REQUEST_AND_APPROVE) |
  (1 << TxAction.SIGN_META_APPROVE) |
  (1 << TxAction.SIGN_META_CANCEL);

/**
 * Meta-tx **execute** action bits (must not share a grant with meta-sign bits).
 * Time-delay execute bits are intentionally excluded — they are not the broadcaster
 * half of a meta flow.
 */
const EXECUTE_ACTION_BITS =
  (1 << TxAction.EXECUTE_META_REQUEST_AND_APPROVE) |
  (1 << TxAction.EXECUTE_META_APPROVE) |
  (1 << TxAction.EXECUTE_META_CANCEL);

function mixesSignAndExecute(bitmap: number): boolean {
  return (bitmap & SIGN_ACTION_BITS) !== 0 && (bitmap & EXECUTE_ACTION_BITS) !== 0;
}

/**
 * Build the role config actions that grant one or more flows: for each spec, an
 * `ADD_FUNCTION_TO_ROLE` on the execution selector **and** one on the handler selector.
 *
 * With a `reader` (a `RuntimeRBAC` built with a role-holding `readAs`), the helper also
 * - derives each grant's `handlerForSelectors` from the schema (runtime-registered selectors
 *   self-reference), and
 * - skips a half the role already holds with every requested action (a second add of the same
 *   (role, selector) reverts `ResourceAlreadyExists`), and throws when the role holds the selector
 *   with **different** actions: changing a grant is a remove + add, which this helper does not do
 *   for you because some built-in grants cannot be removed.
 *
 * Halves requested twice in the **same** `grantFlow` call for the same role and selector are
 * merged into one `ADD_FUNCTION_TO_ROLE` with the union of action bits. Matching
 * `handlerForSelectors` lists are deduplicated; incompatible lists are rejected so a later
 * spec cannot silently drop distinct handlers. The union may widen signer-only or
 * broadcaster-only grants; a mix of meta-sign and meta-execute bits throws (those belong on
 * separate roles — see {@link metaRequestAndApproveFlow}). The same check runs on each
 * spec's initial bitmap before encoding.
 *
 * Put the returned `actions` in one role config batch, sized with `batchGas('roleConfig', n)`.
 */
export async function grantFlow(
  specs: FlowGrantSpec | readonly FlowGrantSpec[],
  options: { reader?: FlowGrantReader } = {}
): Promise<FlowGrantPlan[]> {
  const list = Array.isArray(specs) ? (specs as readonly FlowGrantSpec[]) : [specs as FlowGrantSpec];
  const plans: FlowGrantPlan[] = [];
  const heldCache = new Map<string, HeldPermission[]>();
  // Halves already planned in this call — merge action bits instead of emitting a second ADD.
  const planned = new Map<string, PlannedHalf>();

  for (const spec of list) {
    if (!spec.actions || spec.actions.length === 0) {
      throw new Error(`grantFlow: no actions for role ${spec.role} on ${spec.executionSelector}`);
    }
    const handlerSelector = (spec.handlerSelector ??
      GUARD_CONTROLLER_FUNCTION_SELECTORS.REQUEST_AND_APPROVE_EXECUTION_SELECTOR) as Hex;
    const bitmap = getBitValue(createBitmapFromActions([...spec.actions]));
    if (mixesSignAndExecute(bitmap)) {
      throw new Error(
        `grantFlow: role ${spec.role} on ${spec.executionSelector} mixes sign and execute actions ` +
          `(bitmap ${bitmap}); keep signer and broadcaster grants on separate roles`
      );
    }

    const halves: Array<{ selector: Hex; handlers: Hex[] }> = [
      {
        selector: spec.executionSelector,
        handlers: await resolveHalf(
          options.reader,
          spec.executionSelector,
          handlerSelector,
          spec.executionHandlerForSelectors
        ),
      },
    ];
    if (norm(handlerSelector) !== norm(spec.executionSelector)) {
      halves.push({
        selector: handlerSelector,
        handlers: await resolveHalf(
          options.reader,
          handlerSelector,
          handlerSelector,
          spec.handlerHandlerForSelectors
        ),
      });
    }

    let held: HeldPermission[] = [];
    if (options.reader) {
      const key = norm(spec.role);
      if (!heldCache.has(key)) {
        heldCache.set(key, (await options.reader.getActiveRolePermissions(spec.role)) as HeldPermission[]);
      }
      held = heldCache.get(key)!;
    }

    const plan: FlowGrantPlan = {
      role: spec.role,
      executionSelector: spec.executionSelector,
      handlerSelector,
      actions: [],
      permissions: [],
      alreadyHeld: [],
    };

    for (const half of halves) {
      const plannedKey = `${norm(spec.role)}:${norm(half.selector)}`;
      const existing = held.find((p) => p.functionSelector && norm(p.functionSelector) === norm(half.selector));
      if (existing) {
        const current = Number(existing.grantedActionsBitmap ?? 0);
        if ((current & bitmap) === bitmap) {
          plan.alreadyHeld.push(half.selector);
          continue;
        }
        throw new Error(
          `grantFlow: role ${spec.role} already holds ${half.selector} with action bitmap ${current}, ` +
            `which does not include the requested ${bitmap}. Changing a grant is REMOVE_FUNCTION_FROM_ROLE ` +
            'then ADD_FUNCTION_TO_ROLE with the union; some built-in grants cannot be removed.'
        );
      }

      const previous = planned.get(plannedKey);
      if (previous) {
        const priorHandlers = previous.permission.handlerForSelectors ?? [];
        if (!sameHandlerLists(priorHandlers, half.handlers)) {
          // Same role + selector: either lists match (dedupe) or they conflict — never drop.
          throw new Error(
            `grantFlow: role ${spec.role} on ${half.selector} has incompatible handlerForSelectors ` +
              `[${priorHandlers.join(', ')}] vs [${half.handlers.join(', ')}]; ` +
              'use one matching list, or split into separate role grants'
          );
        }
        const union = previous.bitmap | bitmap;
        if (union === previous.bitmap) {
          // Already planned with every requested action and the same handlers — dedupe.
          plan.alreadyHeld.push(half.selector);
          continue;
        }
        if (mixesSignAndExecute(union)) {
          throw new Error(
            `grantFlow: role ${spec.role} on ${half.selector} would mix sign and execute actions ` +
              `(bitmap ${previous.bitmap} | ${bitmap} = ${union}); keep signer and broadcaster grants on separate roles`
          );
        }
        previous.bitmap = union;
        previous.permission.grantedActionsBitmap = union;
        previous.permission.handlerForSelectors = mergeHandlerLists(priorHandlers, half.handlers);
        previous.action.data = encodeAddFunctionToRole(
          undefined as never,
          ZERO_ADDRESS,
          spec.role,
          previous.permission
        );
        continue;
      }

      const permission: FunctionPermissionForEncoding = {
        functionSelector: half.selector,
        grantedActionsBitmap: bitmap,
        handlerForSelectors: half.handlers,
      };
      const action: RoleConfigAction = {
        actionType: RoleConfigActionType.ADD_FUNCTION_TO_ROLE,
        // The encoder is offline; the client / definitions arguments are unused.
        data: encodeAddFunctionToRole(undefined as never, ZERO_ADDRESS, spec.role, permission),
      };
      plan.permissions.push(permission);
      plan.actions.push(action);
      planned.set(plannedKey, { bitmap, permission, action });
    }
    plans.push(plan);
  }
  return plans;
}

/** All role config actions of {@link grantFlow} plans, flattened for one batch. */
export function flowGrantActions(plans: readonly FlowGrantPlan[]): RoleConfigAction[] {
  return plans.flatMap((p) => p.actions);
}

/** Reads {@link missingFlowGrants} needs. A `BaseStateMachine` wrapper with a role-holding `readAs` satisfies it. */
export interface FlowPermissionReader {
  getWalletRoles(wallet: Address): Promise<readonly Hex[]>;
  getActiveRolePermissions(roleHash: Hex): Promise<readonly unknown[]>;
}

/** Which half of a flow a wallet holds an action on. */
export interface FlowPermissionCheck {
  wallet: Address;
  action: TxAction;
  executionSelector: Hex;
  handlerSelector: Hex;
  /** The wallet holds `action` on the execution selector through some role. */
  executionHeld: boolean;
  /** The wallet holds `action` on the handler selector through some role. */
  handlerHeld: boolean;
  /** Selectors the wallet is missing `action` on (empty = both halves held). */
  missing: Hex[];
  message: string;
}

/**
 * Name the selector behind a `NoPermission(wallet)` / `SignerNotAuthorized(signer)` refusal:
 * reads the wallet's roles and their grants, and reports which of the two selectors lacks the
 * action. The engine's own errors carry only the wallet.
 *
 * Role-gated views: build the reader with a `readAs` that holds a role.
 *
 * @param reader A wrapper on the account (`RuntimeRBAC`, `GuardController`, ...)
 * @param wallet The refused caller or signer
 * @param flow The selectors and the action that was checked
 */
export async function missingFlowGrants(
  reader: FlowPermissionReader,
  wallet: Address,
  flow: { executionSelector: Hex; handlerSelector?: Hex; action: TxAction }
): Promise<FlowPermissionCheck> {
  const handlerSelector = (flow.handlerSelector ??
    GUARD_CONTROLLER_FUNCTION_SELECTORS.REQUEST_AND_APPROVE_EXECUTION_SELECTOR) as Hex;
  const bit = 1 << Number(flow.action);
  const roles = await reader.getWalletRoles(wallet);
  let executionHeld = false;
  let handlerHeld = false;
  for (const role of roles) {
    const perms = (await reader.getActiveRolePermissions(role)) as HeldPermission[];
    for (const p of perms) {
      if (!p.functionSelector) continue;
      const holds = (Number(p.grantedActionsBitmap ?? 0) & bit) !== 0;
      if (!holds) continue;
      if (norm(p.functionSelector) === norm(flow.executionSelector)) executionHeld = true;
      if (norm(p.functionSelector) === norm(handlerSelector)) handlerHeld = true;
    }
  }
  const missing: Hex[] = [];
  if (!executionHeld) missing.push(flow.executionSelector);
  if (!handlerHeld && norm(handlerSelector) !== norm(flow.executionSelector)) missing.push(handlerSelector);
  const actionName = Object.entries(TxAction).find(([, v]) => v === flow.action)?.[0] ?? String(flow.action);
  const message =
    missing.length === 0
      ? `${wallet} holds ${actionName} on both ${flow.executionSelector} (execution) and ${handlerSelector} (handler)`
      : `${wallet} is missing ${actionName} on ${missing
          .map((s) => (norm(s) === norm(flow.executionSelector) ? `${s} (execution selector)` : `${s} (handler selector)`))
          .join(' and ')}; grantFlow() writes both halves`;
  return {
    wallet,
    action: flow.action,
    executionSelector: flow.executionSelector,
    handlerSelector,
    executionHeld,
    handlerHeld,
    missing,
    message,
  };
}
