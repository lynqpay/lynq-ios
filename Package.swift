// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "Lynq",
    platforms: [.iOS(.v16)],
    products: [
        .library(name: "Lynq", targets: ["Lynq"])
    ],
    targets: [
        .target(name: "Lynq", resources: [.copy("PrivacyInfo.xcprivacy")]),
        .testTarget(name: "LynqTests", dependencies: ["Lynq"]),
    ]
)
