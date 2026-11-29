# Example contracts

Implementation samples for **education and local/lab learning**.

They are **not** ready products, are **outside** the Nethermind core audit (`contracts/core/` only), and **must not** be deployed or used to hold value on live networks. Treat them as patterns to study, fork, and harden — not as drop-in contracts.

**Production path:** [BasicFactory](../factory/BasicFactory.sol) → [BasicAccount](../account/BasicAccount.sol). See [Getting Started](../../docs/getting-started.md) and root [SECURITY.md](../../SECURITY.md).

## Layout

| Area | Examples | Notes |
|------|----------|--------|
| `templates/` | `AccountBlox` | 1-second time-lock floor; teaching template |
| `applications/` | `CopyBlox`, `SimpleVault`, `PayBlox`, `SimpleRWA20` | Open factory and sample apps; not for live value |
| `integrations/` | `GuardianSafe` | Safe guard sample; not for live value |
| `extra/` | helpers (e.g. `BasicERC20`) | Test fixtures |

If you want to explore these examples, compile and deploy them from this repository on your own
lab chain. They are not part of the official published mint path.
