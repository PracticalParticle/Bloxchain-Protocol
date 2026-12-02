# Contributing to Bloxchain Protocol

Thank you for your interest in Bloxchain Protocol. This document explains how community feedback reaches the team (Issues and Discussions), why pull requests are team or invite-only, and the rules that apply to the pull requests that do land.

## Table of Contents

- [Code of Conduct](#code-of-conduct)
- [Contribution Policy](#contribution-policy)
- [Core Contracts (`contracts/core/`)](#core-contracts-contractscore)
- [Intellectual Property and Licensing](#intellectual-property-and-licensing)
- [Developer Certificate of Origin (DCO)](#developer-certificate-of-origin-dco)
- [Getting Started](#getting-started)
- [Development Setup](#development-setup)
- [Contributing Process](#contributing-process)
- [Code Standards](#code-standards)
- [Testing Requirements](#testing-requirements)
- [Documentation](#documentation)
- [Security Considerations](#security-considerations)
- [Pull Request Process](#pull-request-process)
- [Issue Reporting](#issue-reporting)
- [Examples and applications](#examples-and-applications)
- [Community](#community)
- [Commit Message Guidelines](#commit-message-guidelines)
- [Development Workflow](#development-workflow)
- [Contact](#contact)

## Code of Conduct

This project follows our [Code of Conduct](CODE_OF_CONDUCT.md). By participating, you agree to uphold this code. Please report unacceptable behavior to conduct@particlecs.com.

## Contribution Policy

> **Feedback via Issues and Discussions. Particle builds and merges. Fork freely under MPL. Unsolicited PRs are closed.**

Bloxchain Protocol accepts **inbound signal, not inbound patches**. Bug reports, questions, ideas, and design feedback from the community are valuable and we read them. Code that lands in this repository is written or explicitly commissioned by the Particle Crypto Security team, so every change has a clear provenance and an owner who answers for it in audits and releases.

### How to give feedback

| You have… | Use |
|-----------|-----|
| A reproducible, non-security bug or a concrete, actionable request (code, SDK, docs, examples) | [GitHub Issues](https://github.com/PracticalParticle/Bloxchain-Protocol/issues) |
| A question, an idea, a design proposal, or an integration you want to talk through | [GitHub Discussions](https://github.com/PracticalParticle/Bloxchain-Protocol/discussions) |
| A security vulnerability | [SECURITY.md](SECURITY.md) → **security@particlecs.com** only. Never a public issue, discussion, or PR. |

- **Triage is best-effort.** There is no response or resolution SLA.
- **Particle alone decides** what becomes internal work. Filing an issue or discussion does not create an obligation to implement, review, or reply.
- When feedback is accepted, the team implements it. A short snippet that reproduces a problem helps; the fix itself is written by the team.

### Pull requests are team or invite-only

- **Only the Particle CS team opens pull requests** against this repository.
- **Unsolicited pull requests from forks are closed automatically** by the [Close unsolicited fork PRs](.github/workflows/close-unsolicited-fork-prs.yml) workflow, with a comment pointing back to Issues and Discussions. This applies to every path (docs, SDK, examples, tooling, tests, typo fixes) and is not a judgment of the change.
- The workflow does **not** close:
  1. **Same-repository branches** (team branches, Dependabot, Release Please);
  2. fork PRs whose **author is a member of the PracticalParticle organization**;
  3. PRs carrying the **`maintainer-invited`** label.
- **Invited patches.** If a maintainer explicitly invites a patch in an issue or discussion, open the PR and link that invitation in the description. A maintainer applies `maintainer-invited` and reopens it if the bot closed it first. Do not open a PR in anticipation of an invitation.
- Invited PRs follow the same rules as team PRs: [IP terms](#intellectual-property-and-licensing), [DCO](#developer-certificate-of-origin-dco), the [pull request template](.github/pull_request_template.md), and the [core restrictions](#core-contracts-contractscore). An invitation does not commit the team to merge.

### Fork freely

You may fork, modify, and use Bloxchain Protocol for your own work under [MPL-2.0](LICENSE) (examples under their per-file SPDX licenses). Fork-for-own-use is the community path for code; merging upstream is not. MPL obligations still apply to MPL-covered files you distribute.

### Never accepted, invited or not

- **Changes to `contracts/core/`** from anyone outside the Particle CS team. See [Core Contracts](#core-contracts-contractscore) below.
- **Security fixes** submitted as public PRs, issues, or discussions. Use [SECURITY.md](SECURITY.md) only.
- Contributions that include secrets, deployment keys, or production addresses hard-coded in source.

## Core Contracts (`contracts/core/`)

The core protocol library under `contracts/core/` is the **audited source of truth** for Bloxchain behavior. It has been independently audited by **Nethermind** (report [NM_0828](audits/nethermind/)); see **[contracts/core/AUDIT.md](contracts/core/AUDIT.md)** for scope, the published report, and change policy. Changes affect deployed security assumptions and require controlled release management.

### Who may change core

- **Only the Particle Crypto Security team** merges changes to `contracts/core/` (and closely coupled core tests under `test/foundry/` that define core semantics).
- **External contributors must not** open pull requests that modify files under `contracts/core/`.

### Security issues in core

- **Do not** open public GitHub issues or pull requests for vulnerabilities.
- Follow **[SECURITY.md](SECURITY.md)** and report to **security@particlecs.com** only.
- Security remediations are handled internally by Particle CS according to the security policy (coordinated disclosure, audit alignment, and release process).

### Non-security feedback and requests (core)

For **non-security** topics related to core (design questions, feature ideas, documentation gaps, suspected non-security bugs):

1. Open a **GitHub issue** with a clear description, reproduction steps (if applicable), and impact.
2. Do **not** submit a PR against `contracts/core/`; the team will triage and implement fixes or enhancements internally if accepted.
3. You may build on core in your **own fork** (examples, integrations) under MPL-2.0; upstream core changes remain maintainer-only.

### SDK and docs relative to core

Changes to `sdk/typescript/` that **require** altering `contracts/core/` behavior will not be merged via external PR. Propose the behavior via a GitHub issue; if accepted, Particle CS will implement core and SDK changes together.

## Intellectual Property and Licensing

### Project license

Bloxchain Protocol is licensed under the **[Mozilla Public License 2.0 (MPL-2.0)](LICENSE)**. Core contracts (`contracts/core/`), the TypeScript SDK (`sdk/typescript/`), documentation, tests, and tooling are Covered Software unless explicitly excluded in `LICENSE` (for example `contracts/examples/`).

### Your contributions

Pull requests are team or invite-only (see [Contribution Policy](#contribution-policy)). By submitting a pull request or otherwise contributing material intended for inclusion in this repository, you agree that:

1. **License** — Your contribution is licensed under **MPL-2.0**, and you grant the rights necessary for maintainers to merge, distribute, and sublicense your contribution under that license (consistent with MPL-2.0 Section 2).
2. **Original work** — The contribution is your original work, or you have sufficient rights to submit it under these terms (including employer or client authorization where applicable).
3. **No incompatible third-party code** — You have not included code whose license is incompatible with MPL-2.0 (for example GPL- or AGPL-licensed code) without explicit, written maintainer approval and proper license notices.
4. **No copyright assignment** — Particle Crypto Security does **not** take copyright assignment through GitHub contribution. You retain copyright in your contribution except as licensed under MPL-2.0.
5. **Developer Certificate of Origin** — You certify the statements in the [DCO](DCO) via `Signed-off-by` on each commit (see below).

We do **not** use a separate Contributor License Agreement (CLA). The combination of MPL-2.0, this section, and DCO sign-off defines inbound contribution terms.

### Maintainer discretion

Maintainers may reject any contribution that raises licensing, provenance, or security concerns, or that falls outside the [contribution policy](#contribution-policy), without obligation to provide a detailed rationale.

## Developer Certificate of Origin (DCO)

This project uses the **[Developer Certificate of Origin (DCO) version 1.1](https://developercertificate.org/)**. The full text is in [DCO](DCO).

Every commit in a pull request **must** include a sign-off line:

```text
Signed-off-by: Jane Contributor <jane@example.com>
```

Use your **real name** and an email address you are comfortable associating with the contribution (often the same email as your GitHub account).

### How to sign commits

After `npm install`, **Husky** runs [`.husky/prepare-commit-msg`](.husky/prepare-commit-msg) and adds `Signed-off-by` automatically from `git user.name` / `git user.email` (same as `git commit -s`). [`.husky/commit-msg`](.husky/commit-msg) rejects commits that still lack a sign-off line.

```bash
# Sign a single commit (optional if hooks are installed — sign-off is added for you)
git commit -s -m "docs: clarify guard controller setup"

# Amend the last commit if you forgot sign-off before pushing
git commit --amend -s --no-edit
git push --force-with-lease
```

For multi-commit PRs, **each commit** must contain `Signed-off-by`.

### Automated check (required)

Pull requests run the **[DCO / Signed-off-by](.github/workflows/dco-signoff.yml)** GitHub Actions workflow. The PR cannot be merged while this check fails. **Exceptions:** Dependabot PRs and **same-repo** Release Please heads (`release-please--branches--*` from this repository only) skip this check (bot commits lack `Signed-off-by`). Fork PRs never skip DCO via that branch-name pattern.

Repository admins must mark **DCO / Signed-off-by** as a **required status check** on protected branches (`dev`, `main`). Prefer **Settings → Rules → Rulesets** (see [Branch protection (maintainers)](#branch-protection-maintainers)).

```bash
# Re-sign all commits on your branch after rebasing onto latest base
git rebase --signoff origin/dev
```

By signing off, you certify the DCO terms (original work or right to submit, permission to contribute under the project license, and good-faith belief in the above).

## Branch protection (maintainers)

OpenSSF Scorecard **Branch-Protection** and **Code-Review** expect enforced human review on `main` and `dev`. Repo files alone are not enough — configure GitHub as follows.

### In this repository

- Root [`CODEOWNERS`](CODEOWNERS) lists default maintainers.
- [Particle CI](.github/workflows/particle-ci.yml) runs on pull requests (and pushes) to **`main` and `dev`**.
- [DCO / Signed-off-by](.github/workflows/dco-signoff.yml) runs on PRs (with Dependabot / same-repo Release Please exemptions).
- [Require dev as PR source to main](.github/workflows/require-dev-to-main.yml) runs on PRs targeting **`main`** only.
- [Close unsolicited fork PRs](.github/workflows/close-unsolicited-fork-prs.yml) comments on and closes fork PRs unless the author is a PracticalParticle org member or the PR has the `maintainer-invited` label. Same-repo heads (team, Dependabot, Release Please) never run its job. It is **not** a required status check, and it does not change DCO, Particle CI, Release Please, or the dev-to-main rule. It runs on `pull_request_target` in the context of the **default branch**, so the live workflow file must exist on `main`. Once there, it enforces this policy for fork PRs targeting protected integration branches such as `dev` and `main`. It never checks out pull request code.

#### Org membership check

The workflow exempts org members using the event's `author_association` (`MEMBER` / `OWNER`) first, then the org members API. The default `GITHUB_TOKEN` can only see **public** org memberships through that API. To also recognise members with private membership when `author_association` does not report them, add a repository secret **`ORG_MEMBERS_READ_TOKEN`** (fine-grained token with organization **Members: read**). Without it, a member with private membership on a fork is closed like anyone else; reopen it and add `maintainer-invited`, or push the branch to this repository instead.

#### Inviting a patch (maintainers)

1. Invite explicitly in the issue or discussion.
2. When the PR arrives (and the bot has closed it), add the **`maintainer-invited`** label, then **Reopen**. The reopen re-runs the workflow, which skips labelled PRs.
3. Review it like a team PR: DCO, template, core restrictions, human Approve.

### GitHub rulesets (manual)

Create **Active** rulesets `protect-main` (target `main`) and `protect-dev` (target `dev`):

| Rule | `main` | `dev` |
|------|--------|-------|
| Restrict deletions / block force pushes | Yes | Yes |
| Require a pull request before merging | Yes | Yes |
| Required approving reviews | **1** (bar A) | **1** |
| Dismiss stale approvals when new commits are pushed | Yes | Yes |
| Require review from Code Owners | Yes | Yes |
| Require approval of the most recent reviewable push | Yes | Yes |
| Require status checks + require branch up to date | Yes | Yes |
| Bypass list (admins / apps) | **Empty** | **Empty** |

**Required status checks** (copy exact names from a PR’s Checks tab after this PR lands):

- **Both branches:** Particle CI (`test` job / whatever GitHub shows) and **DCO / Signed-off-by** (note Dependabot / Release Please may skip DCO via workflow `if` — if GitHub blocks those PRs on a missing DCO check, keep DCO required on `main` only, or confirm skipped checks do not block).
- **`main` only:** the check from [require-dev-to-main](.github/workflows/require-dev-to-main.yml) (source must be `dev` or same-repo `release-please--branches--*`).

Do **not** grant ruleset bypass to administrators. Self-merges without a second-human **Approve** hurt Scorecard Code-Review.

After changing rulesets, re-run **Actions → Scorecard analysis workflow**.

## Getting Started

### Prerequisites

Before contributing, ensure you have:

- **Node.js** **>=22.12.0** for monorepo development (root `engines`; matches `@commitlint/cli` 21.x). SDK **consumers** need **>=18.20.5** at runtime per `sdk/typescript/package.json`.
- **npm** (v8 or higher)
- **Truffle** (v5.15 or higher)
- **Git** (latest version)
- **Solidity** knowledge (0.8.34)
- **TypeScript** knowledge (for SDK contributions)

### Development Environment

```bash
# Clone the repository
git clone https://github.com/PracticalParticle/Bloxchain-Protocol.git
cd Bloxchain-Protocol

# Install dependencies
npm install

# Install Truffle globally (if not already installed)
npm install -g truffle

# Start local blockchain (Ganache)
ganache --deterministic --networkId 1337

# Compile contracts
npm run compile:truffle

# Run tests
npm run test:truffle
```

## Development Setup

### Project Structure

```
Bloxchain-Protocol/
├── contracts/           # Smart contracts
│   ├── core/           # Core framework contracts
│   ├── examples/       # Example implementations
│   ├── interfaces/     # Interface definitions
│   ├── lib/            # Library contracts
│   └── utils/          # Utility contracts
├── docs/               # Generated documentation
├── sdk/                # TypeScript SDK
├── test/               # Test files
├── scripts/            # Deployment and utility scripts
└── migrations/         # Truffle migrations
```

### Key Components

- **EngineBlox Library**: Core state machine engine
- **BaseStateMachine**: Foundation contract for all implementations
- **SecureOwnable**: Multi-role security implementation
- **RuntimeRBAC**: Role-based access control system
- **TypeScript SDK**: Client library for contract interaction

## Contributing Process

Read [Contribution Policy](#contribution-policy) and [Core Contracts](#core-contracts-contractscore) first. The steps below apply to **team** and **maintainer-invited** pull requests. Everyone else: use [Issues or Discussions](#how-to-give-feedback); unsolicited fork PRs are closed automatically.

### 1. Track the work

Team work starts from an issue, discussion, or internal SPEC. Invited contributors link the issue or discussion where a maintainer invited the patch.

### 2. Branch

Team members branch in this repository (same-repo heads are never auto-closed). Invited contributors work from a fork:

```bash
git clone https://github.com/YOUR_USERNAME/Bloxchain-Protocol.git
cd Bloxchain-Protocol
git remote add upstream https://github.com/PracticalParticle/Bloxchain-Protocol.git
```

### 3. Branch, change, and sign commits

```bash
git checkout -b docs/your-topic
# Make changes; every commit must use -s for DCO
git commit -s -m "docs: describe your change"
```

Follow [Code Standards](#code-standards), [Testing Requirements](#testing-requirements), and [DCO](#developer-certificate-of-origin-dco).

### 4. Test your changes

```bash
npm run compile:foundry
npm run test:foundry
npm run test:sanity-sdk:core   # when touching SDK integration paths
```

See `package.json` and [AGENTS.md](AGENTS.md) for the canonical command list.

### 5. Submit a pull request

Use the [pull request template](.github/pull_request_template.md) and, for invited PRs, link the invitation. See [Pull Request Process](#pull-request-process).

## Code Standards

### Solidity Standards

#### Security Requirements
- **Follow Checks-Effects-Interactions pattern**
- **Use OpenZeppelin's ReentrancyGuard** for state-changing functions
- **Implement proper input validation** with custom errors
- **Use SafeMath operations** for arithmetic
- **Follow visibility modifiers** (private/internal for sensitive functions)

#### Code Style
```solidity
// Use custom errors instead of string messages
error InvalidAddress(address provided);
error InsufficientBalance(uint256 required, uint256 available);

// Use explicit visibility modifiers
contract ExampleContract {
    address private _owner;
    uint256 public totalSupply;
    
    function internalFunction() internal {
        // Implementation
    }
}

// Use NatSpec documentation
/**
 * @title Example Contract
 * @dev Brief description of the contract
 * @notice User-facing description
 * @author Your Name
 */
```

#### Contract Size Optimization
- **Keep contracts under 24KB** (Ethereum mainnet limit)
- **Use libraries** for reusable code
- **Pack structs** efficiently
- **Use events** instead of storage for historical data

### TypeScript Standards

#### SDK Development
```typescript
// Use proper type definitions
export interface TransactionOptions {
  from: Address;
  gasLimit?: bigint;
  gasPrice?: bigint;
}

// Implement comprehensive error handling
export class SecureOwnableError extends Error {
  constructor(message: string, public code: string) {
    super(message);
    this.name = 'SecureOwnableError';
  }
}

// Use JSDoc for documentation
/**
 * Creates a new secure operation request
 * @param operationType The type of operation to request
 * @param options Transaction options
 * @returns Promise resolving to transaction result
 */
async requestOperation(
  operationType: string,
  options: TransactionOptions
): Promise<TransactionResult> {
  // Implementation
}
```

## Testing Requirements

### Test Coverage
- **100% test coverage** required (immutable contracts require complete coverage)
- **All new features** must include comprehensive tests
- **Edge cases** must be tested
- **Integration tests** for complex workflows

### Test Types

#### Unit Tests
```javascript
// Test individual functions
contract('SecureOwnable', (accounts) => {
  it('should create ownership transfer request', async () => {
    const instance = await SecureOwnable.deployed();
    const tx = await instance.transferOwnershipRequest({ from: accounts[0] });
    assert.equal(tx.logs[0].event, 'OperationRequested');
  });
});
```

#### Integration Tests
```javascript
// Test complete workflows
contract('MetaTransaction Workflow', (accounts) => {
  it('should execute meta-transaction workflow', async () => {
    // Test complete meta-transaction flow
    // 1. Create request
    // 2. Sign meta-transaction
    // 3. Execute meta-transaction
    // 4. Verify state changes
  });
});
```

#### Fuzzing Tests
```javascript
// Test with random inputs
contract('Transfer Fuzzing', (accounts) => {
  it('should handle various transfer amounts', async () => {
    for (let i = 0; i < 100; i++) {
      const amount = Math.floor(Math.random() * 1000000);
      // Test with random amount
    }
  });
});
```

### Running Tests

```bash
# Run all Truffle tests
npm run test:truffle

# Run Hardhat tests
npm run test:hardhat

# Run specific test files
truffle test test/SecureOwnable.test.js

# Run with coverage
npm run test:coverage
```

## Documentation

**Source of truth:** Solidity contracts are the source of truth for protocol API and behavior. The `docs/` directory is generated from contract NatSpec; do not edit those generated files by hand. For reviewer context and audit scope, see **[TECHNICAL_OVERVIEW.md](TECHNICAL_OVERVIEW.md)** and **[contracts/core/AUDIT.md](contracts/core/AUDIT.md)**; published third-party reports live under **[audits/](audits/README.md)**.

### Contract Documentation
- **NatSpec comments** for all public functions
- **Security annotations** for sensitive operations
- **Usage examples** in comments
- **Parameter descriptions** for all inputs/outputs
- **Regenerate API docs** after contract changes: `npm run docgen` (see [docgen/README.md](docgen/README.md))

### SDK Documentation
- **JSDoc comments** for all public methods
- **Type definitions** for all interfaces
- **Usage examples** in documentation
- **Error handling** documentation

### README Updates
- **Update README.md** for new features
- **Add examples** for new functionality
- **Update installation** instructions if needed
- **Document breaking changes**

## Security Considerations

### Security Review Process
1. **All smart contract changes** require security review
2. **Critical functions** need additional scrutiny
3. **External dependencies** must be audited
4. **Gas optimization** changes need verification

### Security Best Practices
- **Never commit private keys** or sensitive data
- **Use test networks** for development
- **Follow secure coding** practices
- **Report security issues** privately (see [Security Policy](SECURITY.md))

### Vulnerability Reporting
**⚠️ Do NOT create public issues for security vulnerabilities.**

Report security issues to: security@particlecs.com

## Pull Request Process

### Before submitting

1. Confirm you are opening a **team** or **maintainer-invited** PR per [Contribution Policy](#contribution-policy) (no `contracts/core/` changes from anyone outside the team). Unsolicited fork PRs are closed automatically.
2. **DCO**: Every commit has `Signed-off-by` (`git commit -s`); the **DCO / Signed-off-by** CI check must pass.
3. **Tests** pass for the areas you changed.
4. **Documentation** updated where applicable (not hand-editing generated NatSpec output).
5. **Conventional commits** for changelog automation (see [Commit Message Guidelines](#commit-message-guidelines)).
6. Complete the [pull request template](.github/pull_request_template.md) checkboxes.

### Review process

1. Automated checks must pass (where enabled for the branch).
2. On protected branches (`dev`, `main`): **Human** maintainer review with a GitHub **Approve** from someone other than the merger is **required**. Bot and AI reviews (Dependabot, Bugbot, etc.) **do not** count.
3. Smart contract changes **outside** `contracts/core/` may still require additional scrutiny.
4. PRs touching `contracts/core/` from non-maintainers will be **closed**, including invited PRs.
5. An invitation or a `maintainer-invited` label does not commit the team to merge.

Use GitHub’s PR template at [`.github/pull_request_template.md`](.github/pull_request_template.md) — do not paste a duplicate template in the PR body.

## Issue Reporting

Open issues from the [Issue template chooser](https://github.com/PracticalParticle/Bloxchain-Protocol/issues/new/choose). Blank issues are disabled for contributors.

| Template | Use when |
|----------|----------|
| **Bug report** | Reproducible, **non-security** bug in Protocol, SDK, docs, examples, or tooling |
| **Actionable request** | Concrete, scoped ask (docs, SDK, examples, or a specific Protocol change) — not open brainstorming |

Questions, ideas, design proposals, and open-ended feedback (including Platform UX) → [GitHub Discussions](https://github.com/PracticalParticle/Bloxchain-Protocol/discussions). The chooser also links Discussions and [SECURITY.md](SECURITY.md).

### Issue labels

- `bug` / `enhancement` / `documentation` — type (forms apply `bug` or `enhancement` automatically)
- `triage` — new inbound signal awaiting maintainer look
- `area:protocol` / `area:sdk` / `area:docs` / `area:platform` — optional maintainer area tags
- `maintainer-invited` — invited external PR exception (see [Contribution Policy](#contribution-policy))

Do **not** use public issues for **undisclosed security vulnerabilities** — email **security@particlecs.com** per [SECURITY.md](SECURITY.md).

For **core protocol** non-security topics, use **Bug report** or **Actionable request** when the ask is concrete; use a [Discussion](https://github.com/PracticalParticle/Bloxchain-Protocol/discussions) for open-ended design questions. Pull requests are not the feedback channel for core or anything else; see [Contribution Policy](#contribution-policy).

## Examples and applications

### What lives in this repository

Example and sample code is under **`contracts/examples/`**, not a top-level `applications/` directory. Per [LICENSE](LICENSE), **`contracts/examples/` is excluded from MPL-2.0**; each file declares its own license (today’s in-repo examples use **`SPDX-License-Identifier: MIT`**).

```text
contracts/examples/
├── applications/          # Sample apps (PayBlox, SimpleVault, SimpleRWA20, CopyBlox, …)
├── templates/             # TestAccount — full Account-pattern reference implementation
├── integrations/          # Third-party integrations (e.g. GuardianSafe under Safe/)
└── extra/                 # Small helpers (e.g. BasicERC20)
```

**Core protocol** (`contracts/core/`) remains MPL-2.0 and is maintained only by Particle CS — see [Core Contracts](#core-contracts-contractscore). Examples **import** core; they do not change it.

Guides: [docs/examples-basic.md](docs/examples-basic.md), [docs/getting-started.md](docs/getting-started.md), [docs/account-pattern.md](docs/account-pattern.md).

### Where to build your solution

| Goal | Recommended approach |
|------|----------------------|
| **Client / proprietary product** | **Separate repository** — depend on Bloxchain (submodule, Foundry `lib/`, or published package). License client-specific contracts under your commercial terms; comply with MPL for `contracts/core/` you distribute. |
| **Open example you think belongs upstream** | Build it in your own fork, then start a [Discussion](https://github.com/PracticalParticle/Bloxchain-Protocol/discussions) linking it. Particle decides whether to adopt it; the team may build its own version or invite a PR. Do not open an unsolicited PR. |
| **Experiment locally** | Copy patterns from `contracts/examples/templates/TestAccount.sol` and existing applications. |

### Fork-first development (recommended)

For products you maintain long-term (especially outside this repo):

1. **Phase 1 — Build in your fork or private repo** on top of a **pinned** Bloxchain release; do not modify `contracts/core/` unless you accept MPL obligations for those files.
2. **Phase 2 — Validate** — production or testnet usage, tests, documentation, and security review appropriate to your risk.
3. **Phase 3 — Share it (optional)** — start a **GitHub Discussion** linking your fork. Adoption under `contracts/examples/` is at Particle's discretion and happens through a team or invited PR, not an unsolicited one.

### Adding an example to this repository

These steps are for the team and for **maintainer-invited** contributors only.

1. Track the example in a **GitHub issue** or discussion, with a maintenance plan (for invited work, the thread where the invitation was made).
2. Add a directory under `contracts/examples/applications/<Name>/` (or `integrations/` / `templates/` if that fits better).
3. Include:
   - **`SPDX-License-Identifier`** on every Solidity file (match shipped examples: MIT unless maintainers agree otherwise).
   - **NatSpec** and a short **README** in the app folder (or section in `docs/examples-basic.md`).
   - **Tests** — Foundry tests under `test/foundry/` and/or a sanity runner under `scripts/sanity/` (see existing `simple-vault`, `copy-blox`, `simple-rwa20`).
4. **DCO sign-off** on all commits (`git commit -s`).
5. Open the PR (team branch, or invited fork PR labelled `maintainer-invited`). **Core** changes are never part of an example PR.

Security-sensitive findings in examples still follow [SECURITY.md](SECURITY.md) for core vulnerabilities; example-only bugs can use public issues.

### Development setup

**In-repo example** (team branch, or an invited contributor's fork):

```bash
git clone https://github.com/YOUR_USERNAME/Bloxchain-Protocol.git
cd Bloxchain-Protocol
npm install

# New application next to PayBlox, SimpleVault, etc.
mkdir -p contracts/examples/applications/YourApp
# Add YourApp.sol, *Definitions.sol if needed — import from contracts/core/

npm run compile:foundry
npm run test:foundry
npm run test:sanity:examples      # JS sanity suites for select examples
npm run test:sanity-sdk:examples  # SDK sanity against examples (when applicable)

git add contracts/examples/applications/YourApp
git commit -s -m "feat(examples): add YourApp sample application"
git push origin your-branch
```

Use **`contracts/examples/templates/TestAccount.sol`** when you need the full **Account** pattern (SecureOwnable + RuntimeRBAC + GuardController). Use **`CopyBlox`** as a reference for factory + `initialize` in one transaction ([getting-started.md](docs/getting-started.md)).

**Private / client repo** — same compile/test commands if you vendor this repository; keep Bloxchain core as a **read-only dependency** and put custom logic in your own paths.

### License notes

- **Core** (`contracts/core/`, SDK, main tooling): **MPL-2.0**.
- **Examples** (`contracts/examples/`): **excluded** from root MPL; follow the **SPDX license** on each file (in-repo samples are **MIT**).
- **Proprietary client work** does not belong in this public tree unless explicitly agreed with maintainers; use a separate repo and your own license.

### Disclaimer

**Examples and applications in `contracts/examples/`:**

- Are **not** the audited core protocol and are **not** covered by the same security assurances as `contracts/core/`.
- Are **not** officially supported unless called out in release notes or a support agreement.
- Are provided **as-is** under their stated SPDX license (typically MIT for current samples).
- **Core** remains MPL-2.0; combining examples with core in deployments is your responsibility (notices, source for MPL files you distribute, etc.).

## Community

### Getting Help
- **GitHub Discussions**: Questions, ideas, design proposals, and community conversation — [Discussions](https://github.com/PracticalParticle/Bloxchain-Protocol/discussions)
- **GitHub Issues**: Non-security bugs and concrete requests via the [issue forms](https://github.com/PracticalParticle/Bloxchain-Protocol/issues/new/choose) only
- **Documentation**: Guides in this repository and [bloxchain.app docs](https://docs.bloxchain.app/) when applicable
- **Contact**: https://particlecs.com/contact

Triage is best-effort with no SLA. Pull requests are not a support or feedback channel; see [Contribution Policy](#contribution-policy).

### Contributing Guidelines
- **Be respectful** and constructive
- **Help others** learn and grow
- **Follow the code of conduct**
- **Ask questions** when unsure

### Recognition
- **Reporters** whose issues or discussions lead to a change may be credited in release notes
- **Invited contributors** are credited through their commits
- **Security researchers** will be acknowledged in advisories

## Commit Message Guidelines

This project uses [Conventional Commits](https://www.conventionalcommits.org/) for automated changelog generation and version management. All commit messages must follow this format:

### Commit Message Format

```text
<type>(<scope>): <subject>

<body>

<footer>
```

### Commit Types

- **`feat`**: A new feature
- **`fix`**: A bug fix
- **`docs`**: Documentation only changes
- **`style`**: Code style changes (formatting, missing semicolons, etc.)
- **`refactor`**: Code refactoring without feature changes or bug fixes
- **`perf`**: Performance improvements
- **`test`**: Adding or updating tests
- **`chore`**: Maintenance tasks, dependency updates
- **`ci`**: CI/CD configuration changes
- **`build`**: Build system or external dependencies changes
- **`revert`**: Revert a previous commit

### Scope (recommended for publishable changes)

Use a **scope** on every commit that affects a release-managed npm package so history and Release Please attribution stay clear. Allowed scopes (enforced by commitlint): `contracts`, `sdk`, `examples`, `docs`, `ci`, `scripts`, `deps`, `release`.

| Scope | Use when you change… | Release Please package |
|-------|-------------------|-------------------------|
| **`contracts`** | `contracts/`, `package/`, Foundry tests for core Solidity, ABI extract affecting the contracts npm artifact | `@bloxchain/contracts` → [package/CHANGELOG.md](./package/CHANGELOG.md) |
| **`sdk`** | `sdk/typescript/` (sources, build, SDK tests) | `@bloxchain/sdk` → [sdk/typescript/CHANGELOG.md](./sdk/typescript/CHANGELOG.md) |
| **`examples`** | `contracts/examples/` (sample apps, templates, example tests) | — (not an npm package; no Release Please bump alone) |
| **`docs`** | `docs/`, root or package README (no semver bump alone) | — |
| **`ci`** | `.github/workflows/`, CI config | — |
| **`scripts`** | `scripts/` (release, deploy, sanity runners) | — |
| **`deps`** | Dependency version bumps at root or in packages | Usually no release unless combined with `feat`/`fix` on a package path |
| **`release`** | Version manifests, release-please config, changelog policy | — |

Release Please also uses **changed file paths**. If a single commit touches both `package/` and `sdk/typescript/`, both packages may receive changelog entries when their release PRs are cut. Prefer **focused commits** per package when possible.

**Avoid** unscoped `feat:` / `fix:` on publishable paths — use `feat(contracts):` or `feat(sdk):` instead.

### Release attribution (Release Please)

- **Independent semver:** `@bloxchain/contracts` and `@bloxchain/sdk` version separately (npm majors need not match each other or on-chain `EngineBlox.VERSION`) — [docs/VERSIONING.md](./docs/VERSIONING.md).
- **On-chain protocol** `EngineBlox.VERSION` is **not** bumped by npm patch releases; it is updated only for deliberate protocol releases.
- **Changelogs:** npm consumers should read package changelogs, not the repo root [CHANGELOG.md](./CHANGELOG.md).

### Examples

```bash
# Feature in contracts
git commit -m "feat(contracts): add PayBlox contract implementation"

# Bug fix in SDK
git commit -m "fix(sdk): correct transaction receipt parsing"

# Documentation update
git commit -m "docs: update installation instructions"

# Breaking change (use ! after type)
git commit -m "feat(contracts)!: change SecureOwnable interface"

# Multiple changes
git commit -m "feat(contracts): add new role management

- Add createRole function
- Add removeRole function
- Update access control logic"
```

### Breaking Changes

To indicate a breaking change, add a `!` after the type/scope:
```text
feat(contracts)!: change API signature
```

Or include `BREAKING CHANGE:` in the footer:
```text
feat(contracts): update interface

BREAKING CHANGE: The transferOwnership function now requires an additional parameter
```

### Benefits

- **Automatic changelog generation**: Release Please updates [package/CHANGELOG.md](./package/CHANGELOG.md) and [sdk/typescript/CHANGELOG.md](./sdk/typescript/CHANGELOG.md) per publishable package (use scopes like `feat(contracts):` or `feat(sdk):`)
- **Semantic versioning**: Version bumps are determined by commit types
- **Better git history**: Clear, searchable commit history
- **Automated releases**: Release PRs are created automatically

## Development Workflow

### Daily Development
```bash
# Start development session
git checkout main
git pull upstream main
git checkout -b feature/new-feature

# Make changes and test
npm run compile:truffle:size
npm run test:truffle

# Commit changes
git add .
git commit -m "feat(sdk): add new feature"

# Push and create PR
git push origin feature/new-feature
```

### Release Process

Releases use **Release Please** on `main`, then **human npm publish** after the release line is on `main`.

**Branching:** product work merges **`dev` → `main`** (enforced by [require-dev-to-main](.github/workflows/require-dev-to-main.yml)). **Exception:** Release Please may open `release-please--branches--main` (and related `release-please--branches--*` heads) **directly onto `main`**, but only when the head is from **this repository** (not a fork). Those bot PRs are exempt from the DCO sign-off check the same way Dependabot is (Dependabot still targets `dev`). Do **not** retarget a Release Please PR to `dev` — merge it into `main` after review.

1. **Land feature/fix work on `main` via `dev`** using scoped conventional commits (`feat(contracts):`, `fix(sdk):`, etc.).
2. **Release Please** opens a release PR onto `main` (`release-please--branches--main`) with updated versions and per-package changelogs.
3. **Second-human review, then merge** that release PR **into `main`** (do not retarget to `dev`):
   - A maintainer who did not author the merge clicks GitHub **Approve**.
   - Then merge (prefer merger ≠ sole approver when two maintainers are available).
   - Do **not** use admin/ruleset bypass and do **not** count bot/AI reviews.
   - Tags/GitHub releases are created per package.
4. **Required back-merge `main` → `dev` immediately after** any Release Please merge (and after any other `main`-only merge). Release Please updates versions, the release-please manifest, and per-package changelogs on `main` only. If `dev` is left behind, the next `dev` → `main` PR conflicts on those files every cycle. Prefer a fast merge commit (not a rewrite of `main`). Do **not** move RP onto `dev` — tags and npm publish stay tied to `main`.
5. **Publish to npm** (maintainers, after `main` contains the release versions) — three commands only:

   ```bash
   npm run release:prepare      # gate: protocol VERSION, build, tests
   npm run publish:contracts    # @bloxchain/contracts @ latest
   npm run publish:sdk          # @bloxchain/sdk @ latest
   ```

   The first stable **`1.0.0`** npm publish happens **after** the versioning baseline PR is on `main`, not from long-lived feature branches. See [docs/VERSIONING.md](./docs/VERSIONING.md#publishing-stable-100-to-npm).

#### Manual Release (if needed)

If you need to create a release manually:

```bash
# Ensure all changes are committed
git checkout main
git pull

# Preview Release Please release PR locally (requires token)
npm run release:please-pr
# or: npx release-please release-pr --repo-url=github.com/PracticalParticle/Bloxchain-Protocol --token=YOUR_TOKEN
```

#### Version Bumping Rules

- **Major** (x.0.0): Breaking changes (`feat!`, `fix!`, or `BREAKING CHANGE:`)
- **Minor** (x.y.0): New features (`feat:`)
- **Patch** (x.y.z): Bug fixes (`fix:`)

Other commit types (docs, style, refactor, etc.) don't trigger version bumps but are included in changelog.

## License

Inbound contribution terms are defined in [Intellectual Property and Licensing](#intellectual-property-and-licensing) and [DCO](#developer-certificate-of-origin-dco). The project license is [MPL-2.0](LICENSE).

## Contact

**Particle Crypto Security**
- **Website**: https://particlecs.com
- **Email**: contact@particlecs.com
- **GitHub**: https://github.com/PracticalParticle/Bloxchain-Protocol

---

*Thank you for your feedback on Bloxchain Protocol. Issues and discussions from the community shape what the team builds.*

**Last Updated**: November 2026
