// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "bg_location_core",
    platforms: [
        .iOS("16.0")
    ],
    products: [
        .library(name: "bg-location-core", targets: ["bg_location_core"])
    ],
    dependencies: [
        .package(name: "FlutterFramework", path: "../FlutterFramework")
    ],
    targets: [
        .target(
            name: "bg_location_core",
            dependencies: [
                "BgLocationNative",
                .product(name: "FlutterFramework", package: "FlutterFramework"),
            ]
        ),
        // The engine: a prebuilt binary, replaced with scripts/update-engine.sh. It carries its own privacy manifest.
        .binaryTarget(name: "BgLocationNative", path: "Frameworks/BgLocationNative.xcframework"),
    ]
)
