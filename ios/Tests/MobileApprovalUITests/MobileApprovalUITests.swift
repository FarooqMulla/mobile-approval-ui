import Testing
@testable import MobileApprovalUI

@Suite("MobileApprovalUI Tests")
struct MobileApprovalUITests {

    @Test("Computes structured field diffs for inline SwiftUI approval cards")
    func computesStructuredFieldDiffs() async {
        let coordinator = MobileApprovalCoordinator()
        let proposal = ApprovalActionProposal(
            proposalId: "prop-1",
            toolName: "calendar.update_event",
            title: "Reschedule Q4 Planning",
            targetScope: "calendar:work",
            riskLevel: .medium,
            beforeFields: [
                "title": "Q4 Planning",
                "time": "10:00 AM",
                "location": "Room 4B"
            ],
            afterFields: [
                "title": "Q4 Planning",
                "time": "2:30 PM",
                "notes": "Bring roadmap deck"
            ]
        )

        let card = await coordinator.buildCardPresentation(for: proposal)
        #expect(card.diffs.count == 4)
        #expect(card.changedDiffs.count == 3)
        #expect(card.diffs.first { $0.fieldName == "time" }?.kind == .modified)
        #expect(card.diffs.first { $0.fieldName == "location" }?.kind == .removed)
        #expect(card.diffs.first { $0.fieldName == "notes" }?.kind == .added)
    }

    @Test("Persists standing scope permissions and auto-approves subsequent matching low/medium actions")
    func standingPermissionAutoApprovesSubsequentCalls() async {
        let coordinator = MobileApprovalCoordinator()
        let firstProposal = ApprovalActionProposal(
            proposalId: "prop-10",
            toolName: "messages.send_reply",
            title: "Reply to Jordan",
            targetScope: "recipient:jordan",
            riskLevel: .medium,
            beforeFields: [:],
            afterFields: ["body": "On my way!"]
        )

        let firstReceipt = await coordinator.evaluateOrResolve(
            proposal: firstProposal,
            userConfirmed: true,
            selectedScope: .alwaysAllowForTargetScope
        )
        #expect(firstReceipt.status == .approvedOnce)

        let secondProposal = ApprovalActionProposal(
            proposalId: "prop-11",
            toolName: "messages.send_reply",
            title: "Second reply to Jordan",
            targetScope: "recipient:jordan",
            riskLevel: .medium,
            beforeFields: [:],
            afterFields: ["body": "Parking now"]
        )

        let secondReceipt = await coordinator.evaluateOrResolve(
            proposal: secondProposal,
            userConfirmed: false
        )
        #expect(secondReceipt.status == .autoApprovedByStandingRule)
        #expect(secondReceipt.appliedScope == .alwaysAllowForTargetScope)
    }

    @Test("Enforces biometric step-up for high/critical risk actions and blocks on FaceID failure")
    func enforcesBiometricStepUpOnHighRiskActions() async {
        let coordinator = MobileApprovalCoordinator(
            biometricVerifier: MockBiometricVerifier(shouldSucceed: false)
        )
        let wireTransfer = ApprovalActionProposal(
            proposalId: "prop-99",
            toolName: "payments.send_funds",
            title: "Send $250 to Contractor",
            targetScope: "payments:external",
            riskLevel: .critical,
            beforeFields: ["balance": "$1000"],
            afterFields: ["balance": "$750", "transfer": "$250"]
        )

        let failedBio = await coordinator.evaluateOrResolve(
            proposal: wireTransfer,
            userConfirmed: true
        )
        #expect(failedBio.status == .failedBiometricStepUp)
        #expect(failedBio.biometricVerified == false)

        await coordinator.setBiometricVerifier(MockBiometricVerifier(shouldSucceed: true))
        let passedBio = await coordinator.evaluateOrResolve(
            proposal: wireTransfer,
            userConfirmed: true
        )
        #expect(passedBio.status == .approvedOnce)
        #expect(passedBio.biometricVerified == true)
    }

    @Test("Verifies hash-chained cryptographic audit ledger and formats VoiceOver announcements")
    func verifiesCryptographicAuditLedgerAndVoiceOver() async {
        let coordinator = MobileApprovalCoordinator(
            biometricVerifier: MockBiometricVerifier(shouldSucceed: true)
        )
        let proposal = ApprovalActionProposal(
            proposalId: "prop-audit-1",
            toolName: "files.delete",
            title: "Delete Temporary Cache",
            targetScope: "sandbox:tmp",
            riskLevel: .high,
            beforeFields: ["file": "cache.db"],
            afterFields: [:]
        )

        let card = await coordinator.buildCardPresentation(for: proposal)
        let announcement = ApprovalAccessibilityFormatter.voiceOverAnnouncement(for: card)
        #expect(announcement.contains("Agent confirmation sheet. Risk high. Delete Temporary Cache."))
        #expect(announcement.contains("Biometric authentication required."))

        let receipt = await coordinator.evaluateOrResolve(proposal: proposal, userConfirmed: true)
        let ledger = CryptographicAuditLedger()
        let entry1 = await ledger.append(receipt: receipt)
        #expect(entry1.previousHash == "0000000000000000")
        #expect(await ledger.verifyChainIntegrity() == true)
    }
}
