# Bloxchain TypeScript SDK Documentation

Welcome to the Bloxchain TypeScript SDK documentation. This guide covers SDK usage, from basic setup to advanced workflows. **Contract behavior and API are defined by the Solidity source; see `contracts/core`, [AUDIT.md](../contracts/core/AUDIT.md), and [TECHNICAL_OVERVIEW.md](../TECHNICAL_OVERVIEW.md).**

## 📚 **Documentation Structure**

### **Core SDK**
- [**Versioning & releases**](./VERSIONING.md) – npm `@bloxchain/contracts` / `@bloxchain/sdk`, on-chain protocol version, publishing
- [**Getting Started**](./getting-started.md) – Quick setup, basic usage, and [deployment / initializer checklist](./getting-started.md#deployment-and-initialization) (upgradeable Account contracts)
- [**API Reference**](./api-reference.md) – Core SDK classes and types
- [**Integrator Checklist**](./integrator-checklist.md) – Ten things an outside builder hits, and what the SDK gives you instead
- [**SecureOwnable**](./secure-ownable.md) – SecureOwnable contract integration
- [**RuntimeRBAC**](./runtime-rbac.md) – RuntimeRBAC contract integration
- [**GuardController**](./guard-controller.md) – Guarded execution and whitelists
- [**Definitions**](./definition-contract.md) – Definition library interaction (`IDefinition`)
- [**Meta-Transactions**](./meta-transactions.md) – Meta‑transaction workflows and signing
- [**Types & Interfaces**](./types-interfaces.md) – TypeScript type definitions

### **Architecture & Concepts**
- [**Bloxchain Architecture**](./bloxchain-architecture.md) – Protocol and state machine
- [**State Machine Engine**](./state-machine-engine.md) – `SecureOperationState` and EngineBlox
- [**Core Contract Graph**](./core-contract-graph.md) – Graph of core contracts and SDK wrappers

### **Advanced Topics**
- [**Best Practices**](./best-practices.md) – Development guidelines and patterns

### **Examples & Tutorials**
- [**Basic Examples**](./examples-basic.md) – Simple usage examples

## 🚀 **Quick Start**

```typescript
import { SecureOwnable } from '@bloxchain/sdk'
import { createPublicClient, http } from 'viem'
import { mainnet } from 'viem/chains'

// Initialize client
const client = createPublicClient({
  chain: mainnet,
  transport: http()
})

// Create SecureOwnable instance
const secureOwnable = new SecureOwnable(
  client,
  undefined, // walletClient (optional)
  '0x...', // contract address
  mainnet
)

// Use the contract
const owner = await secureOwnable.owner()
console.log('Contract owner:', owner)
```

## 📋 **Table of Contents**

1. [Getting Started](./getting-started.md)
2. [API Reference](./api-reference.md)
3. [Integrator Checklist](./integrator-checklist.md)
4. [SecureOwnable](./secure-ownable.md)
5. [RuntimeRBAC](./runtime-rbac.md)
6. [Definitions](./definition-contract.md)
7. [Meta-Transactions](./meta-transactions.md)
8. [Types & Interfaces](./types-interfaces.md)
9. [Best Practices](./best-practices.md)
10. [Basic Examples](./examples-basic.md)
11. [Bloxchain Architecture](./bloxchain-architecture.md)
12. [State Machine Engine](./state-machine-engine.md)

## 🔗 **External Resources**

- [Bloxchain Protocol README](../README.md)
- [Contract API (generated)](docs/_auto_generated_docs_/core/) – from Solidity NatSpec via `npm run docgen`
- [Technical overview](../TECHNICAL_OVERVIEW.md) · [Core audit](../contracts/core/AUDIT.md) · [Audits index](../audits/README.md)

## 📞 **Support**

- **Issues:** [GitHub Issues](https://github.com/PracticalParticle/Bloxchain-Protocol/issues)
- **Security:** [SECURITY.md](../SECURITY.md) · [Core audit](../contracts/core/AUDIT.md) · [Nethermind report](../audits/nethermind/)
- **Vulnerabilities:** [security@particlecs.com](mailto:security@particlecs.com) (do not use public issues)

---

**Version**: npm major **2** current line (`@bloxchain/contracts` / `@bloxchain/sdk`; on-chain `EngineBlox.VERSION` is separate — see [sdk/typescript/package.json](../sdk/typescript/package.json) and [VERSIONING.md](./VERSIONING.md))  
**License**: MPL-2.0
