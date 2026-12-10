// swift-tools-version: 5.9
import PackageDescription

let package = Package(
  name: "RuntimeHost", platforms: [.macOS(.v14)],
  dependencies: [.package(name: "Loom", path: "../../..")],
  targets: [
    .executableTarget(
      name: "RuntimeHost", dependencies: [.product(name: "LoomCore", package: "Loom")],
      path: "Sources")
  ]
)
