// swift-tools-version: 5.9
import PackageDescription

let package = Package(
  name: "Loom",
  platforms: [.macOS(.v14)],
  products: [
    .library(name: "LoomCore", targets: ["LoomCore"]),
    .executable(name: "loomd", targets: ["LoomDaemon"]),
    .executable(name: "loom", targets: ["LoomCLI"]),
  ],
  dependencies: [
    .package(
      url: "https://github.com/migueldeicaza/SwiftTerm.git",
      revision: "5c83a9d214e7354697624c11deb4e488bdcfabad")
  ],
  targets: [
    .target(name: "LoomSystem", linkerSettings: [.linkedLibrary("sqlite3")]),
    .target(
      name: "LoomCore",
      dependencies: ["LoomSystem", .product(name: "SwiftTerm", package: "SwiftTerm")]),
    .executableTarget(name: "LoomDaemon", dependencies: ["LoomCore"]),
    .executableTarget(name: "LoomCLI", dependencies: ["LoomCore"]),
    .testTarget(name: "LoomCoreTests", dependencies: ["LoomCore"]),
  ]
)
