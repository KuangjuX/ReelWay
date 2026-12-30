// swift-tools-version: 5.9
import PackageDescription
import AppleProductTypes

let package = Package(
    name: "Reelway",
    platforms: [.iOS("17.0")],
    products: [
        .iOSApplication(
            name: "映途",
            targets: ["AppModule"],
            displayVersion: "1.1", bundleVersion: "2",
            appIcon: .placeholder(icon: .camera),
            accentColor: .presetColor(.orange),
            supportedDeviceFamilies: [.pad, .phone],
            supportedInterfaceOrientations: [
                .landscapeLeft, .landscapeRight, .portrait,
                .portraitUpsideDown(.when(deviceFamilies: [.pad]))
            ],
            additionalInfoPlistContentFilePath: "LocalNetwork.plist"
        )
    ],
    targets: [
        .executableTarget(name: "AppModule", path: ".", exclude: ["LocalNetwork.plist"], resources: [.process("Resources")])
    ]
)
