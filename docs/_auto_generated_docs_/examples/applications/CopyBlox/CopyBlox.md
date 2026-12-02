# Solidity API

# CopyBlox

Teaching sample under contracts/examples/ — not a ready product; do not use on live networks.
Example open factory: clone any `IBaseStateMachine` and initialize it in one call.

This contract provides functionality to:
- Clone any blox contract using EIP-1167 minimal proxy pattern
- Initialize the cloned contract with caller-provided owner, broadcaster, recovery, and timelock
- Centralize events from clones by setting eventForwarder to CopyBlox address
- Implement IEventForwarder to receive and forward events from all clones
- Ensure all clones implement at least IBaseStateMachine interface
- Enumerate the clones created for a given initial owner (`clonesOf`)

## Intended use (developers / testing only)

CopyBlox is an **example application** under `contracts/examples/applications/`. It is
**not** core protocol, **not** covered by the Nethermind core audit, and **must not** be
used as a production mint. Production integrators use **BasicFactory → BasicAccount**
(`contracts/factory/`, CreateX catalog). CopyBlox has no official deployment and no
TypeScript SDK client; developers who need it compile and deploy their own copy.

The open mint is deliberate for developer work: a caller may name **any** `initialOwner`
(mint for another entity), choose **recovery** and **broadcaster**, and pair with
templates such as `TestAccount` that allow a **1-second** time-lock floor. BasicFactory
is intentionally more restrictive (self-owner mint, pinned BasicAccount, 1-day floor).
Do not "fix" CopyBlox into that model; document and accept the trust trade-offs below.

## Known risks and limitations (accepted)

- **Permissionless provisioning.** Anyone may call `cloneBlox`. There is no
  `msg.sender == initialOwner` check. A third party can index a clone under an address
  they do not control and set recovery to an address they do control.
- **Recovery is powerful.** On SecureOwnable-based clones, the recovery role can drive
  ownership transfer. Only pass recovery addresses you trust for that clone.
- **Index is not custody.** `clonesOf(initialOwner)` / `BloxCloned` list clones *created
  for* that owner argument. They do not prove the named party requested or funded the
  clone. Never treat the index alone as "my accounts"; verify `owner()`, roles, and
  recovery on-chain before sending value.
- **Short timelock.** Pairing with TestAccount (1-second floor) is for lab loops, not
  production security assumptions.

The clone + owner-index + event-forwarding API stays additive for already-deployed
factories; storage layout is preserved. CopyBlox must not move into `contracts/core`.

A CopyBlox instance is deliberately **not** an account. It answers ERC-165
`IBaseStateMachine` (it inherits `BaseStateMachine`) but it never answers
`ISecureOwnable`, and while it is left uninitialized `owner()` reverts and
`initialized()` is false. Integrators must therefore gate "is this an account I can
load?" on `getCode` + `owner()` + `initialized()` + ERC-165 `ISecureOwnable`, never
on `IBaseStateMachine` alone, or they will adopt the factory as an account.
See the SDK helper `isAccount` and `docs/account-pattern.md`.

## Gas

`cloneBlox` against the `TestAccount` template costs ~16.2 M gas, against a public
per-transaction cap of 2^24 = 16,777,216 (EIP-7825). Send it with an explicit gas
limit at the cap, never with a bare estimate. See `docs/getting-started.md`.




## Functions

### initialize

```solidity
function initialize(address initialOwner, address broadcaster, address recovery, uint256 timeLockPeriodSec, address eventForwarder) public nonpayable
```



**Parameters:**
- `` (): The initial owner address
- `` (): The broadcaster address
- `` (): The recovery address
- `` (): The timelock period in seconds
- `` (): The event forwarder address (optional)



---

### cloneBlox

```solidity
function cloneBlox(address bloxAddress, address initialOwner, address broadcaster, address recovery, uint256 timeLockPeriodSec) external nonpayable returns (address)
```

Developer / test path only. Does **not** require `msg.sender == initialOwner`.
     Caller chooses recovery and timelock; see contract-level known risks. Production
     mint is BasicFactory (self-owner). Event forwarder is this CopyBlox.

**Parameters:**
- `` (): The address of the blox contract to clone
- `` (): The initial owner address for the cloned blox (need not be caller)
- `` (): The broadcaster address for the cloned blox
- `` (): The recovery address for the cloned blox (trusted; can move ownership)
- `` (): The timelock period in seconds for the cloned blox

**Returns:**
- The address of the newly cloned blox contract


---

### _validateBloxImplementation

```solidity
function _validateBloxImplementation(address bloxAddress) internal view
```

Validates that an address is not zero, not this contract, has code, and implements IBaseStateMachine.




---

### getCloneCount

```solidity
function getCloneCount() external view returns (uint256)
```




**Returns:**
- The total number of clones created by this CopyBlox instance


---

### getCloneAtIndex

```solidity
function getCloneAtIndex(uint256 index) external view returns (address)
```



**Parameters:**
- `` (): The index of the clone to retrieve

**Returns:**
- The clone address at the specified index


---

### isClone

```solidity
function isClone(address cloneAddress) external view returns (bool)
```



**Parameters:**
- `` (): The address to check

**Returns:**
- True if the address is a clone, false otherwise


---

### clonesOf

```solidity
function clonesOf(address initialOwner) external view returns (address[])
```

Returns all of them, not only the most recent one: an owner may hold several
     accounts, and picking "the latest `BloxCloned` log" silently strands the rest.
     The key is the owner the clone was initialized with; verify `owner()` on an
     entry before treating it as currently owned.

**Parameters:**
- `` (): The initial owner to look up

**Returns:**
- The clone addresses created for that owner, in creation order


---

### clonesOfCount

```solidity
function clonesOfCount(address initialOwner) external view returns (uint256)
```



**Parameters:**
- `` (): The initial owner to look up

**Returns:**
- The number of clones created for that owner


---

### cloneOfOwnerAt

```solidity
function cloneOfOwnerAt(address initialOwner, uint256 index) external view returns (address)
```

Reverts on an out-of-range index, matching `getCloneAtIndex`.

**Parameters:**
- `` (): The initial owner to look up
- `` (): The index into that owner&#x27;s clone list (creation order)

**Returns:**
- The clone address at the specified index


---

### forwardTxEvent

```solidity
function forwardTxEvent(uint256 txId, bytes4 functionSelector, enum EngineBlox.TxStatus status, address requester, address target, bytes32 operationType, bytes32 resultHash) external nonpayable
```

This function is called by clones to forward their events to CopyBlox
Only clones created by this CopyBlox can forward events

**Parameters:**
- `` (): The transaction ID
- `` (): The function selector for the event (bytes4)
- `` (): The transaction status
- `` (): The address of the requester
- `` (): The target contract address
- `` (): The type of operation



---

### fallback

```solidity
function fallback() external payable
```

Fallback function to reject accidental calls




---

### receive

```solidity
function receive() external payable
```






---


## Events

### BloxCloned

```solidity
event BloxCloned(address original, address clone, address initialOwner, uint256 cloneNumber)
```

Event emitted when a blox is cloned

**Parameters:**
- `` (): The address of the original blox contract
- `` (): The address of the cloned blox contract
- `` (): The initial owner of the cloned blox
- `` (): The sequential number of this clone

---

### CloneEventForwarded

```solidity
event CloneEventForwarded(address cloneAddress, uint256 txId, bytes4 functionSelector, enum EngineBlox.TxStatus status, address requester, address target, bytes32 operationType, bytes32 resultHash)
```

Event emitted when a transaction event is forwarded from a clone

**Parameters:**
- `` (): The address of the clone that emitted the event
- `` (): The transaction ID
- `` (): The function selector for the event
- `` (): The transaction status
- `` (): The address of the requester
- `` (): The target contract address
- `` (): The type of operation

---


## Structs


## Enums


