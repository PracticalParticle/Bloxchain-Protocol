# Solidity API

# BasicFactory

Canonical minter: clones exactly one implementation, pinned in the constructor.

## One blox, fixed for good

The constructor vets and stores one already-deployed implementation as an `immutable`.
The pin must answer ERC-165 `IBaseStateMachine`. That check runs once, at deployment.
Neither mint has an implementation argument, so there is no way to mint anything else from
this factory. There is no owner, no role, no timelock and no whitelist to change.
A new template means a new factory. `BasicAccount` is the intended canonical pin; the
1-day floor is enforced by that account, not by this factory.

## Two mint paths, one sequence

- `cloneBlox` (nonce, `CREATE`): every call lands on a new address.
- `cloneBloxDeterministic` (`CREATE2`): the address is fixed by the minter, the owner, an
  `index` and a user `salt`. `predictClone` returns it before the mint.

Both are permissionless **for the caller's own account** and follow the CopyBlox sequence:
self-owner check, EIP-1167 clone, record the clone,
`initialize(address,address,address,uint256,address)` in the same transaction with this
factory as the clone's event forwarder, then `BloxCloned`. A failed initialize reverts the
whole mint, code and lineage. The only lineage record is whether this factory minted that
address, by either path.

## Self-owner mint

Both mints revert `RestrictedOwner(msg.sender, initialOwner)` unless
`initialOwner == msg.sender`. Anyone may mint, but only for themselves: this pin cannot
name a third party as owner while the minter keeps a helper role. Broadcaster and recovery
stay caller-chosen and may be other wallets. Minting for another owner is a valid pattern
for other factories; it is not available on this one. Relayed or sponsored mints therefore
need the owner to be the sending account (for example a smart account that sends the call).

## Deterministic address

The `CREATE2` salt is `keccak256(abi.encode(minter, initialOwner, index, salt))`, where
`minter` is `msg.sender` on the write path and `deployer` on `predictClone`. Nothing else
goes in the hash: no broadcaster, recovery or timelock (those are `initialize` arguments
only), no `block.chainid`, no factory address (the factory is already the `CREATE2`
deployer), and no version tag. A different formula needs a different factory.

The cross-chain key is the **minter**. Because a successful mint needs
`msg.sender == initialOwner`, the minter and the owner are the same account,
so in practice the address is owner-keyed; the formula still hashes both. The same owner
repeating the same index and salt gets the same clone address on every chain where this
factory and its pinned implementation sit at the same addresses (this contract does not
arrange that). A relayer or a different wallet cannot mint for that owner, and a per-chain
smart-account owner derives a different address. The broadcaster, recovery and timelock at
that address may differ per chain unless the minter passes the same values. Default
convention: `salt = bytes32(0)` and `index = 0, 1, 2, ...` per owner.

## Lineage claim (what `isClone` means)

`isClone(a)` is true when `a` was minted **by this factory**. That is the whole claim. It
does **not** mean every copy of the implementation on the chain came from this factory:
anyone can still deploy, clone, or proxy the same implementation by another path (including
`CopyBlox`), and those copies are not `isClone` here. Integrators that need "official"
lineage must check `isClone` on the declared factory address, not the implementation's
bytecode.

## Not an account

This factory does not inherit `BaseStateMachine` or `Account`. It answers ERC-165
`IEventForwarder` only, never `ISecureOwnable`, and it has no `owner()`. The SDK account
gate therefore rejects it at the owner check.

## Gas

Per-mint cost is the implementation's `initialize` (Account pattern) plus the clone and
one lineage write; the deterministic path adds one salt hash and the `CREATE2` address
check. On networks that enforce the EIP-7825 per-transaction cap (2^24 = 16,777,216),
both fit under it against `BasicAccount`; `test/foundry/unit/BasicFactory.t.sol` records
the numbers. Networks that reprice gas or raise the per-transaction limit can need far more
(one testnet measures ~76.7M). Send either mint with the network's explicit limit from
`official-deployed-addresses.json` (`gas.BasicFactory.sendWithGasLimit`, or `16777216`
where the network publishes none), never a bare estimate. See `docs/getting-started.md`.

## Status

Source for a future mainnet declaration. No official deployment is declared, and this
contract is not covered by the Nethermind core audit (NM_0828).



**Security Contact:** security@particlecs.com

## Functions

### constructor

```solidity
function constructor(address implementation_) public nonpayable
```

Vets the pin once, here. `cloneBlox` clones the stored address and never re-checks it.
     The pin must answer ERC-165 `IBaseStateMachine`. A failed call, a short answer, or a
     false answer reverts `InvalidOperation`. The probe is a low-level `staticcall` that
     must return a full 32-byte word, so an address without code (including zero) fails
     the same way: a call to it succeeds with no return data. This is not a bytecode proof.
     The mint still calls `initialize(address,address,address,uint256,address)`.

**Parameters:**
- `` (): The blox to pin. It must already be deployed.



---

### supportsInterface

```solidity
function supportsInterface(bytes4 interfaceId) public view returns (bool)
```

See {IERC165-supportsInterface}. Answers `IEventForwarder` and `IERC165`; never an
     account interface.




---

### cloneBlox

```solidity
function cloneBlox(address initialOwner, address broadcaster, address recovery, uint256 timeLockPeriodSec) external nonpayable returns (address)
```

Reverts `RestrictedOwner(msg.sender, initialOwner)` unless the caller is the owner.
     Nonce path (`CREATE`): each call yields a new address. Registration happens before
     initialize so the clone can forward events during its own initialize; a failed
     initialize reverts the registration. Send with the network's catalog gas limit
     (`sendWithGasLimit`; `16777216` where none is published).

**Parameters:**
- `` (): The initial owner address for the clone; must be &#x60;msg.sender&#x60;
- `` (): The broadcaster address for the clone (may be a helper wallet)
- `` (): The recovery address for the clone (may be a helper wallet)
- `` (): The timelock period in seconds (&#x60;BasicAccount&#x60; accepts 1 day to 90 days)

**Returns:**
- The address of the new clone


---

### cloneBloxDeterministic

```solidity
function cloneBloxDeterministic(address initialOwner, address broadcaster, address recovery, uint256 timeLockPeriodSec, uint256 index, bytes32 salt) external nonpayable returns (address)
```

`CREATE2` path. Reverts `RestrictedOwner(msg.sender, initialOwner)` unless the caller
     is the owner. The address binds `msg.sender`, so a different sender (relayer, other
     wallet) derives a different address. Reverts `ItemAlreadyExists` when the address
     already holds code (a repeat on this chain). A failed initialize reverts the code and
     the lineage, so the address stays free. Send with the network's catalog gas limit
     (`sendWithGasLimit`; `16777216` where none is published).

**Parameters:**
- `` (): The initial owner address for the clone (part of the address); must be &#x60;msg.sender&#x60;
- `` (): The broadcaster address for the clone (not part of the address; may be a helper)
- `` (): The recovery address for the clone (not part of the address; may be a helper)
- `` (): The timelock period in seconds (not part of the address;
       &#x60;BasicAccount&#x60; accepts 1 day to 90 days)
- `` (): Caller-chosen slot, so one minter and owner can hold many clones (default 0, 1, 2, ...)
- `` (): Caller-chosen salt (default &#x60;bytes32(0)&#x60;)

**Returns:**
- The new clone; equals &#x60;predictClone(msg.sender, initialOwner, index, salt)&#x60;


---

### isClone

```solidity
function isClone(address cloneAddress) external view returns (bool)
```

Lineage of this factory only; see the contract-level lineage claim.




---

### predictClone

```solidity
function predictClone(address deployer, address initialOwner, uint256 index, bytes32 salt) external view returns (address)
```

For a mint that can succeed, `deployer` must equal `initialOwner`;
     any other pair predicts an address the write path will never mint, because the mint
     reverts `RestrictedOwner`. The view still takes both so the salt formula is unchanged.
     Broadcaster, recovery and timelock do not affect the address. Independent of
     `block.chainid`; matches another chain only when this factory and the pinned
     implementation sit at the same addresses there. Does not say whether the address is
     already minted; check `isClone`.

**Parameters:**
- `` (): The account that will send the mint (&#x60;msg.sender&#x60; on the write path)
- `` (): The initial owner the mint will pass
- `` (): The index the mint will pass
- `` (): The salt the mint will pass



---

### forwardTxEvent

```solidity
function forwardTxEvent(uint256 txId, bytes4 functionSelector, enum EngineBlox.TxStatus status, address requester, address target, bytes32 operationType, bytes32 resultHash) external nonpayable
```

Only clones in `isClone` may call. The factory has no downstream forwarder of its
     own, so the event ends here.




---


## Events

### BloxCloned

```solidity
event BloxCloned(address original, address clone, address initialOwner)
```




---

### CloneEventForwarded

```solidity
event CloneEventForwarded(address cloneAddress, uint256 txId, bytes4 functionSelector, enum EngineBlox.TxStatus status, address requester, address target, bytes32 operationType, bytes32 resultHash)
```




---


## Structs


## Enums


