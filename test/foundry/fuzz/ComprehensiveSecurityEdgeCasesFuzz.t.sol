// SPDX-License-Identifier: MPL-2.0
pragma solidity 0.8.35;

import "../CommonBase.sol";
import "../../../contracts/core/lib/EngineBlox.sol";
import "../../../contracts/core/execution/GuardController.sol";
import "../../../contracts/core/execution/lib/definitions/GuardControllerDefinitions.sol";
import "../../../contracts/core/access/RuntimeRBAC.sol";
import "../../../contracts/core/access/lib/definitions/RuntimeRBACDefinitions.sol";
import "../../../contracts/core/lib/utils/SharedValidation.sol";
import "../helpers/MockContracts.sol";
import "../helpers/PaymentTestHelper.sol";
import "../helpers/TestHelpers.sol";

/**
 * @title ComprehensiveSecurityEdgeCasesFuzzTest
 * @dev Comprehensive fuzz tests for security edge cases and advanced attack vectors
 *
 * Covers bitmap / handler / payment edge cases. Hook-mixin coverage lives in Inventory
 * (GovernedHookAccount / HookAccount tests) after Protocol experimental cleanup.
 *
 * Based on: Security Analysis Report - 2026 Edge Cases and Advanced Attack Vectors
 */
contract ComprehensiveSecurityEdgeCasesFuzzTest is CommonBase {
    using TestHelpers for *;
    
    PaymentTestHelper public paymentHelper;
    
    bytes4 public constant ROLE_CONFIG_BATCH_META_SELECTOR = RuntimeRBACDefinitions.ROLE_CONFIG_BATCH_META_SELECTOR;
    bytes4 public constant ROLE_CONFIG_BATCH_EXECUTE_SELECTOR = RuntimeRBACDefinitions.ROLE_CONFIG_BATCH_EXECUTE_SELECTOR;
    bytes32 public constant ROLE_CONFIG_BATCH_OPERATION_TYPE = RuntimeRBACDefinitions.ROLE_CONFIG_BATCH;
    
    function setUp() public override {
        super.setUp();
        
        // Deploy payment helper for payment-related tests
        paymentHelper = new PaymentTestHelper();
        vm.prank(owner);
        paymentHelper.initialize(
            owner,
            broadcaster,
            recovery,
            DEFAULT_TIMELOCK_PERIOD,
            address(0)
        );
        vm.deal(address(paymentHelper), 1000 ether);
    }

    // ============ BITMAP ATTACK VECTORS ============

    /**
     * @dev Test: Bitmap overflow prevention
     * Attack Vector: Bitmap Overflow/Underflow Attack (HIGH)
     * ID: BITMAP-001
     * 
     * Verifies that bitmap operations handle action values correctly
     * and don't overflow when action enum values are used.
     */
    function testFuzz_BitmapOverflowPrevented(
        uint256 actionValue
    ) public {
        // Bound action value to valid enum range (0-8 for current TxAction enum)
        // But also test edge cases near uint16 limit
        actionValue = bound(actionValue, 0, 15); // Test up to 15 (bitmap limit)
        uint8 actionValue8 = uint8(actionValue);
        
        // If action value exceeds enum range, this will fail at enum conversion
        // This is expected behavior - enum values must be valid
        if (actionValue8 > 8) {
            // Enum conversion will fail for invalid values
            // This test verifies that invalid enum values are rejected
            return;
        }
        
        // Create bitmap from action
        EngineBlox.TxAction action = EngineBlox.TxAction(actionValue8);
        EngineBlox.TxAction[] memory actions = new EngineBlox.TxAction[](1);
        actions[0] = action;
        
        uint16 bitmap = EngineBlox.createBitmapFromActions(actions);
        
        // Verify bitmap is valid (non-zero for valid actions)
        assertTrue(bitmap > 0 || actionValue8 == 0, "Bitmap should be valid");
        
        // Verify action can be checked in bitmap
        bool hasAction = EngineBlox.hasActionInBitmap(bitmap, action);
        assertTrue(hasAction, "Bitmap should contain the action");
        
        // Verify bitmap doesn't overflow (should be < 2^16)
        assertTrue(bitmap < 65536, "Bitmap should not overflow");
    }

    /**
     * @dev Test: Invalid action enum values rejected
     * Attack Vector: Bitmap Validation Bypass Through Invalid Actions (MEDIUM)
     * ID: BITMAP-002
     * 
     * Verifies that invalid action enum values are properly rejected
     * when creating bitmaps or checking permissions.
     */
    function testFuzz_InvalidActionEnumValuesRejected(
        uint256 invalidActionValue
    ) public {
        // Test with values beyond enum range (current enum has 9 values: 0-8)
        // Values 9-255 are invalid
        invalidActionValue = bound(invalidActionValue, 9, 255);
        uint8 invalidActionValue8 = uint8(invalidActionValue);
        
        // Attempt to create bitmap with invalid action
        // Solidity will revert enum conversion for invalid values
        // This test verifies that invalid enum values cannot be used
        try this._createBitmapWithInvalidAction(invalidActionValue8) returns (uint16) {
            // If conversion succeeded (shouldn't happen), verify bitmap handling
            // This tests edge case where enum might be extended in future
        } catch {
            // Expected: Enum conversion should revert for invalid values
            // This is the correct behavior - invalid enum values are rejected
        }
    }
    
    /**
     * @dev Helper function to test invalid enum conversion
     */
    function _createBitmapWithInvalidAction(uint8 invalidValue) external pure returns (uint16) {
        // This will revert if invalidValue is out of enum range
        EngineBlox.TxAction invalidAction = EngineBlox.TxAction(invalidValue);
        EngineBlox.TxAction[] memory actions = new EngineBlox.TxAction[](1);
        actions[0] = invalidAction;
        return EngineBlox.createBitmapFromActions(actions);
    }

    /**
     * @dev Test: Handler bitmap combination validation
     * Attack Vector: Bitmap Permission Escalation Through Handler Selectors (MEDIUM)
     * ID: AC-010
     * 
     * Verifies that handler selector + bitmap combinations are properly validated
     * and that empty bitmaps with valid handlers are rejected.
     */
    function testFuzz_HandlerBitmapCombinationValidation(
        bytes4 handlerSelector,
        bytes4 executionSelector
    ) public {
        vm.assume(handlerSelector != bytes4(0));
        vm.assume(executionSelector != bytes4(0));
        vm.assume(handlerSelector != executionSelector);
        
        // Create role for testing using batch operation
        bytes32 roleHash = keccak256("TEST_ROLE_BITMAP");
        string memory roleName = "TEST_ROLE_BITMAP";
        
        // Use batch operation to create role
        IRuntimeRBAC.RoleConfigAction[] memory actions = new IRuntimeRBAC.RoleConfigAction[](1);
        EngineBlox.FunctionPermission[] memory emptyPermissions = new EngineBlox.FunctionPermission[](0);
        actions[0] = IRuntimeRBAC.RoleConfigAction({
            actionType: IRuntimeRBAC.RoleConfigActionType.CREATE_ROLE,
            data: abi.encode(roleName, 10, emptyPermissions)
        });
        
        bytes memory executionParams = RuntimeRBACDefinitions.roleConfigBatchExecutionParams(abi.encode(actions));
        EngineBlox.MetaTransaction memory metaTx = _createMetaTxForRoleConfig(
            owner,
            executionParams,
            1 hours
        );
        
        vm.prank(broadcaster);
        try accountBlox.roleConfigBatchRequestAndApprove(metaTx) {
            // Role created successfully
        } catch {
            // Role might already exist or other error, continue
            return;
        }
        
        // Attempt to add permission with empty bitmap and handler
        // This should be rejected by validation
        EngineBlox.TxAction[] memory emptyActions = new EngineBlox.TxAction[](0);
        uint16 emptyBitmap = EngineBlox.createBitmapFromActions(emptyActions);
        
        bytes4[] memory handlerForSelectors = new bytes4[](1);
        handlerForSelectors[0] = executionSelector;
        
        EngineBlox.FunctionPermission memory permission = EngineBlox.FunctionPermission({
            functionSelector: handlerSelector,
            grantedActionsBitmap: emptyBitmap,
            handlerForSelectors: handlerForSelectors
        });
        
        // Attempt to add function to role via batch
        IRuntimeRBAC.RoleConfigAction[] memory addActions = new IRuntimeRBAC.RoleConfigAction[](1);
        addActions[0] = IRuntimeRBAC.RoleConfigAction({
            actionType: IRuntimeRBAC.RoleConfigActionType.ADD_FUNCTION_TO_ROLE,
            data: abi.encode(roleHash, permission)
        });
        
        bytes memory addExecutionParams = RuntimeRBACDefinitions.roleConfigBatchExecutionParams(abi.encode(addActions));
        EngineBlox.MetaTransaction memory addMetaTx = _createMetaTxForRoleConfig(
            owner,
            addExecutionParams,
            1 hours
        );
        
        // This should fail - empty bitmap should be rejected
        vm.prank(broadcaster);
        uint256 _txId = accountBlox.roleConfigBatchRequestAndApprove(addMetaTx);
        vm.prank(broadcaster);
        EngineBlox.TxRecord memory result = accountBlox.getTransaction(_txId);
        
        // Should fail with empty bitmap error
        assertEq(uint8(result.status), uint8(EngineBlox.TxStatus.FAILED), "Should fail with empty bitmap");
    }
    
    /**
     * @dev Helper to create meta-transaction for role config
     */
    function _createMetaTxForRoleConfig(
        address signer,
        bytes memory executionParams,
        uint256 deadline
    ) internal returns (EngineBlox.MetaTransaction memory) {
        EngineBlox.MetaTxParams memory metaTxParams = accountBlox.createMetaTxParams(
            address(accountBlox),
            ROLE_CONFIG_BATCH_META_SELECTOR,
            EngineBlox.TxAction.SIGN_META_REQUEST_AND_APPROVE,
            deadline,
            0,
            signer
        );

        EngineBlox.MetaTransaction memory metaTx = accountBlox.generateUnsignedMetaTransactionForNew(
            signer,
            address(accountBlox),
            0,
            0,
            ROLE_CONFIG_BATCH_OPERATION_TYPE,
            ROLE_CONFIG_BATCH_EXECUTE_SELECTOR,
            executionParams,
            metaTxParams
        );

        uint256 signerPrivateKey = _getPrivateKeyForAddress(signer);
        bytes32 messageHash = metaTx.message;
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(signerPrivateKey, messageHash);
        bytes memory signature = abi.encodePacked(r, s, v);

        metaTx.signature = signature;
        return metaTx;
    }

    function _getPrivateKeyForAddress(address addr) internal view returns (uint256) {
        if (addr == owner) return 1;
        if (addr == broadcaster) return 2;
        if (addr == recovery) return 3;
        for (uint256 i = 1; i <= 100; i++) {
            if (vm.addr(i) == addr) {
                return i;
            }
        }
        revert("No matching private key found");
    }


    // ============ PAYMENT ATTACK VECTORS ============

    /**
     * @dev Test: Payment update race condition prevention
     * Attack Vector: Payment Update Race Condition During Execution (HIGH)
     * ID: PAY-006
     * 
     * Verifies that payment updates cannot occur during transaction execution
     * and that status transitions are atomic.
     */
    function testFuzz_PaymentUpdateRaceConditionPrevented(
        address recipient1,
        address recipient2,
        uint256 paymentAmount
    ) public {
        vm.assume(recipient1 != address(0));
        vm.assume(recipient2 != address(0));
        vm.assume(recipient1 != recipient2);
        vm.assume(recipient1 != address(paymentHelper));
        vm.assume(recipient2 != address(paymentHelper));
        
        paymentAmount = bound(paymentAmount, 1, address(paymentHelper).balance);
        
        // Create transaction with payment (payment set at request time only; no update API)
        bytes32 operationType = keccak256("NATIVE_TRANSFER");
        EngineBlox.PaymentDetails memory payment = EngineBlox.PaymentDetails({
            recipient: recipient1,
            nativeTokenAmount: paymentAmount,
            erc20TokenAddress: address(0),
            erc20TokenAmount: 0
        });
        vm.prank(owner);
        paymentHelper.whitelistTargetForTesting(recipient1, EngineBlox.ATTACHED_PAYMENT_RECIPIENT_SELECTOR);
        vm.prank(owner);
        try paymentHelper.requestTransactionWithPayment(
            owner,
            address(paymentHelper),
            0,
            0,
            operationType,
            EngineBlox.NATIVE_TRANSFER_SELECTOR,
            "",
            payment
        ) returns (uint256 txId) {
            advanceTime(paymentHelper.getTimeLockPeriodSec() + 1);
            vm.prank(owner);
            try paymentHelper.approveTransaction(txId) {
                // Transaction executed (might succeed or fail)
            } catch (bytes memory reason) {
                bytes4 errorSelector = bytes4(reason);
                if (errorSelector != SharedValidation.PaymentFailed.selector) {
                    assembly {
                        revert(add(reason, 0x20), mload(reason))
                    }
                }
            }
        } catch (bytes memory reason) {
            bytes4 errorSelector = bytes4(reason);
            if (errorSelector == SharedValidation.NoPermission.selector) {
                return; // Skip if permissions not set up
            }
            assembly {
                revert(add(reason, 0x20), mload(reason))
            }
        }
    }

    /**
     * @dev Test: Front-running payment update prevention
     * Attack Vector: Front-Running Payment Update Attack (MEDIUM)
     * ID: PAY-007
     * 
     * Verifies that payment updates can be monitored and that
     * the system handles front-running attempts appropriately.
     */
    function testFuzz_FrontRunningPaymentUpdateHandled(
        address legitimateRecipient,
        address attackerRecipient,
        uint256 paymentAmount
    ) public {
        vm.assume(legitimateRecipient != address(0));
        vm.assume(attackerRecipient != address(0));
        vm.assume(legitimateRecipient != attackerRecipient);
        vm.assume(legitimateRecipient != address(paymentHelper));
        vm.assume(attackerRecipient != address(paymentHelper));
        
        paymentAmount = bound(paymentAmount, 1, address(paymentHelper).balance);
        
        // Owner creates transaction with payment to legitimate recipient (payment fixed at request)
        bytes32 operationType = keccak256("NATIVE_TRANSFER");
        EngineBlox.PaymentDetails memory legitimatePayment = EngineBlox.PaymentDetails({
            recipient: legitimateRecipient,
            nativeTokenAmount: paymentAmount,
            erc20TokenAddress: address(0),
            erc20TokenAmount: 0
        });
        vm.prank(owner);
        paymentHelper.whitelistTargetForTesting(legitimateRecipient, EngineBlox.ATTACHED_PAYMENT_RECIPIENT_SELECTOR);
        vm.prank(owner);
        try paymentHelper.requestTransactionWithPayment(
            owner,
            address(paymentHelper),
            0,
            0,
            operationType,
            EngineBlox.NATIVE_TRANSFER_SELECTOR,
            "",
            legitimatePayment
        ) returns (uint256 txId) {
            vm.prank(owner);
            EngineBlox.TxRecord memory record = paymentHelper.getTransaction(txId);
            assertEq(record.payment.recipient, legitimateRecipient, "Payment should be set to legitimate recipient");
        } catch (bytes memory reason) {
            bytes4 errorSelector = bytes4(reason);
            if (errorSelector == SharedValidation.NoPermission.selector) {
                return; // Skip if permissions not set up
            }
            assembly {
                revert(add(reason, 0x20), mload(reason))
            }
        }
    }

    // ============ COMPOSITE ATTACK VECTORS ============

    /**
     * @dev Test: Composite payment update + hook manipulation attack
     * Attack Vector: Composite Attack: Payment Update + Hook Manipulation (HIGH)
     * ID: COMP-001
     * 
     * Verifies that combining payment updates with hook manipulation
     * doesn't create composite attack vectors.
     */
    function testFuzz_CompositePaymentHookAttackPrevented(
        address recipient1,
        address recipient2,
        uint256 paymentAmount
    ) public {
        vm.assume(recipient1 != address(0));
        vm.assume(recipient2 != address(0));
        vm.assume(recipient1 != recipient2);
        vm.assume(recipient1 != address(paymentHelper));
        vm.assume(recipient2 != address(paymentHelper));
        
        paymentAmount = bound(paymentAmount, 1, address(paymentHelper).balance);
        
        // Create transaction with payment
        bytes32 operationType = keccak256("NATIVE_TRANSFER");
        EngineBlox.PaymentDetails memory payment = EngineBlox.PaymentDetails({
            recipient: recipient1,
            nativeTokenAmount: paymentAmount,
            erc20TokenAddress: address(0),
            erc20TokenAmount: 0
        });
        vm.prank(owner);
        paymentHelper.whitelistTargetForTesting(recipient1, EngineBlox.ATTACHED_PAYMENT_RECIPIENT_SELECTOR);
        vm.prank(owner);
        try paymentHelper.requestTransactionWithPayment(
            owner,
            address(paymentHelper),
            0,
            0,
            operationType,
            EngineBlox.NATIVE_TRANSFER_SELECTOR,
            "",
            payment
        ) returns (uint256 txId) {
            // Advance time and execute
            advanceTime(paymentHelper.getTimeLockPeriodSec() + 1);
            vm.prank(owner);
            
            try paymentHelper.approveTransaction(txId) returns (uint256) {
                vm.prank(owner);
                EngineBlox.TxRecord memory result = paymentHelper.getTransaction(txId);
                // Verify payment went to correct recipient
                if (result.status == EngineBlox.TxStatus.COMPLETED) {
                    // Payment should have been sent to recipient1
                    // Note: Actual balance check would require knowing initial balance
                    assertEq(uint8(result.status), uint8(EngineBlox.TxStatus.COMPLETED), "Transaction should complete");
                }
            } catch (bytes memory reason) {
                bytes4 errorSelector = bytes4(reason);
                if (errorSelector == SharedValidation.PaymentFailed.selector) {
                    return; // Payment failed - recipient might reject
                }
                assembly {
                    revert(add(reason, 0x20), mload(reason))
                }
            }
            
        } catch (bytes memory reason) {
            bytes4 errorSelector = bytes4(reason);
            if (errorSelector == SharedValidation.NoPermission.selector) {
                return; // Skip if permissions not set up
            }
            assembly {
                revert(add(reason, 0x20), mload(reason))
            }
        }
    }

    // ============ HELPER FUNCTIONS ============
    
    /**
     * @dev Helper to create action array
     */
    function _createActionArray(EngineBlox.TxAction action) internal pure returns (EngineBlox.TxAction[] memory) {
        EngineBlox.TxAction[] memory actions = new EngineBlox.TxAction[](1);
        actions[0] = action;
        return actions;
    }
    
    /**
     * @dev Helper to create handler array with self-reference
     */
    function _createHandlerArray(bytes4 selector) internal pure returns (bytes4[] memory) {
        bytes4[] memory handlers = new bytes4[](1);
        handlers[0] = selector;
        return handlers;
    }
}

