import Foundation

// MARK: - Risk Tiers, Diff Previews & Approval Card View-Model State

public enum ApprovalRiskLevel: String, Sendable, Codable, Comparable {
    case low
    case medium
    case high
    case critical

    private var rank: Int {
        switch self {
        case .low: return 0
        case .medium: return 1
        case .high: return 2
        case .critical: return 3
        }
    }

    public static func < (lhs: ApprovalRiskLevel, rhs: ApprovalRiskLevel) -> Bool {
        lhs.rank < rhs.rank
    }

    public var requiresBiometricStepUp: Bool {
        self >= .high
    }
}

public enum DiffChangeKind: String, Sendable, Codable, Equatable {
    case added
    case modified
    case removed
    case unchanged
}

public struct ApprovalFieldDiff: Sendable, Codable, Equatable {
    public let fieldName: String
    public let kind: DiffChangeKind
    public let oldValue: String?
    public let newValue: String?

    public init(fieldName: String, kind: DiffChangeKind, oldValue: String?, newValue: String?) {
        self.fieldName = fieldName
        self.kind = kind
        self.oldValue = oldValue
        self.newValue = newValue
    }
}

public struct StructuredDiffEngine: Sendable {
    public init() {}

    public func computeDiff(
        before: [String: String],
        after: [String: String]
    ) -> [ApprovalFieldDiff] {
        let allKeys = Set(before.keys).union(after.keys).sorted()
        return allKeys.map { key in
            let oldVal = before[key]
            let newVal = after[key]
            switch (oldVal, newVal) {
            case (nil, let new?):
                return ApprovalFieldDiff(fieldName: key, kind: .added, oldValue: nil, newValue: new)
            case (let old?, nil):
                return ApprovalFieldDiff(fieldName: key, kind: .removed, oldValue: old, newValue: nil)
            case (let old?, let new?) where old != new:
                return ApprovalFieldDiff(fieldName: key, kind: .modified, oldValue: old, newValue: new)
            default:
                return ApprovalFieldDiff(fieldName: key, kind: .unchanged, oldValue: oldVal, newValue: newVal)
            }
        }
    }
}

// MARK: - Standing Permission Scopes & Biometric Step-Up Policy

public enum StandingApprovalScope: String, Sendable, Codable, Equatable {
    case approveOnce = "approve_once"
    case allowForSession = "allow_for_session"
    case alwaysAllowForTargetScope = "always_allow_for_target_scope"
}

public struct ApprovalActionProposal: Sendable, Codable, Equatable {
    public let proposalId: String
    public let toolName: String
    public let title: String
    public let targetScope: String
    public let riskLevel: ApprovalRiskLevel
    public let beforeFields: [String: String]
    public let afterFields: [String: String]

    public init(
        proposalId: String,
        toolName: String,
        title: String,
        targetScope: String,
        riskLevel: ApprovalRiskLevel,
        beforeFields: [String: String],
        afterFields: [String: String]
    ) {
        self.proposalId = proposalId
        self.toolName = toolName
        self.title = title
        self.targetScope = targetScope
        self.riskLevel = riskLevel
        self.beforeFields = beforeFields
        self.afterFields = afterFields
    }
}

public struct ApprovalCardPresentation: Sendable, Equatable {
    public let proposal: ApprovalActionProposal
    public let diffs: [ApprovalFieldDiff]
    public let requiresBiometrics: Bool
    public let matchedStandingScope: StandingApprovalScope?

    public var changedDiffs: [ApprovalFieldDiff] {
        diffs.filter { $0.kind != .unchanged }
    }
}

public enum ApprovalResolutionStatus: String, Sendable, Codable, Equatable {
    case approvedOnce = "approved_once"
    case autoApprovedByStandingRule = "auto_approved_by_standing_rule"
    case rejectedByUser = "rejected_by_user"
    case failedBiometricStepUp = "failed_biometric_step_up"
}

public struct ApprovalReceipt: Sendable, Codable, Equatable {
    public let proposalId: String
    public let toolName: String
    public let status: ApprovalResolutionStatus
    public let biometricVerified: Bool
    public let appliedScope: StandingApprovalScope?
}

public protocol BiometricStepUpVerifier: Sendable {
    func verifyBiometrics(reason: String) async -> Bool
}

public struct MockBiometricVerifier: BiometricStepUpVerifier {
    public let shouldSucceed: Bool

    public init(shouldSucceed: Bool = true) {
        self.shouldSucceed = shouldSucceed
    }

    public func verifyBiometrics(reason: String) async -> Bool {
        shouldSucceed
    }
}

public actor MobileApprovalCoordinator {
    private let diffEngine: StructuredDiffEngine
    private var biometricVerifier: any BiometricStepUpVerifier
    private var sessionRules: Set<String> = []
    private var scopedRules: Set<String> = []

    public init(
        diffEngine: StructuredDiffEngine = StructuredDiffEngine(),
        biometricVerifier: any BiometricStepUpVerifier = MockBiometricVerifier(shouldSucceed: true)
    ) {
        self.diffEngine = diffEngine
        self.biometricVerifier = biometricVerifier
    }

    public func setBiometricVerifier(_ verifier: any BiometricStepUpVerifier) {
        self.biometricVerifier = verifier
    }

    public func buildCardPresentation(for proposal: ApprovalActionProposal) -> ApprovalCardPresentation {
        let diffs = diffEngine.computeDiff(before: proposal.beforeFields, after: proposal.afterFields)
        let matchedScope: StandingApprovalScope?
        if proposal.riskLevel == .critical {
            // Critical actions never auto-approve via standing rules
            matchedScope = nil
        } else if scopedRules.contains("\(proposal.toolName)|\(proposal.targetScope)") {
            matchedScope = .alwaysAllowForTargetScope
        } else if sessionRules.contains(proposal.toolName) {
            matchedScope = .allowForSession
        } else {
            matchedScope = nil
        }

        return ApprovalCardPresentation(
            proposal: proposal,
            diffs: diffs,
            requiresBiometrics: proposal.riskLevel.requiresBiometricStepUp,
            matchedStandingScope: matchedScope
        )
    }

    public func evaluateOrResolve(
        proposal: ApprovalActionProposal,
        userConfirmed: Bool,
        selectedScope: StandingApprovalScope = .approveOnce
    ) async -> ApprovalReceipt {
        let presentation = buildCardPresentation(for: proposal)

        // Auto-approve if a standing rule matches and the action does not require biometric step-up
        if let standing = presentation.matchedStandingScope, !presentation.requiresBiometrics {
            return ApprovalReceipt(
                proposalId: proposal.proposalId,
                toolName: proposal.toolName,
                status: .autoApprovedByStandingRule,
                biometricVerified: false,
                appliedScope: standing
            )
        }

        guard userConfirmed else {
            return ApprovalReceipt(
                proposalId: proposal.proposalId,
                toolName: proposal.toolName,
                status: .rejectedByUser,
                biometricVerified: false,
                appliedScope: nil
            )
        }

        var bioVerified = false
        if presentation.requiresBiometrics {
            bioVerified = await biometricVerifier.verifyBiometrics(
                reason: "Approve \(proposal.title)"
            )
            if !bioVerified {
                return ApprovalReceipt(
                    proposalId: proposal.proposalId,
                    toolName: proposal.toolName,
                    status: .failedBiometricStepUp,
                    biometricVerified: false,
                    appliedScope: nil
                )
            }
        }

        if proposal.riskLevel < .critical {
            switch selectedScope {
            case .approveOnce:
                break
            case .allowForSession:
                sessionRules.insert(proposal.toolName)
            case .alwaysAllowForTargetScope:
                scopedRules.insert("\(proposal.toolName)|\(proposal.targetScope)")
            }
        }

        return ApprovalReceipt(
            proposalId: proposal.proposalId,
            toolName: proposal.toolName,
            status: .approvedOnce,
            biometricVerified: bioVerified,
            appliedScope: selectedScope
        )
    }
}
