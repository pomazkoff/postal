// swift-tools-version: 6.0
import PackageDescription

// Чистая логика якоря, Счёта находок и бирок. Собирается на Linux без UIKit.
let package = Package(
    name: "PostmanLogic",
    targets: [
        .target(name: "PostmanLogic"),
        .testTarget(name: "PostmanLogicTests", dependencies: ["PostmanLogic"]),
    ]
)
