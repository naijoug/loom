// swift-tools-version: 5.9
import PackageDescription

// Source layout (see docs/architecture/README.md):
//   src/Core   shared engine: LoomSystem (C) + LoomCore, and its unit tests
//   src/macOS  Mac-only products: loomd, loom CLI, SwiftUI app (Xcode project)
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
    .target(
      name: "LoomSystem", path: "src/Core/LoomSystem",
      linkerSettings: [.linkedLibrary("sqlite3")]),
    .target(
      name: "LoomCore",
      dependencies: ["LoomSystem", .product(name: "SwiftTerm", package: "SwiftTerm")],
      path: "src/Core/LoomCore"),
    .executableTarget(name: "LoomDaemon", dependencies: ["LoomCore"], path: "src/macOS/Daemon"),
    .executableTarget(name: "LoomCLI", dependencies: ["LoomCore"], path: "src/macOS/CLI"),
    .testTarget(name: "LoomCoreTests", dependencies: ["LoomCore"], path: "src/Core/Tests"),
  ]
)
