// swift-tools-version: 5.9
import PackageDescription

let package = Package(
  name: "Loom",
  platforms: [.macOS(.v14)],
  products: [
    .library(name: "LoomCore", targets: ["LoomCore"]),
    .executable(name: "loom", targets: ["LoomCLI"]),
  ],
  targets: [
    .target(name: "LoomSystem", linkerSettings: [.linkedLibrary("sqlite3")]),
    .target(name: "LoomCore", dependencies: ["LoomSystem"]),
    .executableTarget(name: "LoomCLI", dependencies: ["LoomCore"]),
    .testTarget(name: "LoomCoreTests", dependencies: ["LoomCore"]),
  ]
)
