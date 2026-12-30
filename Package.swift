// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "UnitPin",
    platforms: [
        .macOS("15.6")
    ],
    products: [
        .library(
            name: "UnitPin",
            targets: ["UnitPin"]),
    ],
    targets: [
        .target(
            name: "UnitPin",
            dependencies: [],
            path: "UnitPin",
            exclude: ["UnitPinApp.swift", "Assets.xcassets", "UnitPin.entitlements", "Info.plist"]
        ),
        .testTarget(
            name: "UnitPinTests",
            dependencies: ["UnitPin"],
            path: "UnitPinTests"
        ),
    ]
)
