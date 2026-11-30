// SPDX-License-Identifier: MPL-2.0
pragma solidity 0.8.35;

import "../core/pattern/Account.sol";
import "../core/lib/EngineBlox.sol";
import "../core/lib/utils/SharedValidation.sol";

/**
 * @title BasicAccount
 * @dev Canonical account implementation built on the Account pattern
 *      (GuardController + RuntimeRBAC + SecureOwnable).
 *
 * This is the source intended for a future mainnet declaration. It is the same engine as the
 * `TestAccount` teaching template under `contracts/examples/templates/`, with production
 * timelock bounds:
 * - `MIN_TIME_LOCK_PERIOD` = 1 day (TestAccount allows 1 second)
 * - `MAX_TIME_LOCK_PERIOD` = 90 days
 *
 * Both bounds are enforced on `initialize` and on every timelock update.
 *
 * **Attached payment (SPEC-2026-0199 / EXP-2026-0150):** this account **fail-closes** the
 * attached-payment rail via three `BaseStateMachine` overrides. Soft-off (no default OWNER
 * grant for `executeWithPayment`) is **not** this SKU — once a payee is listed, meta
 * request-and-approve paths can attach payouts on an unfenced Account. Here:
 * 1. `_requestTransactionWithPayment` reverts `NotSupported` (closes `executeWithPayment`;
 *    that entrypoint is not virtual on GuardController).
 * 2. `_requestAndApproveTransaction` requires empty `PaymentDetails` (closes meta payouts on
 *    `requestAndApproveExecution` and SecureOwnable timelock/recovery R&A).
 * 3. `_addTargetToWhitelist` refuses `ATTACHED_PAYMENT_RECIPIENT` only; remove stays open;
 *    `NATIVE_TRANSFER` / `ERC20_TRANSFER` whitelist writes stay open. Payment schemas stay
 *    registered. PayBlox (examples) remains the enable twin.
 *
 * The constructor disables initializers, so the deployed implementation can never be
 * initialized or taken over. Use it only as a clone source: `BasicFactory.cloneBlox` creates
 * an EIP-1167 clone (which copies runtime code, not storage) and initializes it in the same
 * transaction.
 *
 * This contract is not covered by the Nethermind core audit (NM_0828). No official deployment
 * of it is declared.
 *
 * @custom:security-contact security@particlecs.com
 */
contract BasicAccount is Account {
    /// @notice Minimum timelock period in seconds (1 day)
    uint256 public constant MIN_TIME_LOCK_PERIOD = 1 days;

    /// @notice Maximum timelock period in seconds (90 days)
    uint256 public constant MAX_TIME_LOCK_PERIOD = 90 days;

    /// @custom:oz-upgrades-unsafe-allow constructor
    constructor() {
        _disableInitializers();
    }

    /**
     * @notice Initializer for BasicAccount (top-level; sets initializing flag then delegates to Account).
     * @param initialOwner The initial owner address
     * @param broadcaster The broadcaster address
     * @param recovery The recovery address
     * @param timeLockPeriodSec The timelock period in seconds (1 day to 90 days inclusive)
     * @param eventForwarder The event forwarder address (optional)
     */
    function initialize(
        address initialOwner,
        address broadcaster,
        address recovery,
        uint256 timeLockPeriodSec,
        address eventForwarder
    ) public virtual override initializer {
        _validateTimeLockBounds(timeLockPeriodSec);
        Account.initialize(initialOwner, broadcaster, recovery, timeLockPeriodSec, eventForwarder);
    }

    // ============ ATTACHED-PAYMENT FENCE (SPEC-2026-0199) ============

    /// @dev Fence (a): delayed payment request door is closed outright.
    function _requestTransactionWithPayment(
        address,
        address,
        uint256,
        uint256,
        bytes32,
        bytes4,
        bytes memory,
        EngineBlox.PaymentDetails memory
    ) internal virtual override returns (EngineBlox.TxRecord memory) {
        revert SharedValidation.NotSupported();
    }

    /// @dev Fence (b): every meta request-and-approve must carry an empty payment.
    function _requestAndApproveTransaction(
        EngineBlox.MetaTransaction memory metaTx
    ) internal virtual override returns (EngineBlox.TxRecord memory) {
        SharedValidation.validateEmptyPayment(
            metaTx.txRecord.payment.recipient,
            metaTx.txRecord.payment.nativeTokenAmount,
            metaTx.txRecord.payment.erc20TokenAddress,
            metaTx.txRecord.payment.erc20TokenAmount
        );
        return super._requestAndApproveTransaction(metaTx);
    }

    /// @dev Fence (c): no attached-payment recipient can be listed. Other selectors pass through.
    function _addTargetToWhitelist(bytes4 functionSelector, address target) internal virtual override {
        if (functionSelector == EngineBlox.ATTACHED_PAYMENT_RECIPIENT_SELECTOR) {
            revert SharedValidation.NotSupported();
        }
        super._addTargetToWhitelist(functionSelector, target);
    }

    // ============ TIMELOCK BOUNDS ============

    /**
     * @dev Internal function to update the timelock period with validation
     * @param newTimeLockPeriodSec The new timelock period in seconds
     */
    function _updateTimeLockPeriod(uint256 newTimeLockPeriodSec) internal virtual override {
        _validateTimeLockBounds(newTimeLockPeriodSec);
        super._updateTimeLockPeriod(newTimeLockPeriodSec);
    }

    /**
     * @dev Reverts with `InvalidTimeLockPeriod` outside [MIN_TIME_LOCK_PERIOD, MAX_TIME_LOCK_PERIOD].
     */
    function _validateTimeLockBounds(uint256 timeLockPeriodSec) internal pure {
        if (timeLockPeriodSec < MIN_TIME_LOCK_PERIOD || timeLockPeriodSec > MAX_TIME_LOCK_PERIOD) {
            revert SharedValidation.InvalidTimeLockPeriod(timeLockPeriodSec);
        }
    }
}
