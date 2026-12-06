// swift-tools-version: 6.0
import PackageDescription

// Root manifest so the package can be added by URL with Swift Package Manager.
// The sources live in ios/; ios/Package.swift is kept for local development there.

let package = Package(
    name: "MobileApprovalUI",
    platforms: [
        .iOS(.v17),
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "MobileApprovalUI",
            targets: ["MobileApprovalUI"]
        )
    ],
    targets: [
        .target(
            name: "MobileApprovalUI",
            path: "ios/Sources/MobileApprovalUI"
        ),
        .testTarget(
            name: "MobileApprovalUITests",
            dependencies: ["MobileApprovalUI"],
            path: "ios/Tests/MobileApprovalUITests"
        )
    ]
)
