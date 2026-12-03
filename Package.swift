// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "nxCompile",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .executable(name: "nxCompile", targets: ["nxCompile"]),
    ],
    targets: [
        .executableTarget(
            name: "nxCompile",
            path: "Sources",
            swiftSettings: [
                .swiftLanguageMode(.v5),
            ]
        ),
        .testTarget(
            name: "nxCompileTests",
            dependencies: ["nxCompile"],
            path: "Tests",
            swiftSettings: [
                .swiftLanguageMode(.v5),
            ]
        ),
    ]
)
