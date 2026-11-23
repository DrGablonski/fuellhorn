// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "Fuellhorn",
    defaultLocalization: "de",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "FuellhornKit", targets: ["FuellhornKit"]),
        .executable(name: "Fuellhorn", targets: ["FuellhornApp"]),
    ],
    targets: [
        .target(name: "FuellhornKit"),
        .executableTarget(name: "FuellhornApp", dependencies: ["FuellhornKit"]),
        .testTarget(name: "FuellhornKitTests", dependencies: ["FuellhornKit"]),
    ]
)
