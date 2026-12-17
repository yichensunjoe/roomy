// swift-tools-version: 6.0
import PackageDescription
import Foundation

var testSwiftSettings: [SwiftSetting] = []
let cltBasePlugins = "/Library/Developer/CommandLineTools/usr/lib/swift/host/plugins"
let cltTestingPlugins = "/Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing"
if FileManager.default.fileExists(atPath: cltTestingPlugins) {
    testSwiftSettings.append(.unsafeFlags([
        "-plugin-path", cltBasePlugins,
        "-plugin-path", cltTestingPlugins
    ]))
}

let package = Package(
    name: "Roomy",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "RoomyCore", targets: ["RoomyCore"]),
        .executable(name: "Roomy", targets: ["RoomyApp"])
    ],
    targets: [
        .target(
            name: "RoomyCore",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("IOKit")
            ]
        ),
        .executableTarget(
            name: "RoomyApp",
            dependencies: ["RoomyCore"],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("UserNotifications")
            ]
        ),
        .testTarget(
            name: "RoomyTests",
            dependencies: ["RoomyCore"],
            swiftSettings: testSwiftSettings
        )
    ],
    swiftLanguageModes: [.v5]
)
