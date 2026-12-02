// SPDX-License-Identifier: MPL-2.0
pragma solidity 0.8.35;

import "@openzeppelin/contracts/utils/structs/EnumerableSet.sol";
import "../../../contracts/core/base/BaseStateMachine.sol";
import "../../../contracts/core/lib/EngineBlox.sol";
import "../../../contracts/core/lib/utils/SharedValidation.sol";

/**
 * @title PaymentTestHelper
 * @dev Test helper contract that exposes payment functionality for testing
 * 
 * This contract extends BaseStateMachine and exposes internal payment functions
 * so that tests can properly set up and test payment scenarios.
 * For testing purposes, it bypasses permission checks.
 */
contract PaymentTestHelper is BaseStateMachine {
    using EnumerableSet for EnumerableSet.Bytes32Set;
    using EnumerableSet for EnumerableSet.AddressSet;
    /**
     * @notice Initializer to initialize PaymentTestHelper
     * @param initialOwner The initial owner address
     * @param broadcaster The broadcaster address
     * @param recovery The recovery address
     * @param timeLockPeriodSec The timelock period in seconds
     * @param eventForwarder The event forwarder address (optional)
     */
    function initialize(
        address initialOwner,
        address broadcaster,
        address recovery,
        uint256 timeLockPeriodSec,
        address eventForwarder
    ) public initializer {
        // Input validation
        SharedValidation.validateNotZeroAddress(initialOwner);
        SharedValidation.validateNotZeroAddress(broadcaster);
        SharedValidation.validateNotZeroAddress(recovery);
        SharedValidation.validateTimeLockPeriod(timeLockPeriodSec);
        
        _initializeBaseStateMachine(
            initialOwner,
            broadcaster,
            recovery,
            timeLockPeriodSec,
            eventForwarder
        );
        
        // Set up permissions for NATIVE_TRANSFER_SELECTOR to allow payment testing
        _setupPaymentPermissions();
    }
    
    /**
     * @notice Internal function to set up payment permissions for testing
     * @dev Registers NATIVE_TRANSFER_SELECTOR and requestTransaction function, grants owner permissions
     */
    function _setupPaymentPermissions() internal {
        EngineBlox.SecureOperationState storage state = _getSecureState();

        EngineBlox.TxAction[] memory allTxActions = new EngineBlox.TxAction[](9);
        allTxActions[0] = EngineBlox.TxAction.EXECUTE_TIME_DELAY_REQUEST;
        allTxActions[1] = EngineBlox.TxAction.EXECUTE_TIME_DELAY_APPROVE;
        allTxActions[2] = EngineBlox.TxAction.EXECUTE_TIME_DELAY_CANCEL;
        allTxActions[3] = EngineBlox.TxAction.SIGN_META_REQUEST_AND_APPROVE;
        allTxActions[4] = EngineBlox.TxAction.SIGN_META_APPROVE;
        allTxActions[5] = EngineBlox.TxAction.SIGN_META_CANCEL;
        allTxActions[6] = EngineBlox.TxAction.EXECUTE_META_REQUEST_AND_APPROVE;
        allTxActions[7] = EngineBlox.TxAction.EXECUTE_META_APPROVE;
        allTxActions[8] = EngineBlox.TxAction.EXECUTE_META_CANCEL;
        uint16 policySchemaActionsBitmap = EngineBlox.createBitmapFromActions(allTxActions);

        // Same policy schemas as GuardControllerDefinitions (this helper does not load that bundle).
        if (!state.supportedFunctionsSet.contains(bytes32(EngineBlox.ATTACHED_PAYMENT_RECIPIENT_SELECTOR))) {
            bytes4[] memory prh = new bytes4[](1);
            prh[0] = EngineBlox.ATTACHED_PAYMENT_RECIPIENT_SELECTOR;
            EngineBlox.registerFunction(
                state,
                "__bloxchain_attached_payment_recipient__()",
                EngineBlox.ATTACHED_PAYMENT_RECIPIENT_SELECTOR,
                "ATTACHED_PAYMENT_RECIPIENT",
                policySchemaActionsBitmap,
                false,
                true,
                true,
                prh
            );
        }
        if (!state.supportedFunctionsSet.contains(bytes32(EngineBlox.ERC20_TRANSFER_SELECTOR))) {
            bytes4[] memory eth = new bytes4[](1);
            eth[0] = EngineBlox.ERC20_TRANSFER_SELECTOR;
            EngineBlox.registerFunction(
                state,
                "transfer(address,uint256)",
                EngineBlox.ERC20_TRANSFER_SELECTOR,
                "ERC20_TRANSFER",
                policySchemaActionsBitmap,
                false,
                true,
                true,
                eth
            );
        }

        bytes4 nativeTransferSelector = EngineBlox.NATIVE_TRANSFER_SELECTOR;
        bytes4 requestTxSelector = this.requestTransaction.selector;
        
        // Note: OWNER_ROLE has maxWallets=1, so we can't add the contract address
        // The owner address is already in OWNER_ROLE from initialization
        // When tests call with vm.prank(owner), msg.sender will be owner, so permissions should work
        bytes32 ownerRoleHash = EngineBlox.OWNER_ROLE;
        EngineBlox.Role storage ownerRole = state.roles[ownerRoleHash];
        
        // Create bitmap for EXECUTE_TIME_DELAY_REQUEST action
        EngineBlox.TxAction[] memory requestActions = new EngineBlox.TxAction[](1);
        requestActions[0] = EngineBlox.TxAction.EXECUTE_TIME_DELAY_REQUEST;
        uint16 requestActionsBitmap = EngineBlox.createBitmapFromActions(requestActions);
        
        // Create bitmap for EXECUTE_TIME_DELAY_APPROVE action (for approveTransaction)
        EngineBlox.TxAction[] memory approveActions = new EngineBlox.TxAction[](1);
        approveActions[0] = EngineBlox.TxAction.EXECUTE_TIME_DELAY_APPROVE;
        uint16 approveActionsBitmap = EngineBlox.createBitmapFromActions(approveActions);
        
        // REQUEST + APPROVE + CANCEL on execution path (cancel/complete re-check whitelist in EngineBlox)
        EngineBlox.TxAction[] memory bothActions = new EngineBlox.TxAction[](3);
        bothActions[0] = EngineBlox.TxAction.EXECUTE_TIME_DELAY_REQUEST;
        bothActions[1] = EngineBlox.TxAction.EXECUTE_TIME_DELAY_APPROVE;
        bothActions[2] = EngineBlox.TxAction.EXECUTE_TIME_DELAY_CANCEL;
        uint16 bothActionsBitmap = EngineBlox.createBitmapFromActions(bothActions);
        
        // Register NATIVE_TRANSFER_SELECTOR function schema if not already registered
        bytes4[] memory nativeTransferHandlers = new bytes4[](1);
        nativeTransferHandlers[0] = nativeTransferSelector; // Self-reference
        
        if (!state.supportedFunctionsSet.contains(bytes32(nativeTransferSelector))) {
            EngineBlox.registerFunction(
                state,
                "__bloxchain_native_transfer__()",
                nativeTransferSelector,
                "NATIVE_TRANSFER",
                policySchemaActionsBitmap,
                false,
                true,
                true,
                nativeTransferHandlers
            );
        }
        
        // Ensure permissions are granted even if schema already exists
        // Check if permission already exists to avoid duplicates
        if (!ownerRole.functionSelectorsSet.contains(bytes32(nativeTransferSelector))) {
            EngineBlox.FunctionPermission memory nativeTransferPermission = EngineBlox.FunctionPermission({
                functionSelector: nativeTransferSelector,
                grantedActionsBitmap: bothActionsBitmap, // Both REQUEST and APPROVE
                handlerForSelectors: nativeTransferHandlers
            });
            EngineBlox.addFunctionToRole(state, ownerRoleHash, nativeTransferPermission);
        }
        
        // No whitelist entry: native-transfer destinations are open and ADD under
        // NATIVE_TRANSFER_SELECTOR reverts NotSupported.

        // Register requestTransaction function schema if not already registered
        // Handler selectors must include self-reference (requestTransaction.selector) 
        // and can also include the execution selector (NATIVE_TRANSFER_SELECTOR)
        bytes4[] memory requestTxHandlers = new bytes4[](2);
        requestTxHandlers[0] = requestTxSelector; // Self-reference (required)
        requestTxHandlers[1] = nativeTransferSelector; // Points to NATIVE_TRANSFER_SELECTOR
        
        if (!state.supportedFunctionsSet.contains(bytes32(requestTxSelector))) {
            EngineBlox.registerFunction(
                state,
                "requestTransaction(address,address,uint256,uint256,bytes32,bytes4,bytes)",
                requestTxSelector,
                "TEST_OPERATION",
                requestActionsBitmap,
                true, // enforceHandlerRelations
                true, // isProtected = true (required because function exists in contract bytecode)
                true,
                requestTxHandlers
            );
        }
        
        // Ensure permissions are granted even if schema already exists
        if (!ownerRole.functionSelectorsSet.contains(bytes32(requestTxSelector))) {
            // handlerForSelectors in permission should include requestTransaction.selector itself (self-reference)
            // so it can be used as a handler, and also NATIVE_TRANSFER_SELECTOR
            bytes4[] memory requestTxPermissionHandlers = new bytes4[](2);
            requestTxPermissionHandlers[0] = requestTxSelector; // Self-reference (allows it to be used as handler)
            requestTxPermissionHandlers[1] = nativeTransferSelector; // Can handle NATIVE_TRANSFER_SELECTOR
            
            EngineBlox.FunctionPermission memory requestTxPermission = EngineBlox.FunctionPermission({
                functionSelector: requestTxSelector,
                grantedActionsBitmap: requestActionsBitmap,
                handlerForSelectors: requestTxPermissionHandlers
            });
            EngineBlox.addFunctionToRole(state, ownerRoleHash, requestTxPermission);
        }
        
        // Register requestTransactionWithPayment function schema (needs REQUEST + execution selector permission)
        bytes4 requestWithPaymentSelector = this.requestTransactionWithPayment.selector;
        bytes4[] memory requestWithPaymentHandlers = new bytes4[](2);
        requestWithPaymentHandlers[0] = requestWithPaymentSelector;
        requestWithPaymentHandlers[1] = nativeTransferSelector;
        if (!state.supportedFunctionsSet.contains(bytes32(requestWithPaymentSelector))) {
            EngineBlox.registerFunction(
                state,
                "requestTransactionWithPayment(address,address,uint256,uint256,bytes32,bytes4,bytes,(address,uint256,address,uint256))",
                requestWithPaymentSelector,
                "TEST_OPERATION_WITH_PAYMENT",
                requestActionsBitmap,
                true, // enforceHandlerRelations
                true,
                true,
                requestWithPaymentHandlers
            );
        }
        if (!ownerRole.functionSelectorsSet.contains(bytes32(requestWithPaymentSelector))) {
            bytes4[] memory requestWithPaymentPermissionHandlers = new bytes4[](2);
            requestWithPaymentPermissionHandlers[0] = requestWithPaymentSelector;
            requestWithPaymentPermissionHandlers[1] = nativeTransferSelector;
            EngineBlox.FunctionPermission memory requestWithPaymentPermission = EngineBlox.FunctionPermission({
                functionSelector: requestWithPaymentSelector,
                grantedActionsBitmap: requestActionsBitmap,
                handlerForSelectors: requestWithPaymentPermissionHandlers
            });
            EngineBlox.addFunctionToRole(state, ownerRoleHash, requestWithPaymentPermission);
        }
        
        // Register approveTransaction function schema if not already registered
        bytes4 approveTxSelector = this.approveTransaction.selector;
        // Handler selectors include self-reference and the execution selector this approval is allowed to trigger.
        bytes4[] memory approveTxHandlers = new bytes4[](2);
        approveTxHandlers[0] = approveTxSelector;      // Self-reference
        approveTxHandlers[1] = nativeTransferSelector; // Allowed execution selector (NATIVE_TRANSFER_SELECTOR)
        
        if (!state.supportedFunctionsSet.contains(bytes32(approveTxSelector))) {
            EngineBlox.registerFunction(
                state,
                "approveTransaction(uint256)",
                approveTxSelector,
                "TEST_APPROVAL",
                approveActionsBitmap,
                true, // enforceHandlerRelations
                true, // isProtected = true (required because function exists in contract bytecode)
                true,
                approveTxHandlers
            );
        }
        
        // Ensure permissions are granted even if schema already exists
        if (!ownerRole.functionSelectorsSet.contains(bytes32(approveTxSelector))) {
            EngineBlox.FunctionPermission memory approveTxPermission = EngineBlox.FunctionPermission({
                functionSelector: approveTxSelector,
                grantedActionsBitmap: approveActionsBitmap,
                handlerForSelectors: approveTxHandlers
            });
            EngineBlox.addFunctionToRole(state, ownerRoleHash, approveTxPermission);
        }

        // Register cancelTransaction for EXECUTE_TIME_DELAY_CANCEL
        EngineBlox.TxAction[] memory cancelActions = new EngineBlox.TxAction[](1);
        cancelActions[0] = EngineBlox.TxAction.EXECUTE_TIME_DELAY_CANCEL;
        uint16 cancelActionsBitmap = EngineBlox.createBitmapFromActions(cancelActions);

        bytes4 cancelTxSelector = this.cancelTransaction.selector;
        bytes4[] memory cancelTxHandlers = new bytes4[](2);
        cancelTxHandlers[0] = cancelTxSelector;
        cancelTxHandlers[1] = nativeTransferSelector;

        if (!state.supportedFunctionsSet.contains(bytes32(cancelTxSelector))) {
            EngineBlox.registerFunction(
                state,
                "cancelTransaction(uint256)",
                cancelTxSelector,
                "TEST_CANCEL",
                cancelActionsBitmap,
                true,
                true,
                true,
                cancelTxHandlers
            );
        }

        if (!ownerRole.functionSelectorsSet.contains(bytes32(cancelTxSelector))) {
            EngineBlox.FunctionPermission memory cancelTxPermission = EngineBlox.FunctionPermission({
                functionSelector: cancelTxSelector,
                grantedActionsBitmap: cancelActionsBitmap,
                handlerForSelectors: cancelTxHandlers
            });
            EngineBlox.addFunctionToRole(state, ownerRoleHash, cancelTxPermission);
        }
    }
    
    // _requestTransaction is inherited from BaseStateMachine and uses msg.sig as handlerSelector
    // This means we need to grant permission for the calling function's selector
    // For PaymentTestHelper.requestTransaction, we need to set up permissions for that selector
    
    /**
     * @notice Exposes _requestTransactionWithPayment for testing (request tx with payment attached in one step)
     * @param requester The address requesting the transaction
     * @param target The target contract address
     * @param value The value to send with the transaction
     * @param gasLimit The gas limit for the transaction
     * @param operationType The operation type
     * @param executionSelector The function selector to execute
     * @param executionParams The execution parameters
     * @param paymentDetails The payment details to attach
     * @return txId The transaction ID (use getTransaction(txId) for full record)
     */
    function requestTransactionWithPayment(
        address requester,
        address target,
        uint256 value,
        uint256 gasLimit,
        bytes32 operationType,
        bytes4 executionSelector,
        bytes memory executionParams,
        EngineBlox.PaymentDetails memory paymentDetails
    ) external returns (uint256 txId) {
        EngineBlox.TxRecord memory txRecord = _requestTransactionWithPayment(
            requester,
            target,
            value,
            gasLimit,
            operationType,
            executionSelector,
            executionParams,
            paymentDetails
        );
        return txRecord.txId;
    }
    
    /**
     * @notice Exposes _requestTransaction for testing
     * @param requester The address requesting the transaction
     * @param target The target contract address
     * @param value The value to send with the transaction
     * @param gasLimit The gas limit for the transaction
     * @param operationType The operation type
     * @param executionSelector The function selector to execute
     * @param executionParams The execution parameters
     * @return txId The transaction ID (use getTransaction(txId) for full record)
     */
    function requestTransaction(
        address requester,
        address target,
        uint256 value,
        uint256 gasLimit,
        bytes32 operationType,
        bytes4 executionSelector,
        bytes memory executionParams
    ) external returns (uint256 txId) {
        EngineBlox.TxRecord memory txRecord = _requestTransaction(
            requester,
            target,
            value,
            gasLimit,
            operationType,
            executionSelector,
            executionParams
        );
        return txRecord.txId;
    }
    
    /**
     * @notice Exposes _approveTransaction for testing
     * @param txId The transaction ID to approve
     * @return The transaction ID (use getTransaction(txId) for full record)
     */
    function approveTransaction(uint256 txId) external returns (uint256) {
        EngineBlox.TxRecord memory txRecord = _approveTransaction(txId);
        return txRecord.txId;
    }

    /**
     * @notice Exposes _cancelTransaction for testing
     */
    function cancelTransaction(uint256 txId) external returns (uint256) {
        EngineBlox.TxRecord memory txRecord = _cancelTransaction(txId);
        return txRecord.txId;
    }
    
    /**
     * @notice Helper function to set up test permissions
     * @dev This is a placeholder - permissions should be set up via proper role management
     * @dev For now, we rely on the owner role having default permissions
     */
    function setupTestPermissions(address wallet, bytes4 selector) external {
        // Placeholder - in a real scenario, you would set up permissions here
        // For testing, we assume owner role has necessary permissions
        // This function exists for API compatibility but doesn't need to do anything
        // if owner role is properly initialized
    }
    
    /**
     * @notice Helper function to whitelist target for testing  
     * @dev Whitelists a target using EngineBlox library
     * @param target The target address to whitelist
     * @param selector The function selector
     */
    function whitelistTargetForTesting(address target, bytes4 selector) external {
        // Only owner can whitelist for testing
        require(msg.sender == owner(), "Only owner can whitelist for testing");
        
        // Input validation
        SharedValidation.validateNotZeroAddress(target);
        require(selector != bytes4(0), "Selector cannot be zero");
        
        // Add target to whitelist using EngineBlox library function
        EngineBlox.SecureOperationState storage state = _getSecureState();
        EngineBlox.addTargetToWhitelist(state, selector, target);
    }

    /**
     * @notice Writes a whitelist row directly into storage, bypassing `EngineBlox.addTargetToWhitelist`
     * @dev Test-only: simulates rows written before ADD under `NATIVE_TRANSFER_SELECTOR` was refused
     *      (stale rows that `removeTargetFromWhitelist` must still clear).
     */
    function seedWhitelistRowForTesting(address target, bytes4 selector) external {
        require(msg.sender == owner(), "Only owner can seed whitelist for testing");
        EnumerableSet.add(_getSecureState().functionTargetWhitelist[selector], target);
    }

    /**
     * @notice Removes a target from the whitelist (owner-only test helper)
     */
    function removeTargetFromWhitelistForTesting(address target, bytes4 selector) external {
        require(msg.sender == owner(), "Only owner can remove whitelist for testing");
        SharedValidation.validateNotZeroAddress(target);
        require(selector != bytes4(0), "Selector cannot be zero");
        EngineBlox.SecureOperationState storage state = _getSecureState();
        EngineBlox.removeTargetFromWhitelist(state, selector, target);
    }
    
    /**
     * @notice Returns true if the given function selector is a system macro selector (for testing).
     * @param functionSelector The function selector to check.
     */
    function containsSystemMacroSelector(bytes4 functionSelector) external view returns (bool) {
        return EngineBlox.isMacroSelector(_getSecureState(), functionSelector);
    }
    
    /**
     * @dev Fallback function that accepts calls for NATIVE_TRANSFER_SELECTOR
     * @notice For testing: allows NATIVE_TRANSFER_SELECTOR transactions to succeed
     * @notice This is safe for test contracts only
     */
    fallback() external payable {
        // For NATIVE_TRANSFER_SELECTOR, we allow the call to succeed
        // The actual payment is handled by executeAttachedPayment
        // This is only for test contracts - production contracts should have proper fallback handling
    }
    
    /**
     * @dev Receive function to accept ETH for payment testing
     * @notice For testing: allows contract to receive ETH for payment tests
     */
    receive() external payable {
        // Accept ETH for payment testing
    }
    
    // getTransaction() and getTimeLockPeriodSec() are already public in BaseStateMachine
    // so they can be called directly on PaymentTestHelper instances
}
