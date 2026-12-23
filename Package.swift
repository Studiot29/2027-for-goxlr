// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "GoXLRMac",
    platforms: [.macOS("27.0")],
    products: [
        .library(name: "GoXLRKit", targets: ["GoXLRKit"]),
        .executable(name: "Apercu", targets: ["Apercu"]),
        .executable(name: "EssaiDirect", targets: ["EssaiDirect"]),
        .executable(name: "GoXLR2027", targets: ["GoXLR2027"]),
    ],
    targets: [
        .target(name: "GoXLRKit"),
        .executableTarget(name: "Apercu", dependencies: ["GoXLRKit"]),
        .executableTarget(name: "EssaiDirect", dependencies: ["GoXLRKit"]),
        .executableTarget(name: "GoXLR2027", dependencies: ["GoXLRKit"]),
        .testTarget(
            name: "GoXLRKitTests",
            dependencies: ["GoXLRKit"],
            resources: [.copy("Fixtures")]
        ),
        .testTarget(name: "GoXLR2027Tests", dependencies: ["GoXLR2027"]),
    ]
)
