// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "radiactive-osx",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "Radiactive", targets: ["Radiactive"]),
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
        .executableTarget(name: "Radiactive", dependencies: ["RadiacodeKit"]),
        .testTarget(name: "RadiactiveTests", dependencies: ["Radiactive", "RadiacodeKit"]),
        .testTarget(name: "RadiacodeKitTests", dependencies: ["RadiacodeKit"]),
    ]
)
