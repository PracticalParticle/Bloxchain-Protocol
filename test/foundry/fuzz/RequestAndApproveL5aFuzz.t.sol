// SPDX-License-Identifier: MPL-2.0
pragma solidity 0.8.35;

import "forge-std/Vm.sol";
import "../security/RequestAndApproveBase.sol";

/**
 * @title RequestAndApproveL5aFuzzTest
 * @dev Fuzz pressure on protocol `1.1.0` request-and-approve (signed `txId = 0`, ledger id assigned at inclusion)
 *      and the meta approve / cancel path that still binds the real `txId`.
 *
 * Attack families:
 *  - Interleaving: arbitrary requests / other signers' request-and-approves between sign and submit.
 *  - Smuggled ledger id: any non-zero (including the predicted) `txId` on request-and-approve.
 *  - Multi-signer: independent signers land in any submission order; same intent executes once per signer.
 *  - Identical-params swap: a meta approve / cancel signed for one PENDING tx never retargets a twin.
 *  - Path confusion: meta approve / cancel signatures on request-and-approve and vice versa.
 *  - Same-signer ordering: per-signer nonces still serialize; another signer is unaffected.
 *  - Revocation levers: role revoke, deadline and nonce burn kill an outstanding signature; interleaving does not.
 *  - Tampering: every signed field is bound; unsigned record fields never reach execution.
 *  - Entrypoint: an execution request-and-approve cannot be routed through a config wrapper.
 */
contract RequestAndApproveL5aFuzzTest is RequestAndApproveBase {
    uint256 internal constant MAX_INTERLEAVE = 6;

    // ================================================================ interleaving

    function testFuzz_PreSignedRASurvivesArbitraryInterleaving(uint256 seed, uint8 nReq, uint8 nOther, uint256 p) public {
        uint256 reqLeft = bound(nReq, 0, MAX_INTERLEAVE);
        uint256 otherLeft = bound(nOther, 0, 4);
        EngineBlox.MetaTransaction memory ra = _signedProbeRA(signerB, p);

        uint256[] memory pending = new uint256[](reqLeft);
        uint256 pendingCount;
        for (uint256 i = 0; reqLeft + otherLeft > 0; i++) {
            bool doRequest = otherLeft == 0 || (reqLeft > 0 && ((seed >> i) & 1) == 1);
            if (doRequest) {
                pending[pendingCount++] = _requestProbe(i + 1);
                reqLeft--;
            } else {
                EngineBlox.MetaTransaction memory other = _signedProbeRA(signerC, 1000 + i);
                vm.prank(broadcaster);
                _assertCompleted(testAccount.requestAndApproveExecution(other));
                otherLeft--;
            }
        }

        uint256 nonceBefore = _nonce(signerB);
        uint256 expected = _nextTxId();
        vm.prank(broadcaster);
        uint256 id = testAccount.requestAndApproveExecution(ra);

        assertEq(id, expected, "ledger id assigned at inclusion");
        _assertCompleted(id);
        assertEq(mockTarget.data(), abi.encode(p, PROBE_ARG), "executed the signed intent");
        assertEq(_nonce(signerB), nonceBefore + 1, "exactly one nonce consumed");
        for (uint256 i = 0; i < pendingCount; i++) {
            _assertPending(pending[i]);
        }
    }

    function testFuzz_SmuggledTxIdRejectedAfterInterleaving(uint256 smuggled, uint8 nReq, bool usePredicted) public {
        EngineBlox.MetaTransaction memory ra = _signedProbeRA(signerB, 7);
        uint256 n = bound(nReq, 0, MAX_INTERLEAVE);
        for (uint256 i = 0; i < n; i++) {
            _requestProbe(i);
        }
        uint256 next = _nextTxId();
        smuggled = usePredicted ? next : bound(smuggled, 1, type(uint256).max);
        ra.txRecord.txId = smuggled;
        uint256 nonceBefore = _nonce(signerB);

        vm.prank(broadcaster);
        vm.expectRevert(abi.encodeWithSelector(SharedValidation.TransactionIdMismatch.selector, 0, smuggled));
        testAccount.requestAndApproveExecution(ra);

        assertEq(_nonce(signerB), nonceBefore, "nonce untouched");
        assertEq(_nextTxId(), next, "no record created");
    }

    // ================================================================ multi-signer

    function testFuzz_MultiSignerAnyOrderAllLand(uint256 seed, uint256 pO, uint256 pB, uint256 pC) public {
        address[3] memory who = [owner, signerB, signerC];
        uint256[3] memory ps = [pO, pB, pC];
        EngineBlox.MetaTransaction[3] memory ms;
        uint256[3] memory nonces;
        for (uint256 i = 0; i < 3; i++) {
            ms[i] = _signedProbeRA(who[i], ps[i]);
            nonces[i] = _nonce(who[i]);
        }

        uint8[3][6] memory perms = [
            [0, 1, 2], [0, 2, 1], [1, 0, 2], [1, 2, 0], [2, 0, 1], [2, 1, 0]
        ];
        uint8[3] memory order = perms[seed % 6];

        uint256 first = _nextTxId();
        for (uint256 k = 0; k < 3; k++) {
            vm.prank(broadcaster);
            uint256 id = testAccount.requestAndApproveExecution(ms[order[k]]);
            assertEq(id, first + k, "consecutive ledger ids in submission order");
            _assertCompleted(id);
        }
        assertEq(mockTarget.data(), abi.encode(ps[order[2]], PROBE_ARG), "last submitted intent wins the slot");
        for (uint256 i = 0; i < 3; i++) {
            assertEq(_nonce(who[i]), nonces[i] + 1, "each signer consumed one nonce");
        }
    }

    /// Residual R-2: distinct signers on the same intent each execute exactly once; neither replays.
    function testFuzz_SameIntentDistinctSignersEachExecuteOnce(uint256 p, bool reverse) public {
        EngineBlox.MetaTransaction memory m1 = _signedProbeRA(reverse ? signerC : signerB, p);
        EngineBlox.MetaTransaction memory m2 = _signedProbeRA(reverse ? signerB : signerC, p);

        vm.startPrank(broadcaster);
        uint256 id1 = testAccount.requestAndApproveExecution(m1);
        uint256 id2 = testAccount.requestAndApproveExecution(m2);
        assertEq(id2, id1 + 1);

        uint256 next = id2 + 1;
        vm.expectRevert(abi.encodeWithSelector(SharedValidation.InvalidNonce.selector, m1.params.nonce, m1.params.nonce + 1));
        testAccount.requestAndApproveExecution(m1);
        vm.expectRevert(abi.encodeWithSelector(SharedValidation.InvalidNonce.selector, m2.params.nonce, m2.params.nonce + 1));
        testAccount.requestAndApproveExecution(m2);
        vm.stopPrank();

        _assertCompleted(id1);
        _assertCompleted(id2);
        assertEq(_nextTxId(), next, "replays created no record");
    }

    // ================================================================ identical-params swap (meta approve / cancel)

    function testFuzz_MetaSwapAcrossIdenticalPendingsReverts(uint256 p, uint8 n, uint8 ia, uint8 ib, bool cancel) public {
        uint256 count = bound(n, 2, MAX_INTERLEAVE);
        uint256[] memory ids = new uint256[](count);
        for (uint256 i = 0; i < count; i++) {
            ids[i] = _requestProbe(p);
        }
        uint256 a = ia % count;
        uint256 b = ib % count;
        if (a == b) b = (a + 1) % count;

        EngineBlox.MetaTransaction memory mtx = cancel ? _signedMetaCancel(ids[a]) : _signedMetaApprove(ids[a]);
        uint256 ownerNonce = _nonce(owner);

        mtx.txRecord.txId = ids[b];
        vm.prank(broadcaster);
        vm.expectRevert(abi.encodeWithSelector(SharedValidation.InvalidSignature.selector, mtx.signature));
        _submitMetaDecision(mtx, cancel);

        assertEq(_nonce(owner), ownerNonce, "swap consumed no nonce");
        for (uint256 i = 0; i < count; i++) {
            _assertPending(ids[i]);
        }

        mtx.txRecord.txId = ids[a];
        vm.prank(broadcaster);
        _submitMetaDecision(mtx, cancel);
        EngineBlox.TxStatus decided = cancel ? EngineBlox.TxStatus.CANCELLED : EngineBlox.TxStatus.COMPLETED;
        for (uint256 i = 0; i < count; i++) {
            if (i == a) {
                assertEq(uint8(_status(ids[i])), uint8(decided), "honest target decided");
            } else {
                _assertPending(ids[i]);
            }
        }
    }

    // ================================================================ path confusion

    function testFuzz_CrossPathSignaturesNeverExecute(uint256 p, uint8 mode) public {
        uint256 a = _requestProbe(p);
        uint256 m = mode % 8;
        uint256 ownerNonce = _nonce(owner);
        uint256 next = _nextTxId();

        if (m < 4) {
            // Meta approve / cancel signature driven through request-and-approve (real id or sentinel).
            EngineBlox.MetaTransaction memory mtx = (m & 1) == 0 ? _signedMetaApprove(a) : _signedMetaCancel(a);
            if (m >= 2) mtx.txRecord.txId = 0;
            vm.prank(broadcaster);
            vm.expectRevert();
            testAccount.requestAndApproveExecution(mtx);
        } else {
            // Request-and-approve signature driven through meta approve / cancel (sentinel or a live PENDING id).
            EngineBlox.MetaTransaction memory ra = _signedProbeRA(owner, p);
            if (m >= 6) ra.txRecord.txId = a;
            vm.prank(broadcaster);
            vm.expectRevert();
            _submitMetaDecision(ra, (m & 1) == 1);
        }

        _assertPending(a);
        assertEq(_nonce(owner), ownerNonce, "no nonce consumed");
        assertEq(_nextTxId(), next, "no record created");
    }

    // ================================================================ same-signer ordering

    function testFuzz_SameSignerNoncesSerializeOtherSignerUnaffected(uint8 k, uint256 seed) public {
        uint256 extra = bound(k, 1, 3);
        uint256 n = _nonce(signerB);
        EngineBlox.MetaTransaction[] memory ms = new EngineBlox.MetaTransaction[](extra + 1);
        for (uint256 i = 0; i <= extra; i++) {
            ms[i] = _signedProbeRAWithNonce(signerB, 10 + i, n + i);
        }

        uint256 j = 1 + (seed % extra);
        vm.prank(broadcaster);
        vm.expectRevert(abi.encodeWithSelector(SharedValidation.InvalidNonce.selector, n + j, n));
        testAccount.requestAndApproveExecution(ms[j]);

        EngineBlox.MetaTransaction memory other = _signedProbeRA(signerC, 4242);
        vm.prank(broadcaster);
        _assertCompleted(testAccount.requestAndApproveExecution(other));

        for (uint256 i = 0; i <= extra; i++) {
            vm.prank(broadcaster);
            _assertCompleted(testAccount.requestAndApproveExecution(ms[i]));
        }
        assertEq(_nonce(signerB), n + extra + 1);
    }

    // ================================================================ revocation levers (residual R-1)

    function testFuzz_OutstandingSigLevers(uint256 p, uint8 lever, uint256 extraTime) public {
        EngineBlox.MetaTransaction memory ra = _signedProbeRA(signerB, p);
        uint256 l = lever % 4;
        uint256 nonceB = _nonce(signerB);

        if (l == 0) {
            _revokeWallet(SIGNERS_ROLE, signerB);
            uint256 next = _nextTxId();
            vm.prank(broadcaster);
            vm.expectRevert();
            testAccount.requestAndApproveExecution(ra);
            assertEq(_nextTxId(), next, "revoked signer created no record");
        } else if (l == 1) {
            vm.warp(ra.params.deadline + 1 + bound(extraTime, 0, 365 days));
            vm.prank(broadcaster);
            vm.expectRevert(abi.encodeWithSelector(SharedValidation.MetaTxExpired.selector, ra.params.deadline, block.timestamp));
            testAccount.requestAndApproveExecution(ra);
        } else if (l == 2) {
            EngineBlox.MetaTransaction memory burn = _signedProbeRA(signerB, p ^ 1);
            vm.prank(broadcaster);
            _assertCompleted(testAccount.requestAndApproveExecution(burn));
            vm.prank(broadcaster);
            vm.expectRevert(abi.encodeWithSelector(SharedValidation.InvalidNonce.selector, nonceB, nonceB + 1));
            testAccount.requestAndApproveExecution(ra);
        } else {
            // Interleaved requests are no longer a revocation lever.
            uint256 n = bound(extraTime, 1, MAX_INTERLEAVE);
            for (uint256 i = 0; i < n; i++) {
                _requestProbe(i);
            }
            vm.prank(broadcaster);
            _assertCompleted(testAccount.requestAndApproveExecution(ra));
        }
    }

    // ================================================================ tampering

    function testFuzz_TamperedSignedFieldsRejected(uint256 p, uint256 q, uint8 field) public {
        EngineBlox.MetaTransaction memory ra = _signedProbeRA(signerB, p);
        uint256 f = field % 7;
        if (f == 0) {
            if (q == p) q = p ^ 1;
            ra.txRecord.params.executionParams = abi.encode(q, PROBE_ARG);
        } else if (f == 1) {
            ra.txRecord.params.value = bound(q, 1, 1 ether);
        } else if (f == 2) {
            ra.txRecord.params.requester = signerC;
        } else if (f == 3) {
            ra.params.deadline = ra.params.deadline + bound(q, 1, 1 days);
        } else if (f == 4) {
            ra.txRecord.params.gasLimit = bound(q, 1, 10_000_000);
        } else if (f == 5) {
            ra.txRecord.params.target = address(uint160(bound(q, 1, type(uint160).max)));
            if (ra.txRecord.params.target == address(mockTarget)) ra.txRecord.params.target = address(0xDEAD);
        } else {
            ra.txRecord.params.operationType = keccak256(abi.encode(q));
        }
        uint256 nonceBefore = _nonce(signerB);
        uint256 next = _nextTxId();

        vm.prank(broadcaster);
        vm.expectRevert();
        testAccount.requestAndApproveExecution(ra);

        assertEq(_nonce(signerB), nonceBefore, "nonce untouched");
        assertEq(_nextTxId(), next, "no record created");
    }

    function testFuzz_UnsignedRecordFieldsNeverAffectExecution(
        uint256 releaseTime,
        uint8 status,
        bytes32 message,
        bytes32 resultHash,
        uint256 p
    ) public {
        EngineBlox.MetaTransaction memory ra = _signedProbeRA(signerB, p);
        ra.txRecord.releaseTime = releaseTime;
        ra.txRecord.status = EngineBlox.TxStatus(status % 7);
        ra.txRecord.message = message;
        ra.txRecord.resultHash = resultHash;

        vm.prank(broadcaster);
        uint256 id = testAccount.requestAndApproveExecution(ra);
        _assertCompleted(id);
        assertEq(mockTarget.data(), abi.encode(p, PROBE_ARG));
    }

    // ================================================================ entrypoint binding

    function testFuzz_ExecutionRANotRoutableThroughConfigWrappers(uint256 p, bool viaGuard) public {
        EngineBlox.MetaTransaction memory ra = _signedProbeRA(signerB, p);
        uint256 nonceBefore = _nonce(signerB);
        uint256 next = _nextTxId();

        vm.prank(broadcaster);
        vm.expectRevert();
        if (viaGuard) {
            testAccount.guardConfigBatchRequestAndApprove(ra);
        } else {
            testAccount.roleConfigBatchRequestAndApprove(ra);
        }

        assertEq(_nonce(signerB), nonceBefore, "nonce untouched");
        assertEq(_nextTxId(), next, "no record created");
    }

    // ================================================================ helpers

    function _submitMetaDecision(EngineBlox.MetaTransaction memory m, bool cancel) internal {
        if (cancel) {
            testAccount.cancelTimeLockExecutionWithMetaTx(m);
        } else {
            testAccount.approveTimeLockExecutionWithMetaTx(m);
        }
    }
}

/**
 * @title RequestAndApproveL5aHandler
 * @dev Stateful driver: interleaves time-lock requests, pre-signed and fresh request-and-approves from three signers,
 *      honest meta approve / cancel, identical-params swap attempts and cross-path attempts. Records any violation.
 */
contract RequestAndApproveL5aHandler {
    Vm internal constant vm = Vm(address(uint160(uint256(keccak256("hevm cheat code")))));

    AccountPatternTest internal immutable acct;
    address internal immutable target;
    address internal immutable owner;
    address internal immutable broadcaster;
    bytes4 internal immutable probeSelector;
    bytes32 internal immutable probeOp;
    address internal immutable probeArg;

    address[3] internal signers;
    uint256[3] internal keys;
    bytes[3] internal queued;

    uint256[] public pendingIds;
    uint256[2][] public twins;
    uint256[] public landedRAs;
    mapping(address => uint256) public metaLanded;

    bool public swapLanded;
    bool public crossPathLanded;
    bool public staleLanded;
    bool public honestFailed;

    uint256 public decisionsTried;
    uint256 public swapsTried;
    uint256 public crossTried;
    uint256 public staleTried;

    constructor(
        AccountPatternTest acct_,
        address target_,
        address owner_,
        address broadcaster_,
        address[3] memory signers_,
        uint256[3] memory keys_,
        bytes4 probeSelector_,
        bytes32 probeOp_,
        address probeArg_
    ) {
        acct = acct_;
        target = target_;
        owner = owner_;
        broadcaster = broadcaster_;
        signers = signers_;
        keys = keys_;
        probeSelector = probeSelector_;
        probeOp = probeOp_;
        probeArg = probeArg_;
    }

    // ------------------------------------------------------------ actions

    function request(uint256 p) external {
        pendingIds.push(_request(p));
    }

    function requestTwins(uint256 p) external {
        uint256 a = _request(p);
        uint256 b = _request(p);
        pendingIds.push(a);
        pendingIds.push(b);
        twins.push([a, b]);
    }

    function preSign(uint8 who, uint256 p) external {
        uint256 i = who % 3;
        queued[i] = abi.encode(_signedRA(i, p));
    }

    function submitQueued(uint8 who) external {
        uint256 i = who % 3;
        if (queued[i].length == 0) return;
        EngineBlox.MetaTransaction memory m = abi.decode(queued[i], (EngineBlox.MetaTransaction));
        delete queued[i];
        bool fresh = m.params.nonce == nonceOf(signers[i]);
        if (!fresh) staleTried++;
        vm.prank(broadcaster);
        try acct.requestAndApproveExecution(m) returns (uint256 id) {
            if (!fresh) staleLanded = true;
            landedRAs.push(id);
            metaLanded[signers[i]]++;
        } catch {
            if (fresh) honestFailed = true;
        }
    }

    function freshRA(uint8 who, uint256 p) external {
        uint256 i = who % 3;
        EngineBlox.MetaTransaction memory m = _signedRA(i, p);
        vm.prank(broadcaster);
        try acct.requestAndApproveExecution(m) returns (uint256 id) {
            landedRAs.push(id);
            metaLanded[signers[i]]++;
        } catch {
            honestFailed = true;
        }
    }

    function decide(uint256 idx, bool cancel) external {
        if (pendingIds.length == 0) return;
        uint256 id = pendingIds[idx % pendingIds.length];
        if (statusOf(id) != EngineBlox.TxStatus.PENDING) return;
        decisionsTried++;
        if (_tryDecision(_signedDecision(id, cancel), cancel)) {
            metaLanded[owner]++;
        } else {
            honestFailed = true;
        }
    }

    function swapAttempt(uint256 idx, bool cancel, bool flip) external {
        if (twins.length == 0) return;
        uint256[2] memory pair = twins[idx % twins.length];
        (uint256 a, uint256 b) = flip ? (pair[1], pair[0]) : (pair[0], pair[1]);
        if (statusOf(a) != EngineBlox.TxStatus.PENDING || statusOf(b) != EngineBlox.TxStatus.PENDING) return;
        swapsTried++;
        EngineBlox.MetaTransaction memory m = _signedDecision(a, cancel);
        m.txRecord.txId = b;
        if (_tryDecision(m, cancel)) swapLanded = true;
    }

    function crossPath(uint256 idx, uint8 mode) external {
        if (pendingIds.length == 0) return;
        uint256 id = pendingIds[idx % pendingIds.length];
        if (statusOf(id) != EngineBlox.TxStatus.PENDING) return;
        crossTried++;
        uint256 m = mode % 4;
        if (m < 2) {
            EngineBlox.MetaTransaction memory d = _signedDecision(id, m == 1);
            d.txRecord.txId = 0;
            vm.prank(broadcaster);
            try acct.requestAndApproveExecution(d) {
                crossPathLanded = true;
            } catch {}
        } else {
            EngineBlox.MetaTransaction memory ra = _signedRA(0, id);
            ra.txRecord.txId = id;
            if (_tryDecision(ra, m == 3)) crossPathLanded = true;
        }
    }

    // ------------------------------------------------------------ views

    function landedCount() external view returns (uint256) {
        return landedRAs.length;
    }

    function signerAt(uint256 i) external view returns (address) {
        return signers[i];
    }

    function nonceOf(address s) public returns (uint256) {
        vm.prank(owner);
        return acct.getSignerNonce(s);
    }

    function statusOf(uint256 id) public returns (EngineBlox.TxStatus) {
        vm.prank(owner);
        return acct.getTransaction(id).status;
    }

    // ------------------------------------------------------------ internals

    function _request(uint256 p) internal returns (uint256 id) {
        vm.prank(owner);
        id = acct.executeWithTimeLock(target, 0, probeSelector, abi.encode(p, probeArg), 0, probeOp);
    }

    function _tryDecision(EngineBlox.MetaTransaction memory m, bool cancel) internal returns (bool ok) {
        vm.prank(broadcaster);
        if (cancel) {
            try acct.cancelTimeLockExecutionWithMetaTx(m) {
                ok = true;
            } catch {}
        } else {
            try acct.approveTimeLockExecutionWithMetaTx(m) {
                ok = true;
            } catch {}
        }
    }

    function _sign(uint256 key, bytes32 digest) internal pure returns (bytes memory) {
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(key, digest);
        return abi.encodePacked(r, s, v);
    }

    function _signedRA(uint256 i, uint256 p) internal view returns (EngineBlox.MetaTransaction memory m) {
        EngineBlox.MetaTxParams memory mp = acct.createMetaTxParams(
            address(acct), GuardControllerDefinitions.REQUEST_AND_APPROVE_EXECUTION_SELECTOR,
            EngineBlox.TxAction.SIGN_META_REQUEST_AND_APPROVE, 1 hours, 0, signers[i]
        );
        m = acct.generateUnsignedMetaTransactionForNew(
            signers[i], target, 0, 0, probeOp, probeSelector, abi.encode(p, probeArg), mp
        );
        m.signature = _sign(keys[i], m.message);
    }

    function _signedDecision(uint256 id, bool cancel) internal view returns (EngineBlox.MetaTransaction memory m) {
        EngineBlox.MetaTxParams memory mp = acct.createMetaTxParams(
            address(acct),
            cancel
                ? GuardControllerDefinitions.CANCEL_TIMELOCK_EXECUTION_META_SELECTOR
                : GuardControllerDefinitions.APPROVE_TIMELOCK_EXECUTION_META_SELECTOR,
            cancel ? EngineBlox.TxAction.SIGN_META_CANCEL : EngineBlox.TxAction.SIGN_META_APPROVE,
            1 hours,
            0,
            owner
        );
        m = acct.generateUnsignedMetaTransactionForExisting(id, mp);
        m.signature = _sign(keys[0], m.message);
    }
}

/**
 * @title RequestAndApproveL5aInvariantTest
 * @dev Invariants over arbitrary interleavings: no swap / cross-path / stale signature ever lands, an honest
 *      current-nonce signature always lands, signer nonces equal landed metas, and every landed
 *      request-and-approve is COMPLETED under a unique ledger id.
 */
contract RequestAndApproveL5aInvariantTest is RequestAndApproveBase {
    RequestAndApproveL5aHandler internal handler;
    uint256[3] internal baseNonces;

    function setUp() public override {
        super.setUp();
        address[3] memory s = [owner, signerB, signerC];
        uint256[3] memory k = [uint256(1), SIGNER_B_KEY, SIGNER_C_KEY];
        handler = new RequestAndApproveL5aHandler(
            testAccount, address(mockTarget), owner, broadcaster, s, k, PROBE_SELECTOR, PROBE_OP, PROBE_ARG
        );
        for (uint256 i = 0; i < 3; i++) {
            baseNonces[i] = _nonce(s[i]);
        }

        bytes4[] memory selectors = new bytes4[](8);
        selectors[0] = RequestAndApproveL5aHandler.request.selector;
        selectors[1] = RequestAndApproveL5aHandler.requestTwins.selector;
        selectors[2] = RequestAndApproveL5aHandler.preSign.selector;
        selectors[3] = RequestAndApproveL5aHandler.submitQueued.selector;
        selectors[4] = RequestAndApproveL5aHandler.freshRA.selector;
        selectors[5] = RequestAndApproveL5aHandler.decide.selector;
        selectors[6] = RequestAndApproveL5aHandler.swapAttempt.selector;
        selectors[7] = RequestAndApproveL5aHandler.crossPath.selector;
        targetSelector(FuzzSelector({addr: address(handler), selectors: selectors}));
        targetContract(address(handler));
    }

    /// forge-config: default.invariant.runs = 48
    /// forge-config: default.invariant.depth = 60
    function invariant_NoForgedDecisionLands() public view {
        assertFalse(handler.swapLanded(), "identical-params swap landed");
        assertFalse(handler.crossPathLanded(), "cross-path signature landed");
        assertFalse(handler.staleLanded(), "stale-nonce signature landed");
    }

    /// forge-config: default.invariant.runs = 48
    /// forge-config: default.invariant.depth = 60
    function invariant_HonestSignatureAlwaysLands() public view {
        assertFalse(handler.honestFailed(), "current-nonce signature failed to land");
    }

    /// forge-config: default.invariant.runs = 48
    /// forge-config: default.invariant.depth = 60
    function invariant_SignerNoncesMatchLandedMetas() public {
        for (uint256 i = 0; i < 3; i++) {
            address s = handler.signerAt(i);
            assertEq(_nonce(s), baseNonces[i] + handler.metaLanded(s), "nonce != landed metas");
        }
    }

    /// forge-config: default.invariant.runs = 48
    /// forge-config: default.invariant.depth = 60
    function invariant_LandedRAsCompletedWithUniqueIds() public {
        uint256 n = handler.landedCount();
        for (uint256 i = 0; i < n; i++) {
            uint256 id = handler.landedRAs(i);
            _assertCompleted(id);
            if (i > 0) assertGt(id, handler.landedRAs(i - 1), "ledger ids strictly increase");
        }
    }

    /// @dev Fixed walk through every handler attack path so the invariants above cannot pass vacuously.
    function test_HandlerExercisesEveryAttackPath() public {
        handler.requestTwins(1);
        handler.swapAttempt(0, false, false);
        handler.swapAttempt(0, true, true);
        for (uint8 m = 0; m < 4; m++) {
            handler.crossPath(0, m);
        }
        handler.preSign(0, 2);
        handler.decide(0, false);
        handler.submitQueued(0);
        handler.freshRA(1, 3);
        handler.freshRA(2, 4);

        assertEq(handler.swapsTried(), 2, "swap paths");
        assertEq(handler.crossTried(), 4, "cross paths");
        assertEq(handler.decisionsTried(), 1, "honest decisions");
        assertEq(handler.staleTried(), 1, "stale submits");
        assertEq(handler.landedCount(), 2, "landed RAs");

        invariant_NoForgedDecisionLands();
        invariant_HonestSignatureAlwaysLands();
        invariant_SignerNoncesMatchLandedMetas();
        invariant_LandedRAsCompletedWithUniqueIds();
    }
}
