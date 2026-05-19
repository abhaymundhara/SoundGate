// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "SoundGate",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "SoundGate", targets: ["SoundGate"])
    ],
    targets: [
        .executableTarget(
            name: "SoundGate",
            path: "Sources/SoundGate",
            linkerSettings: [
                .linkedFramework("AudioToolbox"),
                .linkedFramework("CoreAudio"),
                .linkedFramework("CoreAudioKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("AppKit")
            ]
        ),
        .testTarget(
            name: "SoundGateTests",
            dependencies: ["SoundGate"],
            path: "Tests/SoundGateTests"
        )
    ]
)
