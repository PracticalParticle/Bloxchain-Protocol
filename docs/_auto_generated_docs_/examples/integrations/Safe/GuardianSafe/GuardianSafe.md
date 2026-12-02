# Solidity API

# ISafe






## Functions

### execTransaction

```solidity
function execTransaction(address to, uint256 value, bytes data, uint8 operation, uint256 safeTxGas, uint256 baseGas, uint256 gasPrice, address gasToken, address payable refundReceiver, bytes signatures) external payable returns (bool)
```






---


## Events


## Structs


## Enums


# ITransactionGuard






## Functions

### checkTransaction

```solidity
function checkTransaction(address to, uint256 value, bytes data, enum ITransactionGuard.Operation operation, uint256 safeTxGas, uint256 baseGas, uint256 gasPrice, address gasToken, address payable refundReceiver, bytes signatures, address msgSender) external nonpayable
```






---

### checkAfterExecution

```solidity
function checkAfterExecution(bytes32 hash, bool success) external nonpayable
```






---


## Events


## Structs


## Enums


# GuardianSafe

Teaching sample under contracts/examples/ — not a ready product; do not use on live networks.
A secure wrapper for Safe wallet functionality using SecureOwnable security framework.
Implements time-locked operations and meta-transaction support for enhanced security.




## Functions

### initialize

```solidity
function initialize(address _safe, address initialOwner, address broadcaster, address recovery, uint256 timeLockPeriodSec, address eventForwarder) public nonpayable
```



**Parameters:**
- `` (): The Safe contract address
- `` (): The initial owner address
- `` (): The broadcaster address for meta-transactions
- `` (): The recovery address
- `` (): The timelock period for operations in seconds
- `` (): The event forwarder address



---

### getSafeAddress

```solidity
function getSafeAddress() external view returns (address)
```




**Returns:**
- The address of the Safe contract


---

### setDelegatedCallEnabled

```solidity
function setDelegatedCallEnabled(bool enabled) external nonpayable
```



**Parameters:**
- `` (): True to enable delegated calls, false to disable



---

### requestTransaction

```solidity
function requestTransaction(struct GuardianSafe.SafeTx safeTx) external nonpayable returns (uint256)
```



**Parameters:**
- `` (): The Safe transaction parameters



---

### approveTransactionAfterDelay

```solidity
function approveTransactionAfterDelay(uint256 txId) external nonpayable returns (uint256)
```



**Parameters:**
- `` (): The transaction ID to approve



---

### approveTransactionWithMetaTx

```solidity
function approveTransactionWithMetaTx(struct EngineBlox.MetaTransaction metaTx) external nonpayable returns (uint256)
```



**Parameters:**
- `` (): Meta transaction data



---

### cancelTransaction

```solidity
function cancelTransaction(uint256 txId) external nonpayable returns (uint256)
```



**Parameters:**
- `` (): The transaction ID to cancel



---

### cancelTransactionWithMetaTx

```solidity
function cancelTransactionWithMetaTx(struct EngineBlox.MetaTransaction metaTx) external nonpayable returns (uint256)
```



**Parameters:**
- `` (): Meta transaction data



---

### requestAndApproveTransactionWithMetaTx

```solidity
function requestAndApproveTransactionWithMetaTx(struct EngineBlox.MetaTransaction metaTx) public nonpayable returns (uint256)
```



**Parameters:**
- `` (): Meta transaction data

**Returns:**
- The transaction record


---

### executeTransaction

```solidity
function executeTransaction(struct GuardianSafe.SafeTx safeTx) external nonpayable
```

Binds the guard to exactly this Safe transaction (all Safe call fields, signatures, and
     `msgSender == address(this)`) for the duration of the call. The binding is single-use: the guard
     consumes it on the first matching `checkTransaction`, so a nested `execTransaction` from the call
     target — different or identical fields — is rejected. Cleared after the call whether it succeeds or
     fails; a revert rolls the write back with the rest of the frame.

**Parameters:**
- `` (): The Safe transaction parameters



---

### supportsInterface

```solidity
function supportsInterface(bytes4 interfaceId) public view returns (bool)
```

Returns whether the module supports a given interface

**Parameters:**
- `` (): The interface identifier

**Returns:**
- bool True if the interface is supported


---

### receive

```solidity
function receive() external payable
```

Receive function to accept ETH




---

### generateUnsignedSafeMetaTxForNew

```solidity
function generateUnsignedSafeMetaTxForNew(struct GuardianSafe.SafeTx safeTx, struct GuardianSafe.SafeMetaTxParams params) public view returns (struct EngineBlox.MetaTransaction)
```



**Parameters:**
- `` (): The Safe transaction parameters
- `` (): Meta transaction parameters

**Returns:**
- The unsigned meta-transaction


---

### generateUnsignedSafeMetaTxForExisting

```solidity
function generateUnsignedSafeMetaTxForExisting(uint256 txId, struct GuardianSafe.SafeMetaTxParams params, bool isApproval) public view returns (struct EngineBlox.MetaTransaction)
```



**Parameters:**
- `` (): The ID of the existing transaction
- `` (): Meta transaction parameters
- `` (): Whether this is for approval (true) or cancellation (false)

**Returns:**
- The unsigned meta-transaction


---

### createTransactionExecutionParams

```solidity
function createTransactionExecutionParams(struct GuardianSafe.SafeTx safeTx) public pure returns (bytes)
```



**Parameters:**
- `` (): The Safe transaction parameters

**Returns:**
- The execution params bytes


---

### checkTransaction

```solidity
function checkTransaction(address to, uint256 value, bytes data, enum ITransactionGuard.Operation operation, uint256 safeTxGas, uint256 baseGas, uint256 gasPrice, address gasToken, address payable refundReceiver, bytes signatures, address msgSender) external nonpayable
```

The live transaction (all Safe call fields, signatures, and `msgSender`) must hash to
     `approvedSafeTxHash`, set by `executeTransaction`. The binding is consumed on admit, so any further
     `execTransaction` in the same window (nested from the call target, or a replay of the same fields) is
     rejected. Only the bound Safe may call this hook. Installing this contract as the guard
     (`setGuard(address(this))`) stays allowed without a binding only while no governed execution window is
     open (initial setup path); inside the window it must match the binding like any other transaction.
     The binding is a GuardianSafe-local identity, not Safe's EIP-712 safeTxHash (no Safe nonce/domain).




---

### checkAfterExecution

```solidity
function checkAfterExecution(bytes32 , bool ) external nonpayable
```

Only the bound Safe may call this hook.




---

### _validateDelegation

```solidity
function _validateDelegation() internal view
```

Reverts if delegated calls are not enabled




---


## Events

### TransactionRequested

```solidity
event TransactionRequested(struct GuardianSafe.SafeTx safeTx)
```




---

### TransactionExecuted

```solidity
event TransactionExecuted(bytes32 operationType, bytes executionData)
```




---

### TransactionCancelled

```solidity
event TransactionCancelled(uint256 txId)
```




---

### DelegatedCallStatusChanged

```solidity
event DelegatedCallStatusChanged(bool enabled)
```




---


## Structs


## Enums


