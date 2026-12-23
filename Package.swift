// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Taboret",
    platforms: [.macOS(.v26)],
    targets: [
        .target(name: "TaboretKit"),
        .executableTarget(name: "Taboret", dependencies: ["TaboretKit"]),
        .testTarget(name: "TaboretKitTests", dependencies: ["TaboretKit"]),
    ],
    swiftLanguageModes: [.v5]
)
