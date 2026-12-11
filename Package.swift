// swift-tools-version:5.10
import PackageDescription

let sparkleRoot = "\(Context.packageDirectory)/vendor/sparkle"
let engineFrameworks = Context.environment["CRA_ENGINE_FRAMEWORKS"] ?? "\(Context.packageDirectory)/vendor/engine"

let package = Package(
    name: "Cra",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "Cra", targets: ["Cra"]),
    ],
    dependencies: [.package(path: "Packages/CraCore")],
    targets: [
        .target(
            name: "CraCEF",
            path: "Sources/CraCEF",
            exclude: ["CraContentBlocker.h"],
            sources: ["ChromiumEngine.m", "ChildWindowAttach.m"],
            publicHeadersPath: "include",
            linkerSettings: [
                .unsafeFlags(["-F", engineFrameworks, "-Xlinker", "-weak_framework", "-Xlinker", "Cra Framework"]),
                .linkedFramework("AppKit"),
            ]
        ),
        .executableTarget(
            name: "Cra",
            dependencies: ["CraCEF", .product(name: "CraCore", package: "CraCore")],
            path: "Sources/Cra",
            swiftSettings: [
                .unsafeFlags(["-F", sparkleRoot]),
                .unsafeFlags(["-Onone"], .when(configuration: .debug)),
                .unsafeFlags(["-Osize"], .when(configuration: .release)),
            ],
            linkerSettings: [
                .unsafeFlags([
                    "-F", sparkleRoot,
                    "-Xlinker", "-weak_framework", "-Xlinker", "Sparkle",
                    "-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks",
                ])
            ]
        ),
    ],
    swiftLanguageVersions: [.v5],
    cxxLanguageStandard: .cxx20
)
