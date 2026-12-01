# GuardController SDK Tests

TypeScript SDK tests for GuardController contract functionality, specifically testing the secure whitelist management workflow using meta-transactions.

## Overview

These tests verify that the GuardController SDK correctly implements the secure whitelist update workflow:
- **Owner signs** meta-transactions for whitelist updates
- **Broadcaster executes** the meta-transactions
- All operations are protected by EngineBlox's workflow system

## Test Suites

### Whitelist Management Tests (`whitelist-tests.ts`)

Tests the complete whitelist management lifecycle:
0. **Native destination ADD refused** - ADD under `NATIVE_TRANSFER_SELECTOR` fails the batch with `NotSupported` (native-transfer destinations are open, not whitelist-gated)
1. **Add Target to Whitelist** - Uses `updateTargetWhitelistRequestAndApprove` via meta-transaction on a gated selector (`ERC20_TRANSFER_SELECTOR`)
2. **Verify Target is Whitelisted** - Queries whitelist using `getFunctionWhitelistTargets`
3. **Query All Allowed Targets** - Tests the query functionality
4. **Remove Target from Whitelist** - Uses `updateTargetWhitelistRequestAndApprove` with `isAdd=false`
5. **Verify Target is Removed** - Confirms target is no longer in whitelist

## Running Tests

### Prerequisites

1. Contracts must be deployed (run `npm run deploy:truffle`)
2. TestAccount contract must be initialized with proper roles
3. Function schemas must be registered (if testing with custom function selectors)

### Run All Tests

```bash
npm run test:sanity-sdk:guard-controller -- --all
```

### Run Specific Test Suite

```bash
npm run test:sanity-sdk:guard-controller -- --whitelist
```

### Test Modes

The tests support two modes (set via `TEST_MODE` environment variable):

- **Auto Mode** (`TEST_MODE=auto`): 
  - Automatically fetches contract address from Truffle artifacts
  - Uses Ganache deterministic accounts
  
- **Manual Mode** (`TEST_MODE=manual`):
  - Uses `GUARDCONTROLLER_ADDRESS` or `TESTACCOUNT_ADDRESS` from environment
  - Uses `TEST_WALLET_*_PRIVATE_KEY` environment variables

## Environment Variables

For manual mode, set these in your `.env` file:

```bash
# Contract Address
GUARDCONTROLLER_ADDRESS=0x...
# or
TESTACCOUNT_ADDRESS=0x...

# Test Wallets (for manual mode)
TEST_WALLET_1_PRIVATE_KEY=0x...
TEST_WALLET_2_PRIVATE_KEY=0x...
TEST_WALLET_3_PRIVATE_KEY=0x...
TEST_WALLET_4_PRIVATE_KEY=0x...
TEST_WALLET_5_PRIVATE_KEY=0x...

# RPC Configuration (required; no localhost fallback)
# Option 1: full URL
RPC_URL=https://your-remote-host:443
# Option 2: remote host (defaults: REMOTE_PROTOCOL=https, REMOTE_PORT=443)
REMOTE_HOST=your-remote-host
REMOTE_PORT=443
REMOTE_PROTOCOL=https
```

## Test Structure

```
guard-controller/
├── base-test.ts          # Base test class with GuardController-specific helpers
├── whitelist-tests.ts    # Whitelist management test suite
├── run-tests.ts          # Test runner
└── README.md            # This file
```

## Key Features Tested

### Meta-Transaction Workflow

The tests verify the complete meta-transaction workflow:
1. Owner creates execution params using `updateTargetWhitelistExecutionParams`
2. Owner signs meta-transaction using EIP-712
3. Broadcaster executes meta-transaction via `updateTargetWhitelistRequestAndApprove`
4. Contract validates permissions and executes `executeUpdateTargetWhitelist` internally

### Security Features

- ✅ Owner must sign meta-transactions
- ✅ Broadcaster must execute meta-transactions
- ✅ All operations go through EngineBlox workflow
- ✅ Role and function selector validation
- ✅ Target address validation

## Example Usage

```typescript
import { GuardController } from '@bloxchain/sdk';
import { createPublicClient, createWalletClient } from 'viem';

// Initialize GuardController SDK
const guardController = new GuardController(
  publicClient,
  walletClient,
  contractAddress,
  chain
);

// Get execution params
const executionParams = await guardController.updateTargetWhitelistExecutionParams(
  roleHash,
  functionSelector,
  targetAddress,
  true // isAdd
);

// Create and sign meta-transaction (see base-test.ts for full example)
// ...

// Execute via broadcaster
const result = await guardController.updateTargetWhitelistRequestAndApprove(
  signedMetaTx,
  { from: broadcasterAddress }
);

// Query whitelisted targets
const allowedTargets = await guardController.getFunctionWhitelistTargets(
  roleHash,
  functionSelector
);
```

## Notes

- Native-transfer destinations are open: ADD under `NATIVE_TRANSFER_SELECTOR` is refused (`NotSupported`). The ADD/REMOVE cycle uses `ERC20_TRANSFER_SELECTOR` (`0xa9059cbb`, IERC20 `transfer`) as the gated key for token contracts.
- The role must have permission for the function selector before adding targets
- The whitelist is function-selector-specific
- For **gated** selectors, an empty whitelist means no targets are allowed (explicit deny). Registered `NATIVE_TRANSFER_SELECTOR` does not use a destination whitelist.
