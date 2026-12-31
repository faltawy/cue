// swift-tools-version: 6.2
import PackageDescription

let package = Package(
  name: "CueNative",
  platforms: [.macOS(.v26)],
  targets: [
    .systemLibrary(name: "CTinyASR", path: "Vendor/TinyASR"),
    .executableTarget(
      name: "CueNative", dependencies: ["CTinyASR"], swiftSettings: [.swiftLanguageMode(.v5)],
      linkerSettings: [.unsafeFlags(["-L\(Context.packageDirectory)/Vendor/TinyASR"])]),
    .testTarget(name: "CueNativeTests", dependencies: ["CueNative"], swiftSettings: [.swiftLanguageMode(.v5)]),
  ]
)
