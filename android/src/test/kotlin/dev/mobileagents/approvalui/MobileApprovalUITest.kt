package dev.mobileagents.approvalui

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class MobileApprovalUITest {

    @Test
    fun computesStructuredFieldDiffs() {
        val coordinator = MobileApprovalCoordinator()
        val proposal = ApprovalActionProposal(
            proposalId = "prop-1",
            toolName = "calendar.update_event",
            title = "Reschedule Q4 Planning",
            targetScope = "calendar:work",
            riskLevel = ApprovalRiskLevel.MEDIUM,
            beforeFields = mapOf(
                "title" to "Q4 Planning",
                "time" to "10:00 AM",
                "location" to "Room 4B"
            ),
            afterFields = mapOf(
                "title" to "Q4 Planning",
                "time" to "2:30 PM",
                "notes" to "Bring roadmap deck"
            )
        )

        val card = coordinator.buildCardPresentation(proposal)
        assertEquals(4, card.diffs.size)
        assertEquals(3, card.changedDiffs.size)
        assertEquals(DiffChangeKind.MODIFIED, card.diffs.first { it.fieldName == "time" }.kind)
        assertEquals(DiffChangeKind.REMOVED, card.diffs.first { it.fieldName == "location" }.kind)
        assertEquals(DiffChangeKind.ADDED, card.diffs.first { it.fieldName == "notes" }.kind)
    }

    @Test
    fun standingPermissionAutoApprovesSubsequentCalls() {
        val coordinator = MobileApprovalCoordinator()
        val firstProposal = ApprovalActionProposal(
            proposalId = "prop-10",
            toolName = "messages.send_reply",
            title = "Reply to Jordan",
            targetScope = "recipient:jordan",
            riskLevel = ApprovalRiskLevel.MEDIUM,
            beforeFields = emptyMap(),
            afterFields = mapOf("body" to "On my way!")
        )

        val firstReceipt = coordinator.evaluateOrResolve(
            proposal = firstProposal,
            userConfirmed = true,
            selectedScope = StandingApprovalScope.ALWAYS_ALLOW_FOR_TARGET_SCOPE
        )
        assertEquals(ApprovalResolutionStatus.APPROVED_ONCE, firstReceipt.status)

        val secondProposal = ApprovalActionProposal(
            proposalId = "prop-11",
            toolName = "messages.send_reply",
            title = "Second reply to Jordan",
            targetScope = "recipient:jordan",
            riskLevel = ApprovalRiskLevel.MEDIUM,
            beforeFields = emptyMap(),
            afterFields = mapOf("body" to "Parking now")
        )

        val secondReceipt = coordinator.evaluateOrResolve(
            proposal = secondProposal,
            userConfirmed = false
        )
        assertEquals(ApprovalResolutionStatus.AUTO_APPROVED_BY_STANDING_RULE, secondReceipt.status)
        assertEquals(StandingApprovalScope.ALWAYS_ALLOW_FOR_TARGET_SCOPE, secondReceipt.appliedScope)
    }

    @Test
    fun enforcesBiometricStepUpOnHighRiskActions() {
        val coordinator = MobileApprovalCoordinator(
            biometricVerifier = MockBiometricVerifier(shouldSucceed = false)
        )
        val wireTransfer = ApprovalActionProposal(
            proposalId = "prop-99",
            toolName = "payments.send_funds",
            title = "Send $250 to Contractor",
            targetScope = "payments:external",
            riskLevel = ApprovalRiskLevel.CRITICAL,
            beforeFields = mapOf("balance" to "$1000"),
            afterFields = mapOf("balance" to "$750", "transfer" to "$250")
        )

        val failedBio = coordinator.evaluateOrResolve(proposal = wireTransfer, userConfirmed = true)
        assertEquals(ApprovalResolutionStatus.FAILED_BIOMETRIC_STEP_UP, failedBio.status)
        assertFalse(failedBio.biometricVerified)

        coordinator.biometricVerifier = MockBiometricVerifier(shouldSucceed = true)
        val passedBio = coordinator.evaluateOrResolve(proposal = wireTransfer, userConfirmed = true)
        assertEquals(ApprovalResolutionStatus.APPROVED_ONCE, passedBio.status)
        assertTrue(passedBio.biometricVerified)
    }

    @Test
    fun verifiesCryptographicAuditLedgerAndTalkBack() {
        val coordinator = MobileApprovalCoordinator(
            biometricVerifier = MockBiometricVerifier(shouldSucceed = true)
        )
        val proposal = ApprovalActionProposal(
            proposalId = "prop-audit-1",
            toolName = "files.delete",
            title = "Delete Temporary Cache",
            targetScope = "sandbox:tmp",
            riskLevel = ApprovalRiskLevel.HIGH,
            beforeFields = mapOf("file" to "cache.db"),
            afterFields = emptyMap()
        )

        val card = coordinator.buildCardPresentation(proposal)
        val announcement = ApprovalAccessibilityFormatter.talkBackAnnouncement(card)
        assertTrue(announcement.contains("Agent confirmation sheet. Risk high. Delete Temporary Cache."))
        assertTrue(announcement.contains("Biometric authentication required."))

        val receipt = coordinator.evaluateOrResolve(proposal = proposal, userConfirmed = true)
        val ledger = CryptographicAuditLedger()
        val entry1 = ledger.append(receipt)
        assertEquals("0000000000000000", entry1.previousHash)
        assertTrue(ledger.verifyChainIntegrity())
    }
}
