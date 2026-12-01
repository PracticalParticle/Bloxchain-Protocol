// SPDX-License-Identifier: MPL-2.0
pragma solidity 0.8.35;

import { Test } from "forge-std/Test.sol";
import { Clones } from "@openzeppelin/contracts/proxy/Clones.sol";

import { BasicAccount } from "../../../contracts/account/BasicAccount.sol";
import { EngineBlox } from "../../../contracts/core/lib/EngineBlox.sol";
import { SharedValidation } from "../../../contracts/core/lib/utils/SharedValidation.sol";
import { IGuardController } from "../../../contracts/core/execution/interface/IGuardController.sol";
import { GuardControllerDefinitions } from "../../../contracts/core/execution/lib/definitions/GuardControllerDefinitions.sol";
import { IRuntimeRBAC } from "../../../contracts/core/access/interface/IRuntimeRBAC.sol";
import { RuntimeRBACDefinitions } from "../../../contracts/core/access/lib/definitions/RuntimeRBACDefinitions.sol";
import { SecureOwnableDefinitions } from "../../../contracts/core/security/lib/definitions/SecureOwnableDefinitions.sol";
import { MockERC20 } from "./mocks/MockERC20.sol";

/**
 * @title BasicAccountPaymentFenceTest
 * @dev BasicAccount disables attached-payment create paths and payee whitelist adds.
 */
contract BasicAccountPaymentFenceTest is Test {
    uint256 internal ownerPk = 0xA11CE;
    address internal owner = vm.addr(0xA11CE);
    address internal broadcaster = makeAddr("broadcaster");
    address internal recovery = makeAddr("recovery");
    address internal dest = makeAddr("destination");
    address internal payee = makeAddr("payee");

    uint256 internal constant TIMELOCK = 1 days;
    uint256 internal constant EIP170 = 24_576;
    bytes32 internal constant NATIVE_OP = keccak256("NATIVE_TRANSFER");
    bytes4 internal constant PAYEE_KEY = EngineBlox.ATTACHED_PAYMENT_RECIPIENT_SELECTOR;
    bytes4 internal constant NATIVE = EngineBlox.NATIVE_TRANSFER_SELECTOR;
    bytes4 internal constant ERC20 = EngineBlox.ERC20_TRANSFER_SELECTOR;

    bytes32 internal constant DOMAIN_TYPE_HASH =
        keccak256("EIP712Domain(string name,string version,uint256 chainId,address verifyingContract)");
    bytes32 internal constant META_TX_TYPE_HASH = keccak256(
        "MetaTransaction(MetaTxRecord txRecord,MetaTxParams params,bytes data)"
        "MetaTxParams(uint256 chainId,uint256 nonce,address handlerContract,bytes4 handlerSelector,uint8 action,uint256 deadline,uint256 maxGasPrice,address signer)"
        "MetaTxRecord(uint256 txId,TxParams params,PaymentDetails payment)"
        "PaymentDetails(address recipient,uint256 nativeTokenAmount,address erc20TokenAddress,uint256 erc20TokenAmount)"
        "TxParams(address requester,address target,uint256 value,uint256 gasLimit,bytes32 operationType,bytes4 executionSelector,bytes executionParams)"
    );
    bytes32 internal constant META_TX_RECORD_TYPE_HASH = keccak256(
        "MetaTxRecord(uint256 txId,TxParams params,PaymentDetails payment)"
        "PaymentDetails(address recipient,uint256 nativeTokenAmount,address erc20TokenAddress,uint256 erc20TokenAmount)"
        "TxParams(address requester,address target,uint256 value,uint256 gasLimit,bytes32 operationType,bytes4 executionSelector,bytes executionParams)"
    );
    bytes32 internal constant TX_PARAMS_TYPE_HASH = keccak256(
        "TxParams(address requester,address target,uint256 value,uint256 gasLimit,bytes32 operationType,bytes4 executionSelector,bytes executionParams)"
    );
    bytes32 internal constant META_TX_PARAMS_TYPE_HASH = keccak256(
        "MetaTxParams(uint256 chainId,uint256 nonce,address handlerContract,bytes4 handlerSelector,uint8 action,uint256 deadline,uint256 maxGasPrice,address signer)"
    );
    bytes32 internal constant PAYMENT_DETAILS_TYPE_HASH = keccak256(
        "PaymentDetails(address recipient,uint256 nativeTokenAmount,address erc20TokenAddress,uint256 erc20TokenAmount)"
    );

    BasicAccount internal impl;
    BasicAccount internal account;
    MockERC20 internal token;

    function setUp() public {
        vm.warp(1_700_000_000);
        impl = new BasicAccount();
        account = BasicAccount(payable(Clones.clone(address(impl))));
        account.initialize(owner, broadcaster, recovery, TIMELOCK, address(0));
        token = new MockERC20();
        _openRails();
    }

    function test_E0_RuntimeSizeUnderEip170() public view {
        assertLe(address(impl).code.length, EIP170, "EIP-170");
    }

    function test_E1_ExecuteWithPaymentReverts() public {
        EngineBlox.PaymentDetails memory pay = _nativePayment(payee, 0.1 ether);
        vm.prank(owner);
        vm.expectRevert(SharedValidation.NotSupported.selector);
        account.executeWithPayment(dest, 0, NATIVE, "", 0, NATIVE_OP, pay);
    }

    function test_E1_ExecuteWithPaymentRevertsWithGrant() public {
        _grantExecuteWithPayment();
        EngineBlox.PaymentDetails memory pay = _nativePayment(payee, 0.1 ether);
        vm.prank(owner);
        vm.expectRevert(SharedValidation.NotSupported.selector);
        account.executeWithPayment(dest, 0, NATIVE, "", 0, NATIVE_OP, pay);
    }

    function test_E2_MetaRequestAndApproveWithPaymentReverts() public {
        vm.deal(address(account), 1 ether);
        EngineBlox.MetaTransaction memory metaTx = _signedExecutionRA(_nativePayment(payee, 0.1 ether));
        vm.prank(broadcaster);
        vm.expectRevert(SharedValidation.InvalidPayment.selector);
        account.requestAndApproveExecution(metaTx);
    }

    function test_E2_MetaRequestAndApproveEmptyStillWorks() public {
        vm.deal(address(account), 1 ether);
        EngineBlox.PaymentDetails memory empty;
        EngineBlox.MetaTransaction memory metaTx = _signedExecutionRA(empty);
        vm.prank(broadcaster);
        account.requestAndApproveExecution(metaTx);
        assertEq(dest.balance, 0.01 ether);
    }

    function test_E2b_TimelockUpdateWithPaymentReverts() public {
        EngineBlox.MetaTransaction memory metaTx = _signedTimelockRA(2 days, _nativePayment(payee, 0.1 ether));
        vm.prank(broadcaster);
        vm.expectRevert(SharedValidation.InvalidPayment.selector);
        account.updateTimeLockRequestAndApprove(metaTx);
    }

    function test_E3_GuardBatchAddPayeeFails() public {
        uint256 txId = _guardBatch(IGuardController.GuardConfigActionType.ADD_TARGET_TO_WHITELIST, PAYEE_KEY, payee);
        vm.prank(owner);
        assertEq(uint8(account.getTransaction(txId).status), uint8(EngineBlox.TxStatus.FAILED));
        assertFalse(_listed(PAYEE_KEY, payee));
    }

    /// @dev Native-transfer destinations are open; the guard batch ADD is refused by EngineBlox (NotSupported).
    function test_E3_GuardBatchAddNativeDestinationFails() public {
        uint256 txId = _guardBatch(IGuardController.GuardConfigActionType.ADD_TARGET_TO_WHITELIST, NATIVE, dest);
        vm.prank(owner);
        EngineBlox.TxRecord memory rec = account.getTransaction(txId);
        assertEq(uint8(rec.status), uint8(EngineBlox.TxStatus.FAILED));
        assertEq(rec.resultHash, keccak256(abi.encodeWithSelector(SharedValidation.NotSupported.selector)), "NotSupported");
        assertFalse(_listed(NATIVE, dest));
    }

    /// @dev Native send to a destination with no whitelist row succeeds through the public GuardController path.
    function test_E4_ExecuteWithTimeLockNativeStillWorks() public {
        assertFalse(_listed(NATIVE, dest), "destination not whitelisted");
        vm.deal(address(account), 1 ether);
        vm.prank(owner);
        uint256 txId = account.executeWithTimeLock(dest, 0.02 ether, NATIVE, "", 0, NATIVE_OP);
        skip(TIMELOCK);
        vm.prank(owner);
        account.approveTimeLockExecution(txId);
        assertEq(dest.balance, 0.02 ether);
    }

    // ============ helpers ============

    function _openRails() internal {
        IRuntimeRBAC.RoleConfigAction[] memory actions = new IRuntimeRBAC.RoleConfigAction[](3);
        actions[0] = _grantAction(
            EngineBlox.OWNER_ROLE,
            NATIVE,
            _bits5(
                EngineBlox.TxAction.EXECUTE_TIME_DELAY_REQUEST,
                EngineBlox.TxAction.EXECUTE_TIME_DELAY_APPROVE,
                EngineBlox.TxAction.EXECUTE_TIME_DELAY_CANCEL,
                EngineBlox.TxAction.SIGN_META_REQUEST_AND_APPROVE,
                EngineBlox.TxAction.SIGN_META_APPROVE
            )
        );
        actions[1] = _grantAction(
            EngineBlox.BROADCASTER_ROLE,
            NATIVE,
            _bit(EngineBlox.TxAction.EXECUTE_META_REQUEST_AND_APPROVE) | _bit(EngineBlox.TxAction.EXECUTE_META_APPROVE)
        );
        actions[2] = _grantAction(
            EngineBlox.OWNER_ROLE,
            ERC20,
            _bit(EngineBlox.TxAction.EXECUTE_TIME_DELAY_REQUEST) | _bit(EngineBlox.TxAction.EXECUTE_TIME_DELAY_APPROVE)
        );
        _rbacBatch(actions);
        // No native destination row: native-transfer destinations are open.
        _guardBatch(IGuardController.GuardConfigActionType.ADD_TARGET_TO_WHITELIST, ERC20, address(token));
    }

    function _grantExecuteWithPayment() internal {
        IRuntimeRBAC.RoleConfigAction[] memory actions = new IRuntimeRBAC.RoleConfigAction[](1);
        actions[0] = _grantAction(
            EngineBlox.OWNER_ROLE,
            GuardControllerDefinitions.EXECUTE_WITH_PAYMENT_SELECTOR,
            _bit(EngineBlox.TxAction.EXECUTE_TIME_DELAY_REQUEST)
        );
        _rbacBatch(actions);
    }

    function _grantAction(bytes32 role, bytes4 selector, uint16 bitmap)
        internal
        pure
        returns (IRuntimeRBAC.RoleConfigAction memory)
    {
        bytes4[] memory selfRef = new bytes4[](1);
        selfRef[0] = selector;
        return IRuntimeRBAC.RoleConfigAction({
            actionType: IRuntimeRBAC.RoleConfigActionType.ADD_FUNCTION_TO_ROLE,
            data: RuntimeRBACDefinitions.encodeAddFunctionToRole(
                role,
                EngineBlox.FunctionPermission({
                    functionSelector: selector, grantedActionsBitmap: bitmap, handlerForSelectors: selfRef
                })
            )
        });
    }

    function _bit(EngineBlox.TxAction a) internal pure returns (uint16) {
        return uint16(1) << uint16(uint8(a));
    }

    function _bits5(
        EngineBlox.TxAction a,
        EngineBlox.TxAction b,
        EngineBlox.TxAction c,
        EngineBlox.TxAction d,
        EngineBlox.TxAction e
    ) internal pure returns (uint16) {
        return _bit(a) | _bit(b) | _bit(c) | _bit(d) | _bit(e);
    }

    function _rbacBatch(IRuntimeRBAC.RoleConfigAction[] memory actions) internal {
        EngineBlox.MetaTxParams memory mp = account.createMetaTxParams(
            address(account),
            RuntimeRBACDefinitions.ROLE_CONFIG_BATCH_META_SELECTOR,
            EngineBlox.TxAction.SIGN_META_REQUEST_AND_APPROVE,
            block.timestamp + 1 hours,
            0,
            owner
        );
        EngineBlox.MetaTransaction memory metaTx = account.generateUnsignedMetaTransactionForNew(
            owner,
            address(account),
            0,
            0,
            RuntimeRBACDefinitions.ROLE_CONFIG_BATCH,
            RuntimeRBACDefinitions.ROLE_CONFIG_BATCH_EXECUTE_SELECTOR,
            RuntimeRBACDefinitions.roleConfigBatchExecutionParams(actions),
            mp
        );
        _sign(metaTx);
        vm.prank(broadcaster);
        uint256 txId = account.roleConfigBatchRequestAndApprove(metaTx);
        vm.prank(owner);
        assertEq(uint8(account.getTransaction(txId).status), uint8(EngineBlox.TxStatus.COMPLETED));
    }

    function _guardBatch(IGuardController.GuardConfigActionType t, bytes4 selector, address target)
        internal
        returns (uint256)
    {
        IGuardController.GuardConfigAction[] memory actions = new IGuardController.GuardConfigAction[](1);
        bytes memory data = t == IGuardController.GuardConfigActionType.ADD_TARGET_TO_WHITELIST
            ? GuardControllerDefinitions.encodeAddTargetToWhitelist(selector, target)
            : GuardControllerDefinitions.encodeRemoveTargetFromWhitelist(selector, target);
        actions[0] = IGuardController.GuardConfigAction({ actionType: t, data: data });

        EngineBlox.MetaTxParams memory mp = account.createMetaTxParams(
            address(account),
            GuardControllerDefinitions.GUARD_CONFIG_BATCH_META_SELECTOR,
            EngineBlox.TxAction.SIGN_META_REQUEST_AND_APPROVE,
            block.timestamp + 1 hours,
            0,
            owner
        );
        EngineBlox.MetaTransaction memory metaTx = account.generateUnsignedMetaTransactionForNew(
            owner,
            address(account),
            0,
            0,
            GuardControllerDefinitions.CONTROLLER_CONFIG_BATCH,
            GuardControllerDefinitions.GUARD_CONFIG_BATCH_EXECUTE_SELECTOR,
            GuardControllerDefinitions.guardConfigBatchExecutionParams(actions),
            mp
        );
        _sign(metaTx);
        vm.prank(broadcaster);
        return account.guardConfigBatchRequestAndApprove(metaTx);
    }

    function _signedExecutionRA(EngineBlox.PaymentDetails memory pay)
        internal
        view
        returns (EngineBlox.MetaTransaction memory metaTx)
    {
        EngineBlox.MetaTxParams memory mp = account.createMetaTxParams(
            address(account),
            GuardControllerDefinitions.REQUEST_AND_APPROVE_EXECUTION_SELECTOR,
            EngineBlox.TxAction.SIGN_META_REQUEST_AND_APPROVE,
            block.timestamp + 1 hours,
            0,
            owner
        );
        metaTx = account.generateUnsignedMetaTransactionForNew(owner, dest, 0.01 ether, 0, NATIVE_OP, NATIVE, "", mp);
        _attachAndSign(metaTx, pay);
    }

    function _signedTimelockRA(uint256 newPeriod, EngineBlox.PaymentDetails memory pay)
        internal
        view
        returns (EngineBlox.MetaTransaction memory metaTx)
    {
        EngineBlox.MetaTxParams memory mp = account.createMetaTxParams(
            address(account),
            SecureOwnableDefinitions.UPDATE_TIMELOCK_META_SELECTOR,
            EngineBlox.TxAction.SIGN_META_REQUEST_AND_APPROVE,
            block.timestamp + 1 hours,
            0,
            owner
        );
        metaTx = account.generateUnsignedMetaTransactionForNew(
            owner,
            address(account),
            0,
            0,
            SecureOwnableDefinitions.TIMELOCK_UPDATE,
            SecureOwnableDefinitions.UPDATE_TIMELOCK_SELECTOR,
            SecureOwnableDefinitions.updateTimeLockExecutionParams(newPeriod),
            mp
        );
        _attachAndSign(metaTx, pay);
    }

    function _attachAndSign(EngineBlox.MetaTransaction memory metaTx, EngineBlox.PaymentDetails memory pay)
        internal
        view
    {
        metaTx.txRecord.payment = pay;
        metaTx.message = _digest(metaTx);
        _sign(metaTx);
    }

    function _sign(EngineBlox.MetaTransaction memory metaTx) internal view {
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(ownerPk, metaTx.message);
        metaTx.signature = abi.encodePacked(r, s, v);
    }

    function _digest(EngineBlox.MetaTransaction memory m) internal view returns (bytes32) {
        bytes32 domain = keccak256(
            abi.encode(
                DOMAIN_TYPE_HASH, EngineBlox.PROTOCOL_NAME_HASH, keccak256(bytes(EngineBlox.VERSION)), block.chainid, address(account)
            )
        );
        EngineBlox.TxParams memory tp = m.txRecord.params;
        bytes32 tpHash = keccak256(
            abi.encode(
                TX_PARAMS_TYPE_HASH,
                tp.requester,
                tp.target,
                tp.value,
                tp.gasLimit,
                tp.operationType,
                tp.executionSelector,
                keccak256(tp.executionParams)
            )
        );
        EngineBlox.PaymentDetails memory p = m.txRecord.payment;
        bytes32 payHash = keccak256(
            abi.encode(PAYMENT_DETAILS_TYPE_HASH, p.recipient, p.nativeTokenAmount, p.erc20TokenAddress, p.erc20TokenAmount)
        );
        bytes32 recordHash = keccak256(abi.encode(META_TX_RECORD_TYPE_HASH, m.txRecord.txId, tpHash, payHash));
        EngineBlox.MetaTxParams memory mp = m.params;
        bytes32 mpHash = keccak256(
            abi.encode(
                META_TX_PARAMS_TYPE_HASH,
                mp.chainId,
                mp.nonce,
                mp.handlerContract,
                mp.handlerSelector,
                uint8(mp.action),
                mp.deadline,
                mp.maxGasPrice,
                mp.signer
            )
        );
        bytes32 structHash = keccak256(abi.encode(META_TX_TYPE_HASH, recordHash, mpHash, keccak256(m.data)));
        return keccak256(abi.encodePacked("\x19\x01", domain, structHash));
    }

    function _nativePayment(address to, uint256 amount) internal pure returns (EngineBlox.PaymentDetails memory) {
        return EngineBlox.PaymentDetails({
            recipient: to, nativeTokenAmount: amount, erc20TokenAddress: address(0), erc20TokenAmount: 0
        });
    }

    function _listed(bytes4 selector, address target) internal returns (bool) {
        vm.prank(owner);
        address[] memory list = account.getFunctionWhitelistTargets(selector);
        for (uint256 i = 0; i < list.length; ++i) {
            if (list[i] == target) return true;
        }
        return false;
    }
}
