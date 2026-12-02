package dev.mobileagents.approvalui

enum class ApprovalRiskLevel(val rank: Int) {
    LOW(0),
    MEDIUM(1),
    HIGH(2),
    CRITICAL(3);

    val requiresBiometricStepUp: Boolean
        get() = rank >= HIGH.rank
}

enum class DiffChangeKind {
    ADDED,
    MODIFIED,
    REMOVED,
    UNCHANGED
}

data class ApprovalFieldDiff(
    val fieldName: String,
    val kind: DiffChangeKind,
    val oldValue: String?,
    val newValue: String?
)

class StructuredDiffEngine {
    fun computeDiff(
        before: Map<String, String>,
        after: Map<String, String>
    ): List<ApprovalFieldDiff> {
        val allKeys = (before.keys + after.keys).toSortedSet()
        return allKeys.map { key ->
            val oldVal = before[key]
            val newVal = after[key]
            when {
                oldVal == null && newVal != null ->
                    ApprovalFieldDiff(key, DiffChangeKind.ADDED, null, newVal)
                oldVal != null && newVal == null ->
                    ApprovalFieldDiff(key, DiffChangeKind.REMOVED, oldVal, null)
                oldVal != newVal ->
                    ApprovalFieldDiff(key, DiffChangeKind.MODIFIED, oldVal, newVal)
                else ->
                    ApprovalFieldDiff(key, DiffChangeKind.UNCHANGED, oldVal, newVal)
            }
        }
    }
}

enum class StandingApprovalScope(val wireName: String) {
    APPROVE_ONCE("approve_once"),
    ALLOW_FOR_SESSION("allow_for_session"),
    ALWAYS_ALLOW_FOR_TARGET_SCOPE("always_allow_for_target_scope")
}

data class ApprovalActionProposal(
    val proposalId: String,
    val toolName: String,
    val title: String,
    val targetScope: String,
    val riskLevel: ApprovalRiskLevel,
    val beforeFields: Map<String, String>,
    val afterFields: Map<String, String>
)

data class ApprovalCardPresentation(
    val proposal: ApprovalActionProposal,
    val diffs: List<ApprovalFieldDiff>,
    val requiresBiometrics: Boolean,
    val matchedStandingScope: StandingApprovalScope?
) {
    val changedDiffs: List<ApprovalFieldDiff>
        get() = diffs.filter { it.kind != DiffChangeKind.UNCHANGED }
}

enum class ApprovalResolutionStatus {
    APPROVED_ONCE,
    AUTO_APPROVED_BY_STANDING_RULE,
    REJECTED_BY_USER,
    FAILED_BIOMETRIC_STEP_UP
}

data class ApprovalReceipt(
    val proposalId: String,
    val toolName: String,
    val status: ApprovalResolutionStatus,
    val biometricVerified: Boolean,
    val appliedScope: StandingApprovalScope?
)

fun interface BiometricStepUpVerifier {
    fun verifyBiometrics(reason: String): Boolean
}

class MockBiometricVerifier(private val shouldSucceed: Boolean = true) : BiometricStepUpVerifier {
    override fun verifyBiometrics(reason: String): Boolean = shouldSucceed
}

class MobileApprovalCoordinator(
    private val diffEngine: StructuredDiffEngine = StructuredDiffEngine(),
    var biometricVerifier: BiometricStepUpVerifier = MockBiometricVerifier(true)
) {
    private val sessionRules = mutableSetOf<String>()
    private val scopedRules = mutableSetOf<String>()

    @Synchronized
    fun buildCardPresentation(proposal: ApprovalActionProposal): ApprovalCardPresentation {
        val diffs = diffEngine.computeDiff(proposal.beforeFields, proposal.afterFields)
        val matchedScope = when {
            proposal.riskLevel == ApprovalRiskLevel.CRITICAL -> null
            scopedRules.contains("${proposal.toolName}|${proposal.targetScope}") ->
                StandingApprovalScope.ALWAYS_ALLOW_FOR_TARGET_SCOPE
            sessionRules.contains(proposal.toolName) ->
                StandingApprovalScope.ALLOW_FOR_SESSION
            else -> null
        }
        return ApprovalCardPresentation(
            proposal = proposal,
            diffs = diffs,
            requiresBiometrics = proposal.riskLevel.requiresBiometricStepUp,
            matchedStandingScope = matchedScope
        )
    }

    @Synchronized
    fun evaluateOrResolve(
        proposal: ApprovalActionProposal,
        userConfirmed: Boolean,
        selectedScope: StandingApprovalScope = StandingApprovalScope.APPROVE_ONCE
    ): ApprovalReceipt {
        val presentation = buildCardPresentation(proposal)

        if (presentation.matchedStandingScope != null && !presentation.requiresBiometrics) {
            return ApprovalReceipt(
                proposalId = proposal.proposalId,
                toolName = proposal.toolName,
                status = ApprovalResolutionStatus.AUTO_APPROVED_BY_STANDING_RULE,
                biometricVerified = false,
                appliedScope = presentation.matchedStandingScope
            )
        }

        if (!userConfirmed) {
            return ApprovalReceipt(
                proposalId = proposal.proposalId,
                toolName = proposal.toolName,
                status = ApprovalResolutionStatus.REJECTED_BY_USER,
                biometricVerified = false,
                appliedScope = null
            )
        }

        var bioVerified = false
        if (presentation.requiresBiometrics) {
            bioVerified = biometricVerifier.verifyBiometrics("Approve ${proposal.title}")
            if (!bioVerified) {
                return ApprovalReceipt(
                    proposalId = proposal.proposalId,
                    toolName = proposal.toolName,
                    status = ApprovalResolutionStatus.FAILED_BIOMETRIC_STEP_UP,
                    biometricVerified = false,
                    appliedScope = null
                )
            }
        }

        if (proposal.riskLevel.rank < ApprovalRiskLevel.CRITICAL.rank) {
            when (selectedScope) {
                StandingApprovalScope.APPROVE_ONCE -> Unit
                StandingApprovalScope.ALLOW_FOR_SESSION ->
                    sessionRules.add(proposal.toolName)
                StandingApprovalScope.ALWAYS_ALLOW_FOR_TARGET_SCOPE ->
                    scopedRules.add("${proposal.toolName}|${proposal.targetScope}")
            }
        }

        return ApprovalReceipt(
            proposalId = proposal.proposalId,
            toolName = proposal.toolName,
            status = ApprovalResolutionStatus.APPROVED_ONCE,
            biometricVerified = bioVerified,
            appliedScope = selectedScope
        )
    }
}
