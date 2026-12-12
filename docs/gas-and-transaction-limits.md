# Gas and Transaction Limits

This page is the one place that explains how much gas to send for the official mint and for
governed writes. Other guides, NatSpec and SDK comments link here instead of repeating it.

- **[Default: cap-era networks](#default-cap-era-networks-eip-7825)** is the normal case. Read it
  first.
- **[Exception: Glamsterdam (raised-tx-gas)](#exception-glamsterdam-raised-tx-gas)** covers the
  networks whose catalog row declares a higher per-transaction limit. Read it only if you target
  one.

In both cases the rule for code is the same: **take the limit from the catalog, not from an
estimate and not from a chain id.** `BasicFactory.fromOfficialNetwork(...)` (or passing
`basicFactorySendGasLimit(network)` to the `BasicFactory` constructor) does that for the mint;
`batchGas` / `governedWriteGas` with `{ network }` do it for governed writes.

---

## Default: cap-era networks (EIP-7825)

### The per-transaction cap

Where EIP-7825 is active (Osaka), a single transaction may not ask for more than
**`2^24` = 16,777,216** gas, whatever the block gas limit is. A network can have a 60M block and
still refuse a 20M transaction with `transaction gas limit too high (cap: 16777216, tx: 20000000)`.
The SDK exports this as `MAX_TX_GAS`, and the shared catalog row for `BasicFactory` sends at
exactly this value.

- **It bites on batches.** A configuration batch or multi-action meta-transaction that estimates
  near the cap is rejected outright, not mined and failed. Size it with `batchGas` and split it
  with `maxActionsPerBatch` (see [API Reference](./api-reference.md#sizing-governed-writes-and-config-batches)).
- **The signed `gasLimit` counts.** The `gasLimit` in `TxParams` is a cap the guard forwards to
  the inner call, not a price, but it still counts toward the outer transaction's limit. Send the
  outer transaction with `withOuterHeadroom(gasLimit)` so the inner call can receive all of it.
- **Lab chains lie.** A local chain that has not implemented EIP-7825 accepts more, which is how a
  flow passes in the lab and fails on a public network.

### Minting an account: direct EOA call only

```text
                                           gas used    gas limit the sender needs
BasicFactory mint, direct EOA call          ~16.14M     ~16.67M   fits, ~108k headroom
  ... one contract frame in front               -       ~16.94M   over the cap
  ... ERC-4337 (two frames)                     -       ~17.21M   over the cap
EIP-7825 per-transaction cap                           16,777,216 (2^24)
```

`initialize` on a new `BasicAccount` is large, and at every nested call it receives only 63/64 of
the remaining gas (EIP-150). So a mint that **uses** about 16.14M must be **sent** with about
16.67M available.

- **Supported:** the owner's **EOA calls `BasicFactory` directly** with the catalog limit
  (`16777216`). About 108k of limit headroom remains.
- **Unsupported under the cap:** any contract between the owner and the factory: a Safe or
  another smart-contract wallet, an ERC-4337 account, a meta-transaction forwarder, a
  multicall/batching contract. Each frame holds back more gas, the required limit goes over
  `2^24`, and the transaction fails with a generic out-of-gas error rather than a named revert.
- **Do not size the send from gas used.** ~16.14M is correct as gas *used*; the headroom that
  matters is between the required limit (~16.67M) and the cap, not between gas used and the cap.
- **A network whose block or per-transaction limit is below about 16.7M** cannot mint at all.

The factory and implementation have no settings, so changing this needs a new implementation or
factory. It is a known limitation of the `BasicAccount` + `BasicFactory` stack.

### Send rules for the mint

1. **Send an explicit limit from the catalog**, not an estimate. The wrapper sends `options.gas`
   when set, else the constructor `sendGasLimit` (what `fromOfficialNetwork` passes), else
   `2^24` (`GAS_ENVELOPE.cloneSendGasLimit`). `factory.sendGasLimit` shows what it will send.
2. **Fail loudly below the floor.** An estimate well under ~15M means the estimator never priced
   the clone: a public node without a state override answers "insufficient funds" rather than a
   number, and an estimate that comes back exactly *at* the cap was clamped. `assertGasEnvelope`
   treats both as errors.
3. **Simulation does not size gas.** `simulationMode` proves the call is revert-free and nothing
   more. The wrapper runs the pre-flight at the **same** gas it sends, so a correct limit is not
   false-negatived by a low default `eth_call` gas. The default stays `'strict'`; `'warn-only'`
   and `'skip'` are escapes, never a per-network default.

### Governed writes and config batches

`GAS_ENVELOPE.guardConfigBatch` (1M) and `roleConfigBatch` (2M) fit only a one-action guard batch
and a one-to-three-action role batch. Size anything larger per action with `batchGas(path, n)`,
which applies `base + n x perAction` (`GAS_ENVELOPE.perPath`) and throws `MaxTxGasExceededError`
when the batch cannot fit one transaction. Helper reference:
[API Reference, sizing governed writes](./api-reference.md#sizing-governed-writes-and-config-batches).

Count-based sizing fits grants, whitelist entries, and similar actions whose cost scales with
`n`. Do **not** use `batchGas('roleConfig', n)` alone to size a state-dependent teardown such as
`REMOVE_ROLE` (storage walks grow with wallets and function permissions still on the role). Pass
an explicit inner `gasLimit` measured for that cleanup, or split cleanup into bounded
`REVOKE_WALLET` / `REMOVE_FUNCTION_FROM_ROLE` batches first, then remove the empty role.

```typescript
import { MAX_TX_GAS, GAS_ENVELOPE, assertUnderMaxTxGas, batchGas, withOuterHeadroom } from '@bloxchain/sdk';
```

---

## Exception: Glamsterdam (raised-tx-gas)

Some catalog networks do not enforce the `2^24` cap. The clearest case is a network running the
Glamsterdam upgrade (Sepolia, today), where EIP-7825 no longer binds **and** gas is repriced, so
the same mint costs several times more. The same mechanism also covers networks that never
adopted the cap but need more than `2^24` for the mint (for example L2s whose gas limit includes
L1 posting cost).

### How the catalog declares it

The shared catalog row (`catalog.contracts.BasicFactory.gas`) always stays at the cap-era value.
A raised-tx-gas network adds a **network overlay** under `networks.<name>.gas.BasicFactory`:

| Field | Meaning |
|---|---|
| `sendWithGasLimit` | The limit to send the mint with on that network |
| `maxTxGas` | That network's per-transaction cap (what `networkMaxTxGas(network)` returns) |
| `cloneBloxObserved` | Gas used by a measured mint there; `networkGasScale(network)` divides it by the cap-era mint |

On Glamsterdam Sepolia the overlay declares a 100M send limit and cap, against an observed mint of
about 76.7M. Other overlays sit between 20M and 30M. Read the values from the catalog; never
hard-code a network.

### What changes for you

- **The mint:** nothing in your code, if you build the factory with `fromOfficialNetwork` (or
  pass `basicFactorySendGasLimit(network)`). A client built any other way falls back to `2^24`
  and runs out of gas on these networks.
- **Governed writes and batches:** pass `{ network }` to `batchGas` / `governedWriteGas` /
  `maxActionsPerBatch`. They scale the cap-era figures by `networkGasScale(network)` (about 4.8x
  on Glamsterdam Sepolia, so a role batch costs roughly 4-5x as much) and check against
  `networkMaxTxGas(network)` instead of `2^24`.
- **Contract callers:** with a raised cap, a contract frame in front of the factory can fit where
  it cannot under `2^24`. This is not a supported path yet; treat the direct EOA call as the only
  supported mint on every network.
- **The RPC is part of the path.** Some public gateways cap `eth_call` gas below the mint (the
  pre-flight reverts even at the catalog gas), and some reject `eth_sendRawTransaction` above
  their own limit ("Request exceeds defined limit"). These are gateway limits, not network
  limits: keep the catalog `sendWithGasLimit` and use an RPC that accepts it. Where no single RPC
  does both, give the wrapper a `PublicClient` on an RPC that simulates at that gas and a
  `WalletClient` on one that accepts the send.

---

## Measurements

The cap-era mint figures above come from the Foundry suite: `test/foundry/unit/BasicFactory.t.sol`
logs gas used for both mints, factory creation gas and runtime sizes, and asserts they fit EIP-170
and the EIP-7825 cap. Run `forge test --match-contract BasicFactoryTest -vv` to see them. Per-network
mint measurements are the catalog's `cloneBloxObserved` values.
