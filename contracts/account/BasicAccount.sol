// SPDX-License-Identifier: MPL-2.0
pragma solidity 0.8.35;

import "../core/pattern/Account.sol";
import "../core/lib/EngineBlox.sol";
import "../core/lib/utils/SharedValidation.sol";

/**
 * @title BasicAccount
 * @dev Canonical account on the Account pattern (GuardController + RuntimeRBAC + SecureOwnable).
 *
 * Timelock bounds (enforced on `initialize` and every timelock update):
 * - `MIN_TIME_LOCK_PERIOD` = 1 day
 * - `MAX_TIME_LOCK_PERIOD` = 90 days
 *
 * Attached payment is not supported. Overrides:
 * 1. `_requestTransactionWithPayment` reverts (`NotSupported`).
 * 2. `_requestAndApproveTransaction` requires empty `PaymentDetails`.
 * 3. `_addTargetToWhitelist` rejects `ATTACHED_PAYMENT_RECIPIENT` targets (removal still allowed).
 *    `ERC20_TRANSFER` whitelist writes are unchanged. Payment-related schemas stay registered
 *    for Account compatibility.
 *
 * Constructor disables initializers — use only as a clone source (`BasicFactory.cloneBlox`).
 * Outside the Nethermind core audit scope; see `contracts/core/AUDIT.md`.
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

    // ============ ATTACHED PAYMENT DISABLED ============

    /// @dev Rejects delayed requests that attach payment details.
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

    /// @dev Requires empty payment on every meta request-and-approve path.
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

    /// @dev Rejects whitelist adds for attached-payment recipients; other selectors pass through.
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
