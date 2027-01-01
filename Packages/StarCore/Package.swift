// swift-tools-version: 5.10
import PackageDescription

// StarCore holds everything that does not need UIKit, SwiftUI or AVFoundation, so the
// DSP, the database and the theme data can be compiled and tested on Linux as well.

#if os(Linux)
let sqlite: [Target] = [
    .systemLibrary(name: "CSQLite", providers: [.apt(["libsqlite3-dev"])])
]
let sqliteDependency: [Target.Dependency] = ["CSQLite"]
let guarded: [Target] = [], guardedNames: [String] = []
#else
let sqlite: [Target] = []
let sqliteDependency: [Target.Dependency] = []
// Objective-C around AVFAudio, so it exists on Apple systems only.
let guarded: [Target] = [.target(name: "StarGuard", linkerSettings: [.linkedFramework("AVFAudio")])], guardedNames = ["StarGuard"]
#endif

// The render path is unusable without optimisation, even while debugging the app.
let realtime: [SwiftSetting] = [.unsafeFlags(["-O", "-enforce-exclusivity=unchecked"])]

let package = Package(
    name: "StarCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "StarDSP", targets: ["StarDSP"] + guardedNames),
        .library(name: "StarLibrary", targets: ["StarLibrary"]),
        .library(name: "StarThemes", targets: ["StarThemes"]),
    ],
    targets: sqlite + guarded + [
        .target(name: "StarAtomics"),
        .target(name: "StarDSP", dependencies: ["StarAtomics"], swiftSettings: realtime),
        .target(name: "StarLibrary", dependencies: sqliteDependency),
        .target(name: "StarThemes"),
        .testTarget(name: "StarDSPTests", dependencies: ["StarDSP"]),
        .testTarget(name: "StarLibraryTests", dependencies: ["StarLibrary"], resources: [.copy("Fixtures")]),
        .testTarget(name: "StarThemesTests", dependencies: ["StarThemes"]),
    ]
)
