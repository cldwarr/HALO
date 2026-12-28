// swift-tools-version: 6.0
import PackageDescription
let package = Package(name: "HaloCore", platforms: [.macOS(.v15)], targets: [
    .target(name: "HaloCore", path: "HALO/Core"),
    .testTarget(name: "CoreTests", dependencies: ["HaloCore"], path: "Tests")
])
