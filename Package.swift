// swift-tools-version: 6.0
import PackageDescription
let package = Package(name: "Stud0Gen", platforms: [.macOS(.v14)], products: [.executable(name: "Stud0Gen", targets: ["Stud0GenApp"]), .executable(name: "Stud0GenControl", targets: ["Stud0GenControl"])], targets: [.target(name: "H3Core"), .executableTarget(name: "Stud0GenControl", dependencies: ["H3Core"]), .executableTarget(name: "Stud0GenApp", dependencies: ["H3Core"]), .testTarget(name: "H3CoreTests", dependencies: ["H3Core"]), .testTarget(name: "H3StudioTests", dependencies: ["Stud0GenApp"])], swiftLanguageModes: [.v5])
