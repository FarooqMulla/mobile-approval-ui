import Foundation

/// Tamper-evident hash-chained audit entry recording every human-in-the-loop approval or rejection.
public struct AuditLedgerEntry: Sendable, Equatable {
    public let index: Int
    public let actionId: String
    public let decisionDescription: String
    public let previousHash: String
    public let entryHash: String
}

/// Append-only cryptographic audit ledger using deterministic 64-bit FNV-1a hash chaining.
public actor CryptographicAuditLedger {
    private var entries: [AuditLedgerEntry] = []

    public init() {}

    @discardableResult
    public func append(receipt: ApprovalReceipt) -> AuditLedgerEntry {
        let prevHash = entries.last?.entryHash ?? "0000000000000000"
        let desc = "\(receipt.status.rawValue)|bio=\(receipt.biometricVerified)"
        let nextIndex = entries.count
        let hashInput = "\(nextIndex)|\(receipt.proposalId)|\(desc)|\(prevHash)"
        let currentHash = Self.fnv1a64Hex(hashInput)
        let entry = AuditLedgerEntry(
            index: nextIndex,
            actionId: receipt.proposalId,
            decisionDescription: desc,
            previousHash: prevHash,
            entryHash: currentHash
        )
        entries.append(entry)
        return entry
    }

    public func allEntries() -> [AuditLedgerEntry] {
        entries
    }

    public func verifyChainIntegrity() -> Bool {
        var expectedPrev = "0000000000000000"
        for entry in entries {
            if entry.previousHash != expectedPrev { return false }
            let recomputed = Self.fnv1a64Hex("\(entry.index)|\(entry.actionId)|\(entry.decisionDescription)|\(entry.previousHash)")
            if recomputed != entry.entryHash { return false }
            expectedPrev = entry.entryHash
        }
        return true
    }

    public static func fnv1a64Hex(_ text: String) -> String {
        var hash: UInt64 = 14695981039346656037
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 1099511628211
        }
        return String(format: "%016llx", hash)
    }
}

/// Formats screen-reader (iOS VoiceOver / Android TalkBack) announcements for agent confirmation sheets.
public enum ApprovalAccessibilityFormatter {
    public static func voiceOverAnnouncement(for card: ApprovalCardPresentation) -> String {
        let biometricNotice = card.requiresBiometrics ? "Biometric authentication required." : "Standard confirmation."
        let changedCount = card.changedDiffs.count
        return "Agent confirmation sheet. Risk \(card.proposal.riskLevel.rawValue). \(card.proposal.title). \(changedCount) fields modified. \(biometricNotice)"
    }
}
