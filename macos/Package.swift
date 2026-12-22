// swift-tools-version: 6.0
import PackageDescription

let kit = "novrin-kit"
let package = Package(
    name: "novrin-shield-mac",
    platforms: [.macOS(.v14)],
    dependencies: [.package(path: "../../novrin-kit")],
    targets: [
        // The checks and the score, scans and the quarantine, and what is written for macOS. No window.
        .target(name: "ShieldCore", dependencies: [.product(name: "NovrinKit", package: kit)]),
        // The window, the menu-bar shield and the app around them.
        .target(name: "ShieldApp", dependencies: ["ShieldCore", .product(name: "NovrinKit", package: kit), .product(name: "NovrinUI", package: kit)]),
        // Only starts the library above.
        .executableTarget(name: "NovrinShield", dependencies: ["ShieldApp"]),
        .testTarget(name: "ShieldCoreTests", dependencies: ["ShieldCore", .product(name: "NovrinKit", package: kit)], resources: [.copy("Fixtures")]),
        .testTarget(name: "ShieldAppTests", dependencies: ["ShieldApp", "ShieldCore", .product(name: "NovrinKit", package: kit)]),
    ],
    swiftLanguageModes: [.v6]
)
