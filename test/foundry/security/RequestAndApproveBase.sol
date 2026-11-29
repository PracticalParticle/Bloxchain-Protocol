// SPDX-License-Identifier: MPL-2.0
pragma solidity 0.8.35;

import "../CommonBase.sol";
import "../../../contracts/core/base/interface/IBaseStateMachine.sol";
import "../../../contracts/core/access/interface/IRuntimeRBAC.sol";
import "../../../contracts/core/access/lib/definitions/RuntimeRBACDefinitions.sol";
import "../../../contracts/core/execution/interface/IGuardController.sol";
import "../../../contracts/core/execution/lib/definitions/GuardControllerDefinitions.sol";
import "../../../contracts/core/lib/utils/SharedValidation.sol";
import "../../../contracts/core/lib/EngineBlox.sol";

/**
 * @title RequestAndApproveBase
 * @dev Shared fixture for protocol `1.1.0` request-and-approve suites: a PROBE selector on `mockTarget`,
 *      the owner holding every meta action on it, the broadcaster submitting them, and two extra
 *      request-and-approve-only signers (B, C).
 */
abstract contract RequestAndApproveBase is CommonBase {
    bytes4 internal constant PROBE_SELECTOR = bytes4(keccak256("executeWithParams(uint256,address)"));
    bytes32 internal constant PROBE_OP = keccak256("RA_TXID_PROBE");
    address internal constant PROBE_ARG = address(0xBEEF);
    string internal constant SIGNERS_ROLE = "RA_TXID_SIGNERS";

    uint256 internal constant SIGNER_B_KEY = 0xB0B1;
    uint256 internal constant SIGNER_C_KEY = 0xC0C1;
    address internal signerB;
    address internal signerC;

    function setUp() public virtual override {
        super.setUp();
        signerB = vm.addr(SIGNER_B_KEY);
        signerC = vm.addr(SIGNER_C_KEY);

        // PROBE schema: time-lock request/approve/cancel + every meta action used below.
        EngineBlox.TxAction[] memory all = new EngineBlox.TxAction[](9);
        all[0] = EngineBlox.TxAction.EXECUTE_TIME_DELAY_REQUEST;
        all[1] = EngineBlox.TxAction.EXECUTE_TIME_DELAY_APPROVE;
        all[2] = EngineBlox.TxAction.EXECUTE_TIME_DELAY_CANCEL;
        all[3] = EngineBlox.TxAction.SIGN_META_REQUEST_AND_APPROVE;
        all[4] = EngineBlox.TxAction.SIGN_META_APPROVE;
        all[5] = EngineBlox.TxAction.SIGN_META_CANCEL;
        all[6] = EngineBlox.TxAction.EXECUTE_META_REQUEST_AND_APPROVE;
        all[7] = EngineBlox.TxAction.EXECUTE_META_APPROVE;
        all[8] = EngineBlox.TxAction.EXECUTE_META_CANCEL;
        IGuardController.GuardConfigAction[] memory g = new IGuardController.GuardConfigAction[](2);
        g[0] = IGuardController.GuardConfigAction({
            actionType: IGuardController.GuardConfigActionType.REGISTER_FUNCTION,
            data: abi.encode("executeWithParams(uint256,address)", "RA_TXID_PROBE", all)
        });
        g[1] = IGuardController.GuardConfigAction({
            actionType: IGuardController.GuardConfigActionType.ADD_TARGET_TO_WHITELIST,
            data: abi.encode(PROBE_SELECTOR, address(mockTarget))
        });
        _submitGuardConfig(_signedGuardConfigRA(g));

        // Owner signs every meta action on PROBE and may request with a time lock.
        EngineBlox.TxAction[] memory ownerActs = new EngineBlox.TxAction[](4);
        ownerActs[0] = EngineBlox.TxAction.EXECUTE_TIME_DELAY_REQUEST;
        ownerActs[1] = EngineBlox.TxAction.SIGN_META_REQUEST_AND_APPROVE;
        ownerActs[2] = EngineBlox.TxAction.SIGN_META_APPROVE;
        ownerActs[3] = EngineBlox.TxAction.SIGN_META_CANCEL;
        _grantRole("RA_TXID_OWNER_PROBE", _one(owner), _perm1(PROBE_SELECTOR, ownerActs));

        // Broadcaster submits every meta action on PROBE.
        EngineBlox.TxAction[] memory bcActs = new EngineBlox.TxAction[](3);
        bcActs[0] = EngineBlox.TxAction.EXECUTE_META_REQUEST_AND_APPROVE;
        bcActs[1] = EngineBlox.TxAction.EXECUTE_META_APPROVE;
        bcActs[2] = EngineBlox.TxAction.EXECUTE_META_CANCEL;
        _grantRole("RA_TXID_BROADCASTER_PROBE", _one(broadcaster), _perm1(PROBE_SELECTOR, bcActs));

        // Two independent request-and-approve signers (neither is the owner).
        EngineBlox.TxAction[] memory raOnly = new EngineBlox.TxAction[](1);
        raOnly[0] = EngineBlox.TxAction.SIGN_META_REQUEST_AND_APPROVE;
        EngineBlox.FunctionPermission[] memory signerPerms = new EngineBlox.FunctionPermission[](2);
        signerPerms[0] = _perm(PROBE_SELECTOR, raOnly);
        signerPerms[1] = _perm(GuardControllerDefinitions.REQUEST_AND_APPROVE_EXECUTION_SELECTOR, raOnly);
        address[] memory signers = new address[](2);
        signers[0] = signerB;
        signers[1] = signerC;
        _grantRole(SIGNERS_ROLE, signers, signerPerms);
    }

    // ================================================================ ledger reads

    function _requestProbe(uint256 p) internal returns (uint256 id) {
        vm.prank(owner);
        id = testAccount.executeWithTimeLock(address(mockTarget), 0, PROBE_SELECTOR, abi.encode(p, PROBE_ARG), 0, PROBE_OP);
    }

    function _twinPending() internal returns (uint256 a, uint256 b) {
        a = _requestProbe(77);
        b = _requestProbe(77);
        assertEq(b, a + 1);
    }

    function _status(uint256 txId) internal returns (EngineBlox.TxStatus) {
        vm.prank(owner);
        return testAccount.getTransaction(txId).status;
    }

    function _assertCompleted(uint256 txId) internal {
        assertEq(uint8(_status(txId)), uint8(EngineBlox.TxStatus.COMPLETED), "tx not COMPLETED");
    }

    function _assertPending(uint256 txId) internal {
        assertEq(uint8(_status(txId)), uint8(EngineBlox.TxStatus.PENDING), "tx not PENDING");
    }

    /// @dev Next ledger id, derived from a throwaway request rolled back via snapshot.
    function _nextTxId() internal returns (uint256 id) {
        uint256 snap = vm.snapshotState();
        id = _requestProbe(0);
        vm.revertToState(snap);
    }

    function _nonce(address signer) internal returns (uint256) {
        vm.prank(owner);
        return testAccount.getSignerNonce(signer);
    }

    // ================================================================ signing

    function _keyOf(address a) internal view returns (uint256) {
        if (a == owner) return 1;
        if (a == broadcaster) return 2;
        if (a == recovery) return 3;
        if (a == signerB) return SIGNER_B_KEY;
        if (a == signerC) return SIGNER_C_KEY;
        revert("unknown signer");
    }

    function _sign(address signer, bytes32 digest) internal view returns (bytes memory) {
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(_keyOf(signer), digest);
        return abi.encodePacked(r, s, v);
    }

    function _unsignedProbeRA(address signer, uint256 p) internal view returns (EngineBlox.MetaTransaction memory) {
        EngineBlox.MetaTxParams memory mp = testAccount.createMetaTxParams(
            address(testAccount), GuardControllerDefinitions.REQUEST_AND_APPROVE_EXECUTION_SELECTOR,
            EngineBlox.TxAction.SIGN_META_REQUEST_AND_APPROVE, 1 hours, 0, signer
        );
        return testAccount.generateUnsignedMetaTransactionForNew(
            signer, address(mockTarget), 0, 0, PROBE_OP, PROBE_SELECTOR, abi.encode(p, PROBE_ARG), mp
        );
    }

    function _signedProbeRA(address signer, uint256 p) internal view returns (EngineBlox.MetaTransaction memory m) {
        m = _unsignedProbeRA(signer, p);
        m.signature = _sign(signer, m.message);
    }

    /// @dev Pre-sign with an explicit nonce (the contract helper always uses the current nonce).
    function _signedProbeRAWithNonce(address signer, uint256 p, uint256 nonce)
        internal
        returns (EngineBlox.MetaTransaction memory m)
    {
        uint256 current = _nonce(signer);
        if (nonce == current) return _signedProbeRA(signer, p);
        // Build the future-nonce digest by advancing the nonce in a snapshot, then roll back.
        uint256 snap = vm.snapshotState();
        for (uint256 i = current; i < nonce; i++) {
            EngineBlox.MetaTransaction memory filler = _signedProbeRA(signer, 999);
            vm.prank(broadcaster);
            testAccount.requestAndApproveExecution(filler);
        }
        m = _signedProbeRA(signer, p);
        vm.revertToState(snap);
    }

    function _signedMetaApproveOrCancel(uint256 txId, EngineBlox.TxAction action, bytes4 handler)
        internal
        view
        returns (EngineBlox.MetaTransaction memory m)
    {
        EngineBlox.MetaTxParams memory mp = testAccount.createMetaTxParams(address(testAccount), handler, action, 1 hours, 0, owner);
        m = testAccount.generateUnsignedMetaTransactionForExisting(txId, mp);
        m.signature = _sign(owner, m.message);
    }

    function _signedMetaApprove(uint256 txId) internal view returns (EngineBlox.MetaTransaction memory) {
        return _signedMetaApproveOrCancel(
            txId, EngineBlox.TxAction.SIGN_META_APPROVE, GuardControllerDefinitions.APPROVE_TIMELOCK_EXECUTION_META_SELECTOR
        );
    }

    function _signedMetaCancel(uint256 txId) internal view returns (EngineBlox.MetaTransaction memory) {
        return _signedMetaApproveOrCancel(
            txId, EngineBlox.TxAction.SIGN_META_CANCEL, GuardControllerDefinitions.CANCEL_TIMELOCK_EXECUTION_META_SELECTOR
        );
    }

    function _signedGuardConfigRA(IGuardController.GuardConfigAction[] memory actions)
        internal
        view
        returns (EngineBlox.MetaTransaction memory m)
    {
        EngineBlox.MetaTxParams memory mp = testAccount.createMetaTxParams(
            address(testAccount), GuardControllerDefinitions.GUARD_CONFIG_BATCH_META_SELECTOR,
            EngineBlox.TxAction.SIGN_META_REQUEST_AND_APPROVE, 1 hours, 0, owner
        );
        m = testAccount.generateUnsignedMetaTransactionForNew(
            owner, address(testAccount), 0, 0, GuardControllerDefinitions.CONTROLLER_CONFIG_BATCH,
            GuardControllerDefinitions.GUARD_CONFIG_BATCH_EXECUTE_SELECTOR,
            GuardControllerDefinitions.guardConfigBatchExecutionParams(actions), mp
        );
        m.signature = _sign(owner, m.message);
    }

    function _signedWhitelistRA(address newTarget) internal view returns (EngineBlox.MetaTransaction memory) {
        IGuardController.GuardConfigAction[] memory g = new IGuardController.GuardConfigAction[](1);
        g[0] = IGuardController.GuardConfigAction({
            actionType: IGuardController.GuardConfigActionType.ADD_TARGET_TO_WHITELIST,
            data: abi.encode(PROBE_SELECTOR, newTarget)
        });
        return _signedGuardConfigRA(g);
    }

    function _submitGuardConfig(EngineBlox.MetaTransaction memory m) internal {
        vm.prank(broadcaster);
        uint256 id = testAccount.guardConfigBatchRequestAndApprove(m);
        _assertCompleted(id);
    }

    // ================================================================ RBAC config

    function _perm(bytes4 sel, EngineBlox.TxAction[] memory acts) internal pure returns (EngineBlox.FunctionPermission memory) {
        bytes4[] memory h = new bytes4[](1);
        h[0] = sel; // self-reference
        return EngineBlox.FunctionPermission({
            functionSelector: sel,
            grantedActionsBitmap: EngineBlox.createBitmapFromActions(acts),
            handlerForSelectors: h
        });
    }

    function _perm1(bytes4 sel, EngineBlox.TxAction[] memory acts) internal pure returns (EngineBlox.FunctionPermission[] memory p) {
        p = new EngineBlox.FunctionPermission[](1);
        p[0] = _perm(sel, acts);
    }

    function _one(address a) internal pure returns (address[] memory w) {
        w = new address[](1);
        w[0] = a;
    }

    function _grantRole(string memory roleName, address[] memory wallets, EngineBlox.FunctionPermission[] memory perms) internal {
        bytes32 roleHash = keccak256(bytes(roleName));
        IRuntimeRBAC.RoleConfigAction[] memory a = new IRuntimeRBAC.RoleConfigAction[](1 + wallets.length + perms.length);
        a[0] = IRuntimeRBAC.RoleConfigAction({
            actionType: IRuntimeRBAC.RoleConfigActionType.CREATE_ROLE,
            data: abi.encode(roleName, 10, new EngineBlox.FunctionPermission[](0))
        });
        for (uint256 i = 0; i < wallets.length; i++) {
            a[1 + i] = IRuntimeRBAC.RoleConfigAction({
                actionType: IRuntimeRBAC.RoleConfigActionType.ADD_WALLET,
                data: abi.encode(roleHash, wallets[i])
            });
        }
        for (uint256 i = 0; i < perms.length; i++) {
            a[1 + wallets.length + i] = IRuntimeRBAC.RoleConfigAction({
                actionType: IRuntimeRBAC.RoleConfigActionType.ADD_FUNCTION_TO_ROLE,
                data: abi.encode(roleHash, perms[i])
            });
        }
        _roleConfig(a);
    }

    function _revokeWallet(string memory roleName, address wallet) internal {
        IRuntimeRBAC.RoleConfigAction[] memory a = new IRuntimeRBAC.RoleConfigAction[](1);
        a[0] = IRuntimeRBAC.RoleConfigAction({
            actionType: IRuntimeRBAC.RoleConfigActionType.REVOKE_WALLET,
            data: abi.encode(keccak256(bytes(roleName)), wallet)
        });
        _roleConfig(a);
    }

    function _roleConfig(IRuntimeRBAC.RoleConfigAction[] memory a) internal {
        EngineBlox.MetaTxParams memory mp = testAccount.createMetaTxParams(
            address(testAccount), RuntimeRBACDefinitions.ROLE_CONFIG_BATCH_META_SELECTOR,
            EngineBlox.TxAction.SIGN_META_REQUEST_AND_APPROVE, 1 hours, 0, owner
        );
        EngineBlox.MetaTransaction memory m = testAccount.generateUnsignedMetaTransactionForNew(
            owner, address(testAccount), 0, 0, RuntimeRBACDefinitions.ROLE_CONFIG_BATCH,
            RuntimeRBACDefinitions.ROLE_CONFIG_BATCH_EXECUTE_SELECTOR,
            RuntimeRBACDefinitions.roleConfigBatchExecutionParams(abi.encode(a)), mp
        );
        m.signature = _sign(owner, m.message);
        vm.prank(broadcaster);
        uint256 id = testAccount.roleConfigBatchRequestAndApprove(m);
        _assertCompleted(id);
    }
}
