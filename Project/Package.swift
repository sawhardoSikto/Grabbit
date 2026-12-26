import Foundation
// swift-tools-version: 6.1
import PackageDescription

let package = Package(
  name: "Grabbit",
  platforms: [.macOS(.v14)],
  products: [
    .library(name: "GrabbitEngine", targets: ["GrabbitEngine"]),
    .executable(name: "grabbit", targets: ["GrabbitCLI"]),
    .executable(name: "transport-probe", targets: ["TransportProbe"]),
  ],
  dependencies: [.package(path: "Vendor/GRDB.swift")],
  targets: [
    .target(
      name: "GrabbitSystem",
      linkerSettings: [
        .linkedLibrary("crypto", .when(platforms: [.linux])),
        .linkedLibrary("curl", .when(platforms: [.linux])),
        .linkedFramework("IOKit", .when(platforms: [.macOS])),
        .linkedFramework("CoreFoundation", .when(platforms: [.macOS])),
      ]),
    .target(
      name: "GrabbitEngine",
      dependencies: [
        "GrabbitSystem", .product(name: "GRDB", package: "GRDB.swift"),
      ]),
    .executableTarget(name: "GrabbitCLI", dependencies: ["GrabbitEngine"]),
    .executableTarget(name: "TransportProbe"),
    .target(name: "GrabbitMedia", dependencies: ["GrabbitEngine", "GrabbitSystem"]),
    .testTarget(
      name: "MediaTests", dependencies: ["GrabbitMedia", "GrabbitEngine", "GrabbitDesk"]),
    .target(
      name: "GrabbitDesk",
      dependencies: [
        "GrabbitEngine", "GrabbitMedia", .product(name: "GRDB", package: "GRDB.swift"),
      ]),
    .testTarget(name: "DeskTests", dependencies: ["GrabbitDesk", "GrabbitEngine"]),
    .testTarget(name: "GrabbitTests", dependencies: ["GrabbitEngine"]),
  ], swiftLanguageModes: [.v6])

#if os(macOS)
  package.products.append(.executable(name: "GrabbitMac", targets: ["GrabbitMac"]))
  package.targets.append(
    .executableTarget(
      name: "GrabbitMac", dependencies: ["GrabbitDesk", "GrabbitEngine", "GrabbitMedia"]))
  package.targets.append(
    .testTarget(name: "MacViewTests", dependencies: ["GrabbitMac", "GrabbitDesk", "GrabbitEngine"]))
#endif

#if os(macOS)
  if ProcessInfo.processInfo.environment["GRABBIT_SPARKLE"] == "1" {
    package.dependencies.append(
      .package(url: "https://github.com/sparkle-project/Sparkle.git", exact: "2.11.0"))
    let app = package.targets.first(where: { $0.name == "GrabbitMac" })!
    app.dependencies.append(.product(name: "Sparkle", package: "Sparkle"))
    app.linkerSettings = [
      .unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])
    ]
  }
#endif
