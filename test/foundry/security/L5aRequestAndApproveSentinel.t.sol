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
 * @title L5aRequestAndApproveSentinelTest
 * @dev SPEC-2026-0195 (L5a) acceptance for protocol `1.1.0`:
 *      - request-and-approve (R&A) signs `txId = 0`; verify -> nonce++ -> create -> execute (shape S3)
 *      - approve / cancel of existing txs (P3) keep the real `txId` in the digest
 *      - `BaseStateMachine.protocolVersion()` exposes the domain version for mixed-fleet clients
 *      AC1 race, AC2 sentinel + replay, AC3 F-P3 approve + cancel, AC4 multi-signer, path confusion both ways.
 */
contract L5aRequestAndApproveSentinelTest is CommonBase {
    bytes4 internal constant PROBE_SELECTOR = bytes4(keccak256("executeWithParams(uint256,address)"));
    bytes32 internal constant PROBE_OP = keccak256("L5A_PROBE");
    /// @dev `type(IBaseStateMachine).interfaceId` before L5a (protocol tip 70a212cc). Must not change.
    bytes4 internal constant IBASE_STATE_MACHINE_ID_PRE_L5A = 0xc721b6bc;

    uint256 internal constant SIGNER_B_KEY = 0xB0B1;
    uint256 internal constant SIGNER_C_KEY = 0xC0C1;
    address internal signerB;
    address internal signerC;

    function setUp() public override {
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
            data: abi.encode("executeWithParams(uint256,address)", "L5A_PROBE", all)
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
        _grantRole("L5A_OWNER_PROBE", _one(owner), _perm1(PROBE_SELECTOR, ownerActs));

        // Broadcaster submits every meta action on PROBE.
        EngineBlox.TxAction[] memory bcActs = new EngineBlox.TxAction[](3);
        bcActs[0] = EngineBlox.TxAction.EXECUTE_META_REQUEST_AND_APPROVE;
        bcActs[1] = EngineBlox.TxAction.EXECUTE_META_APPROVE;
        bcActs[2] = EngineBlox.TxAction.EXECUTE_META_CANCEL;
        _grantRole("L5A_BROADCASTER_PROBE", _one(broadcaster), _perm1(PROBE_SELECTOR, bcActs));

        // Two independent R&A signers (neither is the owner).
        EngineBlox.TxAction[] memory raOnly = new EngineBlox.TxAction[](1);
        raOnly[0] = EngineBlox.TxAction.SIGN_META_REQUEST_AND_APPROVE;
        EngineBlox.FunctionPermission[] memory signerPerms = new EngineBlox.FunctionPermission[](2);
        signerPerms[0] = _perm(PROBE_SELECTOR, raOnly);
        signerPerms[1] = _perm(GuardControllerDefinitions.REQUEST_AND_APPROVE_EXECUTION_SELECTOR, raOnly);
        address[] memory signers = new address[](2);
        signers[0] = signerB;
        signers[1] = signerC;
        _grantRole("L5A_RA_SIGNERS", signers, signerPerms);
    }

    // ================================================================ protocolVersion (R2)

    function test_L5a_ProtocolVersionIs110() public view {
        assertEq(accountBlox.protocolVersion(), "1.1.0");
        assertEq(accountBlox.protocolVersion(), EngineBlox.VERSION, "wrapper constant == linked engine VERSION");
    }

    /// `protocolVersion` must stay OUT of IBaseStateMachine so ERC-165 ids match across generations.
    function test_L5a_IBaseStateMachineInterfaceIdUnchanged() public view {
        assertEq(type(IBaseStateMachine).interfaceId, IBASE_STATE_MACHINE_ID_PRE_L5A);
        assertTrue(accountBlox.supportsInterface(IBASE_STATE_MACHINE_ID_PRE_L5A));
    }

    // ================================================================ helper digest (R1)

    /// The new-meta helper emits the sentinel and its digest is the digest the engine verifies.
    function test_L5a_HelperEmitsSentinelDigest() public {
        EngineBlox.MetaTransaction memory ra = _unsignedProbeRA(owner, 1);
        assertEq(ra.txRecord.txId, 0, "helper must emit sentinel txId 0");
        assertTrue(ra.message != bytes32(0), "helper must return the digest");
        // Sign the helper digest; it lands, so the engine hashed txId 0 too.
        ra.signature = _sign(owner, ra.message);
        uint256 expected = _nextTxId();
        vm.prank(broadcaster);
        uint256 id = accountBlox.requestAndApproveExecution(ra);
        assertEq(id, expected);
        _assertCompleted(id);
    }

    // ================================================================ AC1 race

    /// Raw race: sign a config R&A, interleave a PENDING request, submit. `InvalidSignature` on 1.0.0; lands on 1.1.0.
    function test_L5a_AC1_ConfigRASurvivesInterleavedRequest() public {
        EngineBlox.MetaTransaction memory ra = _signedWhitelistRA(address(0xA11CE));
        uint256 pendingId = _requestProbe(1);
        vm.prank(broadcaster);
        uint256 raId = accountBlox.guardConfigBatchRequestAndApprove(ra);
        assertEq(raId, pendingId + 1, "ledger id assigned at inclusion");
        _assertCompleted(raId);
        assertEq(uint8(_status(pendingId)), uint8(EngineBlox.TxStatus.PENDING), "interleaved request untouched");
    }

    /// Same race on the generic execution R&A path, with several interleaved requests.
    function test_L5a_AC1_ExecutionRASurvivesInterleavedRequests() public {
        EngineBlox.MetaTransaction memory ra = _signedProbeRA(owner, 42);
        _requestProbe(1);
        _requestProbe(2);
        uint256 last = _requestProbe(3);
        vm.prank(broadcaster);
        uint256 raId = accountBlox.requestAndApproveExecution(ra);
        assertEq(raId, last + 1);
        _assertCompleted(raId);
        assertEq(mockTarget.data(), abi.encode(uint256(42), address(0xBEEF)));
    }

    // ================================================================ AC2 sentinel + replay

    /// Sentinel is mandatory: the old predicted id is rejected before any state write.
    function test_L5a_AC2_RejectsPredictedTxId() public {
        EngineBlox.MetaTransaction memory ra = _signedProbeRA(owner, 7);
        uint256 predicted = _nextTxId();
        ra.txRecord.txId = predicted;
        uint256 nonceBefore = _nonce(owner);
        vm.prank(broadcaster);
        vm.expectRevert(abi.encodeWithSelector(SharedValidation.TransactionIdMismatch.selector, 0, predicted));
        accountBlox.requestAndApproveExecution(ra);
        assertEq(_nonce(owner), nonceBefore, "nonce untouched");
        assertEq(_nextTxId(), predicted, "no record created");
    }

    function testFuzz_L5a_AC2_RejectsAnyNonZeroTxId(uint256 smuggled) public {
        vm.assume(smuggled != 0);
        EngineBlox.MetaTransaction memory ra = _signedProbeRA(owner, 7);
        ra.txRecord.txId = smuggled;
        vm.prank(broadcaster);
        vm.expectRevert(abi.encodeWithSelector(SharedValidation.TransactionIdMismatch.selector, 0, smuggled));
        accountBlox.requestAndApproveExecution(ra);
    }

    /// Replay: the same R&A signature cannot be included twice (per-signer nonce consumed before create).
    function test_L5a_AC2_ReplayRejected() public {
        EngineBlox.MetaTransaction memory ra = _signedProbeRA(owner, 8);
        vm.prank(broadcaster);
        uint256 id = accountBlox.requestAndApproveExecution(ra);
        _assertCompleted(id);
        uint256 next = _nextTxId();
        vm.prank(broadcaster);
        vm.expectRevert(abi.encodeWithSelector(SharedValidation.InvalidNonce.selector, ra.params.nonce, ra.params.nonce + 1));
        accountBlox.requestAndApproveExecution(ra);
        assertEq(_nextTxId(), next, "replay created no record");
    }

    /// Calldata-only record fields are ignored: the record is built from the signed params + payment.
    function test_L5a_IgnoresUnsignedRecordFields() public {
        EngineBlox.MetaTransaction memory ra = _signedProbeRA(owner, 9);
        ra.txRecord.releaseTime = 123;
        ra.txRecord.status = EngineBlox.TxStatus.FAILED;
        ra.txRecord.message = bytes32(uint256(0xdead));
        ra.txRecord.resultHash = bytes32(uint256(0xbeef));
        vm.prank(broadcaster);
        uint256 id = accountBlox.requestAndApproveExecution(ra);
        _assertCompleted(id);
    }

    // ================================================================ AC3 F-P3 (approve + cancel)

    /// FALSIFIER: two PENDING txs with identical params; a P3 approval signed for A must NOT approve B.
    function test_L5a_AC3_P3ApproveIdenticalParamsSwapReverts() public {
        (uint256 a, uint256 b) = _twinPending();
        EngineBlox.MetaTransaction memory mtx = _signedP3(a, EngineBlox.TxAction.SIGN_META_APPROVE,
            GuardControllerDefinitions.APPROVE_TIMELOCK_EXECUTION_META_SELECTOR);

        EngineBlox.MetaTransaction memory swapped = mtx;
        swapped.txRecord.txId = b;
        vm.prank(broadcaster);
        vm.expectRevert(abi.encodeWithSelector(SharedValidation.InvalidSignature.selector, mtx.signature));
        accountBlox.approveTimeLockExecutionWithMetaTx(swapped);

        mtx.txRecord.txId = a;
        vm.prank(broadcaster);
        accountBlox.approveTimeLockExecutionWithMetaTx(mtx);
        _assertCompleted(a);
        assertEq(uint8(_status(b)), uint8(EngineBlox.TxStatus.PENDING));
    }

    /// FALSIFIER (cancel side): a P3 cancel signed for A must NOT cancel B.
    function test_L5a_AC3_P3CancelIdenticalParamsSwapReverts() public {
        (uint256 a, uint256 b) = _twinPending();
        EngineBlox.MetaTransaction memory mtx = _signedP3(a, EngineBlox.TxAction.SIGN_META_CANCEL,
            GuardControllerDefinitions.CANCEL_TIMELOCK_EXECUTION_META_SELECTOR);

        EngineBlox.MetaTransaction memory swapped = mtx;
        swapped.txRecord.txId = b;
        vm.prank(broadcaster);
        vm.expectRevert(abi.encodeWithSelector(SharedValidation.InvalidSignature.selector, mtx.signature));
        accountBlox.cancelTimeLockExecutionWithMetaTx(swapped);

        mtx.txRecord.txId = a;
        vm.prank(broadcaster);
        accountBlox.cancelTimeLockExecutionWithMetaTx(mtx);
        assertEq(uint8(_status(a)), uint8(EngineBlox.TxStatus.CANCELLED));
        assertEq(uint8(_status(b)), uint8(EngineBlox.TxStatus.PENDING));
    }

    /// P3 still binds the real id: the existing-tx helper digest carries the real txId (never the sentinel).
    function test_L5a_P3HelperKeepsRealTxId() public {
        uint256 a = _requestProbe(5);
        EngineBlox.MetaTransaction memory mtx = _signedP3(a, EngineBlox.TxAction.SIGN_META_APPROVE,
            GuardControllerDefinitions.APPROVE_TIMELOCK_EXECUTION_META_SELECTOR);
        assertEq(mtx.txRecord.txId, a);
        mtx.txRecord.txId = 0;
        vm.prank(broadcaster);
        vm.expectRevert();
        accountBlox.approveTimeLockExecutionWithMetaTx(mtx);
    }

    // ================================================================ path confusion

    /// A P3 signature (real txId or 0) cannot drive an R&A entrypoint.
    function test_L5a_P3SigOnRAPathReverts() public {
        uint256 a = _requestProbe(9);
        EngineBlox.MetaTransaction memory mtx = _signedP3(a, EngineBlox.TxAction.SIGN_META_APPROVE,
            GuardControllerDefinitions.APPROVE_TIMELOCK_EXECUTION_META_SELECTOR);
        vm.prank(broadcaster);
        vm.expectRevert();
        accountBlox.requestAndApproveExecution(mtx);
        mtx.txRecord.txId = 0;
        vm.prank(broadcaster);
        vm.expectRevert();
        accountBlox.requestAndApproveExecution(mtx);
        assertEq(uint8(_status(a)), uint8(EngineBlox.TxStatus.PENDING));
    }

    /// An R&A signature (sentinel or pointed at a real pending id) cannot drive a P3 approve or cancel.
    function test_L5a_RASigOnP3PathReverts() public {
        uint256 a = _requestProbe(10);
        EngineBlox.MetaTransaction memory ra = _signedProbeRA(owner, 10);
        vm.startPrank(broadcaster);
        vm.expectRevert();
        accountBlox.approveTimeLockExecutionWithMetaTx(ra);
        vm.expectRevert();
        accountBlox.cancelTimeLockExecutionWithMetaTx(ra);
        ra.txRecord.txId = a;
        vm.expectRevert();
        accountBlox.approveTimeLockExecutionWithMetaTx(ra);
        vm.expectRevert();
        accountBlox.cancelTimeLockExecutionWithMetaTx(ra);
        vm.stopPrank();
        assertEq(uint8(_status(a)), uint8(EngineBlox.TxStatus.PENDING));
    }

    // ================================================================ AC4 multi-signer

    /// Two different signers pre-sign two R&As from the same state; both land in the same block.
    function test_L5a_AC4_TwoSignersTwoRAsBothLand() public {
        EngineBlox.MetaTransaction memory rb = _signedProbeRA(signerB, 100);
        EngineBlox.MetaTransaction memory rc = _signedProbeRA(signerC, 200);
        assertEq(rb.txRecord.txId, 0);
        assertEq(rc.txRecord.txId, 0);
        uint256 first = _nextTxId();

        vm.prank(broadcaster);
        uint256 idB = accountBlox.requestAndApproveExecution(rb);
        vm.prank(broadcaster);
        uint256 idC = accountBlox.requestAndApproveExecution(rc);

        assertEq(idB, first);
        assertEq(idC, first + 1);
        _assertCompleted(idB);
        _assertCompleted(idC);
        assertEq(mockTarget.data(), abi.encode(uint256(200), address(0xBEEF)));
    }

    /// Submission order does not matter: the second-signed lands first, the first still lands.
    function test_L5a_AC4_TwoSignersReverseOrder() public {
        EngineBlox.MetaTransaction memory rb = _signedProbeRA(signerB, 100);
        EngineBlox.MetaTransaction memory rc = _signedProbeRA(signerC, 200);
        vm.prank(broadcaster);
        uint256 idC = accountBlox.requestAndApproveExecution(rc);
        vm.prank(broadcaster);
        uint256 idB = accountBlox.requestAndApproveExecution(rb);
        assertEq(idB, idC + 1);
        _assertCompleted(idB);
        _assertCompleted(idC);
    }

    /// Residual R-2 (documented): two signers on the SAME intent now produce two executions (no implicit dedupe).
    function test_L5a_R2_SameIntentTwoSignersTwoExecutions() public {
        EngineBlox.MetaTransaction memory rb = _signedProbeRA(signerB, 300);
        EngineBlox.MetaTransaction memory rc = _signedProbeRA(signerC, 300);
        vm.prank(broadcaster);
        uint256 idB = accountBlox.requestAndApproveExecution(rb);
        vm.prank(broadcaster);
        uint256 idC = accountBlox.requestAndApproveExecution(rc);
        assertTrue(idB != idC);
        _assertCompleted(idB);
        _assertCompleted(idC);
    }

    /// Same signer, two pre-signed R&As: nonce ordering still serializes them (n, then n+1).
    function test_L5a_SameSignerSequentialNonces() public {
        uint256 n = _nonce(signerB);
        EngineBlox.MetaTransaction memory r0 = _signedProbeRAWithNonce(signerB, 1, n);
        EngineBlox.MetaTransaction memory r1 = _signedProbeRAWithNonce(signerB, 2, n + 1);
        vm.prank(broadcaster);
        vm.expectRevert(abi.encodeWithSelector(SharedValidation.InvalidNonce.selector, r1.params.nonce, r0.params.nonce));
        accountBlox.requestAndApproveExecution(r1);
        vm.startPrank(broadcaster);
        accountBlox.requestAndApproveExecution(r0);
        accountBlox.requestAndApproveExecution(r1);
        vm.stopPrank();
    }

    // ================================================================ helpers

    function _requestProbe(uint256 p) internal returns (uint256 id) {
        vm.prank(owner);
        id = accountBlox.executeWithTimeLock(address(mockTarget), 0, PROBE_SELECTOR, abi.encode(p, address(0xBEEF)), 0, PROBE_OP);
    }

    function _twinPending() internal returns (uint256 a, uint256 b) {
        a = _requestProbe(77);
        b = _requestProbe(77);
        assertEq(b, a + 1);
    }

    function _status(uint256 txId) internal returns (EngineBlox.TxStatus) {
        vm.prank(owner);
        return accountBlox.getTransaction(txId).status;
    }

    function _assertCompleted(uint256 txId) internal {
        assertEq(uint8(_status(txId)), uint8(EngineBlox.TxStatus.COMPLETED), "tx not COMPLETED");
    }

    /// @dev Next ledger id, derived from a throwaway request rolled back via snapshot.
    function _nextTxId() internal returns (uint256 id) {
        uint256 snap = vm.snapshotState();
        id = _requestProbe(0);
        vm.revertToState(snap);
    }

    function _nonce(address signer) internal returns (uint256) {
        vm.prank(owner);
        return accountBlox.getSignerNonce(signer);
    }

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
        EngineBlox.MetaTxParams memory mp = accountBlox.createMetaTxParams(
            address(accountBlox), GuardControllerDefinitions.REQUEST_AND_APPROVE_EXECUTION_SELECTOR,
            EngineBlox.TxAction.SIGN_META_REQUEST_AND_APPROVE, 1 hours, 0, signer
        );
        return accountBlox.generateUnsignedMetaTransactionForNew(
            signer, address(mockTarget), 0, 0, PROBE_OP, PROBE_SELECTOR, abi.encode(p, address(0xBEEF)), mp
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
            accountBlox.requestAndApproveExecution(filler);
        }
        m = _signedProbeRA(signer, p);
        vm.revertToState(snap);
    }

    function _signedP3(uint256 txId, EngineBlox.TxAction action, bytes4 handler)
        internal
        view
        returns (EngineBlox.MetaTransaction memory m)
    {
        EngineBlox.MetaTxParams memory mp = accountBlox.createMetaTxParams(address(accountBlox), handler, action, 1 hours, 0, owner);
        m = accountBlox.generateUnsignedMetaTransactionForExisting(txId, mp);
        m.signature = _sign(owner, m.message);
    }

    function _signedGuardConfigRA(IGuardController.GuardConfigAction[] memory actions)
        internal
        view
        returns (EngineBlox.MetaTransaction memory m)
    {
        EngineBlox.MetaTxParams memory mp = accountBlox.createMetaTxParams(
            address(accountBlox), GuardControllerDefinitions.GUARD_CONFIG_BATCH_META_SELECTOR,
            EngineBlox.TxAction.SIGN_META_REQUEST_AND_APPROVE, 1 hours, 0, owner
        );
        m = accountBlox.generateUnsignedMetaTransactionForNew(
            owner, address(accountBlox), 0, 0, GuardControllerDefinitions.CONTROLLER_CONFIG_BATCH,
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
        uint256 id = accountBlox.guardConfigBatchRequestAndApprove(m);
        _assertCompleted(id);
    }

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
        EngineBlox.MetaTxParams memory mp = accountBlox.createMetaTxParams(
            address(accountBlox), RuntimeRBACDefinitions.ROLE_CONFIG_BATCH_META_SELECTOR,
            EngineBlox.TxAction.SIGN_META_REQUEST_AND_APPROVE, 1 hours, 0, owner
        );
        EngineBlox.MetaTransaction memory m = accountBlox.generateUnsignedMetaTransactionForNew(
            owner, address(accountBlox), 0, 0, RuntimeRBACDefinitions.ROLE_CONFIG_BATCH,
            RuntimeRBACDefinitions.ROLE_CONFIG_BATCH_EXECUTE_SELECTOR,
            RuntimeRBACDefinitions.roleConfigBatchExecutionParams(abi.encode(a)), mp
        );
        m.signature = _sign(owner, m.message);
        vm.prank(broadcaster);
        uint256 id = accountBlox.roleConfigBatchRequestAndApprove(m);
        _assertCompleted(id);
    }
}
