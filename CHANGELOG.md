# Repository changelog (monorepo)

This file is **not** an npm product changelog. Release history for published packages:

- [@bloxchain/contracts](./package/CHANGELOG.md)
- [@bloxchain/sdk](./sdk/typescript/CHANGELOG.md)

See [docs/VERSIONING.md](./docs/VERSIONING.md) for the full versioning model.

## Experimental alpha line (not documented here)

Prior npm publishes used `1.0.0-alpha.N` with dist-tag `alpha.24` for development and testing only. That line is **not** listed in the per-package changelogs.

## Stable line

The first documented stable releases are **`1.0.0`** on dist-tag **`latest`** for both packages. On-chain `EngineBlox.VERSION` remains **`"1.0.0"`** for the v1 protocol line until a deliberate protocol version change.

## Protocol version (`EngineBlox.VERSION`)

On-chain / EIP-712 protocol version bumps are **manual** and rare. Document them here when they occur (in addition to updating `contracts/core/lib/EngineBlox.sol` and `sdk/typescript/lib/EngineBlox.tsx`).

### `1.1.0` — Request-and-approve signs `txId = 0`

- **EIP-712 domain:** `EngineBlox.VERSION` is `1.1.0` (type strings unchanged).
- **Request-and-approve** (`SIGN_META_REQUEST_AND_APPROVE`) requires signed `txRecord.txId = 0`. The engine verifies the signature first, consumes the signer nonce, then creates the record (ledger id `txCounter + 1`) and executes. A non-zero signed `txId` reverts `TransactionIdMismatch(0, txId)`.
- **Approve / cancel** of existing transactions include the real `txId` in the digest.
- `generateUnsignedForNewMetaTx` returns `txId = 0`; read the ledger id from the result or the `TransactionEvent` log.
- `BaseStateMachine.protocolVersion()` returns `"1.1.0"`. Not part of `IBaseStateMachine` (ERC-165 interface id unchanged).
- Delayed approve, meta approve, and request-and-approve share one execute path (`_executeFromStorage`), which re-checks `PENDING` before setting `EXECUTING` (closes the event-forwarder window after `_txRequest` on request-and-approve).
- **Native-transfer destinations are open:** for `NATIVE_TRANSFER_SELECTOR`, `_validateTargetWhitelist` checks only a non-zero destination and a registered selector — no destination whitelist. Execution still uses empty calldata; if the destination is a contract, its `receive` / `fallback` runs with the account as caller (prefer a positive `gasLimit` when paying contracts). `addTargetToWhitelist` under `NATIVE_TRANSFER_SELECTOR` reverts `NotSupported`; `removeTargetFromWhitelist` still clears stale rows, which validation ignores. `ATTACHED_PAYMENT_RECIPIENT_SELECTOR` and `ERC20_TRANSFER_SELECTOR` lists are unchanged. No separate `VERSION` bump; ships with this `1.1.0` line.
  - **History:** before `1.1.0`, every native-transfer destination had to be whitelisted under `NATIVE_TRANSFER_SELECTOR`, or the request reverted `TargetNotWhitelisted`. Deployed `1.0.0` clones keep that rule.
- **Migration:** Deployed `1.0.0` clones are unchanged. Only accounts minted from a `1.1.0` implementation/factory use the new domain, request-and-approve rule, and open native destinations. Clients must resolve the domain per account (missing `protocolVersion` → `1.0.0`). Two different signers who sign the same intent each produce an execution; de-duplicate at the app layer if you need co-sign semantics. Guard-config (and similar) batches written for `1.0.0` that still **add** native-transfer destinations will revert `NotSupported` on that action and **fail the whole batch** on a `1.1.0` account — remove those ADD rows before replaying setup against new mints.
