# MobileApprovalUI (`mobile-approval-ui`)

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE) ![Swift 6](https://img.shields.io/badge/Swift-6-orange.svg) ![Kotlin 2.0](https://img.shields.io/badge/Kotlin-2.0-purple.svg) ![Platforms](https://img.shields.io/badge/platforms-iOS%20%7C%20Android-lightgrey.svg)

> **Human-in-the-Loop Mobile Approval UI State, Biometric Step-Up & Audit Kit for SwiftUI (iOS) & Jetpack Compose (Android):**  
> Provides field-by-field diff previews (`added`, `modified`, `removed`), standing permission scopes (`Approve Once`, `Allow for Session`, `Always Allow for Target Scope`), mandatory hardware biometric step-up gates (`FaceID` / `TouchID` / `BiometricPrompt`), VoiceOver/TalkBack screen-reader announcements, and a tamper-evident FNV-1a hash-chained audit ledger.

> **Status: reference implementation (v0.1.0).** The core logic is plain Swift (Foundation) and plain Kotlin (JVM) with unit tests. Platform integrations such as SwiftUI / Jetpack Compose views, FaceID / TouchID / BiometricPrompt and VoiceOver / TalkBack are modeled as types and simulated in the tests; your app connects them to the real system APIs.
>
> **Free and open source:** released under the [MIT License](LICENSE), so you can use it in personal and commercial apps.

---

## Why Mobile AI Agents Need Specialized Approval UX

When an AI agent proposes mutating user state—rescheduling a meeting, sending a message, editing a contact, or initiating a payment—users cannot inspect raw JSON tool arguments on a 6-inch mobile screen. Furthermore, prompting the user for every repetitive low-risk action causes **approval fatigue**, while allowing critical actions without hardware-backed biometric verification creates **security risk**.

`MobileApprovalUI` provides a unified, cross-platform presentation and policy layer:

1. **Structured Field Diff Engine (`StructuredDiffEngine`):** Computes deterministic `ApprovalFieldDiff` rows (`added`, `modified`, `removed`, `unchanged`) between `beforeFields` and `afterFields` ready to bind directly to SwiftUI / Jetpack Compose diff cards.
2. **Scoped Standing Permissions (`StandingApprovalScope`):** Supports `approveOnce`, `allowForSession` (per tool), and `alwaysAllowForTargetScope` (e.g., `messages.send_reply|recipient:jordan`) so routine actions auto-approve cleanly.
3. **Biometric Step-Up Policy (`BiometricStepUpVerifier`):** Automatically requires FaceID / TouchID (`LAContext`) on iOS and `BiometricPrompt` on Android for `.high` and `.critical` actions, and **never** allows `.critical` actions to bypass explicit confirmation via standing rules.

---

## How & Why This Is Useful for Mobile (iOS & Android)

| Mobile Constraint / Challenge | Why Raw JSON Prompts Fail on Mobile Screens | How `mobile-approval-ui` Solves It on iOS & Android |
| :--- | :--- | :--- |
| **Small 6-Inch Touchscreens** | Showing raw JSON tool arguments (`{"start":"2026-12-01T14:30:00Z"}`) in a modal alert is unreadable and error-prone on mobile. | `StructuredDiffEngine` computes clean `added` / `modified` / `removed` field rows ready for native SwiftUI and Jetpack Compose bottom sheets. |
| **Approval Fatigue on Repetitive Mobile Actions** | Asking the user to tap "Approve" 10 times during a single chat session causes users to blindly approve everything. | `StandingApprovalScope` lets users choose `approveOnce`, `allowForSession`, or `alwaysAllowForTargetScope` (e.g., `recipient:jordan`) for low/medium-risk tools. |
| **High-Risk Financial / Destructive Actions** | If a phone is unlocked on a table, a single tap shouldn't allow an agent to wire funds or wipe files. | Enforces hardware-backed biometric step-up (`FaceID`/`TouchID` on iOS, `BiometricPrompt` on Android) for `.high` and `.critical` risk levels, and **never** allows `.critical` actions to auto-approve. |
| **Mobile Screen Readers & Compliance Auditing** | Visually impaired users need clear VoiceOver/TalkBack summaries, and regulated mobile apps need tamper-evident approval logs. | `ApprovalAccessibilityFormatter` builds screen-reader announcements and `CryptographicAuditLedger` chains every receipt with 64-bit FNV-1a hashes. |

### Real-World Mobile Use Cases
- **Calendar & Messaging Copilot Sheet:** Shows a compact visual diff (`time: 10:00 AM → 2:30 PM`, `location: Room 4B [REMOVED]`, `notes: Bring roadmap deck [ADDED]`) with a one-tap "Always allow for work calendar" toggle.
- **Mobile Banking / Expense Agent:** Requires FaceID / Android Class 3 Biometric verification before submitting a payment or deleting records, recording a hash-chained receipt in `CryptographicAuditLedger`.

---

## 1. End-to-End Flow Diagram

```mermaid
%%{init: {'flowchart': {'curve': 'basis', 'nodeSpacing': 38, 'rankSpacing': 46}, 'theme': 'base', 'themeVariables': {'fontFamily': 'system-ui, -apple-system, sans-serif', 'lineColor': '#64748b'}}}%%
flowchart TD
    classDef entry fill:#0f172a,stroke:#38bdf8,stroke-width:2.5px,color:#f8fafc,rx:20,ry:20;
    classDef process fill:#1e293b,stroke:#818cf8,stroke-width:2px,color:#f8fafc,rx:14,ry:14;
    classDef guard fill:#1e1b4b,stroke:#f59e0b,stroke-width:2px,color:#fef3c7,rx:14,ry:14;
    classDef error fill:#3f1d2e,stroke:#f43f5e,stroke-width:2px,color:#ffe4e6,rx:14,ry:14;
    classDef success fill:#064e3b,stroke:#10b981,stroke-width:2.5px,color:#ecfdf5,rx:20,ry:20;

    Proposal(["📱 ApprovalActionProposal<br/>(toolName, targetScope, riskLevel,<br/>beforeFields, afterFields)"]):::entry ==> Diff("🔍 StructuredDiffEngine<br/>Compute Added / Modified / Removed Rows"):::process
    Diff ==> Card("🗂️ ApprovalCardPresentation<br/>(SwiftUI / Jetpack Compose Bottom Sheet State)"):::process
    Card ==> A11y("🔊 ApprovalAccessibilityFormatter<br/>Build iOS VoiceOver / Android TalkBack Summary"):::process

    Card ==> StandingCheck{"Matches Standing Scope<br/>&& riskLevel &lt; HIGH?"}:::guard
    StandingCheck ==>|"Yes (Zero Modal Prompt)"| AutoReceipt("⚡ Emit ApprovalReceipt<br/>(AUTO_APPROVED_BY_STANDING_RULE)"):::process

    StandingCheck ==>|"No (Present Sheet)"| UserSheet{"👤 User Confirms on<br/>Mobile Bottom Sheet?"}:::guard
    UserSheet -.->|"Rejected"| RejectReceipt("🚫 Emit ApprovalReceipt<br/>(REJECTED_BY_USER)"):::error

    UserSheet ==>|"Confirmed"| BioGate{"🔐 riskLevel &gt;= HIGH?<br/>(Requires Biometrics)"}:::guard
    BioGate ==>|"Yes"| BioPrompt("🪪 Trigger iOS FaceID / TouchID<br/>or Android BiometricPrompt"):::guard
    BioPrompt -.->|"Biometric Failed"| BioFail("🛑 Emit ApprovalReceipt<br/>(FAILED_BIOMETRIC_STEP_UP)"):::error
    BioPrompt ==>|"Biometric Verified"| SaveRule("💾 Persist Standing Scope (if &lt; CRITICAL)<br/>Emit ApprovalReceipt (APPROVED_ONCE)"):::process
    BioGate ==>|"No"| SaveRule

    AutoReceipt ==> Ledger("🔗 CryptographicAuditLedger<br/>Append 64-Bit FNV-1a Hash-Chained Entry"):::process
    RejectReceipt -.-> Ledger
    BioFail -.-> Ledger
    SaveRule ==> Ledger
    Ledger ==> Verify(["✅ Tamper-Evident Audit Chain Verified"]):::success
```

---

## 2. Chronological Sequence Diagram

```mermaid
sequenceDiagram
    autonumber
    actor User as Mobile User
    participant UI as SwiftUI / Compose Sheet + VoiceOver/TalkBack
    participant Coord as MobileApprovalCoordinator
    participant Bio as FaceID / BiometricPrompt
    participant Ledger as CryptographicAuditLedger

    Coord->>Coord: buildCardPresentation(proposal="Reschedule Q4 Planning", risk=.medium)
    Coord-->>UI: ApprovalCardPresentation(diffs=[time: MODIFIED, location: REMOVED, notes: ADDED])
    UI->>UI: ApprovalAccessibilityFormatter -> "Agent confirmation sheet. Risk medium..."
    User->>UI: Taps "Approve" + Selects "Always Allow for Target Scope (calendar:work)"
    UI->>Coord: evaluateOrResolve(userConfirmed=true, selectedScope=.alwaysAllowForTargetScope)
    Coord-->>UI: ApprovalReceipt(status=.approvedOnce)
    UI->>Ledger: append(receipt) -> Entry #0 (prevHash="0000000000000000", entryHash="c49a...")

    Note over User,Coord: Next proposal on same scope ("calendar:work", risk=.medium)
    Coord->>Coord: evaluateOrResolve(proposal #2)
    Coord-->>UI: ApprovalReceipt(status=.autoApprovedByStandingRule) (Zero UI interruption!)
    UI->>Ledger: append(receipt #2) -> Entry #1 (prevHash="c49a...", entryHash="81f2...")

    Note over User,Coord: Critical-risk action ("payments.send_funds", risk=.critical)
    Coord->>UI: Present Critical Approval Sheet (requiresBiometrics = true)
    User->>UI: Taps "Approve with FaceID / Biometric"
    UI->>Coord: evaluateOrResolve(userConfirmed=true)
    Coord->>Bio: verifyBiometrics("Approve Send $250 to Contractor")
    Bio-->>Coord: true (Hardware Biometric Verified)
    Coord-->>UI: ApprovalReceipt(status=.approvedOnce, biometricVerified=true)
    UI->>Ledger: append(receipt #3) & verifyChainIntegrity() == true
```

---

## 3. Video Walkthrough & Visualization Explanation

![MobileApprovalUI Animated Walkthrough](assets/walkthrough.gif)

> 🎬 **Full HD Video Format:** [▶️ Watch / Download `assets/walkthrough.mp4` (1280×720 H.264 Video)](assets/walkthrough.mp4)

### Stage-by-Stage Video Walkthrough
1. **Stage 1 — Structured Field Diff (`StructuredDiffEngine`):** Compares `beforeFields` and `afterFields` to produce human-readable `added`, `modified`, and `removed` rows for SwiftUI and Jetpack Compose confirmation sheets.
2. **Stage 2 — VoiceOver & TalkBack Accessibility (`ApprovalAccessibilityFormatter`):** Synthesizes a spoken screen-reader summary announcing the risk badge, action title, modified field count, and biometric requirement.
3. **Stage 3 — Standing Scope Rules (`StandingApprovalScope`):** Saves user-selected scopes (`alwaysAllowForTargetScope` such as `recipient:jordan`) so subsequent low/medium-risk actions auto-approve without repetitive popups.
4. **Stage 4 — Biometric Step-Up Gate (`BiometricStepUpVerifier`):** Enforces hardware `FaceID` / `TouchID` / `BiometricPrompt` verification for `.high` and `.critical` risk proposals and blocks execution if biometric authentication fails.
5. **Stage 5 — Tamper-Evident Hash-Chained Ledger (`CryptographicAuditLedger`):** Chains every approval and rejection receipt using 64-bit FNV-1a hashes and verifies ledger integrity via `verifyChainIntegrity()`.

---

## Repository Structure

```text
mobile-approval-ui/
├── README.md
├── Package.swift                                    # Swift Package Manager manifest (sources live in ios/)
├── .gitignore
├── validate.sh                                             # Runs both iOS & Android test suites
├── ios/
│   ├── Package.swift                                       # Swift 6.0 Package (iOS 17+ / macOS 14+)
│   ├── Sources/MobileApprovalUI/
│   │   ├── MobileApprovalUI.swift                          # Structured Diff Engine, Standing Scopes & Biometric Gate
│   │   └── ApprovalViewsAuditAndAccessibility.swift        # Hash-Chained Audit Ledger & VoiceOver Formatter
│   └── Tests/MobileApprovalUITests/
│       └── MobileApprovalUITests.swift                     # Swift Testing (@Test) suite
└── android/
    ├── settings.gradle.kts
    ├── build.gradle.kts                                    # Kotlin 2.0.21 + JUnit 5
    ├── gradlew
    ├── src/main/kotlin/dev/mobileagents/approvalui/
    │   ├── MobileApprovalUI.kt                             # Structured Diff Engine, Standing Scopes & Biometric Gate
    │   └── ApprovalViewsAuditAndAccessibility.kt           # Hash-Chained Audit Ledger & TalkBack Formatter
    └── src/test/kotlin/dev/mobileagents/approvalui/
        └── MobileApprovalUITest.kt                         # Kotlin unit test suite
```

---

## Installation

### iOS (Swift Package Manager)

In Xcode, choose **File > Add Package Dependencies** and enter `https://github.com/FarooqMulla/mobile-approval-ui.git`, or add it to `Package.swift`:

```swift
dependencies: [
    .package(url: "https://github.com/FarooqMulla/mobile-approval-ui.git", branch: "main")
],
targets: [
    .target(name: "YourApp", dependencies: [
        .product(name: "MobileApprovalUI", package: "mobile-approval-ui")
    ])
]
```

### Android (Gradle)

The Kotlin module is a plain JVM library, so any Android or Kotlin project can use it. Until it is published to a Maven repository, clone this repo next to your project and include it as a composite build:

```kotlin
// settings.gradle.kts
includeBuild("../mobile-approval-ui/android")

// app/build.gradle.kts
dependencies {
    implementation("dev.mobileagents:mobile-approval-ui:0.1.0")
}
```

---

## Quick Start

### iOS (Swift)

```swift
import MobileApprovalUI

let coordinator = MobileApprovalCoordinator()
let proposal = ApprovalActionProposal(
    proposalId: "prop-1",
    toolName: "calendar.update_event",
    title: "Reschedule Q4 Planning",
    targetScope: "calendar:work",
    riskLevel: .medium,
    beforeFields: ["time": "10:00 AM", "location": "Room 4B"],
    afterFields: ["time": "2:30 PM", "notes": "Bring roadmap deck"]
)

let card = await coordinator.buildCardPresentation(for: proposal)
let receipt = await coordinator.evaluateOrResolve(
    proposal: proposal,
    userConfirmed: true,
    selectedScope: .alwaysAllowForTargetScope
)
```

### Android (Kotlin)

```kotlin
import dev.mobileagents.approvalui.*

val coordinator = MobileApprovalCoordinator()
val proposal = ApprovalActionProposal(
    proposalId = "prop-1",
    toolName = "calendar.update_event",
    title = "Reschedule Q4 Planning",
    targetScope = "calendar:work",
    riskLevel = ApprovalRiskLevel.MEDIUM,
    beforeFields = mapOf("time" to "10:00 AM", "location" to "Room 4B"),
    afterFields = mapOf("time" to "2:30 PM", "notes" to "Bring roadmap deck")
)

val card = coordinator.buildCardPresentation(proposal)
val receipt = coordinator.evaluateOrResolve(
    proposal = proposal,
    userConfirmed = true,
    selectedScope = StandingApprovalScope.ALWAYS_ALLOW_FOR_TARGET_SCOPE
)
```

---

## Validation

Run the unified validation script from the repository root:

```bash
./validate.sh
```

- **iOS:** `cd ios && xcrun swift test`
- **Android:** `cd android && ./gradlew test`

---

## License

This project is free and open source under the [MIT License](LICENSE). You may use, copy, modify, merge, publish, distribute, sublicense and sell copies of the software, including in commercial apps, as long as the copyright notice and license text are kept. The software is provided "as is", without warranty of any kind.

## Contributing

Issues and pull requests are welcome. Please run `./validate.sh` before opening a pull request so both the Swift and Kotlin test suites pass.
