// SPDX-License-Identifier: MPL-2.0
pragma solidity 0.8.35;

import "../CommonBase.sol";
import "forge-std/StdInvariant.sol";

/**
 * @title StateMachineInvariantsTest
 * @dev Invariant tests for state machine. Targets TestAccount but excludes permissioned
 *      execute* selectors so the fuzzer does not call them with random senders (NoPermission).
 */
contract StateMachineInvariantsTest is CommonBase {
    function setUp() public override {
        super.setUp();
        targetContract(address(testAccount));
        bytes4[] memory excluded = new bytes4[](4);
        excluded[0] = TRANSFER_OWNERSHIP_SELECTOR;
        excluded[1] = UPDATE_BROADCASTER_SELECTOR;
        excluded[2] = UPDATE_RECOVERY_SELECTOR;
        excluded[3] = UPDATE_TIMELOCK_SELECTOR;
        excludeSelector(StdInvariant.FuzzSelector({ addr: address(testAccount), selectors: excluded }));
    }

    function invariant_OwnerRoleSingleWallet() public {
        vm.prank(owner);
        (, , uint256 maxWallets, uint256 walletCount, ) = testAccount.getRole(OWNER_ROLE);
        assertEq(walletCount, 1);
        assertEq(maxWallets, 1);
    }

    function invariant_NoZeroAddressInProtectedRoles() public {
        address ownerAddr = testAccount.owner();
        address recoveryAddr = testAccount.getRecovery();
        address[] memory broadcasters = testAccount.getBroadcasters();

        assertNotEq(ownerAddr, address(0));
        assertNotEq(recoveryAddr, address(0));
        assertGt(broadcasters.length, 0);
        assertNotEq(broadcasters[0], address(0));
    }

    function invariant_ValidStatusTransitions() public {
        // Get all pending transactions
        vm.prank(owner);
        uint256[] memory pending = testAccount.getPendingTransactions();
        
        for (uint256 i = 0; i < pending.length; i++) {
            vm.prank(owner);
            EngineBlox.TxRecord memory txRecord = testAccount.getTransaction(pending[i]);
            // Pending transactions should have PENDING status
            assertEq(uint8(txRecord.status), uint8(EngineBlox.TxStatus.PENDING));
        }
    }

    function invariant_TimelockPeriodPositive() public {
        uint256 period = testAccount.getTimeLockPeriodSec();
        assertGt(period, 0);
    }

    function invariant_PendingTransactionsConsistency() public {
        vm.prank(owner);
        uint256[] memory pending = testAccount.getPendingTransactions();
        
        // Verify all pending transactions are actually pending
        for (uint256 i = 0; i < pending.length; i++) {
            vm.prank(owner);
            EngineBlox.TxRecord memory txRecord = testAccount.getTransaction(pending[i]);
            assertEq(uint8(txRecord.status), uint8(EngineBlox.TxStatus.PENDING));
        }
    }

    function invariant_TransactionCounterMonotonic() public {
        // Create a transaction to increment counter
        vm.prank(recovery);
        uint256 txId1 = testAccount.transferOwnershipRequest();

        // Cancel it
        vm.prank(recovery);
        testAccount.transferOwnershipCancellation(txId1);

        // Create another transaction
        vm.prank(recovery);
        uint256 txId2 = testAccount.transferOwnershipRequest();

        // Counter should be monotonic
        assertGt(txId2, txId1);
    }
}
