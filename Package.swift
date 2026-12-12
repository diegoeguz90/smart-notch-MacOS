// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "SmartNotch",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "SmartNotch", targets: ["SmartNotch"])
    ],
    targets: [
        .executableTarget(
            name: "SmartNotch",
            path: "SmartNotch",
            exclude: [
                "Info.plist",
                "SmartNotch.entitlements",
                "Resources"
            ],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("EventKit"),
                .linkedFramework("QuickLookThumbnailing"),
                .linkedFramework("ServiceManagement"),
                .linkedFramework("UserNotifications"),
                .linkedFramework("IOKit")
            ]
        ),
        .testTarget(
            name: "SmartNotchTests",
            dependencies: ["SmartNotch"],
            path: "Tests/SmartNotchTests"
        )
    ]
)
