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

### `1.1.0` — L5a request-and-approve `txId` sentinel (SPEC-2026-0195)

- **EIP-712 domain break:** `EngineBlox.VERSION` `1.0.0` → `1.1.0`. Type strings are unchanged.
- **Request-and-approve** (`SIGN_META_REQUEST_AND_APPROVE`) signs `txRecord.txId = 0`. The engine verifies the signature first, consumes the signer nonce, then creates the record (id `txCounter + 1` at inclusion) and executes. An interleaved request no longer invalidates a pre-signed request-and-approve. A non-zero signed `txId` reverts `TransactionIdMismatch(0, txId)`.
- **Approve / cancel** of existing transactions keep the real `txId` in the digest (unchanged).
- `generateUnsignedForNewMetaTx` returns `txId = 0`; read the real id from the result or the `TransactionEvent` log.
- New `BaseStateMachine.protocolVersion()` (returns `"1.1.0"`). Not part of `IBaseStateMachine` (interface id unchanged).
- Engine refactor: one shared execute tail (`_executeFromStorage`) for delayed approve, meta approve and request-and-approve (behavior-preserving; keeps EngineBlox under EIP-170).
- **Migration:** deployed clones keep `1.0.0` and do not gain L5a. Only accounts minted from a new `1.1.0` implementation/factory get it. Clients must resolve the domain per account (missing `protocolVersion` → `1.0.0`). Two different signers who sign the same intent now produce two executions; de-duplicate at the app layer if you need co-sign semantics.
