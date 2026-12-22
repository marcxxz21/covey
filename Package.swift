// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Covey",
    platforms: [.macOS(.v14)],
    targets: [.executableTarget(name: "Covey")],
    swiftLanguageModes: [.v5]
)
