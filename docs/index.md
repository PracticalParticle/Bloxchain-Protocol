# Bloxchain TypeScript SDK – Docs Index

Welcome to the Bloxchain TypeScript SDK documentation index. This page links to the current, maintained docs that match the core Solidity contracts under `contracts/core` and the TypeScript SDK under `sdk/typescript`.

## 📚 **Documentation Structure**

### **🚀 Getting Started**
- [**Main Documentation**](./README.md) – Overview and navigation
- [**Versioning & releases**](./VERSIONING.md) – npm packages, protocol version, Release Please
- [**Getting Started**](./getting-started.md) – Quick setup and basic usage
- [**API Reference**](./api-reference.md) – Core SDK classes and method reference
- [**Integrator Checklist**](./integrator-checklist.md) – Ten things an outside builder hits, and what the SDK gives you instead
- [**Gas and Transaction Limits**](./gas-and-transaction-limits.md) – Mint and batch gas: the cap-era default, and the raised-tx-gas exception

### **🏗️ Architecture & Concepts**
- [**Bloxchain Architecture**](./bloxchain-architecture.md) – Protocol overview and state machine concepts
- [**State Machine Engine**](./state-machine-engine.md) – `SecureOperationState` and EngineBlox internals
- [**Architecture Patterns**](./architecture-patterns.md) – Design patterns and best practices
- [**State Abstraction**](./state-abstraction.md) – State-machine driven security model
- [**State vs Account Abstraction**](./state-abstraction-vs-account-abstraction.md) – Conceptual comparison
- [**Core Contract Graph**](./core-contract-graph.md) – Graph of core contracts and how they relate

### **🔧 Core SDK Components**
- [**SecureOwnable**](./secure-ownable.md) – Ownership, broadcaster, and recovery workflows
- [**RuntimeRBAC**](./runtime-rbac.md) – Dynamic role-based access control
- [**GuardController**](./guard-controller.md) – Guarded execution and whitelisting
- [**Definitions / IDefinition**](./definition-contract.md) – Definition libraries and schemas
- [**Types & Interfaces**](./types-interfaces.md) – Shared TypeScript types and interfaces
- [**Meta-Transactions**](./meta-transactions.md) – Meta-tx params, signing, and execution

### **📖 Development Guides**
- [**Five things the revert will teach you**](./five-things-the-revert-will-teach-you.md) – Guard/RBAC rules outside builders learn by revert, `flowReadiness`, meta-approve vs timelock, and what the guard does not see
- [**Best Practices**](./best-practices.md) – Development guidelines and security patterns

### **💡 Examples & Tutorials**
- [**Basic Examples**](./examples-basic.md) – Simple usage and end‑to‑end flows

## 🎯 **Quick Navigation (By Use Case)**

**I want to…**
- **Understand npm vs on-chain version** → [Versioning & releases](./VERSIONING.md)
- **Get started quickly** → [Getting Started](./getting-started.md)
- **Integrate from outside this repo** → [Integrator Checklist](./integrator-checklist.md)
- **Mint an account (official `BasicFactory` → `BasicAccount`)** → [Provisioning an account](./getting-started.md#-provisioning-an-account-from-npm-alone)
- **Deploy or clone an Account / initializer contract safely** → [Deployment and initialization](./getting-started.md#deployment-and-initialization)
- **Understand the on-chain architecture** → [Bloxchain Architecture](./bloxchain-architecture.md)
- **See how contracts relate** → [Core Contract Graph](./core-contract-graph.md)
- **Understand the state machine** → [State Machine Engine](./state-machine-engine.md)
- **Use SecureOwnable** → [SecureOwnable](./secure-ownable.md)
- **Configure roles at runtime** → [RuntimeRBAC](./runtime-rbac.md)
- **Configure guarded execution / whitelists** → [GuardController](./guard-controller.md)
- **Check whether a flow is actually open** → [Five things the revert will teach you](./five-things-the-revert-will-teach-you.md#probe-the-flow-before-you-send-it)
- **Know what a whitelist does *not* bound** → [What the guard does not see](./five-things-the-revert-will-teach-you.md#what-the-guard-does-not-see)
- **Work with definitions and schemas** → [Definitions](./definition-contract.md)
- **Use meta-transactions safely** → [Meta-Transactions](./meta-transactions.md)
- **Explore SDK types** → [Types & Interfaces](./types-interfaces.md)
- **See working code** → [Basic Examples](./examples-basic.md)

## 📋 **Documentation Status (SDK Docs Folder)**

| Document | Status | Notes |
|----------|--------|-------|
| [README](./README.md) | ✅ Up to date | Entry point for SDK docs |
| [Getting Started](./getting-started.md) | ✅ Up to date | Basic setup and first calls |
| [API Reference](./api-reference.md) | ✅ Up to date | Core SDK classes and types |
| [Integrator Checklist](./integrator-checklist.md) | ✅ Up to date | Public-integrator surface: ABIs, EIP-712, errors, deadlines, inner status |
| [Gas and Transaction Limits](./gas-and-transaction-limits.md) | ✅ Up to date | Mint and batch gas: cap-era default, raised-tx-gas exception |
| [SecureOwnable](./secure-ownable.md) | ✅ Up to date | Maps to `SecureOwnable.sol` and TS wrapper |
| [RuntimeRBAC](./runtime-rbac.md) | ✅ Up to date | Maps to `RuntimeRBAC.sol` and TS wrapper |
| [GuardController](./guard-controller.md) | ✅ Up to date | Maps to `GuardController.sol` and TS wrapper |
| [Definitions](./definition-contract.md) | ✅ Up to date | Definition libraries and `IDefinition` |
| [Meta-Transactions](./meta-transactions.md) | ✅ Up to date | EngineBlox meta‑tx flows |
| [Types & Interfaces](./types-interfaces.md) | ✅ Up to date | Shared TypeScript types |
| [Five things the revert will teach you](./five-things-the-revert-will-teach-you.md) | ✅ New | Guard/RBAC ergonomics, `flowReadiness`, guard scope |
| [Best Practices](./best-practices.md) | ✅ Up to date | Security and usage guidance |
| [Basic Examples](./examples-basic.md) | ✅ Up to date | Sanity‑style examples |
| [Bloxchain Architecture](./bloxchain-architecture.md) | ✅ Up to date | State machine overview |
| [State Machine Engine](./state-machine-engine.md) | ✅ Up to date | EngineBlox internals |
| [Core Contract Graph](./core-contract-graph.md) | ✅ New | Contract relationship graph |

Legend: **✅ Up to date** – in sync with current `contracts/core` and `sdk/typescript` behavior.

## 🔗 **External Resources**

- [Bloxchain Protocol README](../README.md) – Protocol overview and repo‑level docs  
- [Contract API (generated)](./core/) – Solidity NatSpec output (`npm run docgen`)  
- [Technical overview](../TECHNICAL_OVERVIEW.md) · [Core audit](../contracts/core/AUDIT.md) · [Audits](../audits/README.md)

## 📝 **Contributing to Documentation**

- **Edit docs here:** `docs/` (repository root)  
- **Source of truth:** `contracts/core` and `sdk/typescript` (TS wrappers, helpers, and types)  
- **When updating contracts:**  
  - Update NatSpec in Solidity  
  - Regenerate contract docs if needed  
  - Sync the relevant markdown guides and the [Core Contract Graph](./core-contract-graph.md)

For larger changes, open a PR with a short summary of contract changes and how the docs were updated to match.
