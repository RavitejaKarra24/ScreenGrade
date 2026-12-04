// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "ScreenGrade",
    platforms: [
        .macOS(.v15)
    ],
    products: [
        .executable(name: "ScreenGrade", targets: ["ScreenGrade"]),
        .executable(name: "ScreenGradeSelfTests", targets: ["ScreenGradeSelfTests"])
    ],
    targets: [
        .target(
            name: "ScreenGradeCore",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("MediaAccessibility"),
                .linkedFramework("QuartzCore"),
                .linkedFramework("ServiceManagement")
            ]
        ),
        .executableTarget(
            name: "ScreenGrade",
            dependencies: ["ScreenGradeCore"]
        ),
        .executableTarget(
            name: "ScreenGradeSelfTests",
            dependencies: ["ScreenGradeCore"]
        )
    ]
)
