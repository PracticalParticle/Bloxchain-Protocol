# Solidity API

# PayBloxDefinitions

Library containing predefined definitions for PayBlox initialization
This library holds static data that can be used to initialize PayBlox contracts
without increasing the main contract size

This library implements the IDefinition interface from EngineBlox
and provides a direct initialization function for PayBlox contracts

Handler / execution graph (dual-permission model, mirrors SecureOwnableDefinitions):
- Handler selectors (`requestWithPayment`, `approvePaymentAfterDelay`, `cancelPayment`) point at the
  execution selector `EngineBlox.NATIVE_TRANSFER_SELECTOR`.
- `NATIVE_TRANSFER_SELECTOR` is registered as an execution schema (self-reference), mirroring
  GuardControllerDefinitions, and OWNER_ROLE is granted request/approve/cancel on it so EngineBlox's
  execution-side permission check passes for each time-delay step.

Attached payment policy keys:
- `ATTACHED_PAYMENT_RECIPIENT_SELECTOR` and `ERC20_TRANSFER_SELECTOR` are registered so EngineBlox's attached-payment
  whitelist policy can be evaluated. No role is granted actions on them; they are whitelist keys only.
- Recipients (and ERC20 token contracts) must be whitelisted by the owner before a payment can be requested.
  An empty whitelist denies every payout by design.




## Functions

### getFunctionSchemas

```solidity
function getFunctionSchemas() public pure returns (struct EngineBlox.FunctionSchema[])
```

Returns predefined function schemas


**Returns:**
- Array of function schema definitions


---

### getRolePermissions

```solidity
function getRolePermissions() public pure returns (struct IDefinition.RolePermission)
```

Returns predefined role hashes and their corresponding function permissions


**Returns:**
- RolePermission struct containing roleHashes and functionPermissions arrays


---

### supportsInterface

```solidity
function supportsInterface(bytes4 interfaceId) external pure returns (bool)
```

ERC165: report support for IDefinition when this library is used at an address




---


## Events


## Structs


## Enums


