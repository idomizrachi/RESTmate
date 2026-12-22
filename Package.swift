// swift-tools-version: 5.9
import PackageDescription

let package = Package(
  name: "RESTmate", platforms: [.macOS(.v14)],
  products: [.executable(name: "RESTmate", targets: ["RESTmate"])],
  targets: [
    .executableTarget(name: "RESTmate"),
    .testTarget(name: "RESTmateTests", dependencies: ["RESTmate"]),
  ])
