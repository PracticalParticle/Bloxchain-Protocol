# Example contracts

Implementation samples for **education and local/lab learning**.

They are **not** ready products, are **outside** the Nethermind core audit (`contracts/core/` only), and **must not** be deployed or used to hold value on live networks. Treat them as patterns to study, fork, and harden — not as drop-in contracts.

**Production path:** [BasicFactory](../factory/BasicFactory.sol) → [BasicAccount](../account/BasicAccount.sol). See [Getting Started](../../docs/getting-started.md) and root [SECURITY.md](../../SECURITY.md).

## Layout

| Area | Examples | Notes |
|------|----------|--------|
| `templates/` | `TestAccount` | Full Account pattern with a 1-second time-lock floor |
| `applications/` | `CopyBlox`, `SimpleVault`, `PayBlox`, `SimpleRWA20` | Open factory and sample apps; not for live value |
| `integrations/` | `GuardianSafe` | Safe guard sample; not for live value |
| `extra/` | helpers (e.g. `BasicERC20`) | Test fixtures |

None of these contracts has an official deployment or a row in `official-deployed-addresses.json`, and their bytecode is **not** shipped in `@bloxchain/contracts`. To use one in a lab, compile from this tree and deploy your own copy. Details: [Getting Started §10](../../docs/getting-started.md#10-example-contracts-self-deploy).
