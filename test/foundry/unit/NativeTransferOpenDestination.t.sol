// SPDX-License-Identifier: MPL-2.0
pragma solidity 0.8.35;

import "../CommonBase.sol";
import "../../../contracts/core/lib/EngineBlox.sol";
import "../../../contracts/core/lib/utils/SharedValidation.sol";
import "../helpers/PaymentTestHelper.sol";

/// @dev Unit tests: native-transfer destinations are open (no Guard whitelist), ADD under
///      `NATIVE_TRANSFER_SELECTOR` is refused, REMOVE still clears stale rows, and the
///      attached-payment recipient / ERC-20 token whitelists are unchanged.
contract NativeTransferOpenDestinationTest is CommonBase {
    PaymentTestHelper public paymentHelper;

    bytes32 internal constant NATIVE_OP = keccak256("NATIVE_TRANSFER");
    address internal constant PAYEE = address(0xBEEF);
    address internal constant OTHER_PAYEE = address(0xCAFE);

    function setUp() public override {
        super.setUp();
        paymentHelper = new PaymentTestHelper();
        vm.prank(owner);
        paymentHelper.initialize(owner, broadcaster, recovery, DEFAULT_TIMELOCK_PERIOD, address(0));
        vm.deal(address(paymentHelper), 100 ether);
    }

    function _nativeTargets() internal returns (address[] memory) {
        vm.prank(owner);
        return paymentHelper.getFunctionWhitelistTargets(EngineBlox.NATIVE_TRANSFER_SELECTOR);
    }

    function _requestNative(address payee, uint256 value) internal returns (uint256 txId) {
        vm.prank(owner);
        txId = paymentHelper.requestTransaction(owner, payee, value, 0, NATIVE_OP, EngineBlox.NATIVE_TRANSFER_SELECTOR, "");
    }

    function _status(uint256 txId) internal returns (uint8) {
        vm.prank(owner);
        return uint8(paymentHelper.getTransaction(txId).status);
    }

    function _approve(uint256 txId) internal {
        vm.warp(block.timestamp + DEFAULT_TIMELOCK_PERIOD + 1);
        vm.prank(owner);
        paymentHelper.approveTransaction(txId);
    }

    // ------------------------------------------------------------------
    // Open native destinations
    // ------------------------------------------------------------------

    function test_NativeTransfer_SucceedsWithoutDestinationList() public {
        assertEq(_nativeTargets().length, 0, "no native destination list");

        uint256 before = PAYEE.balance;
        uint256 txId = _requestNative(PAYEE, 1 ether);
        assertEq(_status(txId), uint8(EngineBlox.TxStatus.PENDING));

        _approve(txId);

        assertEq(_status(txId), uint8(EngineBlox.TxStatus.COMPLETED));
        assertEq(PAYEE.balance - before, 1 ether, "payee received value");
    }

    function testFuzz_NativeTransfer_AnyNonZeroDestinationAccepted(address payee) public {
        vm.assume(payee != address(0));
        uint256 txId = _requestNative(payee, 0);
        assertEq(_status(txId), uint8(EngineBlox.TxStatus.PENDING));
    }

    function test_NativeTransfer_ZeroDestinationStillReverts() public {
        vm.prank(owner);
        vm.expectRevert(abi.encodeWithSelector(SharedValidation.InvalidAddress.selector, address(0)));
        paymentHelper.requestTransaction(owner, address(0), 1 ether, 0, NATIVE_OP, EngineBlox.NATIVE_TRANSFER_SELECTOR, "");
    }

    // ------------------------------------------------------------------
    // ADD refused for native-transfer selector
    // ------------------------------------------------------------------

    function test_RevertWhen_AddNativeDestination() public {
        vm.prank(owner);
        vm.expectRevert(SharedValidation.NotSupported.selector);
        paymentHelper.whitelistTargetForTesting(PAYEE, EngineBlox.NATIVE_TRANSFER_SELECTOR);
        assertEq(_nativeTargets().length, 0, "no row written");
    }

    function test_RevertWhen_AddNativeDestination_Self() public {
        vm.prank(owner);
        vm.expectRevert(SharedValidation.NotSupported.selector);
        paymentHelper.whitelistTargetForTesting(address(paymentHelper), EngineBlox.NATIVE_TRANSFER_SELECTOR);
    }

    // ------------------------------------------------------------------
    // Stale rows: remove allowed; execution still open
    // ------------------------------------------------------------------

    function test_StaleNativeRow_RemoveAllowed() public {
        vm.prank(owner);
        paymentHelper.seedWhitelistRowForTesting(PAYEE, EngineBlox.NATIVE_TRANSFER_SELECTOR);
        assertEq(_nativeTargets().length, 1, "stale row present");

        vm.prank(owner);
        paymentHelper.removeTargetFromWhitelistForTesting(PAYEE, EngineBlox.NATIVE_TRANSFER_SELECTOR);
        assertEq(_nativeTargets().length, 0, "stale row cleared");
    }

    function test_StaleNativeRow_IgnoredByExecution() public {
        // A stale row for PAYEE does not turn the native path into an allow-list.
        vm.prank(owner);
        paymentHelper.seedWhitelistRowForTesting(PAYEE, EngineBlox.NATIVE_TRANSFER_SELECTOR);

        uint256 before = OTHER_PAYEE.balance;
        uint256 txId = _requestNative(OTHER_PAYEE, 1 ether);
        _approve(txId);
        assertEq(_status(txId), uint8(EngineBlox.TxStatus.COMPLETED));
        assertEq(OTHER_PAYEE.balance - before, 1 ether);
    }

    function test_NativeTransfer_ApproveSucceedsAfterStaleRowRemoved() public {
        // Pending native tx stays executable when its destination row is removed (open path).
        vm.prank(owner);
        paymentHelper.seedWhitelistRowForTesting(PAYEE, EngineBlox.NATIVE_TRANSFER_SELECTOR);
        uint256 txId = _requestNative(PAYEE, 1 ether);

        vm.prank(owner);
        paymentHelper.removeTargetFromWhitelistForTesting(PAYEE, EngineBlox.NATIVE_TRANSFER_SELECTOR);

        _approve(txId);
        assertEq(_status(txId), uint8(EngineBlox.TxStatus.COMPLETED));
    }

    // ------------------------------------------------------------------
    // Attached-payment recipient and ERC-20 token lists unchanged
    // ------------------------------------------------------------------

    function test_AttachedPaymentRecipient_StillGated() public {
        EngineBlox.PaymentDetails memory payment = EngineBlox.PaymentDetails({
            recipient: PAYEE,
            nativeTokenAmount: 1 ether,
            erc20TokenAddress: address(0),
            erc20TokenAmount: 0
        });
        vm.prank(owner);
        vm.expectRevert(
            abi.encodeWithSelector(
                SharedValidation.TargetNotWhitelisted.selector, PAYEE, EngineBlox.ATTACHED_PAYMENT_RECIPIENT_SELECTOR
            )
        );
        paymentHelper.requestTransactionWithPayment(
            owner, address(paymentHelper), 0, 0, NATIVE_OP, EngineBlox.NATIVE_TRANSFER_SELECTOR, "", payment
        );
    }

    function test_AttachedPaymentRecipient_AddStillAllowed() public {
        vm.prank(owner);
        paymentHelper.whitelistTargetForTesting(PAYEE, EngineBlox.ATTACHED_PAYMENT_RECIPIENT_SELECTOR);
        vm.prank(owner);
        address[] memory listed = paymentHelper.getFunctionWhitelistTargets(EngineBlox.ATTACHED_PAYMENT_RECIPIENT_SELECTOR);
        assertEq(listed.length, 1);
        assertEq(listed[0], PAYEE);
    }

    function test_Erc20Token_StillGated() public {
        address token = address(0x70CE);
        vm.prank(owner);
        paymentHelper.whitelistTargetForTesting(PAYEE, EngineBlox.ATTACHED_PAYMENT_RECIPIENT_SELECTOR);

        EngineBlox.PaymentDetails memory payment = EngineBlox.PaymentDetails({
            recipient: PAYEE,
            nativeTokenAmount: 0,
            erc20TokenAddress: token,
            erc20TokenAmount: 1
        });
        vm.prank(owner);
        vm.expectRevert(
            abi.encodeWithSelector(SharedValidation.TargetNotWhitelisted.selector, token, EngineBlox.ERC20_TRANSFER_SELECTOR)
        );
        paymentHelper.requestTransactionWithPayment(
            owner, address(paymentHelper), 0, 0, NATIVE_OP, EngineBlox.NATIVE_TRANSFER_SELECTOR, "", payment
        );
    }

    function test_Erc20Token_AddStillAllowed() public {
        address token = address(0x70CE);
        vm.prank(owner);
        paymentHelper.whitelistTargetForTesting(token, EngineBlox.ERC20_TRANSFER_SELECTOR);
        vm.prank(owner);
        address[] memory listed = paymentHelper.getFunctionWhitelistTargets(EngineBlox.ERC20_TRANSFER_SELECTOR);
        assertEq(listed.length, 1);
        assertEq(listed[0], token);
    }
}
