// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "PilotKit",
    platforms: [
        .macOS(.v15)
    ],
    products: [
        .library(name: "PilotKit", targets: ["PilotKit"])
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-protobuf.git", from: "1.27.0"),
        .package(url: "https://github.com/apple/swift-certificates.git", from: "1.4.0"),
        .package(url: "https://github.com/apple/swift-crypto.git", from: "3.0.0"),
        .package(url: "https://github.com/apple/swift-asn1.git", from: "1.1.0")
    ],
    targets: [
        .target(
            name: "PilotKit",
            dependencies: [
                .product(name: "SwiftProtobuf", package: "swift-protobuf"),
                .product(name: "X509", package: "swift-certificates"),
                .product(name: "Crypto", package: "swift-crypto"),
                .product(name: "SwiftASN1", package: "swift-asn1")
            ]
        ),
        .testTarget(name: "PilotKitTests", dependencies: ["PilotKit"])
    ]
)
