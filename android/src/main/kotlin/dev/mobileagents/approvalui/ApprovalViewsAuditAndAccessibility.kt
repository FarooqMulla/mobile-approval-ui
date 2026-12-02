package dev.mobileagents.approvalui

data class AuditLedgerEntry(
    val index: Int,
    val actionId: String,
    val decisionDescription: String,
    val previousHash: String,
    val entryHash: String
)

/**
 * Append-only cryptographic audit ledger using deterministic 64-bit FNV-1a hash chaining.
 */
class CryptographicAuditLedger {
    private val entries = mutableListOf<AuditLedgerEntry>()

    fun append(receipt: ApprovalReceipt): AuditLedgerEntry {
        val prevHash = entries.lastOrNull()?.entryHash ?: "0000000000000000"
        val desc = "${receipt.status.name.lowercase()}|bio=${receipt.biometricVerified}"
        val nextIndex = entries.size
        val hashInput = "$nextIndex|${receipt.proposalId}|$desc|$prevHash"
        val currentHash = fnv1a64Hex(hashInput)
        val entry = AuditLedgerEntry(
            index = nextIndex,
            actionId = receipt.proposalId,
            decisionDescription = desc,
            previousHash = prevHash,
            entryHash = currentHash
        )
        entries.add(entry)
        return entry
    }

    fun allEntries(): List<AuditLedgerEntry> = entries.toList()

    fun verifyChainIntegrity(): Boolean {
        var expectedPrev = "0000000000000000"
        for (entry in entries) {
            if (entry.previousHash != expectedPrev) return false
            val recomputed = fnv1a64Hex("${entry.index}|${entry.actionId}|${entry.decisionDescription}|${entry.previousHash}")
            if (recomputed != entry.entryHash) return false
            expectedPrev = entry.entryHash
        }
        return true
    }

    companion object {
        fun fnv1a64Hex(text: String): String {
            var hash = -3750763034362895579L
            for (byte in text.encodeToByteArray()) {
                hash = hash xor (byte.toLong() and 0xffL)
                hash *= 1099511628211L
            }
            return java.lang.Long.toUnsignedString(hash, 16).padStart(16, '0')
        }
    }
}

object ApprovalAccessibilityFormatter {
    fun talkBackAnnouncement(card: ApprovalCardPresentation): String {
        val biometricNotice = if (card.requiresBiometrics) "Biometric authentication required." else "Standard confirmation."
        val changedCount = card.changedDiffs.size
        return "Agent confirmation sheet. Risk ${card.proposal.riskLevel.name.lowercase()}. ${card.proposal.title}. $changedCount fields modified. $biometricNotice"
    }
}
