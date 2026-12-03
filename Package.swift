// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "MagyarRadio",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "MagyarRadio",
            path: "MagyarRadio",
            exclude: ["Info.plist", "MagyarRadio.entitlements", "Assets.xcassets"],
            linkerSettings: [
                .linkedFramework("AVFoundation"),
                .linkedFramework("MediaPlayer"),
            ]
        ),
    ]
)
