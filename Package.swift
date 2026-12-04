// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "radiacode-osx",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "Radiacode", targets: ["Radiacode"]),
        .library(name: "RadiacodeKit", targets: ["RadiacodeKit"]),
    ],
    targets: [
        // USB link, device protocol and spectrum analysis; no UI.
        .target(
            name: "RadiacodeKit",
            resources: [.copy("Resources/OpenGamma")],
            linkerSettings: [.linkedFramework("IOKit"), .linkedFramework("IOUSBHost")]
        ),
        // The SwiftUI app.
        .executableTarget(name: "Radiacode", dependencies: ["RadiacodeKit"]),
        .testTarget(name: "RadiacodeTests", dependencies: ["Radiacode", "RadiacodeKit"]),
        .testTarget(name: "RadiacodeKitTests", dependencies: ["RadiacodeKit"]),
    ]
)
