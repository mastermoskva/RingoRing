// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "LumaRing",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "LumaRing", targets: ["LumaRing"])
    ],
    targets: [
        .executableTarget(
            name: "LumaRing",
            path: "Sources/LumaRing",
            resources: [
                .process("Resources")
            ],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("AVFAudio"),
                .linkedFramework("AVKit"),
                .linkedFramework("CoreImage"),
                .linkedFramework("Vision"),
                .linkedFramework("NaturalLanguage"),
                .linkedFramework("PDFKit"),
                .linkedFramework("QuickLookThumbnailing"),
                .linkedFramework("QuickLookUI"),
                .linkedFramework("IOKit"),
                .linkedFramework("Carbon"),
                .linkedFramework("ServiceManagement"),
                .linkedFramework("UniformTypeIdentifiers"),
                .linkedFramework("CryptoKit"),
                .linkedFramework("WebKit")
            ]
        ),
        .testTarget(
            name: "LumaRingTests",
            dependencies: ["LumaRing"],
            path: "Tests/LumaRingTests"
        )
    ]
)
