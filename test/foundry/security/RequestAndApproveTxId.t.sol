// SPDX-License-Identifier: MPL-2.0
pragma solidity 0.8.35;

import "./RequestAndApproveBase.sol";

/**
 * @title RequestAndApproveTxIdTest
 * @dev Protocol `1.1.0` request-and-approve signs `txId = 0` (verify -> nonce++ -> create -> execute).
 *      Meta approve / cancel of existing transactions keep the real `txId` in the digest.
 *      `BaseStateMachine.protocolVersion()` exposes the EIP-712 domain version for mixed-fleet clients.
 */
contract RequestAndApproveTxIdTest is RequestAndApproveBase {
    /// @dev `type(IBaseStateMachine).interfaceId` Pinned ERC-165 id for IBaseStateMachine. Must not change.
    bytes4 internal constant IBASE_STATE_MACHINE_INTERFACE_ID = 0xc721b6bc;

    // ================================================================ protocolVersion (R2)

    function test_ProtocolVersionIs110() public view {
        assertEq(testAccount.protocolVersion(), "1.1.0");
        assertEq(testAccount.protocolVersion(), EngineBlox.VERSION, "wrapper constant == linked engine VERSION");
    }

    /// `protocolVersion` must stay OUT of IBaseStateMachine so ERC-165 ids match across generations.
    function test_IBaseStateMachineInterfaceIdUnchanged() public view {
        assertEq(type(IBaseStateMachine).interfaceId, IBASE_STATE_MACHINE_INTERFACE_ID);
        assertTrue(testAccount.supportsInterface(IBASE_STATE_MACHINE_INTERFACE_ID));
    }

    // ================================================================ helper digest (R1)

    /// The new-meta helper emits txId 0 and its digest is the digest the engine verifies.
    function test_HelperEmitsZeroTxIdDigest() public {
        EngineBlox.MetaTransaction memory ra = _unsignedProbeRA(owner, 1);
        assertEq(ra.txRecord.txId, 0, "helper must emit txId 0");
        assertTrue(ra.message != bytes32(0), "helper must return the digest");
        // Sign the helper digest; it lands, so the engine hashed txId 0 too.
        ra.signature = _sign(owner, ra.message);
        uint256 expected = _nextTxId();
        vm.prank(broadcaster);
        uint256 id = testAccount.requestAndApproveExecution(ra);
        assertEq(id, expected);
        _assertCompleted(id);
    }

    // ================================================================ race

    /// Sign a config request-and-approve, interleave a PENDING request, then submit - must succeed on 1.1.0.
    function test_Race_ConfigRASurvivesInterleavedRequest() public {
        EngineBlox.MetaTransaction memory ra = _signedWhitelistRA(address(0xA11CE));
        uint256 pendingId = _requestProbe(1);
        vm.prank(broadcaster);
        uint256 raId = testAccount.guardConfigBatchRequestAndApprove(ra);
        assertEq(raId, pendingId + 1, "ledger id assigned at inclusion");
        _assertCompleted(raId);
        assertEq(uint8(_status(pendingId)), uint8(EngineBlox.TxStatus.PENDING), "interleaved request untouched");
    }

    /// Same interleaved-request scenario on the generic execution request-and-approve path.
    function test_Race_ExecutionRASurvivesInterleavedRequests() public {
        EngineBlox.MetaTransaction memory ra = _signedProbeRA(owner, 42);
        _requestProbe(1);
        _requestProbe(2);
        uint256 last = _requestProbe(3);
        vm.prank(broadcaster);
        uint256 raId = testAccount.requestAndApproveExecution(ra);
        assertEq(raId, last + 1);
        _assertCompleted(raId);
        assertEq(mockTarget.data(), abi.encode(uint256(42), address(0xBEEF)));
    }

    // ================================================================ non-zero txId + replay

    /// Signed txId must be 0: a predicted ledger id is rejected before any state write.
    function test_RejectsPredictedTxId() public {
        EngineBlox.MetaTransaction memory ra = _signedProbeRA(owner, 7);
        uint256 predicted = _nextTxId();
        ra.txRecord.txId = predicted;
        uint256 nonceBefore = _nonce(owner);
        vm.prank(broadcaster);
        vm.expectRevert(abi.encodeWithSelector(SharedValidation.TransactionIdMismatch.selector, 0, predicted));
        testAccount.requestAndApproveExecution(ra);
        assertEq(_nonce(owner), nonceBefore, "nonce untouched");
        assertEq(_nextTxId(), predicted, "no record created");
    }

    function testFuzz_RejectsAnyNonZeroTxId(uint256 smuggled) public {
        vm.assume(smuggled != 0);
        EngineBlox.MetaTransaction memory ra = _signedProbeRA(owner, 7);
        ra.txRecord.txId = smuggled;
        vm.prank(broadcaster);
        vm.expectRevert(abi.encodeWithSelector(SharedValidation.TransactionIdMismatch.selector, 0, smuggled));
        testAccount.requestAndApproveExecution(ra);
    }

    /// Replay: the same request-and-approve signature cannot be included twice (per-signer nonce consumed before create).
    function test_ReplayRejected() public {
        EngineBlox.MetaTransaction memory ra = _signedProbeRA(owner, 8);
        vm.prank(broadcaster);
        uint256 id = testAccount.requestAndApproveExecution(ra);
        _assertCompleted(id);
        uint256 next = _nextTxId();
        vm.prank(broadcaster);
        vm.expectRevert(abi.encodeWithSelector(SharedValidation.InvalidNonce.selector, ra.params.nonce, ra.params.nonce + 1));
        testAccount.requestAndApproveExecution(ra);
        assertEq(_nextTxId(), next, "replay created no record");
    }

    /// Calldata-only record fields are ignored: the record is built from the signed params + payment.
    function test_IgnoresUnsignedRecordFields() public {
        EngineBlox.MetaTransaction memory ra = _signedProbeRA(owner, 9);
        ra.txRecord.releaseTime = 123;
        ra.txRecord.status = EngineBlox.TxStatus.FAILED;
        ra.txRecord.message = bytes32(uint256(0xdead));
        ra.txRecord.resultHash = bytes32(uint256(0xbeef));
        vm.prank(broadcaster);
        uint256 id = testAccount.requestAndApproveExecution(ra);
        _assertCompleted(id);
    }

    // ================================================================ meta approve / cancel swap

    /// Two PENDING txs with identical params; a meta-approval signed for A must not approve B.
    function test_MetaApproveIdenticalParamsSwapReverts() public {
        (uint256 a, uint256 b) = _twinPending();
        EngineBlox.MetaTransaction memory mtx = _signedMetaApproveOrCancel(a, EngineBlox.TxAction.SIGN_META_APPROVE,
            GuardControllerDefinitions.APPROVE_TIMELOCK_EXECUTION_META_SELECTOR);

        EngineBlox.MetaTransaction memory swapped = mtx;
        swapped.txRecord.txId = b;
        vm.prank(broadcaster);
        vm.expectRevert(abi.encodeWithSelector(SharedValidation.InvalidSignature.selector, mtx.signature));
        testAccount.approveTimeLockExecutionWithMetaTx(swapped);

        mtx.txRecord.txId = a;
        vm.prank(broadcaster);
        testAccount.approveTimeLockExecutionWithMetaTx(mtx);
        _assertCompleted(a);
        assertEq(uint8(_status(b)), uint8(EngineBlox.TxStatus.PENDING));
    }

    /// Two PENDING txs with identical params; a meta-cancel signed for A must not cancel B.
    function test_MetaCancelIdenticalParamsSwapReverts() public {
        (uint256 a, uint256 b) = _twinPending();
        EngineBlox.MetaTransaction memory mtx = _signedMetaApproveOrCancel(a, EngineBlox.TxAction.SIGN_META_CANCEL,
            GuardControllerDefinitions.CANCEL_TIMELOCK_EXECUTION_META_SELECTOR);

        EngineBlox.MetaTransaction memory swapped = mtx;
        swapped.txRecord.txId = b;
        vm.prank(broadcaster);
        vm.expectRevert(abi.encodeWithSelector(SharedValidation.InvalidSignature.selector, mtx.signature));
        testAccount.cancelTimeLockExecutionWithMetaTx(swapped);

        mtx.txRecord.txId = a;
        vm.prank(broadcaster);
        testAccount.cancelTimeLockExecutionWithMetaTx(mtx);
        assertEq(uint8(_status(a)), uint8(EngineBlox.TxStatus.CANCELLED));
        assertEq(uint8(_status(b)), uint8(EngineBlox.TxStatus.PENDING));
    }

    /// Meta approve/cancel helper digest carries the real pending txId.
    function test_MetaApproveHelperKeepsRealTxId() public {
        uint256 a = _requestProbe(5);
        EngineBlox.MetaTransaction memory mtx = _signedMetaApproveOrCancel(a, EngineBlox.TxAction.SIGN_META_APPROVE,
            GuardControllerDefinitions.APPROVE_TIMELOCK_EXECUTION_META_SELECTOR);
        assertEq(mtx.txRecord.txId, a);
        mtx.txRecord.txId = 0;
        vm.prank(broadcaster);
        vm.expectRevert();
        testAccount.approveTimeLockExecutionWithMetaTx(mtx);
    }

    // ================================================================ path confusion

    /// A meta-approve signature cannot drive the request-and-approve entrypoint.
    function test_MetaApproveSigOnRequestAndApprovePathReverts() public {
        uint256 a = _requestProbe(9);
        EngineBlox.MetaTransaction memory mtx = _signedMetaApproveOrCancel(a, EngineBlox.TxAction.SIGN_META_APPROVE,
            GuardControllerDefinitions.APPROVE_TIMELOCK_EXECUTION_META_SELECTOR);
        vm.prank(broadcaster);
        vm.expectRevert();
        testAccount.requestAndApproveExecution(mtx);
        mtx.txRecord.txId = 0;
        vm.prank(broadcaster);
        vm.expectRevert();
        testAccount.requestAndApproveExecution(mtx);
        assertEq(uint8(_status(a)), uint8(EngineBlox.TxStatus.PENDING));
    }

    /// A request-and-approve signature cannot drive a meta approve or cancel.
    function test_RequestAndApproveSigOnMetaApprovePathReverts() public {
        uint256 a = _requestProbe(10);
        EngineBlox.MetaTransaction memory ra = _signedProbeRA(owner, 10);
        vm.startPrank(broadcaster);
        vm.expectRevert();
        testAccount.approveTimeLockExecutionWithMetaTx(ra);
        vm.expectRevert();
        testAccount.cancelTimeLockExecutionWithMetaTx(ra);
        ra.txRecord.txId = a;
        vm.expectRevert();
        testAccount.approveTimeLockExecutionWithMetaTx(ra);
        vm.expectRevert();
        testAccount.cancelTimeLockExecutionWithMetaTx(ra);
        vm.stopPrank();
        assertEq(uint8(_status(a)), uint8(EngineBlox.TxStatus.PENDING));
    }

    // ================================================================ multi-signer

    /// Two different signers pre-sign two request-and-approves from the same state; both land in the same block.
    function test_MultiSigner_TwoSignersTwoRAsBothLand() public {
        EngineBlox.MetaTransaction memory rb = _signedProbeRA(signerB, 100);
        EngineBlox.MetaTransaction memory rc = _signedProbeRA(signerC, 200);
        assertEq(rb.txRecord.txId, 0);
        assertEq(rc.txRecord.txId, 0);
        uint256 first = _nextTxId();

        vm.prank(broadcaster);
        uint256 idB = testAccount.requestAndApproveExecution(rb);
        vm.prank(broadcaster);
        uint256 idC = testAccount.requestAndApproveExecution(rc);

        assertEq(idB, first);
        assertEq(idC, first + 1);
        _assertCompleted(idB);
        _assertCompleted(idC);
        assertEq(mockTarget.data(), abi.encode(uint256(200), address(0xBEEF)));
    }

    /// Submission order does not matter: the second-signed lands first, the first still lands.
    function test_MultiSigner_TwoSignersReverseOrder() public {
        EngineBlox.MetaTransaction memory rb = _signedProbeRA(signerB, 100);
        EngineBlox.MetaTransaction memory rc = _signedProbeRA(signerC, 200);
        vm.prank(broadcaster);
        uint256 idC = testAccount.requestAndApproveExecution(rc);
        vm.prank(broadcaster);
        uint256 idB = testAccount.requestAndApproveExecution(rb);
        assertEq(idB, idC + 1);
        _assertCompleted(idB);
        _assertCompleted(idC);
    }

    /// Residual R-2 (documented): two signers on the SAME intent now produce two executions (no implicit dedupe).
    function test_SameIntentTwoSignersTwoExecutions() public {
        EngineBlox.MetaTransaction memory rb = _signedProbeRA(signerB, 300);
        EngineBlox.MetaTransaction memory rc = _signedProbeRA(signerC, 300);
        vm.prank(broadcaster);
        uint256 idB = testAccount.requestAndApproveExecution(rb);
        vm.prank(broadcaster);
        uint256 idC = testAccount.requestAndApproveExecution(rc);
        assertTrue(idB != idC);
        _assertCompleted(idB);
        _assertCompleted(idC);
    }

    /// Same signer, two pre-signed request-and-approves: nonce ordering still serializes them (n, then n+1).
    function test_SameSignerSequentialNonces() public {
        uint256 n = _nonce(signerB);
        EngineBlox.MetaTransaction memory r0 = _signedProbeRAWithNonce(signerB, 1, n);
        EngineBlox.MetaTransaction memory r1 = _signedProbeRAWithNonce(signerB, 2, n + 1);
        vm.prank(broadcaster);
        vm.expectRevert(abi.encodeWithSelector(SharedValidation.InvalidNonce.selector, r1.params.nonce, r0.params.nonce));
        testAccount.requestAndApproveExecution(r1);
        vm.startPrank(broadcaster);
        testAccount.requestAndApproveExecution(r0);
        testAccount.requestAndApproveExecution(r1);
        vm.stopPrank();
    }
}
