// SPDX-License-Identifier: MPL-2.0
pragma solidity 0.8.35;

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import "@openzeppelin/contracts/utils/structs/EnumerableSet.sol";

// Local imports
import "./utils/SharedValidation.sol";
import "./interfaces/IEventForwarder.sol";

/**
 * @title EngineBlox
 * @dev A library for implementing secure state abstraction with time-locks and meta-transactions
 * 
 * This library provides a comprehensive framework for creating secure operations that require
 * state management and multiple phases of approval before execution. It supports:
 * 
 * - Time-locked operations that can only be executed after a waiting period
 * - Meta-transactions for delegated approvals
 * - Role-based access control for different operation types
 * - Multiple execution types (standard function calls or raw transaction data)
 * - Payment handling for both native tokens and ERC20 tokens
 * - State machine-driven operation workflows
 * 
 * The library supports flexible configuration of operation types, function schemas, and role permissions
 * through direct function calls without requiring external definition files.
 * 
 * The library is designed to be used as a building block for secure smart contract systems
 * that require high levels of security and flexibility through state abstraction.
 *
 * @notice Enumeration vs execution gas: Whitelist enforcement (`_validateTargetWhitelist`) uses set membership
 *         (`contains`) and is O(1) in whitelist length. Helpers that return full sets (`getSupportedRoles`,
 *         `getPendingTransactions`, `getFunctionWhitelistTargets`, `_convert*SetToArray`, etc.) allocate and iterate
 *         in O(set size)—primarily view/RPC or admin cleanup cost, not unbounded execution scans of those sets.
 *         Immutable `MAX_ROLES`, `MAX_FUNCTIONS`, `MAX_HOOKS_PER_SELECTOR`, and `MAX_BATCH_SIZE` cap their domains;
 *         per-role `maxWallets` is operator-chosen (only required > 0) and scales `removeRole` gas linearly.
 */
library EngineBlox {
    // ============ VERSION INFORMATION ============
    bytes32 public constant PROTOCOL_NAME_HASH = keccak256("Bloxchain");
    /// @dev EIP-712 domain `version` for this Engine. With `1.1.0`, `requestAndApprove` requires signed `txRecord.txId == 0`;
    ///      the ledger id is assigned when the record is created. Accounts linked to an older Engine use that Engine's version string.
    string public constant VERSION = "1.1.0";
    
    // ============ SYSTEM SAFETY LIMITS ============
    // These constants define the safety range limits for system operations
    // to prevent gas exhaustion attacks. These are immutable system-wide limits.
    
    /// @dev Maximum number of items allowed in batch operations (prevents gas exhaustion)
    uint256 public constant MAX_BATCH_SIZE = 200;
    
    /// @dev Maximum total number of roles allowed in the system (prevents gas exhaustion in permission checks)
    uint256 public constant MAX_ROLES = 1000;
    
    /// @dev Maximum number of hooks allowed per function selector (prevents gas exhaustion in hook execution)
    uint256 public constant MAX_HOOKS_PER_SELECTOR = 100;
    
    /// @dev Maximum total number of functions allowed in the system (prevents gas exhaustion in function operations)
    uint256 public constant MAX_FUNCTIONS = 2000;
    
    using SharedValidation for *;
    using EnumerableSet for EnumerableSet.UintSet;
    using EnumerableSet for EnumerableSet.Bytes32Set;
    using EnumerableSet for EnumerableSet.AddressSet;
    using SafeERC20 for IERC20;

    enum TxStatus {
        UNDEFINED,
        PENDING,
        EXECUTING,
        PROCESSING_PAYMENT,
        CANCELLED,
        COMPLETED,
        FAILED
    }

    enum TxAction {
        EXECUTE_TIME_DELAY_REQUEST,
        EXECUTE_TIME_DELAY_APPROVE,
        EXECUTE_TIME_DELAY_CANCEL,
        SIGN_META_REQUEST_AND_APPROVE,
        SIGN_META_APPROVE,
        SIGN_META_CANCEL,
        EXECUTE_META_REQUEST_AND_APPROVE,
        EXECUTE_META_APPROVE,
        EXECUTE_META_CANCEL
    }

    struct TxParams {
        address requester;
        address target;
        uint256 value;
        uint256 gasLimit;
        bytes32 operationType;
        bytes4 executionSelector;
        bytes executionParams;
    }

    struct MetaTxParams {
        uint256 chainId;
        uint256 nonce;
        address handlerContract;
        bytes4 handlerSelector;
        TxAction action;
        uint256 deadline;
        uint256 maxGasPrice;
        address signer;
    }

    struct TxRecord {
        uint256 txId;
        uint256 releaseTime;
        TxStatus status;
        TxParams params;
        bytes32 message;
        /// @dev Commitment to execution returndata: `bytes32(0)` when empty, else `keccak256(returndata)`.
        ///      Full returndata is emitted in `TxExecutionResult` on terminal execution (COMPLETED/FAILED).
        bytes32 resultHash;
        PaymentDetails payment;
    }

    struct MetaTransaction {
        TxRecord txRecord;
        MetaTxParams params;
        bytes32 message;
        bytes signature;
        bytes data;
    }

    struct PaymentDetails {
        address recipient;
        uint256 nativeTokenAmount;
        address erc20TokenAddress;
        uint256 erc20TokenAmount;
    }

    struct Role {
        string roleName;
        bytes32 roleHash;
        EnumerableSet.AddressSet authorizedWallets;
        mapping(bytes4 => FunctionPermission) functionPermissions;
        EnumerableSet.Bytes32Set functionSelectorsSet;
        uint256 maxWallets;
        uint256 walletCount;
        bool isProtected;
    }

    struct FunctionPermission {
        bytes4 functionSelector;
        uint16 grantedActionsBitmap; // Bitmap for TxAction enum (9 bits max)
        bytes4[] handlerForSelectors; // Array of execution selectors this function can access. If it contains functionSelector, this is an execution selector; otherwise, these are handler selectors pointing to execution selectors
    }

    struct FunctionSchema {
        string functionSignature;
        bytes4 functionSelector;
        bytes32 operationType;
        string operationName;
        uint16 supportedActionsBitmap; // Bitmap for TxAction enum (9 bits max)
        /// @dev When true (strict mode): handlerForSelectors in role permissions must match this schema's handlerForSelectors at use time.
        ///      When false (flexible mode): no such check; forward references and unregistered selectors in handlerForSelectors are allowed at registration.
        bool enforceHandlerRelations;
        bool isProtected;
        /// @dev When false, `removeFunctionFromRole` cannot remove this selector from any role (revoke + re-add updates blocked).
        ///      When true, grants may be removed from any role, including protected system roles; `isProtected` still blocks `unregisterFunction` for the schema.
        bool isGrantRevocable;
        bytes4[] handlerForSelectors;
    }

    // ============ DEFINITION STRUCTS ============

    struct SecureOperationState {
        // ============ SYSTEM STATE ============
        bool initialized;
        uint256 txCounter;
        uint256 timeLockPeriodSec;
        
        // ============ TRANSACTION MANAGEMENT ============
        mapping(uint256 => TxRecord) txRecords;
        EnumerableSet.UintSet pendingTransactionsSet;
        
        // ============ ROLE-BASED ACCESS CONTROL ============
        mapping(bytes32 => Role) roles;
        EnumerableSet.Bytes32Set supportedRolesSet;
        // Reverse index for O(1) wallet-to-role lookup (optimization for gas efficiency)
        mapping(address => EnumerableSet.Bytes32Set) walletRoles; // wallet => roles set
        
        // ============ FUNCTION MANAGEMENT ============
        mapping(bytes4 => FunctionSchema) functions;
        EnumerableSet.Bytes32Set supportedFunctionsSet; // Using Bytes32Set for bytes4 selectors
        EnumerableSet.Bytes32Set supportedOperationTypesSet;
        
        // ============ META-TRANSACTION SUPPORT ============
        mapping(address => uint256) signerNonces;
        
        // ============ EVENT FORWARDING ============
        address eventForwarder;
        
        // ============ FUNCTION TARGET MANAGEMENT ============
        // Per-function target whitelist (always enforced; address(this) is always allowed)
        mapping(bytes4 => EnumerableSet.AddressSet) functionTargetWhitelist;
        // Per-function target hooks (generic pipeline for hook setup)
        mapping(bytes4 => EnumerableSet.AddressSet) functionTargetHooks;

        // ============ SYSTEM MACRO SELECTORS ============
        // Function selectors that are allowed to target address(this) (e.g. native transfer, update payment)
        EnumerableSet.Bytes32Set systemMacroSelectorsSet;
    }

    bytes32 constant OWNER_ROLE = keccak256(bytes("OWNER_ROLE"));
    bytes32 constant BROADCASTER_ROLE = keccak256(bytes("BROADCASTER_ROLE"));
    bytes32 constant RECOVERY_ROLE = keccak256(bytes("RECOVERY_ROLE"));

    // Native token transfer selector (reserved signature unlikely to exist in real contracts)
    bytes4 public constant NATIVE_TRANSFER_SELECTOR = bytes4(keccak256("__bloxchain_native_transfer__()"));

    /// @dev Reserved pseudo-selector: whitelist key for `PaymentDetails.recipient` (native and ERC20 attached payments).
    ///      Function schema is registered by `GuardControllerDefinitions` (and tests/helpers that mirror it), not in `initialize`.
    bytes4 public constant ATTACHED_PAYMENT_RECIPIENT_SELECTOR = bytes4(keccak256("__bloxchain_attached_payment_recipient__()"));

    /// @dev Standard IERC20 `transfer(address,uint256)`; whitelist key for token contracts used in attached ERC20 payments.
    ///      Function schema is registered by `GuardControllerDefinitions` (and tests/helpers that mirror it), not in `initialize`.
    bytes4 public constant ERC20_TRANSFER_SELECTOR = bytes4(keccak256("transfer(address,uint256)"));
    
    // EIP-712 Type Hashes (selective meta-tx payload: MetaTxRecord = txId + params + payment only)
    // These follow the canonical EIP-712 convention so that eth_signTypedData_v4 and equivalent
    // wallet typed-data signers can reproduce the same hashes when given matching type definitions.
    //
    // Canonical primary type string for MetaTransaction (primary type + all referenced types,
    // appended in alphabetical order by type name
    bytes32 private constant META_TX_TYPE_HASH = keccak256(
        "MetaTransaction(MetaTxRecord txRecord,MetaTxParams params,bytes data)"
        "MetaTxParams(uint256 chainId,uint256 nonce,address handlerContract,bytes4 handlerSelector,uint8 action,uint256 deadline,uint256 maxGasPrice,address signer)"
        "MetaTxRecord(uint256 txId,TxParams params,PaymentDetails payment)"
        "PaymentDetails(address recipient,uint256 nativeTokenAmount,address erc20TokenAddress,uint256 erc20TokenAmount)"
        "TxParams(address requester,address target,uint256 value,uint256 gasLimit,bytes32 operationType,bytes4 executionSelector,bytes executionParams)"
    );

    // Canonical primary type string for MetaTxRecord (primary type + its referenced types).
    bytes32 private constant META_TX_RECORD_TYPE_HASH = keccak256(
        "MetaTxRecord(uint256 txId,TxParams params,PaymentDetails payment)"
        "PaymentDetails(address recipient,uint256 nativeTokenAmount,address erc20TokenAddress,uint256 erc20TokenAmount)"
        "TxParams(address requester,address target,uint256 value,uint256 gasLimit,bytes32 operationType,bytes4 executionSelector,bytes executionParams)"
    );
    bytes32 private constant TX_PARAMS_TYPE_HASH = keccak256("TxParams(address requester,address target,uint256 value,uint256 gasLimit,bytes32 operationType,bytes4 executionSelector,bytes executionParams)");
    bytes32 private constant META_TX_PARAMS_TYPE_HASH = keccak256("MetaTxParams(uint256 chainId,uint256 nonce,address handlerContract,bytes4 handlerSelector,uint8 action,uint256 deadline,uint256 maxGasPrice,address signer)");
    bytes32 private constant PAYMENT_DETAILS_TYPE_HASH = keccak256("PaymentDetails(address recipient,uint256 nativeTokenAmount,address erc20TokenAddress,uint256 erc20TokenAmount)");
    bytes32 private constant DOMAIN_SEPARATOR_TYPE_HASH = keccak256("EIP712Domain(string name,string version,uint256 chainId,address verifyingContract)");


    event TransactionEvent(
        uint256 indexed txId,
        bytes4 indexed functionHash,
        TxStatus status,
        address indexed requester,
        address target,
        bytes32 operationType,
        bytes32 resultHash
    );

    /// @dev Emitted only on terminal execution (COMPLETED/FAILED). Full execution returndata (`result` may be empty).
    ///      Verify against `TxRecord.resultHash` from the same tx: `result.length == 0` implies `resultHash == bytes32(0)`;
    ///      otherwise `keccak256(result) == resultHash` (see `_executionResultHash`).
    event TxExecutionResult(uint256 indexed txId, bytes result);

    // ============ SYSTEM STATE FUNCTIONS ============

    /**
     * @dev Initializes the SecureOperationState with the specified time lock period and roles.
     * @param self The SecureOperationState to initialize.
     * @param _timeLockPeriodSec The time lock period in seconds.
     * @param _owner The address of the owner.
     * @param _broadcaster The address of the broadcaster.
     * @param _recovery The address of the recovery.
     */
    function initialize(
        SecureOperationState storage self,  
        address _owner, 
        address _broadcaster,
        address _recovery,
        uint256 _timeLockPeriodSec
    ) public {
        if (self.initialized) revert SharedValidation.AlreadyInitialized();
        SharedValidation.validateNotZeroAddress(_owner);
        SharedValidation.validateNotZeroAddress(_broadcaster);
        SharedValidation.validateNotZeroAddress(_recovery);
        SharedValidation.validateTimeLockPeriod(_timeLockPeriodSec);

        self.timeLockPeriodSec = _timeLockPeriodSec;
        self.txCounter = 0;

        // Create base roles first
        // OWNER and RECOVERY remain single-wallet roles (maxWallets = 1)
        // BROADCASTER is now a multi-wallet role with support for up to 3 wallets
        createRole(self, "OWNER_ROLE", 1, true);
        createRole(self, "BROADCASTER_ROLE", 3, true);
        createRole(self, "RECOVERY_ROLE", 1, true);
        
        // Add authorized wallets to roles
        assignWallet(self, OWNER_ROLE, _owner);
        assignWallet(self, BROADCASTER_ROLE, _broadcaster);
        assignWallet(self, RECOVERY_ROLE, _recovery);

        // Register default system macro selectors (allowed to target address(this) for system-level operations)
        addMacroSelector(self, NATIVE_TRANSFER_SELECTOR);
        
        // Mark as initialized after successful setup
        self.initialized = true;
    }

    /**
     * @dev Updates the time lock period for the SecureOperationState.
     * @param self The SecureOperationState to modify.
     * @param periodSec The new time lock period in seconds.
     */
    function updateTimeLockPeriod(SecureOperationState storage self, uint256 periodSec) public {
        SharedValidation.validateTimeLockPeriod(periodSec);
        self.timeLockPeriodSec = periodSec;
    }

    // ============ TRANSACTION MANAGEMENT FUNCTIONS ============

    /**
     * @dev Gets the transaction record by its ID.
     * @param self The SecureOperationState to check.
     * @param txId The ID of the transaction to check.
     * @return The TxRecord associated with the transaction ID.
     * @notice Access control should be enforced by the calling contract.
     */
    function getTxRecord(SecureOperationState storage self, uint256 txId) public view returns (TxRecord memory) {
        return self.txRecords[txId];
    }

    /**
     * @dev Requests a transaction with the specified parameters.
     * @param self The SecureOperationState to modify.
     * @param requester The address of the requester.
     * @param target The target contract address for the transaction.
     * @param value The value to send with the transaction (typically 0 for standard calls; non-zero allowed when intentionally forwarding native ETH).
     * @param gasLimit The gas limit for the transaction.
     * @param operationType The type of operation.
     * @param handlerSelector The function selector of the handler/request function.
     * @param executionSelector The function selector to execute (NATIVE_TRANSFER_SELECTOR is a convenience selector for native-only transfers).
     * @param executionParams The encoded parameters for the function (must be empty when using NATIVE_TRANSFER_SELECTOR).
     * @return The created TxRecord.
     */
    function txRequest(
        SecureOperationState storage self,
        address requester,
        address target,
        uint256 value,
        uint256 gasLimit,
        bytes32 operationType,
        bytes4 handlerSelector,
        bytes4 executionSelector,
        bytes memory executionParams
    ) public returns (TxRecord memory) {
        // Validate both execution and handler selector permissions
        _validateExecutionAndHandlerPermissions(self, msg.sender, executionSelector, handlerSelector, TxAction.EXECUTE_TIME_DELAY_REQUEST);
        
        return _txRequest(
            self,
            requester,
            target,
            value,
            gasLimit,
            operationType,
            executionSelector,
            executionParams,
            _emptyPayment()
        );
    }

    /**
     * @dev Requests a transaction with payment details attached from the start.
     * @param self The SecureOperationState to modify.
     * @param requester The address of the requester.
     * @param target The target contract address for the transaction.
     * @param value The value to send with the transaction (typically 0 for standard calls; non-zero allowed when intentionally forwarding native ETH).
     * @param gasLimit The gas limit for the transaction.
     * @param operationType The type of operation.
     * @param handlerSelector The function selector of the handler/request function.
     * @param executionSelector The function selector to execute (NATIVE_TRANSFER_SELECTOR for simple native token transfers).
     * @param executionParams The encoded parameters for the function (empty for simple native token transfers).
     * @param paymentDetails The payment details to attach to the transaction.
     * @return The created TxRecord with payment set.
     * @notice Validates request permissions (same as txRequest).
     */
    function txRequestWithPayment(
        SecureOperationState storage self,
        address requester,
        address target,
        uint256 value,
        uint256 gasLimit,
        bytes32 operationType,
        bytes4 handlerSelector,
        bytes4 executionSelector,
        bytes memory executionParams,
        PaymentDetails memory paymentDetails
    ) public returns (TxRecord memory) {
        // Validate both execution and handler selector permissions (same as txRequest)
        _validateExecutionAndHandlerPermissions(self, msg.sender, executionSelector, handlerSelector, TxAction.EXECUTE_TIME_DELAY_REQUEST);

        _validateAttachedPaymentPolicy(self, paymentDetails);

        return _txRequest(
            self,
            requester,
            target,
            value,
            gasLimit,
            operationType,
            executionSelector,
            executionParams,
            paymentDetails
        );
    }

    /**
     * @dev Internal helper function to request a transaction without permission checks.
     * @param self The SecureOperationState to modify.
     * @param requester The address of the requester.
     * @param target The target contract address for the transaction.
     * @param value The value to send with the transaction.
     * @param gasLimit The gas limit for the transaction.
     * @param operationType The type of operation.
     * @param executionParams The encoded parameters for the function (empty for simple native token transfers).
     * @param paymentDetails The payment details to attach (use empty struct for no payment).
     * @return The created TxRecord.
     * @notice This function skips permission validation and should only be called from functions
     *         that have already validated permissions.
     */
    function _txRequest(
        SecureOperationState storage self,
        address requester,
        address target,
        uint256 value,
        uint256 gasLimit,
        bytes32 operationType,
        bytes4 executionSelector,
        bytes memory executionParams,
        PaymentDetails memory paymentDetails
    ) private returns (TxRecord memory) {
        // Target non-zero and whitelist enforced in `_validateTargetWhitelist`.
        _validateTargetWhitelist(self, executionSelector, target);

        TxRecord memory txRequestRecord = createTxRecord(
            self,
            requester,
            target,
            value,
            gasLimit,
            operationType,
            executionSelector,
            executionParams,
            paymentDetails
        );
    
        self.txRecords[txRequestRecord.txId] = txRequestRecord;
        self.txCounter++;

        // Add to pending transactions list
        addPendingTx(self, txRequestRecord.txId);

        logTxEvent(self, txRequestRecord.txId, executionSelector);
        
        return txRequestRecord;
    }

    /**
     * @dev Approves a pending transaction after the release time.
     * @param self The SecureOperationState to modify.
     * @param txId The ID of the transaction to approve.
     * @param handlerSelector The function selector of the handler/approval function.
     * @return The updated TxRecord.
     */
    function txDelayedApproval(
        SecureOperationState storage self,
        uint256 txId,
        bytes4 handlerSelector
    ) public returns (TxRecord memory) {
        // CHECK: Validate both execution and handler selector permissions
        _validateExecutionAndHandlerPermissions(self, msg.sender, self.txRecords[txId].params.executionSelector, handlerSelector, TxAction.EXECUTE_TIME_DELAY_APPROVE);
        _validateTxStatus(self, txId, TxStatus.PENDING);
        _validateTargetWhitelist(self, self.txRecords[txId].params.executionSelector, self.txRecords[txId].params.target);
        SharedValidation.validateReleaseTime(self.txRecords[txId].releaseTime);

        return _executeFromStorage(self, txId);
    }

    /**
     * @dev Cancels a pending transaction.
     * @param self The SecureOperationState to modify.
     * @param txId The ID of the transaction to cancel.
     * @param handlerSelector The function selector of the handler/cancellation function.
     * @return The updated TxRecord.
     */
    function txCancellation(
        SecureOperationState storage self,
        uint256 txId,
        bytes4 handlerSelector
    ) public returns (TxRecord memory) {
        // Validate both execution and handler selector permissions
        _validateExecutionAndHandlerPermissions(self, msg.sender, self.txRecords[txId].params.executionSelector, handlerSelector, TxAction.EXECUTE_TIME_DELAY_CANCEL);
        _validateTxStatus(self, txId, TxStatus.PENDING);
        
        _cancelTransaction(self, txId);
        
        return self.txRecords[txId];
    }

    /**
     * @dev Cancels a pending transaction using a meta-transaction.
     * @param self The SecureOperationState to modify.
     * @param metaTx The meta-transaction containing the signature and nonce.
     * @return The updated TxRecord.
     */
    function txCancellationWithMetaTx(SecureOperationState storage self, MetaTransaction memory metaTx) public returns (TxRecord memory) {
        uint256 txId = metaTx.txRecord.txId;
        _validateMetaTxAction(metaTx, TxAction.SIGN_META_CANCEL);

        // Validate both execution and handler selector permissions
        _validateExecutionAndHandlerPermissions(self, msg.sender, metaTx.txRecord.params.executionSelector, metaTx.params.handlerSelector, TxAction.EXECUTE_META_CANCEL);
        _validateTxStatus(self, txId, TxStatus.PENDING);
        _validateMetaTxMatchRecord(self, txId, metaTx.txRecord);
        _validateMetaTxPaymentMatchRecord(self, txId, metaTx.txRecord);
        if (!verifySignature(self, metaTx)) revert SharedValidation.InvalidSignature(metaTx.signature);
        
        incrementSignerNonce(self, metaTx.params.signer);
        _cancelTransaction(self, txId);
        
        return self.txRecords[txId];
    }

    /**
     * @dev Approves a pending transaction immediately using a meta-transaction.
     * @param self The SecureOperationState to modify.
     * @param metaTx The meta-transaction containing the signature and nonce.
     * @return The updated TxRecord.
     */
    function txApprovalWithMetaTx(SecureOperationState storage self, MetaTransaction memory metaTx) public returns (TxRecord memory) {
        _validateMetaTxAction(metaTx, TxAction.SIGN_META_APPROVE);

        // Validate both execution and handler selector permissions
        _validateExecutionAndHandlerPermissions(self, msg.sender, metaTx.txRecord.params.executionSelector, metaTx.params.handlerSelector, TxAction.EXECUTE_META_APPROVE);
        
        return _txApprovalWithMetaTx(self, metaTx);
    }

    /**
     * @dev Internal helper function to approve a pending transaction using a meta-transaction without permission checks.
     * @param self The SecureOperationState to modify.
     * @param metaTx The meta-transaction containing the signature and nonce.
     * @return The updated TxRecord.
     * @notice This function skips permission validation and should only be called from functions
     *         that have already validated permissions.
     * @custom:security TIMELOCK: The releaseTime (timelock) is intentionally NOT enforced on this path.
     *         This is by design: the meta-tx workflow allows authorized signers to approve execution
     *         without waiting for releaseTime, providing a hybrid synergy between timelock workflows
     *         (direct path enforces releaseTime) and meta-tx workflows (delegated, time-flexible approval).
     */
    function _txApprovalWithMetaTx(SecureOperationState storage self, MetaTransaction memory metaTx) private returns (TxRecord memory) {
        // CHECK: Validate transaction parameters
        uint256 txId = metaTx.txRecord.txId;
        _validateTxStatus(self, txId, TxStatus.PENDING);
        _validateTargetWhitelist(self, self.txRecords[txId].params.executionSelector, self.txRecords[txId].params.target);
        _validateMetaTxMatchRecord(self, txId, metaTx.txRecord);
        _validateMetaTxPaymentMatchRecord(self, txId, metaTx.txRecord);
        if (!verifySignature(self, metaTx)) revert SharedValidation.InvalidSignature(metaTx.signature);

        incrementSignerNonce(self, metaTx.params.signer);

        return _executeFromStorage(self, txId);
    }

    /**
     * @dev Requests and immediately approves a transaction (one-shot meta-transaction).
     * @param self The SecureOperationState to modify.
     * @param metaTx The meta-transaction containing the signature and nonce.
     * @return The updated TxRecord (its `txId` is the ledger id assigned when the record is created).
     * @notice The signed `metaTx.txRecord.txId` MUST be `0`. The digest binds intent (`params`, `payment`), meta-tx
     *         params, and the per-signer nonce. The ledger id is `txCounter + 1` when the record is created; read it from
     *         the returned record or the `TransactionEvent` log.
     * @custom:security ORDER: verify signature (`txId` must be 0, plus nonce, deadline, signer RBAC) -> consume nonce ->
     *         create the record -> execute from storage. No state write and no external call (event forwarder) happen before
     *         the signature check. A non-zero signed `txId` reverts `TransactionIdMismatch(0, txId)`.
     *         Calldata `txRecord.releaseTime`, `status`, `message` and `resultHash` are ignored; the record is built from
     *         the signed `params` and `payment` only.
     * @custom:security Two different authorized signers who sign the same intent each produce their own execution.
     *         To invalidate an outstanding signature: deadline expiry, consume the signer nonce, or revoke the role.
     */
    function requestAndApprove(
        SecureOperationState storage self,
        MetaTransaction memory metaTx
    ) public returns (TxRecord memory) {
        _validateMetaTxAction(metaTx, TxAction.SIGN_META_REQUEST_AND_APPROVE);

        // Validate both execution and handler selector permissions
        _validateExecutionAndHandlerPermissions(self, msg.sender, metaTx.txRecord.params.executionSelector, metaTx.params.handlerSelector, TxAction.EXECUTE_META_REQUEST_AND_APPROVE);

        _validateAttachedPaymentPolicy(self, metaTx.txRecord.payment);

        // CHECK: verify the intent signature (signed txId must be 0) before any state write
        _verifyNewMetaTxSignature(self, metaTx);
        incrementSignerNonce(self, metaTx.params.signer);

        // EFFECT: create the record (ledger id assigned here) then execute
        uint256 txId = _txRequest(
            self,
            metaTx.txRecord.params.requester,
            metaTx.txRecord.params.target,
            metaTx.txRecord.params.value,
            metaTx.txRecord.params.gasLimit,
            metaTx.txRecord.params.operationType,
            metaTx.txRecord.params.executionSelector,
            metaTx.txRecord.params.executionParams,
            metaTx.txRecord.payment
        ).txId;

        return _executeFromStorage(self, txId);
    }

    /**
     * @dev Shared approve tail for delayed approval, meta approval and request-and-approve:
     *      re-check PENDING -> EXECUTING (CEI) -> external call -> terminal status.
     * @param self The SecureOperationState to modify.
     * @param txId The ID of a PENDING transaction (re-checked here so a change during an earlier
     *        external call - e.g. the event forwarder after `_txRequest` on request-and-approve - cannot
     *        reach the target).
     * @return The updated TxRecord.
     */
    function _executeFromStorage(SecureOperationState storage self, uint256 txId) private returns (TxRecord memory) {
        // CHECK: still PENDING (closes the event-forwarder window on request-and-approve)
        _validateTxStatus(self, txId, TxStatus.PENDING);

        // EFFECT: Update status to EXECUTING before external call to prevent reentrancy
        self.txRecords[txId].status = TxStatus.EXECUTING;

        // INTERACT: External call after state update
        (bool success, bytes memory result) = executeTransaction(self, self.txRecords[txId]);

        _completeTransaction(self, txId, success, result);
        return self.txRecords[txId];
    }

    /**
     * @dev Executes a transaction based on its execution type and attached payment.
     * @param self The SecureOperationState storage reference (for validation)
     * @param record The transaction record to execute.
     * @return A tuple containing the success status and result of the execution.
     * @custom:security REENTRANCY PROTECTION: This function is protected against reentrancy
     *         through a state machine pattern:
     *         1. Entry functions (txDelayedApproval, txApprovalWithMetaTx) set status to EXECUTING
     *            BEFORE calling this function (Checks-Effects-Interactions pattern)
     *         2. _validateTxExecuting ensures transaction is in EXECUTING status at entry
     *         3. All reentry attempts would require PENDING status, but status is EXECUTING,
     *            causing _validateTxPending to revert in entry functions
     *         4. Status flow is one-way: PENDING → EXECUTING → (COMPLETED/FAILED)
     *         This creates an effective reentrancy guard without additional storage overhead.
     * @notice **Atomicity:** If the main call succeeds but `executeAttachedPayment` reverts (e.g.
     *         insufficient balance, whitelist mismatch), the **entire** approval/execute transaction reverts—main
     *         effect included. This is **intentional all-or-nothing** semantics; splitting finalize vs payment
     *         would require a separate design with reentrancy and state-machine implications.
     * @notice `record` is a memory copy: final `status` and `resultHash` are written to storage by `_completeTransaction`;
     *         full returndata is emitted in `TxExecutionResult`.
     */
    function executeTransaction(SecureOperationState storage self, TxRecord memory record) private returns (bool, bytes memory) {
        // Validate that transaction is in EXECUTING status (set by caller before this function)
        // This proves reentrancy protection is active at entry point
        _validateTxStatus(self, record.txId, TxStatus.EXECUTING);

        bytes memory txData = buildCallData(record);
        // gasLimit == 0 → forward all remaining gas (conventional "no cap"). Integrators that want
        // a strict upper bound must set a positive gasLimit in TxParams at request time.
        uint gas = record.params.gasLimit;
        if (gas == 0) {
            gas = gasleft();
        }
        
        // Execute the main transaction
        // REENTRANCY SAFE: Status is EXECUTING, preventing reentry through entry functions
        // that require PENDING status. Any reentry attempt would fail at _validateTxStatus(..., PENDING).
        (bool success, bytes memory result) = record.params.target.call{value: record.params.value, gas: gas}(
            txData
        );

        if (success) {
            // Execute attached payment if transaction was successful
            if (record.payment.recipient != address(0)) {
                executeAttachedPayment(self, record);
            }
        }

        return (success, result);
    }

    /**
     * @dev Executes the payment attached to a transaction record
     * @param self The SecureOperationState storage reference (for validation)
     * @param record The transaction record containing payment details
     * @custom:security REENTRANCY PROTECTION: This function is protected by the same state machine
     *         pattern as executeTransaction:
     *         1. Transaction status is EXECUTING (validated at entry)
     *         2. Status changes to PROCESSING_PAYMENT before external calls
     *         3. Reentry attempts would require PENDING status, which is impossible
     *            since status can only move forward: PENDING → EXECUTING → PROCESSING_PAYMENT
     *         4. All entry functions check for PENDING status first, so reentry fails
     *         The external calls (native token transfer, ERC20 transfer) cannot reenter
     *         critical functions because the transaction is no longer in PENDING state.
     * @notice When payment amounts are non-zero, `payment.recipient` is validated against
     *         `ATTACHED_PAYMENT_RECIPIENT_SELECTOR`; non-zero ERC20 amounts also require
     *         `payment.erc20TokenAddress` on `ERC20_TRANSFER_SELECTOR` whitelist.
     * @notice **ERC20 attached payouts** use `safeTransfer` with the **nominal** `erc20TokenAmount`.
     *         **Fee-on-transfer, rebasing, or other non-standard ERC20s are not supported:** the protocol does not
     *         measure balance deltas at the recipient; operators must only attach **standard** tokens where
     *         transferred amount equals the requested amount.
     */
    function executeAttachedPayment(
        SecureOperationState storage self,
        TxRecord memory record
    ) private {
        // Validate that transaction is still in EXECUTING status
        // This ensures reentrancy protection is maintained throughout payment execution
        _validateTxStatus(self, record.txId, TxStatus.EXECUTING);

        _validateAttachedPaymentPolicy(self, record.payment);

        self.txRecords[record.txId].status = TxStatus.PROCESSING_PAYMENT;
        
        PaymentDetails memory payment = record.payment;
        
        // Execute native token payment if specified
        if (payment.nativeTokenAmount > 0) {
            if (address(this).balance < payment.nativeTokenAmount) {
                revert SharedValidation.InsufficientBalance(address(this).balance, payment.nativeTokenAmount);
            }
            
            // REENTRANCY SAFE: Status is PROCESSING_PAYMENT, preventing reentry
            // through functions that require PENDING status
            (bool success, bytes memory result) = payment.recipient.call{value: payment.nativeTokenAmount}("");
            if (!success) {
                revert SharedValidation.PaymentFailed(payment.recipient, payment.nativeTokenAmount, result);
            }
        }
        
        // Execute ERC20 token payment if specified
        if (payment.erc20TokenAmount > 0) {
            SharedValidation.validateNotZeroAddress(payment.erc20TokenAddress);
            
            IERC20 erc20Token = IERC20(payment.erc20TokenAddress);
            if (erc20Token.balanceOf(address(this)) < payment.erc20TokenAmount) {
                revert SharedValidation.InsufficientBalance(erc20Token.balanceOf(address(this)), payment.erc20TokenAmount);
            }
            
            // REENTRANCY SAFE: Status is PROCESSING_PAYMENT, preventing reentry
            // through functions that require PENDING status. safeTransfer uses
            // SafeERC20 which includes reentrancy protection, but our state machine
            // provides additional defense-in-depth protection.
            erc20Token.safeTransfer(payment.recipient, payment.erc20TokenAmount);
        }
    }

    /**
     * @dev Builds transaction call data from execution selector and params without executing it.
     * @param record The transaction record to prepare data for.
     * @return The prepared transaction data.
     */
    function buildCallData(TxRecord memory record) private pure returns (bytes memory) {
        // If executionSelector is NATIVE_TRANSFER_SELECTOR, it's a simple native token transfer (no function call)
        if (record.params.executionSelector == NATIVE_TRANSFER_SELECTOR) {
            // SECURITY: Validate empty params to prevent confusion with real function calls
            if (record.params.executionParams.length != 0) {
                revert SharedValidation.NotSupported();
            }
            return ""; // Empty calldata for native token transfer
        }
        // Otherwise, encode the function selector with params
        // For low-level calls, we need: selector (4 bytes) + ABI-encoded params
        // abi.encodePacked concatenates bytes4 and bytes memory correctly
        return abi.encodePacked(record.params.executionSelector, record.params.executionParams);
    }


    /**
     * @notice Creates a transaction record with basic fields populated
     * @dev Initializes a TxRecord struct with the provided parameters and default values
     * @param self The SecureOperationState to reference for txId and timelock
     * @param requester The address initiating the transaction
     * @param target The contract address that will receive the transaction
     * @param value The amount of native tokens to send with the transaction
     * @param gasLimit The maximum gas allowed for the transaction
     * @param operationType The type of operation being performed
     * @param executionSelector The function selector to execute (NATIVE_TRANSFER_SELECTOR for simple native token transfers)
     * @param executionParams The encoded parameters for the function (empty for simple native token transfers)
     * @param payment The payment details to attach to the record (use empty struct for no payment)
     * @return TxRecord A new transaction record with populated fields
     */
    function createTxRecord(
        SecureOperationState storage self,
        address requester,
        address target,
        uint256 value,
        uint256 gasLimit,
        bytes32 operationType,
        bytes4 executionSelector,
        bytes memory executionParams,
        PaymentDetails memory payment
    ) private view returns (TxRecord memory) {
        return TxRecord({
            txId: self.txCounter + 1,
            releaseTime: block.timestamp + self.timeLockPeriodSec * 1 seconds,
            status: TxStatus.PENDING,
            params: TxParams({
                requester: requester,
                target: target,
                value: value,
                gasLimit: gasLimit,
                operationType: operationType,
                executionSelector: executionSelector,
                executionParams: executionParams
            }),
            message: 0,
            resultHash: bytes32(0),
            payment: payment
        });
    }

    /**
     * @dev Adds a transaction ID to the pending transactions set.
     * @param self The SecureOperationState to modify.
     * @param txId The transaction ID to add to the pending set.
     */
    function addPendingTx(SecureOperationState storage self, uint256 txId) private {
        SharedValidation.validateTransactionExists(txId, self.txCounter);
        
        // Try to add transaction ID to the set - add() returns false if already exists
        if (!self.pendingTransactionsSet.add(txId)) {
            revert SharedValidation.ResourceAlreadyExists(bytes32(uint256(txId)));
        }
    }

    /**
     * @dev Removes a transaction ID from the pending transactions set.
     * @param self The SecureOperationState to modify.
     * @param txId The transaction ID to remove from the pending set.
     */
    function removePendingTx(SecureOperationState storage self, uint256 txId) private {
        SharedValidation.validateTransactionExists(txId, self.txCounter);
        
        // Remove the transaction ID from the set (O(1) operation)
        if (!self.pendingTransactionsSet.remove(txId)) {
            revert SharedValidation.ResourceNotFound(bytes32(uint256(txId)));
        }
    }

    // ============ ROLE-BASED ACCESS CONTROL FUNCTIONS ============


    /**
     * @dev Gets the role by its hash.
     * @param self The SecureOperationState to check.
     * @param role The role to get the hash for.
     * @return The role associated with the hash, or Role(0) if the role doesn't exist.
     * @notice Access control should be enforced by the calling contract.
     */
    function getRole(SecureOperationState storage self, bytes32 role) public view returns (Role storage) {
        _validateRoleExists(self, role);
        return self.roles[role];
    }

    /**
     * @dev Gets the function schema by selector.
     * @param self The SecureOperationState to read from.
     * @param functionSelector The function selector to get the schema for.
     * @return The FunctionSchema struct (memory copy).
     * @notice Reverts with ResourceNotFound if the schema does not exist.
     */
    function getFunctionSchema(SecureOperationState storage self, bytes4 functionSelector) public view returns (FunctionSchema memory) {
        _validateFunctionSchemaExists(self, functionSelector);
        return self.functions[functionSelector];
    }

    /**
     * @dev Creates a role with specified function permissions.
     * @param self The SecureOperationState to check.
     * @param roleName Name of the role.
     * @param maxWallets Maximum number of wallets allowed for this role. Not capped by a protocol-wide constant;
     *        very large values increase gas for `removeRole` and for view helpers that list this role's wallets.
     * @param isProtected Whether the role is protected from removal.
     */
    function createRole(
        SecureOperationState storage self,
        string memory roleName,
        uint256 maxWallets,
        bool isProtected
    ) public {
        SharedValidation.validateRoleNameNotEmpty(roleName);
        SharedValidation.validateMaxWalletsGreaterThanZero(maxWallets);

        bytes32 roleHash = keccak256(bytes(roleName));
        
        // Validate role count limit
        SharedValidation.validateRoleCount(
            self.supportedRolesSet.length(),
            MAX_ROLES
        );
        
        // Check if role already exists in mapping - if so, revert
        if (self.roles[roleHash].roleHash == roleHash) {
            revert SharedValidation.ResourceAlreadyExists(roleHash);
        }
        
        // Add the role to the set - if it already exists, revert to prevent inconsistent state
        if (!self.supportedRolesSet.add(roleHash)) {
            revert SharedValidation.ResourceAlreadyExists(roleHash);
        }
        
        // Initialize the role mapping
        self.roles[roleHash].roleName = roleName;
        self.roles[roleHash].roleHash = roleHash;
        self.roles[roleHash].maxWallets = maxWallets;
        self.roles[roleHash].walletCount = 0;
        self.roles[roleHash].isProtected = isProtected;
        
        _validateRoleExists(self, roleHash);
    }

    /**
     * @dev Removes a role from the system.
     * @param self The SecureOperationState to modify.
     * @param roleHash The hash of the role to remove.
     * @notice Security: Cannot remove protected roles to maintain system integrity.
     * @notice Gas: Iterates all authorized wallets and function selectors on this role (linear in role size).
     * @custom:security PROTECTED-ROLE POLICY: This library enforces the protected-role check for
     *         REMOVE_ROLE. RuntimeRBAC does not duplicate this check; defense is in layers. The
     *         only component authorized to modify system wallets (protected roles) is SecureOwnable.
     */
    function removeRole(
        SecureOperationState storage self,
        bytes32 roleHash
    ) public {
        // Validate that the role exists (checks both roles mapping and supportedRolesSet)
        _validateRoleExists(self, roleHash);
        
        // Security check: Prevent removing protected roles
        if (self.roles[roleHash].isProtected) {
            revert SharedValidation.CannotModifyProtected(roleHash);
        }
        
        Role storage roleData = self.roles[roleHash];
        
        // Clean up reverse index for all wallets in this role
        // Collect all wallets first (to avoid modifying set during iteration)
        uint256 walletCount = roleData.authorizedWallets.length();
        address[] memory wallets = new address[](walletCount);
        
        for (uint256 i = 0; i < walletCount; i++) {
            wallets[i] = roleData.authorizedWallets.at(i);
        }
        
        // Remove role from each wallet's reverse index
        // This ensures the wallet-to-role index remains consistent for O(1) permission checks
        for (uint256 i = 0; i < walletCount; i++) {
            self.walletRoles[wallets[i]].remove(roleHash);
        }
        
        // Clear the role's authorizedWallets set so storage is clean if role is recreated with same name
        for (uint256 i = 0; i < walletCount; i++) {
            roleData.authorizedWallets.remove(wallets[i]);
        }
        
        // Clear function permissions and functionSelectorsSet (same reason: no stale data on role recreation)
        uint256 selectorCount = roleData.functionSelectorsSet.length();
        bytes32[] memory selectors = new bytes32[](selectorCount);
        for (uint256 i = 0; i < selectorCount; i++) {
            selectors[i] = roleData.functionSelectorsSet.at(i);
        }
        for (uint256 i = 0; i < selectorCount; i++) {
            roleData.functionSelectorsSet.remove(selectors[i]);
            delete roleData.functionPermissions[bytes4(selectors[i])];
        }
        
        // Delete role and remove from supported set (cleanup above ensures no stale RBAC data)
        delete self.roles[roleHash];
        if (!self.supportedRolesSet.remove(roleHash)) {
            revert SharedValidation.ResourceNotFound(roleHash);
        }
    }

    /**
     * @dev Checks if a wallet is authorized for a role.
     * @param self The SecureOperationState to check.
     * @param roleHash The hash of the role to check.
     * @param wallet The wallet address to check.
     * @return True if the wallet is authorized for the role, false otherwise.
     */
    function hasRole(SecureOperationState storage self, bytes32 roleHash, address wallet) public view returns (bool) {
        Role storage role = getRole(self, roleHash);
        return role.authorizedWallets.contains(wallet);
    }

    /**
     * @dev Adds a wallet address to a role in the roles mapping.
     * @param self The SecureOperationState to modify.
     * @param role The role hash to add the wallet to.
     * @param wallet The wallet address to add.
     */
    function assignWallet(SecureOperationState storage self, bytes32 role, address wallet) public {
        SharedValidation.validateNotZeroAddress(wallet);
        _validateRoleExists(self, role);
        
        Role storage roleData = self.roles[role];
        SharedValidation.validateWalletLimit(roleData.authorizedWallets.length(), roleData.maxWallets);
        
        // Check if wallet is already in the role
        if (roleData.authorizedWallets.contains(wallet)) revert SharedValidation.ItemAlreadyExists(wallet);
        
        if (!roleData.authorizedWallets.add(wallet)) {
            revert SharedValidation.ItemAlreadyExists(wallet);
        }
        roleData.walletCount = roleData.authorizedWallets.length();
        
        // Update reverse index for O(1) permission checks
        self.walletRoles[wallet].add(role);
    }

    /**
     * @dev Updates a wallet in a role (replaces oldWallet with newWallet).
     * @param self The SecureOperationState to modify.
     * @param role The role to update.
     * @param newWallet The new wallet address to assign the role to.
     * @param oldWallet The old wallet address to remove from the role.
     */
    function updateWallet(SecureOperationState storage self, bytes32 role, address newWallet, address oldWallet) public {
        _validateRoleExists(self, role);
        SharedValidation.validateNotZeroAddress(newWallet);
        SharedValidation.validateNewAddress(newWallet, oldWallet);
        
        // Check if old wallet exists in the role
        Role storage roleData = self.roles[role];
        
        // Remove old wallet
        if (!roleData.authorizedWallets.remove(oldWallet)) {
            revert SharedValidation.ItemNotFound(oldWallet);
        }
        
        // Add new wallet (should always succeed since we verified it doesn't exist)
        if (!roleData.authorizedWallets.add(newWallet)) {
            revert SharedValidation.OperationFailed();
        }
        
        // Update reverse indices for O(1) permission checks
        self.walletRoles[oldWallet].remove(role);
        self.walletRoles[newWallet].add(role);
    }

    /**
     * @dev Removes a wallet from a role.
     * @param self The SecureOperationState to modify.
     * @param role The role to remove the wallet from.
     * @param wallet The wallet address to remove.
     * @notice Security: Cannot remove the last wallet from a protected role
     */
    function revokeWallet(SecureOperationState storage self, bytes32 role, address wallet) public {
        _validateRoleExists(self, role);
        
        Role storage roleData = self.roles[role];
        
        // Security check: Prevent removing the last wallet from a protected role
        if (roleData.isProtected && roleData.authorizedWallets.length() <= 1) {
            revert SharedValidation.CannotModifyProtected(bytes32(role));
        }
        
        // Remove the wallet (O(1) operation)
        if (!roleData.authorizedWallets.remove(wallet)) {
            revert SharedValidation.ItemNotFound(wallet);
        }
        roleData.walletCount = roleData.authorizedWallets.length();
        
        // Update reverse index for O(1) permission checks
        self.walletRoles[wallet].remove(role);
    }

    /**
     * @dev Adds a function permission to an existing role.
     * @param self The SecureOperationState to modify.
     * @param roleHash The role hash to add the function permission to.
     * @param functionPermission The function permission to add.
     * @notice Reverts **`ResourceAlreadyExists`** if the selector is already present on the role. To update
     *         bitmap or `handlerForSelectors`, **`removeFunctionFromRole`** first then re-add.
     *         **`removeFunctionFromRole`** succeeds only when the schema's **`isGrantRevocable`** is true (see there);
     *         **`isProtected`** on the schema does not, by itself, block removing a grant from a role.
     */
    function addFunctionToRole(
        SecureOperationState storage self,
        bytes32 roleHash,
        FunctionPermission memory functionPermission
    ) public {
        bytes32 functionSelectorHash = bytes32(functionPermission.functionSelector);

        // Check if role exists (checks both roles mapping and supportedRolesSet)
        _validateRoleExists(self, roleHash);

        // Validate that all handlerForSelectors in permission are in the schema's handlerForSelectors array
        _validateHandlerForSelectors(self, functionPermission.functionSelector, functionPermission.handlerForSelectors);
        
        // Validate that all grantedActions are supported by the function
        _validateMetaTxPermissions(self, functionPermission);
        
        // add the function selector to the role's function selectors set and mapping
        Role storage role = self.roles[roleHash];
        role.functionPermissions[functionPermission.functionSelector] = functionPermission;
        
        // Add to role's function selectors set
        if (!role.functionSelectorsSet.add(functionSelectorHash)) {
            revert SharedValidation.ResourceAlreadyExists(functionSelectorHash);
        }
    }

    /**
     * @dev Removes a function permission from an existing role.
     * @param self The SecureOperationState to modify.
     * @param roleHash The role hash to remove the function permission from.
     * @param functionSelector The function selector to remove from the role.
     * @notice When the selector is registered, reverts **`GrantNotRevocable`** if **`isGrantRevocable == false`**
     *         (no role may drop this grant). When **`isGrantRevocable == true`**, the grant may be removed from
     *         any role, including protected system roles; **`isProtected`** on the schema still blocks
     *         **`unregisterFunction`** independently, and **`removeRole`** still blocks protected roles.
     */
    function removeFunctionFromRole(
        SecureOperationState storage self,
        bytes32 roleHash,
        bytes4 functionSelector
    ) public {
        // Check if role exists (checks both roles mapping and supportedRolesSet)
        _validateRoleExists(self, roleHash);
        
        if (self.supportedFunctionsSet.contains(bytes32(functionSelector))) {
            FunctionSchema memory functionSchema = self.functions[functionSelector];
            if (!functionSchema.isGrantRevocable) {
                revert SharedValidation.GrantNotRevocable(functionSelector);
            }
        }
        
        // Remove the function permission
        Role storage role = self.roles[roleHash];
        delete role.functionPermissions[functionSelector];
        if (!role.functionSelectorsSet.remove(bytes32(functionSelector))) {
            revert SharedValidation.ResourceNotFound(bytes32(functionSelector));
        }
    }

    /**
     * @dev Checks if a wallet has permission for a specific function and action.
     * @param self The SecureOperationState to check.
     * @param wallet The wallet address to check.
     * @param functionSelector The function selector to check permissions for.
     * @param requestedAction The specific action being requested.
     * @return True if the wallet has permission for the function and action, false otherwise.
     * @notice Gas scales with the number of roles assigned to `wallet` (reverse index), not with total system roles.
     *         Total distinct roles in the system is bounded by `MAX_ROLES`. Each step uses `functionSelectorsSet.contains`
     *         for the given selector (O(1) in permissions count for that role).
     */
    function hasActionPermission(
        SecureOperationState storage self,
        address wallet,
        bytes4 functionSelector,
        TxAction requestedAction
    ) public view returns (bool) {
        // OPTIMIZED: walletRoles[wallet] lists only this wallet's roles instead of scanning every role in the system.
        EnumerableSet.Bytes32Set storage walletRolesSet = self.walletRoles[wallet];
        uint256 rolesLength = walletRolesSet.length();
        
        for (uint i = 0; i < rolesLength; i++) {
            bytes32 roleHash = walletRolesSet.at(i);
            
            // Use the dedicated role permission check function
            if (roleHasActionPermission(self, roleHash, functionSelector, requestedAction)) {
                return true;
            }
        }
        return false;
    }

    /**
     * @dev Checks if a wallet has view permission for any role (privacy function access)
     * @param self The SecureOperationState to check.
     * @param wallet The wallet address to check.
     * @return True if the wallet has view permission, false otherwise.
     */
    function hasAnyRole(
        SecureOperationState storage self,
        address wallet
    ) public view returns (bool) {
        // OPTIMIZED: Use reverse index - O(1) check instead of O(n) iteration
        // This provides significant gas savings when there are many roles
        return self.walletRoles[wallet].length() > 0;
    }

    /**
     * @dev Checks if a specific role has permission for a function and action.
     * @param self The SecureOperationState to check.
     * @param roleHash The role hash to check.
     * @param functionSelector The function selector to check permissions for.
     * @param requestedAction The specific action being requested.
     * @return True if the role has permission for the function and action, false otherwise.
     * @notice Uses only whether the role lists `functionSelector` and the action bitmap. It does **not** read
     *         `FunctionPermission.handlerForSelectors` at runtime; that array is validated at **`addFunctionToRole`**
     *         against the function schema (`_validateHandlerForSelectors`). Handler↔execution wiring at use time is
     *         enforced **globally** in strict mode via **`_validateExecutionAndHandlerPermissions`**, not per stored role row.
     */
    function roleHasActionPermission(
        SecureOperationState storage self,
        bytes32 roleHash,
        bytes4 functionSelector,
        TxAction requestedAction
    ) public view returns (bool) {
        Role storage role = self.roles[roleHash];
        
        // Check if function has permissions
        if (!role.functionSelectorsSet.contains(bytes32(functionSelector))) {
            return false;
        }
        
        FunctionPermission storage permission = role.functionPermissions[functionSelector];
        
        return hasActionInBitmap(permission.grantedActionsBitmap, requestedAction);
    }

    // ============ FUNCTION MANAGEMENT FUNCTIONS ============

    /**
     * @dev Registers a function access control with specified permissions.
     * @param self The SecureOperationState to check.
     * @param functionSignature Function signature (e.g., "transfer(address,uint256)") or function name.
     * @param functionSelector Hash identifier for the function.
     * @param operationName The name of the operation type.
     * @param supportedActionsBitmap Bitmap of permissions required to execute this function.
     * @param enforceHandlerRelations When true (strict mode), handlerForSelectors in role permissions must match this schema's handlerForSelectors at use time. When false (flexible mode), forward references are allowed.
     * @param isProtected Whether the function schema is protected from **unregister** (`unregisterFunction`).
     * @param isGrantRevocable When false, `removeFunctionFromRole` cannot remove this selector from any role; when true, grants may be removed from any role, including protected system roles.
     * @param handlerForSelectors Non-empty array required - execution selectors must contain self-reference, handler selectors must point to execution selectors.
     * @custom:security OPERATIONAL MODES: We do not require handlerForSelectors[i] to be in supportedFunctionsSet at registration.
     *         - Strict mode (enforceHandlerRelations == true): at use time (_validateHandlerForSelectors) we require role permissions' handlerForSelectors to match this schema's handlerForSelectors; registration order is flexible.
     *         - Flexible mode (enforceHandlerRelations == false): validation is skipped; forward references and unregistered selectors are allowed by design. Callers select the mode per schema.
     */
    function registerFunction(
        SecureOperationState storage self,
        string memory functionSignature,
        bytes4 functionSelector,
        string memory operationName,
        uint16 supportedActionsBitmap,
        bool enforceHandlerRelations,
        bool isProtected,
        bool isGrantRevocable,
        bytes4[] memory handlerForSelectors
    ) public {
        // Validate that functionSignature matches functionSelector
        // Note: NATIVE_TRANSFER_SELECTOR uses a reserved signature that represents native token transfers
        // and doesn't correspond to a real function, but still requires signature validation
        bytes4 derivedSelector = bytes4(keccak256(bytes(functionSignature)));
        if (derivedSelector != functionSelector) {
            revert SharedValidation.FunctionSelectorMismatch(functionSelector, derivedSelector);
        }
        // Derive operation type from operation name
        bytes32 derivedOperationType = keccak256(bytes(operationName));

        // Validate handlerForSelectors: non-empty and all selectors are non-zero.
        // We do NOT require handlerForSelectors[i] to be in supportedFunctionsSet here.
        // Operational mode is controlled by enforceHandlerRelations: strict mode validates at use time;
        // flexible mode allows forward references and unregistered selectors by design. See @custom:security OPERATIONAL MODES above.
        if (handlerForSelectors.length == 0) {
            revert SharedValidation.OperationFailed();
        }
        for (uint256 i = 0; i < handlerForSelectors.length; i++) {
            if (handlerForSelectors[i] == bytes4(0)) {
                revert SharedValidation.ResourceNotFound(bytes32(0)); // Zero selector is invalid
            }
        }
        
        // register the operation type if it's not already in the set
        SharedValidation.validateOperationTypeNotZero(derivedOperationType);
        if (self.supportedOperationTypesSet.add(derivedOperationType)) {
            // do nothing
        }
        
        // Validate function count limit
        SharedValidation.validateFunctionCount(
            self.supportedFunctionsSet.length(),
            MAX_FUNCTIONS
        );
        
        // Check if function already exists in the set
        if (self.supportedFunctionsSet.contains(bytes32(functionSelector))) {
            revert SharedValidation.ResourceAlreadyExists(bytes32(functionSelector));
        }
        
        FunctionSchema storage schema = self.functions[functionSelector];
        schema.functionSignature = functionSignature;
        schema.functionSelector = functionSelector;
        schema.operationType = derivedOperationType;
        schema.operationName = operationName;
        schema.supportedActionsBitmap = supportedActionsBitmap;
        schema.enforceHandlerRelations = enforceHandlerRelations;
        schema.isProtected = isProtected;
        schema.isGrantRevocable = isGrantRevocable;
        schema.handlerForSelectors = handlerForSelectors;
        
        // Add to supportedFunctionsSet
        if (!self.supportedFunctionsSet.add(bytes32(functionSelector))) {
            revert SharedValidation.OperationFailed();
        }
    }

    /**
     * @dev Unregisters a function schema from the system.
     * @param self The SecureOperationState to modify.
     * @param functionSelector The function selector to unregister.
     * @param safeRemoval If true, reverts with ResourceAlreadyExists when any role still references this function.
     *        The safeRemoval check is done inside this function (iterating supportedRolesSet directly) for efficiency.
     * @notice Security: Cannot unregister protected function schemas to maintain system integrity.
     * @notice Cleanup: Automatically removes unused operation types from supportedOperationTypesSet.
     * @notice **Whitelist / hooks:** Per-selector `functionTargetWhitelist` and `functionTargetHooks` are **not**
     *         cleared on unregister. Stale entries are inert while the selector is absent from
     *         `supportedFunctionsSet` (whitelist checks revert `ResourceNotFound`). If the selector is re-registered
     *         later, prior whitelist/hook rows reappear. Operators should clear these via `REMOVE_TARGET_FROM_WHITELIST`
     *         / `clearHook` before or after unregister if a clean slate is desired.
     * @notice **Role grants with `safeRemoval == false`:** Roles may retain `FunctionPermission` entries for the
     *         unregistered selector; execution paths will revert because the schema no longer exists, but
     *         `roleHasActionPermission` still returns true for the orphan row. Use `safeRemoval == true` or
     *         strip role grants before unregister when state consistency matters.
     */
    function unregisterFunction(
        SecureOperationState storage self,
        bytes4 functionSelector,
        bool safeRemoval
    ) public {
        // Security check: Prevent removing protected function schemas
        // MUST check BEFORE removing from set to avoid inconsistent state
        if (self.functions[functionSelector].isProtected) {
            revert SharedValidation.CannotModifyProtected(bytes32(functionSelector));
        }

        // If safeRemoval: ensure no role references this function. Iterate supportedRolesSet directly for efficiency.
        if (safeRemoval) {
            uint256 rolesLength = self.supportedRolesSet.length();
            for (uint256 i = 0; i < rolesLength; i++) {
                bytes32 roleHash = self.supportedRolesSet.at(i);
                if (self.roles[roleHash].functionSelectorsSet.contains(bytes32(functionSelector))) {
                    revert SharedValidation.ResourceAlreadyExists(bytes32(functionSelector));
                }
            }
        }

        // Store operation type before deletion (needed for cleanup check)
        bytes32 operationType = self.functions[functionSelector].operationType;

        // Clear the function schema data
        // Remove the function schema from the supported functions set (O(1) operation)
        // MUST remove BEFORE checking if operation type is still in use, otherwise
        // _getFunctionsByOperationType will still find this function selector
        delete self.functions[functionSelector];
        if (!self.supportedFunctionsSet.remove(bytes32(functionSelector))) {
            revert SharedValidation.ResourceNotFound(bytes32(functionSelector));
        }

        // Check if the operation type is still in use by other functions.
        // Now that the function has been removed, this will correctly detect if the
        // operation type is no longer in use.
        bytes4[] memory functionsUsingOperationType = _getFunctionsByOperationType(self, operationType);
        if (functionsUsingOperationType.length == 0) {
            // Remove the operation type from supported operation types set if no longer in use
            if (!self.supportedOperationTypesSet.remove(operationType)) {
                // This should never happen, but defensive check for safety
                revert SharedValidation.OperationFailed();
            } 
        }
    }

    /**
     * @dev Adds a target address to the whitelist for a function selector.
     * @param self The SecureOperationState to modify.
     * @param functionSelector The function selector whose whitelist will be updated.
     * @param target The target address to add to the whitelist.
     * @notice There is no on-chain cap on how many targets may be listed per selector (unlike `MAX_HOOKS_PER_SELECTOR`
     *         for hooks). Execution still uses O(1) membership checks; only enumeration helpers scale with set size.
     * @notice `NATIVE_TRANSFER_SELECTOR` reverts `NotSupported`: native-transfer destinations are not whitelist-gated
     *         (see `_validateTargetWhitelist`), so listing them would be meaningless configuration.
     * @dev The native-selector check compares `uint32` casts of the `bytes4` values; equality is the same as
     *      `bytes4 == bytes4`, with a smaller compiled form under the current optimizer.
     */
    function addTargetToWhitelist(
        SecureOperationState storage self,
        bytes4 functionSelector,
        address target
    ) public {
        SharedValidation.validateNotZeroAddress(target);

        // Native transfer selector is not whitelist-gated
        if (uint32(functionSelector) == uint32(NATIVE_TRANSFER_SELECTOR)) {
            revert SharedValidation.NotSupported();
        }

        // Function selector must be registered in the schema set
        if (!self.supportedFunctionsSet.contains(bytes32(functionSelector))) {
            revert SharedValidation.ResourceNotFound(bytes32(functionSelector));
        }

        EnumerableSet.AddressSet storage set = self.functionTargetWhitelist[functionSelector];
        if (!set.add(target)) {
            revert SharedValidation.ItemAlreadyExists(target);
        }
    }

    /**
     * @dev Removes a target address from the whitelist for a function selector.
     * @param self The SecureOperationState to modify.
     * @param functionSelector The function selector whose whitelist will be updated.
     * @param target The target address to remove from the whitelist.
     * @notice Allowed for every selector, including `NATIVE_TRANSFER_SELECTOR` (clears stale rows; validation ignores them).
     */
    function removeTargetFromWhitelist(
        SecureOperationState storage self,
        bytes4 functionSelector,
        address target
    ) public {
        SharedValidation.validateNotZeroAddress(target);

        EnumerableSet.AddressSet storage set = self.functionTargetWhitelist[functionSelector];
        if (!set.remove(target)) {
            revert SharedValidation.ItemNotFound(target);
        }
    }

    /**
     * @notice Validates attached `PaymentDetails` at request and execution (whitelist policy).
     * @dev No-op when both amounts are zero. Otherwise `_validateTargetWhitelist` for
     *      `ATTACHED_PAYMENT_RECIPIENT_SELECTOR` and, when `erc20TokenAmount > 0`, `ERC20_TRANSFER_SELECTOR` (non-zero
     *      target enforced inside `_validateTargetWhitelist`). Invoked from `txRequestWithPayment`, `requestAndApprove`,
     *      and `executeAttachedPayment`.
     * @param self The secure operation state.
     * @param payment Attached payment fields.
     */
    function _validateAttachedPaymentPolicy(
        SecureOperationState storage self,
        PaymentDetails memory payment
    ) private view {
        if (payment.nativeTokenAmount == 0 && payment.erc20TokenAmount == 0) {
            return;
        }
        _validateTargetWhitelist(self, ATTACHED_PAYMENT_RECIPIENT_SELECTOR, payment.recipient);
        if (payment.erc20TokenAmount > 0) {
            _validateTargetWhitelist(self, ERC20_TRANSFER_SELECTOR, payment.erc20TokenAddress);
        }
    }

    /**
     * @dev Validates that the target address is whitelisted for the given function selector.
     *      Reverts if `target` is the zero address (`validateNotZeroAddress`) first.
     *      Reverts if `functionSelector` is not registered in `supportedFunctionsSet` (no silent skip).
     *      Internal contract calls (`target == address(this)`) are always allowed once the selector is registered.
     *      `NATIVE_TRANSFER_SELECTOR` destinations are open once the selector is registered: the destination is a
     *      payee, not a call target, so it is not whitelist-gated (any rows left under that key are ignored).
     * @param self The SecureOperationState to check.
     * @param functionSelector The function selector being executed.
     * @param target The target contract address.
     * @notice For every other selector, target MUST be present in functionTargetWhitelist[functionSelector] unless
     *         target is address(this). If whitelist is empty (no entries), no targets are allowed - explicit deny.
     * @notice Attached payments use `ATTACHED_PAYMENT_RECIPIENT_SELECTOR` and `ERC20_TRANSFER_SELECTOR`;
     *         see `_validateAttachedPaymentPolicy`. Deployments using attached payouts must register those schemas.
     * @notice Gas: Membership check only (`EnumerableSet.contains`); does not scan the full whitelist.
     */
    function _validateTargetWhitelist(
        SecureOperationState storage self,
        bytes4 functionSelector,
        address target
    ) internal view {
        SharedValidation.validateNotZeroAddress(target);

        if (!self.supportedFunctionsSet.contains(bytes32(functionSelector))) {
            revert SharedValidation.ResourceNotFound(bytes32(functionSelector));
        }

        // Native-transfer destinations are open (payee, not call target; empty calldata via buildCallData).
        if (functionSelector == NATIVE_TRANSFER_SELECTOR) {
            return;
        }

        // SECURITY: Internal contract calls are always allowed
        // This enables internal execution functions to work without whitelist configuration
        if (target == address(this)) {
            return;
        }

        EnumerableSet.AddressSet storage set = self.functionTargetWhitelist[functionSelector];

        // If target is in whitelist, validation passes
        if (set.contains(target)) {
            return;
        }

        // Target is not whitelisted for this function selector.
        revert SharedValidation.TargetNotWhitelisted(target, functionSelector);
    }

    /**
     * @dev Returns all whitelisted target addresses for a function selector.
     * @param self The SecureOperationState to check.
     * @param functionSelector The function selector to query.
     * @return Array of whitelisted target addresses.
     * @notice Access control should be enforced by the calling contract.
     * @notice Gas / return size scale linearly with whitelist length (full set materialization).
     */
    function getFunctionWhitelistTargets(
        SecureOperationState storage self,
        bytes4 functionSelector
    ) public view returns (address[] memory) {
        EnumerableSet.AddressSet storage set = self.functionTargetWhitelist[functionSelector];
        return _convertAddressSetToArray(set);
    }

    // ============ SYSTEM MACRO SELECTORS ============

    /**
     * @dev Adds a function selector to the system macro selectors set.
     *      Macro selectors are allowed to target address(this) for system-level operations (e.g. native transfer).
     * @param self The SecureOperationState to modify.
     * @param functionSelector The function selector to add (e.g. NATIVE_TRANSFER_SELECTOR).
     */
    function addMacroSelector(
        SecureOperationState storage self,
        bytes4 functionSelector
    ) public {
        SharedValidation.validateHandlerSelector(functionSelector);
        bytes32 sel = bytes32(functionSelector);
        if (!self.systemMacroSelectorsSet.add(sel)) {
            revert SharedValidation.ResourceAlreadyExists(sel);
        }
    }

    /**
     * @dev Returns true if the given function selector is in the system macro selectors set.
     * @param self The SecureOperationState to check.
     * @param functionSelector The function selector to check.
     */
    function isMacroSelector(
        SecureOperationState storage self,
        bytes4 functionSelector
    ) public view returns (bool) {
        return self.systemMacroSelectorsSet.contains(bytes32(functionSelector));
    }

    // ============ FUNCTION TARGET HOOKS MANAGEMENT ============

    /**
     * @dev Sets (adds) a hook contract for a function selector.
     * @param self The SecureOperationState to modify.
     * @param functionSelector The function selector whose hooks will be updated.
     * @param hook The hook contract address to add (must not be zero).
     */
    function setHook(
        SecureOperationState storage self,
        bytes4 functionSelector,
        address hook
    ) public {
        SharedValidation.validateNotZeroAddress(hook);

        // Function selector must be registered in the schema set
        if (!self.supportedFunctionsSet.contains(bytes32(functionSelector))) {
            revert SharedValidation.ResourceNotFound(bytes32(functionSelector));
        }

        EnumerableSet.AddressSet storage set = self.functionTargetHooks[functionSelector];
        
        // Validate hook count limit
        SharedValidation.validateHookCount(
            set.length(),
            MAX_HOOKS_PER_SELECTOR
        );
        
        if (!set.add(hook)) {
            revert SharedValidation.ItemAlreadyExists(hook);
        }
    }

    /**
     * @dev Clears (removes) a hook contract for a function selector.
     * @param self The SecureOperationState to modify.
     * @param functionSelector The function selector whose hooks will be updated.
     * @param hook The hook contract address to remove (must not be zero).
     */
    function clearHook(
        SecureOperationState storage self,
        bytes4 functionSelector,
        address hook
    ) public {
        SharedValidation.validateNotZeroAddress(hook);

        EnumerableSet.AddressSet storage set = self.functionTargetHooks[functionSelector];
        if (!set.remove(hook)) {
            revert SharedValidation.ItemNotFound(hook);
        }
    }

    /**
     * @dev Returns all configured hooks for a function selector.
     * @param self The SecureOperationState to check.
     * @param functionSelector The function selector to query.
     * @return Array of hook contract addresses.
     * @notice Access control should be enforced by the calling contract.
     */
    function getHooks(
        SecureOperationState storage self,
        bytes4 functionSelector
    ) public view returns (address[] memory) {
        EnumerableSet.AddressSet storage set = self.functionTargetHooks[functionSelector];
        return _convertAddressSetToArray(set);
    }

    /**
     * @dev Returns all function schemas that use a specific operation type.
     * @param self The SecureOperationState to check.
     * @param operationType The operation type to search for.
     * @return Array of function selectors that use the specified operation type.
     * @notice Access control should be enforced by the calling contract.
     */
    function getFunctionsByOperationType(
        SecureOperationState storage self,
        bytes32 operationType
    ) public view returns (bytes4[] memory) {
        return _getFunctionsByOperationType(self, operationType);
    }

    /**
     * @dev Internal: Returns all function schemas that use a specific operation type.
     * Used by unregisterFunction and getFunctionsByOperationType.
     */
    function _getFunctionsByOperationType(
        SecureOperationState storage self,
        bytes32 operationType
    ) internal view returns (bytes4[] memory) {
        uint256 functionsLength = self.supportedFunctionsSet.length();
        bytes4[] memory tempResults = new bytes4[](functionsLength);
        uint256 resultCount = 0;
        
        for (uint i = 0; i < functionsLength; i++) {
            bytes4 functionSelector = bytes4(self.supportedFunctionsSet.at(i));
            FunctionSchema memory functionSchema = self.functions[functionSelector];
            if (functionSchema.operationType == operationType) {
                tempResults[resultCount] = functionSelector;
                resultCount++;
            }
        }
        
        bytes4[] memory result = new bytes4[](resultCount);
        for (uint i = 0; i < resultCount; i++) {
            result[i] = tempResults[i];
        }
        
        return result;
    }


    // ============ BACKWARD COMPATIBILITY FUNCTIONS ============

    /**
     * @dev Gets all pending transaction IDs
     * @param self The SecureOperationState to check
     * @return Array of pending transaction IDs
     * @notice Access control should be enforced by the calling contract.
     * @notice Full enumeration of `pendingTransactionsSet`. State-changing engine paths add/remove by id only and
     *         do not walk the entire pending set.
     */
    function getPendingTransactions(SecureOperationState storage self) public view returns (uint256[] memory) {
        return _convertUintSetToArray(self.pendingTransactionsSet);
    }

    /**
     * @dev Gets all supported roles as an array
     * @param self The SecureOperationState to check
     * @return Array of supported role hashes
     * @notice Access control should be enforced by the calling contract.
     */
    function getSupportedRoles(SecureOperationState storage self) public view returns (bytes32[] memory) {
        return _convertBytes32SetToArray(self.supportedRolesSet);
    }

    /**
     * @dev Gets all supported function selectors as an array
     * @param self The SecureOperationState to check
     * @return Array of supported function selectors
     * @notice Access control should be enforced by the calling contract.
     */
    function getSupportedFunctions(SecureOperationState storage self) public view returns (bytes4[] memory) {
        return _convertBytes4SetToArray(self.supportedFunctionsSet);
    }

    /**
     * @dev Gets all supported operation types as an array
     * @param self The SecureOperationState to check
     * @return Array of supported operation type hashes
     * @notice Access control should be enforced by the calling contract.
     */
    function getSupportedOperationTypes(SecureOperationState storage self) public view returns (bytes32[] memory) {
        return _convertBytes32SetToArray(self.supportedOperationTypesSet);
    }

    /**
     * @dev Gets the authorized wallet at a specific index from a role
     * @param self The SecureOperationState to check
     * @param roleHash The role hash to get the wallet from
     * @param index The index position of the wallet to retrieve
     * @return The authorized wallet address at the specified index
     */
    function getAuthorizedWalletAt(SecureOperationState storage self, bytes32 roleHash, uint256 index) public view returns (address) {
        Role storage role = self.roles[roleHash];
        SharedValidation.validateIndexInBounds(index, role.authorizedWallets.length());
        return role.authorizedWallets.at(index);
    }

    /**
     * @dev Gets all authorized wallets for a role
     * @param self The SecureOperationState to check
     * @param roleHash The role hash
     * @return Array of authorized wallet addresses
     * @notice Access control should be enforced by the calling contract.
     */
    function getAuthorizedWallets(
        SecureOperationState storage self,
        bytes32 roleHash
    ) public view returns (address[] memory) {
        Role storage role = self.roles[roleHash];
        uint256 walletCount = role.walletCount;

        address[] memory wallets = new address[](walletCount);
        for (uint256 i = 0; i < walletCount; i++) {
            wallets[i] = getAuthorizedWalletAt(self, roleHash, i);
        }

        return wallets;
    }

    /**
     * @dev Gets all function permissions for a role as an array for backward compatibility
     * @param self The SecureOperationState to check
     * @param roleHash The role hash to get function permissions from
     * @return Array of function permissions with arrays (for external API)
     * @notice Access control should be enforced by the calling contract.
     */
    function getRoleFunctionPermissions(SecureOperationState storage self, bytes32 roleHash) public view returns (FunctionPermission[] memory) {
        Role storage role = self.roles[roleHash];
        
        uint256 length = role.functionSelectorsSet.length();
        FunctionPermission[] memory result = new FunctionPermission[](length);
        
        for (uint256 i = 0; i < length; i++) {
            bytes4 functionSelector = bytes4(role.functionSelectorsSet.at(i));
            result[i] = role.functionPermissions[functionSelector];
        }
        
        return result;
    }

    /**
     * @dev Gets all roles assigned to a wallet using the reverse index
     * @param self The SecureOperationState to check
     * @param wallet The wallet address to get roles for
     * @return Array of role hashes assigned to the wallet
     * @notice Access control should be enforced by the calling contract.
     * @notice This function uses the reverse index (walletRoles) for efficient O(n) lookup where n = wallet's role count
     */
    function getWalletRoles(SecureOperationState storage self, address wallet) public view returns (bytes32[] memory) {
        EnumerableSet.Bytes32Set storage walletRolesSet = self.walletRoles[wallet];
        return _convertBytes32SetToArray(walletRolesSet);
    }

    // ============ META-TRANSACTION SUPPORT FUNCTIONS ============

    /**
     * @dev Gets the current nonce for a specific signer.
     * @param self The SecureOperationState to check.
     * @param signer The address of the signer.
     * @return The current nonce for the signer.
     * @notice Access control should be enforced by the calling contract.
     */
    function getSignerNonce(SecureOperationState storage self, address signer) public view returns (uint256) {
        return self.signerNonces[signer];
    }

    /**
     * @dev Increments the nonce for a specific signer.
     * @param self The SecureOperationState to modify.
     * @param signer The address of the signer.
     */
    function incrementSignerNonce(SecureOperationState storage self, address signer) private {
        self.signerNonces[signer]++;
    }

    /**
     * @dev Verifies the signature of a meta-transaction over an existing pending transaction (approve / cancel).
     *      The digest binds the real, stored `txId`. Two PENDING transactions with identical params, payment and release
     *      time differ only by `txId`, so a signature for one cannot be used on the other.
     * @param self The SecureOperationState to check against
     * @param metaTx The meta-transaction containing the signature to verify
     * @return True if the signature is valid, false otherwise
     * @notice Nonce is **per signer** and **strictly sequential** for replay protection (`nonce` must equal `signerNonces[signer]`).
     *         Different signers have independent counters; same-signer submissions must be ordered by relayers—by design.
     */
    function verifySignature(
        SecureOperationState storage self,
        MetaTransaction memory metaTx
    ) private view returns (bool) {
        // Approve/cancel: digest includes the real PENDING txId
        _validateTxStatus(self, metaTx.txRecord.txId, TxStatus.PENDING);
        return _verifyMetaTxCommon(self, metaTx);
    }

    /**
     * @dev Verifies a request-and-approve signature before any state write. The signed `txId` must be `0`; the ledger id
     *      is assigned when the record is created. Reverts on any failure.
     * @param self The SecureOperationState to check against
     * @param metaTx The meta-transaction containing the signature to verify
     */
    function _verifyNewMetaTxSignature(SecureOperationState storage self, MetaTransaction memory metaTx) private view {
        SharedValidation.validateTransactionId(metaTx.txRecord.txId, 0);
        _verifyMetaTxCommon(self, metaTx);
    }

    /**
     * @dev Checks shared by meta approve/cancel (`verifySignature`) and request-and-approve (`_verifyNewMetaTxSignature`):
     *      signature length, requester, chain id, deadline, gas price, signer nonce, handler-contract binding,
     *      signer RBAC (handler + execution selector) and EIP-712 recovery. Reverts on any failure.
     * @param self The SecureOperationState to check against
     * @param metaTx The meta-transaction containing the signature to verify
     * @return True if the signature is valid
     */
    function _verifyMetaTxCommon(SecureOperationState storage self, MetaTransaction memory metaTx) private view returns (bool) {
        SharedValidation.validateSignatureLength(metaTx.signature);

        // Transaction parameters validation
        SharedValidation.validateNotZeroAddress(metaTx.txRecord.params.requester);
        
        // Meta-transaction parameters validation
        SharedValidation.validateChainId(metaTx.params.chainId);
        SharedValidation.validateMetaTxDeadline(metaTx.params.deadline);
        
        // Gas price validation (if applicable)
        SharedValidation.validateGasPrice(metaTx.params.maxGasPrice);
        
        // Validate signer-specific nonce
        SharedValidation.validateNonce(metaTx.params.nonce, getSignerNonce(self, metaTx.params.signer));

        // Bind signed handlerContract to the verifying contract (EIP-712 verifyingContract).
        // NOTE: Entrypoint binding to the wrapper selector (msg.sig) must be enforced in the wrapper context
        // (e.g. BaseStateMachine), not here, because EngineBlox execute via external-library DELEGATECALL.
        if (metaTx.params.handlerContract != address(this)) {
            revert SharedValidation.MetaTxHandlerContractMismatch(metaTx.params.handlerContract, address(this));
        }

        // Authorization check - verify signer has meta-transaction signing permissions for the function and action
        bool isHandlerAuthorized = hasActionPermission(self, metaTx.params.signer, metaTx.params.handlerSelector, metaTx.params.action);
        bool isExecutionAuthorized = hasActionPermission(self, metaTx.params.signer, metaTx.txRecord.params.executionSelector, metaTx.params.action);
        if (!isHandlerAuthorized || !isExecutionAuthorized) {
            revert SharedValidation.SignerNotAuthorized(metaTx.params.signer);
        }
          
        // Signature verification
        bytes32 messageHash = generateMessageHash(metaTx);
        address recoveredSigner = recoverSigner(messageHash, metaTx.signature);
        if (recoveredSigner != metaTx.params.signer) revert SharedValidation.InvalidSignature(metaTx.signature);

        return true;
    }

    /**
     * @dev Generates the EIP-712 message hash for the meta-transaction.
     *      Uses selective MetaTxRecord (txId, params, payment only) with standard EIP-712 type hashes
     *      so that eth_signTypedData_v4 (and equivalent) can reproduce the same digest when given
     *      matching domain + types:
     *
     *      - primaryType: MetaTransaction
     *      - domain: { name: "Bloxchain", version: VERSION ("1.1.0"), chainId, verifyingContract }
     *      - types: MetaTransaction, MetaTxRecord, TxParams, MetaTxParams, PaymentDetails
     *
     *      Integrators MAY:
     *      - use typed-data signing (eth_signTypedData_v4 / signTypedData) with the above domain/types, or
     *      - sign the resulting digest as a raw hash (e.g. account.sign({ hash: contractDigest })).
     *
     *      In all cases, on-chain verification uses recoverSigner(messageHash, signature) which applies
     *      ecrecover(messageHash, v, r, s) with no personal_sign / EIP-191 prefix.
     *
     *      The resulting digest is also written into the `message` field of helper-built `MetaTransaction`
     *      structs so integrators can use it directly without recomputing the hash client-side.
     * @param metaTx The meta-transaction to generate the hash for
     * @return The EIP-712 digest (no prefix; use standard recovery)
     */
    function generateMessageHash(MetaTransaction memory metaTx) private view returns (bytes32) {
        bytes32 domainSeparator = keccak256(
            abi.encode(
                DOMAIN_SEPARATOR_TYPE_HASH,
                PROTOCOL_NAME_HASH,
                keccak256(bytes(VERSION)),
                block.chainid,
                address(this)
            )
        );

        TxParams memory tp = metaTx.txRecord.params;
        bytes32 txParamsStructHash = keccak256(abi.encode(
            TX_PARAMS_TYPE_HASH,
            tp.requester,
            tp.target,
            tp.value,
            tp.gasLimit,
            tp.operationType,
            tp.executionSelector,
            keccak256(tp.executionParams)
        ));

        PaymentDetails memory payment = metaTx.txRecord.payment;
        bytes32 paymentStructHash = keccak256(abi.encode(
            PAYMENT_DETAILS_TYPE_HASH,
            payment.recipient,
            payment.nativeTokenAmount,
            payment.erc20TokenAddress,
            payment.erc20TokenAmount
        ));

        bytes32 metaTxRecordStructHash = keccak256(abi.encode(
            META_TX_RECORD_TYPE_HASH,
            metaTx.txRecord.txId,
            txParamsStructHash,
            paymentStructHash
        ));

        MetaTxParams memory mp = metaTx.params;
        bytes32 metaTxParamsStructHash = keccak256(abi.encode(
            META_TX_PARAMS_TYPE_HASH,
            mp.chainId,
            mp.nonce,
            mp.handlerContract,
            mp.handlerSelector,
            uint8(mp.action),
            mp.deadline,
            mp.maxGasPrice,
            mp.signer
        ));

        bytes32 structHash = keccak256(abi.encode(
            META_TX_TYPE_HASH,
            metaTxRecordStructHash,
            metaTxParamsStructHash,
            keccak256(metaTx.data)
        ));

        return keccak256(abi.encodePacked(
            "\x19\x01",
            domainSeparator,
            structHash
        ));
    }

    /**
     * @dev Recovers the signer from the EIP-712 digest and signature. Uses standard EIP-712 recovery (no message prefix).
     *
     *      Integrators have two equivalent options:
     *      - Use typed-data signing (eth_signTypedData_v4 / signTypedData) with:
     *          - primaryType: MetaTransaction
     *          - domain: { name: "Bloxchain", version: VERSION ("1.1.0"), chainId, verifyingContract }
     *          - types: MetaTransaction, MetaTxRecord, TxParams, MetaTxParams, PaymentDetails
     *        In this case the wallet computes the same digest as generateMessageHash and signs it.
     *      - Sign the digest returned by generateMessageHash as a raw hash—e.g.
     *        account.sign({ hash: contractDigest }) or equivalent raw-hash signing API—with no
     *        EIP-191/personal prefix.
     *
     *      In all cases, this function applies ecrecover(messageHash, v, r, s) over the raw EIP-712 digest.
     *      personal_sign / EIP-191-prefixed signatures remain incompatible.
     *
     * @param messageHash The EIP-712 digest (keccak256("\x19\x01" || domainSeparator || structHash))
     * @param signature The signature (r, s, v)
     * @return The address of the signer
     */
    function recoverSigner(bytes32 messageHash, bytes memory signature) public pure returns (address) {
        SharedValidation.validateSignatureLength(signature);

        bytes32 r;
        bytes32 s;
        uint8 v;

        // More efficient assembly block with better memory safety
        assembly {
            // First 32 bytes stores the length of the signature
            // add(signature, 32) = pointer of sig + 32
            // effectively, skips first 32 bytes of signature
            r := mload(add(signature, 0x20))
            // add(signature, 64) = pointer of sig + 64
            // effectively, skips first 64 bytes of signature
            s := mload(add(signature, 0x40))
            // add(signature, 96) = pointer of sig + 96
            // effectively, skips first 96 bytes of signature
            // byte(0, mload(add(signature, 96))) = first byte of the next 32 bytes
            v := byte(0, mload(add(signature, 0x60)))
        }

        // EIP-2 still allows signature malleability for ecrecover(). Remove this possibility and make the signature
        // unique. Appendix F in the Ethereum Yellow paper (https://ethereum.github.io/yellowpaper/paper.pdf), defines
        // the valid range for s in (301): 0 < s < secp256k1n ÷ 2 + 1, and for v in (302): v ∈ {27, 28}
        SharedValidation.validateSignatureParams(s, v);

        address signer = ecrecover(messageHash, v, r, s);
        SharedValidation.validateRecoveredSigner(signer);

        return signer;
    }


    /**
     * @dev Creates an unsigned meta-transaction for a new (request-and-approve) operation.
     * @notice The returned `txRecord.txId` is `0` and `message` is the digest over that value. Preview fields
     *         (`releaseTime`, `status`) are informational; the ledger id is assigned when `requestAndApprove` creates
     *         the record. Read it from the result or the `TransactionEvent` log, not from this preview.
     */
    function generateUnsignedForNewMetaTx(
        SecureOperationState storage self,
        TxParams memory txParams,
        MetaTxParams memory metaTxParams
    ) public view returns (MetaTransaction memory) {
        SharedValidation.validateNotZeroAddress(txParams.target);
        
        TxRecord memory txRecord = createTxRecord(
            self,
            txParams.requester,
            txParams.target,
            txParams.value,
            txParams.gasLimit,
            txParams.operationType,
            txParams.executionSelector,
            txParams.executionParams,
            _emptyPayment()
        );
        txRecord.txId = 0; // request-and-approve signs 0; ledger id is assigned when the record is created

         return generateMetaTransaction(self, txRecord, metaTxParams);
    }

    /**
     * @dev Creates a meta-transaction for an existing transaction
     */
    function generateUnsignedForExistingMetaTx(
        SecureOperationState storage self,
        uint256 txId,
        MetaTxParams memory metaTxParams
    ) public view returns (MetaTransaction memory) {
        TxRecord memory txRecord = getTxRecord(self, txId);
        if (txRecord.txId != txId) revert SharedValidation.ResourceNotFound(bytes32(uint256(txId)));
        
        return generateMetaTransaction(self, txRecord, metaTxParams);
    }

    /**
     * @notice Creates a meta-transaction structure with populated nonce from storage
     * @dev Initializes a MetaTransaction with transaction record data and empty signature fields.
     *      The nonce is populated directly from storage for security. The caller is responsible 
     *      for filling in the following fields:
     *      - handlerContract: The contract that will handle the meta-transaction
     *      - handlerSelector: The function selector for the handler
     *      - deadline: The timestamp after which the meta-transaction expires
     *      - maxGasPrice: The maximum gas price allowed for execution
     *      - signer: The address that will sign the meta-transaction
     * @param self The SecureOperationState to reference for nonce
     * @param txRecord The transaction record to include in the meta-transaction
     * @param metaTxParams The meta-transaction parameters to include in the meta-transaction
     * @return MetaTransaction A new meta-transaction structure with default values
     */
    function generateMetaTransaction(
        SecureOperationState storage self,
        TxRecord memory txRecord,
        MetaTxParams memory metaTxParams
    ) private view returns (MetaTransaction memory) {
        SharedValidation.validateChainId(metaTxParams.chainId);
        SharedValidation.validateMetaTxHandlerContractBinding(metaTxParams.handlerContract);
        SharedValidation.validateHandlerSelector(metaTxParams.handlerSelector);
        SharedValidation.validateMetaTxDeadline(metaTxParams.deadline);
        SharedValidation.validateNotZeroAddress(metaTxParams.signer);

        // Populate the nonce directly from storage for security
        metaTxParams.nonce = getSignerNonce(self, metaTxParams.signer);

        MetaTransaction memory metaTx = MetaTransaction({
            txRecord: txRecord,
            params: metaTxParams,
            message: 0,
            signature: "",
            data: buildCallData(txRecord)
        });

        // Generate the message hash for ready to sign meta-transaction
        bytes32 msgHash = generateMessageHash(metaTx);
        metaTx.message = msgHash;

        return metaTx;
    }

    /**
     * @notice Creates meta-transaction parameters with specified values
     * @dev Helper function to create properly formatted MetaTxParams
     * @param handlerContract The contract that will handle the meta-transaction
     * @param handlerSelector The function selector for the handler
     * @param action The transaction action type
     * @param deadline The timestamp after which the meta-transaction expires
     * @param maxGasPrice The maximum gas price allowed for execution
     * @param signer The address that will sign the meta-transaction
     * @return MetaTxParams The formatted meta-transaction parameters
     */
    function createMetaTxParams(
        address handlerContract,
        bytes4 handlerSelector,
        TxAction action,
        uint256 deadline,
        uint256 maxGasPrice,
        address signer
    ) public view returns (MetaTxParams memory) {
        SharedValidation.validateHandlerContract(handlerContract);
        SharedValidation.validateHandlerSelector(handlerSelector);
        SharedValidation.validateNotZeroAddress(signer);
        return MetaTxParams({
            chainId: block.chainid,
            nonce: 0, // Uninitialized - will be populated in generateMetaTransaction
            handlerContract: handlerContract,
            handlerSelector: handlerSelector,
            action: action,
            deadline: block.timestamp + deadline * 1 seconds,
            maxGasPrice: maxGasPrice,
            signer: signer
        });
    }

    // ============ EVENT FUNCTIONS ============

    /**
     * @dev Logs an event by emitting TransactionEvent and forwarding to event forwarder
     * @param self The SecureOperationState
     * @param txId The transaction ID
     * @param functionSelector The function selector to emit in the event
     * @notice **Trust model:** `eventForwarder` is operator-configured (`setEventForwarder` / init). Treat it as a
     *         **trusted** integration point—malicious or pathological callees can waste gas in the outer tx budget.
     * @notice **Silent failure:** The `forwardTxEvent` external call is wrapped in `try` / `catch`; reverts or
     *         panics in the forwarder do **not** revert this contract’s state transitions that already completed.
     *         Monitoring cannot assume off-chain delivery succeeded; rely on `TransactionEvent` logs on-chain.
     * @notice **Gas tradeoff:** There is no explicit `{gas: ...}` stipend; the subcall receives the usual EIP-150
     *         bounded share of remaining gas (not the entire tx). Primary state updates in callers run **before**
     *         `logTxEvent` where applicable. Optional hardening: configurable stipend + explicit failure event.
     * @notice **Execution returndata:** full bytes are emitted only via `TxExecutionResult` from `_completeTransaction`;
     *         this function emits lifecycle `TransactionEvent` with `resultHash` (zero on request/cancel).
     * @custom:security REENTRANCY PROTECTION: This function is safe from reentrancy because:
     *         1. It is called AFTER all state changes are complete (in _completeTransaction,
     *            _cancelTransaction, and txRequest)
     *         2. It only reads state and emits events - no critical state modifications
     *         3. The external call to eventForwarder is wrapped in try-catch, so failures
     *            don't affect contract state
     *         4. Even if eventForwarder is malicious and tries to reenter, all entry functions
     *            require PENDING status, but transactions are already in COMPLETED/CANCELLED
     *            status at this point, preventing reentry
     *         This is a false positive from static analysis - the function is reentrancy-safe.
     */
    function logTxEvent(
        SecureOperationState storage self,
        uint256 txId,
        bytes4 functionSelector
    ) public {
        TxRecord memory txRecord = self.txRecords[txId];

        emit TransactionEvent(
            txId,
            functionSelector,
            txRecord.status,
            txRecord.params.requester,
            txRecord.params.target,
            txRecord.params.operationType,
            txRecord.resultHash
        );

        if (self.eventForwarder != address(0)) {
            try IEventForwarder(self.eventForwarder).forwardTxEvent(
                txId,
                functionSelector,
                txRecord.status,
                txRecord.params.requester,
                txRecord.params.target,
                txRecord.params.operationType,
                txRecord.resultHash
            ) {} catch {}
        }
    }

    /**
     * @dev Set the event forwarder for this specific instance
     * @param self The SecureOperationState
     * @param forwarder The event forwarder address
     */
    function setEventForwarder(
        SecureOperationState storage self,
        address forwarder
    ) public {
        self.eventForwarder = forwarder;
    }

        // ============ BITMAP HELPER FUNCTIONS ============

    /**
     * @dev Checks if a TxAction is present in a bitmap
     * @param bitmap The bitmap to check
     * @param action The TxAction to check for
     * @return True if the action is present in the bitmap
     */
    function hasActionInBitmap(uint16 bitmap, TxAction action) internal pure returns (bool) {
        return (bitmap & (1 << uint8(action))) != 0;
    }

    /**
     * @dev Adds a TxAction to a bitmap
     * @param bitmap The original bitmap
     * @param action The TxAction to add
     * @return The updated bitmap with the action added
     */
    function addActionToBitmap(uint16 bitmap, TxAction action) internal pure returns (uint16) {
        return uint16(bitmap | (1 << uint8(action)));
    }

    /**
     * @dev Creates a bitmap from an array of TxActions
     * @param actions Array of TxActions to convert to bitmap
     * @return Bitmap representation of the actions
     */
    function createBitmapFromActions(TxAction[] memory actions) internal pure returns (uint16) {
        uint16 bitmap = 0;
        for (uint i = 0; i < actions.length; i++) {
            bitmap = addActionToBitmap(bitmap, actions[i]);
        }
        return bitmap;
    }

    /**
     * @dev Converts a bitmap to an array of TxActions
     * @param bitmap The bitmap to convert
     * @return Array of TxActions represented by the bitmap
     */
    function convertBitmapToActions(uint16 bitmap) internal pure returns (TxAction[] memory) {
        // Count how many actions are set
        uint256 count = 0;
        for (uint8 i = 0; i < 16; i++) {
            if ((bitmap & (1 << i)) != 0) {
                count++;
            }
        }
        
        // Create array and populate it
        TxAction[] memory actions = new TxAction[](count);
        uint256 index = 0;
        for (uint8 i = 0; i < 16; i++) {
            if ((bitmap & (1 << i)) != 0) {
                actions[index] = TxAction(i);
                index++;
            }
        }
        
        return actions;
    }


    // ============ OPTIMIZATION HELPER FUNCTIONS ============

    /**
     * @dev Helper function to complete a transaction and remove from pending list
     * @param self The SecureOperationState to modify
     * @param txId The transaction ID to complete
     * @param success Whether the transaction execution was successful
     * @param executionResult Returndata from the main target call (emitted in `TxExecutionResult`).
     */
    function _completeTransaction(
        SecureOperationState storage self,
        uint256 txId,
        bool success,
        bytes memory executionResult
    ) private {
        bytes32 resultHash = _executionResultHash(executionResult);
        if (success) {
            self.txRecords[txId].status = TxStatus.COMPLETED;
        } else {
            self.txRecords[txId].status = TxStatus.FAILED;
        }
        self.txRecords[txId].resultHash = resultHash;

        removePendingTx(self, txId);

        logTxEvent(self, txId, self.txRecords[txId].params.executionSelector);
        emit TxExecutionResult(txId, executionResult);
    }

    /**
     * @dev Helper function to cancel a transaction and remove from pending list
     * @param self The SecureOperationState to modify
     * @param txId The transaction ID to cancel
     */
    function _cancelTransaction(
        SecureOperationState storage self,
        uint256 txId
    ) private {
        self.txRecords[txId].status = TxStatus.CANCELLED;
        
        // Remove from pending transactions list
        removePendingTx(self, txId);
        
        logTxEvent(self, txId, self.txRecords[txId].params.executionSelector);
    }

    /**
     * @dev Commitment to execution returndata for storage and `TransactionEvent.resultHash`.
     * @param executionResult The execution returndata to hash
     * @return `bytes32(0)` when empty, else `keccak256(executionResult)`
     */
    function _executionResultHash(bytes memory executionResult) private pure returns (bytes32) {
        return executionResult.length == 0 ? bytes32(0) : keccak256(executionResult);
    }

    /**
     * @dev Validates that the caller has any role permission
     * @param self The SecureOperationState to check
     * @notice This function consolidates the repeated permission check pattern to reduce contract size
     */
    function _validateAnyRole(SecureOperationState storage self) internal view {
        if (!hasAnyRole(self, msg.sender)) revert SharedValidation.NoPermission(msg.sender);
    }

    /**
     * @dev Validates that a role exists by checking if its hash is not zero
     * @param self The SecureOperationState to check
     * @param roleHash The role hash to validate
     * @notice This function consolidates the repeated role existence check pattern to reduce contract size
     */
    function _validateRoleExists(SecureOperationState storage self, bytes32 roleHash) internal view {
        if (self.roles[roleHash].roleHash == 0 || !self.supportedRolesSet.contains(roleHash)) {
            revert SharedValidation.ResourceNotFound(roleHash);
        }
    }

    /**
     * @dev Validates that a function schema exists for the given selector.
     * @param self The SecureOperationState to check.
     * @param functionSelector The function selector to validate.
     */
    function _validateFunctionSchemaExists(SecureOperationState storage self, bytes4 functionSelector) internal view {
        if (!self.supportedFunctionsSet.contains(bytes32(functionSelector))) {
            revert SharedValidation.ResourceNotFound(bytes32(functionSelector));
        }
    }

    /**
     * @dev Validates that a transaction is in the expected status
     * @param self The SecureOperationState to check
     * @param txId The transaction ID to validate
     * @param expectedStatus The expected transaction status
     * @notice This function consolidates the repeated transaction status check pattern to reduce contract size.
     *         REENTRANCY PROTECTION: This validation is a critical part of the state machine reentrancy guard:
     *         1. Entry functions set status to EXECUTING before calling executeTransaction
     *            (following Checks-Effects-Interactions pattern)
     *         2. If reentry is attempted, the transaction status is EXECUTING (not PENDING)
     *         3. All entry functions check for PENDING status first via _validateTxStatus(..., PENDING)
     *         4. Reentry attempts fail because status check fails (EXECUTING != PENDING)
     *         This creates a one-way state machine: PENDING → EXECUTING → (COMPLETED/FAILED)
     *         that prevents reentrancy without additional storage overhead.
     */
    function _validateTxStatus(
        SecureOperationState storage self,
        uint256 txId,
        TxStatus expectedStatus
    ) internal view {
        TxStatus currentStatus = self.txRecords[txId].status;
        if (currentStatus != expectedStatus) {
            revert SharedValidation.TransactionStatusMismatch(uint8(expectedStatus), uint8(currentStatus));
        }
    }

    /**
     * @dev Validates that the meta-transaction txRecord matches the stored record for the given txId.
     *      Ensures the signer's intent (as reflected in the stored tx from the request phase) is what
     *      is approved or cancelled; override by meta-tx payload is not allowed for approve/cancel flows.
     * @param self The SecureOperationState containing the stored tx record.
     * @param txId The transaction ID.
     * @param metaTxRecord The TxRecord from the meta-transaction calldata.
     * @notice Reverts with MetaTxRecordMismatchStoredTx if any execution-affecting or permission-affecting field differs.
     */
    function _validateMetaTxMatchRecord(
        SecureOperationState storage self,
        uint256 txId,
        TxRecord memory metaTxRecord
    ) internal view {
        TxRecord storage stored = self.txRecords[txId];
        TxParams storage sp = stored.params;
        TxParams memory mp = metaTxRecord.params;
        if (
            sp.executionSelector != mp.executionSelector ||
            sp.target != mp.target ||
            sp.value != mp.value ||
            sp.requester != mp.requester ||
            sp.gasLimit != mp.gasLimit ||
            sp.operationType != mp.operationType ||
            keccak256(sp.executionParams) != keccak256(mp.executionParams) ||
            stored.releaseTime != metaTxRecord.releaseTime ||
            metaTxRecord.resultHash != bytes32(0)
        ) {
            revert SharedValidation.MetaTxRecordMismatchStoredTx(txId);
        }
    }

    /**
     * @dev Validates that the meta-transaction payment matches the stored record for the given txId.
     *      Ensures the signed payment (recipient, amounts, token) equals what will be executed.
     * @param self The SecureOperationState containing the stored tx record.
     * @param txId The transaction ID.
     * @param metaTxRecord The TxRecord from the meta-transaction calldata.
     * @notice Reverts with MetaTxPaymentMismatchStoredTx if any payment field differs from stored.
     */
    function _validateMetaTxPaymentMatchRecord(
        SecureOperationState storage self,
        uint256 txId,
        TxRecord memory metaTxRecord
    ) internal view {
        PaymentDetails storage storedPayment = self.txRecords[txId].payment;
        PaymentDetails memory metaPayment = metaTxRecord.payment;
        if (
            storedPayment.recipient != metaPayment.recipient ||
            storedPayment.nativeTokenAmount != metaPayment.nativeTokenAmount ||
            storedPayment.erc20TokenAddress != metaPayment.erc20TokenAddress ||
            storedPayment.erc20TokenAmount != metaPayment.erc20TokenAmount
        ) {
            revert SharedValidation.MetaTxPaymentMismatchStoredTx(txId);
        }
    }

    /**
     * @dev Validates that a wallet has permission for both execution selector and handler selector for a given action.
     * @param self The SecureOperationState to check.
     * @param wallet The wallet address to check permissions for.
     * @param executionSelector The execution function selector (underlying operation).
     * @param handlerSelector The handler/calling function selector.
     * @param action The action to validate permissions for.
     * @notice This function consolidates the repeated dual permission check pattern to reduce contract size.
     * @notice Reverts with NoPermission if either permission check fails.
     * @notice **Strict mode (`enforceHandlerRelations` on the handler schema):** requires `executionSelector` to appear
     *         in **`functions[handlerSelector].handlerForSelectors`** — a **global** graph on the handler’s `FunctionSchema`,
     *         not a lookup of each role’s stored `FunctionPermission.handlerForSelectors` at runtime.
     * @notice **Role rows:** `FunctionPermission.handlerForSelectors` is enforced when permissions are **granted**
     *         (`addFunctionToRole` → `_validateHandlerForSelectors`); `hasActionPermission` / `roleHasActionPermission` do not
     *         re-apply that list per call. Narrowing is by **which selectors and actions** you grant, plus dual checks here.
     */
    function _validateExecutionAndHandlerPermissions(
        SecureOperationState storage self,
        address wallet,
        bytes4 executionSelector,
        bytes4 handlerSelector,
        TxAction action
    ) internal view {
        // Ensure both execution and handler selectors have registered function schemas
        _validateFunctionSchemaExists(self, executionSelector);
        _validateFunctionSchemaExists(self, handlerSelector);

        // Validate permission for the execution selector (underlying operation)
        if (!hasActionPermission(self, wallet, executionSelector, action)) {
            revert SharedValidation.NoPermission(wallet);
        }
        // Validate permission for the handler/calling function selector (e.g. msg.sig)
        if (!hasActionPermission(self, wallet, handlerSelector, action)) {
            revert SharedValidation.NoPermission(wallet);
        }

        // In strict mode, enforce that the executionSelector is part of the handlerSelector's schema-level flow.
        // Handler schemas declare which execution selectors they are allowed to trigger globally. Role grants still
        // require hasActionPermission on both selectors; per-role FunctionPermission.handlerForSelectors is validated at addFunctionToRole, not re-read here.
        FunctionSchema storage handlerSchema = self.functions[handlerSelector];
        if (handlerSchema.enforceHandlerRelations) {
            if (!_schemaHasHandlerSelector(handlerSchema, executionSelector)) {
                revert SharedValidation.HandlerForSelectorMismatch(
                    executionSelector,
                    handlerSelector
                );
            }
        }
    }

    /**
     * @dev Validates that all handlerForSelectors are present in the schema's handlerForSelectors array.
     *      When schema.enforceHandlerRelations is false (flexible mode), validation is skipped and this function returns immediately.
     *      When true (strict mode), every permission handlerForSelector must appear in the schema's handlerForSelectors.
     * @param self The SecureOperationState to validate against
     * @param functionSelector The function selector for which the permission is defined
     * @param handlerForSelectors The handlerForSelectors array from the permission to validate
     * @notice Reverts with HandlerForSelectorMismatch if any handlerForSelector is not found in the schema's array (strict mode only).
     * @notice Special case: Execution function permissions should include functionSelector in handlerForSelectors (self-reference).
     */
    function _validateHandlerForSelectors(
        SecureOperationState storage self,
        bytes4 functionSelector,
        bytes4[] memory handlerForSelectors
    ) internal view {
        _validateFunctionSchemaExists(self, functionSelector);

        FunctionSchema storage schema = self.functions[functionSelector];

        // If this function schema does not enforce handler relations, skip validation.
        if (!schema.enforceHandlerRelations) {
            return;
        }

        // Validate each handlerForSelector in the array
        for (uint256 j = 0; j < handlerForSelectors.length; j++) {
            bytes4 handlerForSelector = handlerForSelectors[j];

            if (!_schemaHasHandlerSelector(schema, handlerForSelector)) {
                revert SharedValidation.HandlerForSelectorMismatch(
                    bytes4(0), // Cannot return array, use 0 as placeholder
                    handlerForSelector
                );
            }
        }
    }

    /**
     * @dev Checks whether a given handler selector is present in a function schema's handlerForSelectors array.
     * @param schema The function schema to inspect.
     * @param handlerSelector The handler selector to search for.
     * @return True if the handler selector is present, false otherwise.
     */
    function _schemaHasHandlerSelector(
        FunctionSchema storage schema,
        bytes4 handlerSelector
    ) internal view returns (bool) {
        for (uint256 i = 0; i < schema.handlerForSelectors.length; i++) {
            if (schema.handlerForSelectors[i] == handlerSelector) {
                return true;
            }
        }
        return false;
    }

    /**
     * @dev Validates meta-transaction permissions for a function permission
     * @param self The secure operation state
     * @param functionPermission The function permission to validate
     * @custom:security This function prevents conflicting meta-sign and meta-execute permissions
     */
    function _validateMetaTxPermissions(
        SecureOperationState storage self,
        FunctionPermission memory functionPermission
    ) internal view {
        uint16 bitmap = functionPermission.grantedActionsBitmap;
        
        // Revert if permissions are empty (bitmap is 0) to prevent silent failures
        if (bitmap == 0) {
            revert SharedValidation.NotSupported();
        }
        
        // Create bitmasks for meta-sign and meta-execute actions
        // Meta-sign actions: SIGN_META_REQUEST_AND_APPROVE (3), SIGN_META_APPROVE (4), SIGN_META_CANCEL (5)
        uint16 metaSignMask = (1 << 3) | (1 << 4) | (1 << 5);
        
        // Meta-execute actions: EXECUTE_META_REQUEST_AND_APPROVE (6), EXECUTE_META_APPROVE (7), EXECUTE_META_CANCEL (8)
        uint16 metaExecuteMask = (1 << 6) | (1 << 7) | (1 << 8);
        
        // Check if any meta-sign actions are present
        bool hasMetaSign = (bitmap & metaSignMask) != 0;
        
        // Check if any meta-execute actions are present
        bool hasMetaExecute = (bitmap & metaExecuteMask) != 0;
        
        // If both flags are raised, this is a security misconfiguration
        if (hasMetaSign && hasMetaExecute) {
            revert SharedValidation.ConflictingMetaTxPermissions(functionPermission.functionSelector);
        }
        
        _validateActionsSupportedByFunction(self, functionPermission.functionSelector, bitmap);
    }

    /**
     * @dev Validates that the meta-transaction uses the expected signer action for the current workflow.
     * @param metaTx The meta-transaction to validate.
     * @param expectedAction The TxAction that must be used as the signer action.
     * @custom:security Enforces strict separation between SIGN_META_REQUEST_AND_APPROVE,
     *                  SIGN_META_APPROVE and SIGN_META_CANCEL workflows.
     */
    function _validateMetaTxAction(
        MetaTransaction memory metaTx,
        TxAction expectedAction
    ) internal pure {
        if (metaTx.params.action != expectedAction) {
            revert SharedValidation.NotSupported();
        }
    }

    /**
     * @dev Validates that all actions present in the bitmap are supported by the function schema.
     * @param self The SecureOperationState to check.
     * @param functionSelector The function selector to check.
     * @param bitmap The granted actions bitmap to validate.
     */
    function _validateActionsSupportedByFunction(
        SecureOperationState storage self,
        bytes4 functionSelector,
        uint16 bitmap
    ) internal view {
        // If the function itself is not supported, none of its actions can be considered valid
        if (!self.supportedFunctionsSet.contains(bytes32(functionSelector))) {
            revert SharedValidation.NotSupported();
        }

        uint16 granted = bitmap;
        uint16 supported = self.functions[functionSelector].supportedActionsBitmap;

        // Any bit set in granted but not in supported is invalid
        uint16 invalid = granted & ~supported;
        if (invalid != 0) {
            revert SharedValidation.NotSupported();
        }
    }

    /**
     * @dev Generic helper to convert AddressSet to array
     * @param set The EnumerableSet.AddressSet to convert
     * @return Array of address values
     * @notice Allocates `length` slots and reads each element—O(set.length()). Used by several public getters.
     */
    function _convertAddressSetToArray(EnumerableSet.AddressSet storage set) 
        internal view returns (address[] memory) {
        uint256 length = set.length();
        address[] memory result = new address[](length);
        for (uint256 i = 0; i < length; i++) {
            result[i] = set.at(i);
        }
        return result;
    }

    /**
     * @dev Generic helper to convert UintSet to array
     * @param set The EnumerableSet.UintSet to convert
     * @return Array of uint256 values
     */
    function _convertUintSetToArray(EnumerableSet.UintSet storage set) 
        internal view returns (uint256[] memory) {
        uint256 length = set.length();
        uint256[] memory result = new uint256[](length);
        for (uint256 i = 0; i < length; i++) {
            result[i] = set.at(i);
        }
        return result;
    }

    /**
     * @dev Generic helper to convert Bytes32Set to array
     * @param set The EnumerableSet.Bytes32Set to convert
     * @return Array of bytes32 values
     */
    function _convertBytes32SetToArray(EnumerableSet.Bytes32Set storage set) 
        internal view returns (bytes32[] memory) {
        uint256 length = set.length();
        bytes32[] memory result = new bytes32[](length);
        for (uint256 i = 0; i < length; i++) {
            result[i] = set.at(i);
        }
        return result;
    }

    /**
     * @dev Generic helper to convert Bytes32Set (containing bytes4 selectors) to bytes4 array
     * @param set The EnumerableSet.Bytes32Set to convert (stores bytes4 selectors as bytes32)
     * @return Array of bytes4 function selectors
     */
    function _convertBytes4SetToArray(EnumerableSet.Bytes32Set storage set) 
        internal view returns (bytes4[] memory) {
        uint256 length = set.length();
        bytes4[] memory result = new bytes4[](length);
        for (uint256 i = 0; i < length; i++) {
            result[i] = bytes4(set.at(i));
        }
        return result;
    }

    /**
     * @dev Returns an empty PaymentDetails struct for use when no payment is attached.
     * @return payment Empty payment details (recipient and amounts zero).
     */
    function _emptyPayment() internal pure returns (PaymentDetails memory payment) {
        return PaymentDetails({
            recipient: address(0),
            nativeTokenAmount: 0,
            erc20TokenAddress: address(0),
            erc20TokenAmount: 0
        });
    }

}
