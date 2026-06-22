// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "MidnightMobile",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "MidnightMobile",
            path: "Sources/MidnightMobile"
        )
    ]
)
