# Solidity API

# BasicAccount

Canonical account implementation built on the Account pattern
     (GuardController + RuntimeRBAC + SecureOwnable).

This is the source intended for a future mainnet declaration. It is the same engine as the
`TestAccount` teaching template under `contracts/examples/templates/`, with production
timelock bounds:
- `MIN_TIME_LOCK_PERIOD` = 1 day (TestAccount allows 1 second)
- `MAX_TIME_LOCK_PERIOD` = 90 days

Both bounds are enforced on `initialize` and on every timelock update.

**Attached payment:** this account does not support attached-payment flows. Three
`BaseStateMachine` overrides enforce that:
1. `_requestTransactionWithPayment` always reverts (`NotSupported`), so
   `executeWithPayment` cannot queue a payout (that entrypoint is not virtual on
   GuardController).
2. `_requestAndApproveTransaction` requires empty `PaymentDetails`, so meta
   request-and-approve paths (`requestAndApproveExecution`, SecureOwnable timelock /
   recovery request-and-approve) cannot carry a payout.
3. `_addTargetToWhitelist` rejects `ATTACHED_PAYMENT_RECIPIENT` targets; removal of
   that key stays available. `ERC20_TRANSFER` whitelist writes are unchanged;
   `NATIVE_TRANSFER` adds are refused by EngineBlox itself for every account (native
   destinations are open). Payment-related function schemas remain registered for Account
   compatibility. Examples that need attached payment (e.g. `PayBlox`) should not use
   this contract as their shell.

The constructor disables initializers, so the deployed implementation can never be
initialized or taken over. Use it only as a clone source: `BasicFactory.cloneBlox` creates
an EIP-1167 clone (which copies runtime code, not storage) and initializes it in the same
transaction.

This contract is not covered by the Nethermind core audit (NM_0828). No official deployment
of it is declared.



**Security Contact:** security@particlecs.com

## Functions

### constructor

```solidity
function constructor() public nonpayable
```






---

### initialize

```solidity
function initialize(address initialOwner, address broadcaster, address recovery, uint256 timeLockPeriodSec, address eventForwarder) public nonpayable
```



**Parameters:**
- `` (): The initial owner address
- `` (): The broadcaster address
- `` (): The recovery address
- `` (): The timelock period in seconds (1 day to 90 days inclusive)
- `` (): The event forwarder address (optional)



---

### _requestTransactionWithPayment

```solidity
function _requestTransactionWithPayment(address , address , uint256 , uint256 , bytes32 , bytes4 , bytes , struct EngineBlox.PaymentDetails ) internal nonpayable returns (struct EngineBlox.TxRecord)
```

Rejects delayed requests that attach payment details.




---

### _requestAndApproveTransaction

```solidity
function _requestAndApproveTransaction(struct EngineBlox.MetaTransaction metaTx) internal nonpayable returns (struct EngineBlox.TxRecord)
```

Requires empty payment on every meta request-and-approve path.




---

### _addTargetToWhitelist

```solidity
function _addTargetToWhitelist(bytes4 functionSelector, address target) internal nonpayable
```

Rejects whitelist adds for attached-payment recipients; other selectors pass through.




---

### _updateTimeLockPeriod

```solidity
function _updateTimeLockPeriod(uint256 newTimeLockPeriodSec) internal nonpayable
```

Internal function to update the timelock period with validation

**Parameters:**
- `` (): The new timelock period in seconds



---

### _validateTimeLockBounds

```solidity
function _validateTimeLockBounds(uint256 timeLockPeriodSec) internal pure
```

Reverts with `InvalidTimeLockPeriod` outside [MIN_TIME_LOCK_PERIOD, MAX_TIME_LOCK_PERIOD].




---


## Events


## Structs


## Enums


