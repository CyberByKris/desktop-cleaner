// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "DesktopCleaner",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "DesktopCleaner", targets: ["DesktopCleaner"])
    ],
    targets: [
        .executableTarget(
            name: "DesktopCleaner",
            path: "DesktopCleaner"
        ),
        .testTarget(
            name: "DesktopCleanerTests",
            dependencies: ["DesktopCleaner"],
            path: "DesktopCleanerTests"
        )
    ]
)
