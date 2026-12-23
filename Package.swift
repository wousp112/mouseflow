// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "MouseFlow",
    platforms: [.macOS("14.4")],
    targets: [
        .executableTarget(name: "MouseFlow", path: "Sources/MouseFlow"),
        .testTarget(name: "MouseFlowTests", dependencies: ["MouseFlow"], path: "Tests/MouseFlowTests")
    ]
)
