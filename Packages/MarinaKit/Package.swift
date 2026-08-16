// swift-tools-version: 6.0

import PackageDescription

let package = Package(
  name: "MarinaKit",
  platforms: [
    .macOS(.v14)
  ],
  products: [
    .library(name: "MarinaCore", targets: ["MarinaCore"]),
    .library(name: "MarinaAdapters", targets: ["MarinaAdapters"]),
    .library(name: "MarinaHookIPC", targets: ["MarinaHookIPC"]),
    .executable(name: "marina-hook", targets: ["MarinaHook"]),
  ],
  targets: [
    .target(name: "MarinaCore"),
    .target(
      name: "MarinaAdapters",
      dependencies: ["MarinaCore", "MarinaHookIPC"]
    ),
    .target(name: "MarinaHookIPC"),
    .executableTarget(
      name: "MarinaHook",
      dependencies: ["MarinaHookIPC"]
    ),
    .testTarget(
      name: "MarinaCoreTests",
      dependencies: ["MarinaCore"]
    ),
    .testTarget(
      name: "MarinaAdaptersTests",
      dependencies: ["MarinaAdapters", "MarinaHookIPC"],
      resources: [.copy("Fixtures")]
    ),
    .testTarget(
      name: "MarinaHookIPCTests",
      dependencies: ["MarinaHookIPC"]
    ),
  ]
)
