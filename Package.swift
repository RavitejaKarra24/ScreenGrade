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
            name: "ScreenGradeCore"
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
