// swift-tools-version: 6.0
import PackageDescription
let package = Package(
    name: "BoldShiftCore",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [.library(name: "BoldShiftCore", targets: ["BoldShiftCore"])],
    targets: [
        .target(name: "BoldShiftCore"),
        .testTarget(name: "BoldShiftCoreTests", dependencies: ["BoldShiftCore"], exclude: ["Fixtures"])
    ]
)
