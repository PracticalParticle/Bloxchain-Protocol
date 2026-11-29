# Security Policy

## Supported Versions

Official BasicFactory and BasicAccount addresses are published for 10 live networks and 6 testnets in [`official-deployed-addresses.json`](official-deployed-addresses.json), including Ethereum mainnet. The Nethermind audit covers `contracts/core/` only.

We actively maintain security updates for the following versions:

| Version | Supported          | Status |
| ------- | ------------------ | ------ |
| 1.0.x   | :white_check_mark: | Core audited by Nethermind (see below) |
| < 1.0   | :x:                | End of life |

**Core smart contracts (`contracts/core/`):** Independently audited by **Nethermind** ([audit index](audits/README.md), [report PDF](audits/nethermind/Nethermind-Bloxchain-Core-NM_0828.pdf), [core policy](contracts/core/AUDIT.md)). The audit applies to the commit recorded in [audits/nethermind/README.md](audits/nethermind/README.md) (see the report PDF for the exact SHA). Later changes to core are outside that report until a re-audit or addendum.

**All of `contracts/examples/`** (templates, applications, and integrations — including TestAccount, CopyBlox, SimpleVault, PayBlox, SimpleRWA20, GuardianSafe, and similar) are **teaching / implementation samples**. They are **not** covered by the Nethermind engagement, are **not** ready products, and **must not** be deployed or used to hold value on live networks. Production mint and accounts: **BasicFactory → BasicAccount** (or your own reviewed extension). See [`contracts/examples/README.md`](contracts/examples/README.md).

**CopyBlox / TestAccount:** an open factory and a 1-second account template, kept as examples only. They have no official deployment; anyone who uses them compiles and deploys their own copy. Permissionless mint for any named owner with caller-chosen recovery is **by design** in CopyBlox (contrast BasicFactory self-owner mint). Do not treat the owner clone index as custody. See [docs/getting-started.md §10](docs/getting-started.md#10-example-contracts-self-deploy).

## Reporting a Vulnerability

**⚠️ IMPORTANT: Do NOT create public GitHub issues for security vulnerabilities.**

### How to Report

Please report security vulnerabilities through one of the following channels:

**Primary Contact:**
- **Email**: security@particlecs.com
- **Subject**: `[SECURITY] Bloxchain Protocol Vulnerability Report`

**Alternative Contact:**
- **Company Website**: https://particlecs.com/contact
- **Reference**: "Security Vulnerability Report - Bloxchain Protocol"

### What to Include

When reporting a security vulnerability, please include:

1. **Description** of the vulnerability
2. **Steps to reproduce** the issue
3. **Potential impact** assessment
4. **Suggested remediation** (if any)
5. **Your contact information** for follow-up

### What we accept

This channel is for **responsible private disclosure** so we can fix published code. There is **no bug bounty** and **no payment or reward** for reports.

We welcome good-faith reports that help us correct Protocol contracts, Protocol behaviour in published releases, the SDK, or Platform issues that lead to unauthorised on-chain outcomes or key exposure. Teaching templates and example contracts under `contracts/examples/` are **not** live products, but reports are still useful when they can brick, lock funds, or break a documented integration path. Those examples remain **outside** the Nethermind core audit engagement above.

We do not treat as security reports: Platform issues with no security impact, social engineering, third-party wallets and RPC providers, or issues only in your own custom extensions.

We prefer coordinated private handling until we have assessed or fixed the issue. Do not open public GitHub issues for vulnerabilities. Public docs: [Report a vulnerability](https://docs.bloxchain.app/security/report-vulnerabilities).

### Response Timeline

We take security seriously and commit to the following response times:

- **Initial Response**: Within 24 hours
- **Status Update**: Within 72 hours  
- **Resolution**: Within 7 days (for critical issues)
- **Public Disclosure**: Coordinated with reporter (typically 30-90 days)

## Security Features

### Bloxchain Protocol Security Model

Our State Abstraction framework implements multiple layers of security:

#### Multi-Phase Security
- **Time-locked operations** prevent immediate exploitation
- **Request/approval workflows** ensure proper authorization
- **Mandatory multi-signature** requirements eliminate single points of failure

#### Cryptographic Security
- **EIP-712 compliant** meta-transaction signatures
- **Nonce-based replay attack** prevention
- **Role separation** between signing and execution

#### Access Control Security
- **Dynamic RBAC** with runtime permission updates
- **Function-level granular control**
- **Protected system roles** that cannot be modified

### Security Best Practices

#### For Developers
- Always use the latest supported version of our contracts
- Implement proper access controls using our RBAC system
- Follow our secure development guidelines
- Test thoroughly using our provided test suites
- Pin releases and verify them against the [audited core commit](audits/nethermind/README.md) before production use

#### For Auditors
- Start with [contracts/core/AUDIT.md](contracts/core/AUDIT.md) and the [Nethermind report](audits/nethermind/)
- Review [TECHNICAL_OVERVIEW.md](TECHNICAL_OVERVIEW.md) and the EngineBlox library
- Verify multi-signature workflow implementations
- Check meta-transaction signature validation

## Security Audit Status

### Third-party audit (core)

| Item | Status |
|------|--------|
| **Auditor** | Nethermind |
| **Scope** | `contracts/core/` |
| **Report** | [audits/nethermind/Nethermind-Bloxchain-Core-NM_0828.pdf](audits/nethermind/Nethermind-Bloxchain-Core-NM_0828.pdf) (NM_0828) |
| **Engagement details** | [audits/nethermind/README.md](audits/nethermind/README.md) |

### Deployment and launch

| Item | Status |
|------|--------|
| **Mainnet** | 10 live networks in the official catalog, including Ethereum and Monad |
| **Development** | 6 testnets in the same catalog, including Sepolia |

### Completed reviews

- **Nethermind (core):** Completed — see [audits/nethermind/](audits/nethermind/)
- **Internal security review:** Ongoing with releases
- **Code review:** Human GitHub Approve on protected-branch merges (including Release Please); see [CONTRIBUTING.md — Branch protection](CONTRIBUTING.md#branch-protection-maintainers)
- **Supply-chain posture:** OpenSSF Scorecard workflow on `main` ([`.github/workflows/scorecard.yml`](.github/workflows/scorecard.yml)); Foundry fuzz/invariant suites under `test/foundry/` (Scorecard’s Fuzzing check does not detect Foundry — local/CI fuzz remains the source of truth)

## Security Updates

### How We Handle Security Updates

1. **Immediate Assessment**: Evaluate severity and impact
2. **Coordinated Response**: Work with reporter on timeline
3. **Patch Development**: Create and test security fixes
4. **Deployment**: Deploy updates to supported networks
5. **Communication**: Notify users of security updates
6. **Documentation**: Update security documentation

### Notification Methods

- **GitHub Security Advisories**: For public disclosure
- **Email Notifications**: For registered users
- **Documentation Updates**: In our security docs
- **Social Media**: For critical issues

## Contact Information

**Particle Crypto Security**
- **Website**: https://particlecs.com
- **Security Email**: security@particlecs.com
- **General Contact**: https://particlecs.com/contact

## Acknowledgments

We appreciate the security research community's efforts to help keep Bloxchain Protocol secure. All responsible disclosures will be acknowledged in our security advisories.

---

*This security policy is subject to updates. Please check back regularly for the latest information.*

**Last Updated**: November 2026
