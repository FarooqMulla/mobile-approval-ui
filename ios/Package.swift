// swift-tools-version: 6.0
import PackageDescription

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
            name: "MobileApprovalUI"
        ),
        .testTarget(
            name: "MobileApprovalUITests",
            dependencies: ["MobileApprovalUI"]
        )
    ]
)
