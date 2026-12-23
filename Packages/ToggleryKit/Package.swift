// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "ToggleryKit",
    defaultLocalization: "en",
    platforms: [.macOS(.v26)],
    products: [
        .library(name: "ToggleryCore", targets: ["ToggleryCore"]),
        .library(name: "Switches", targets: ["Switches"]),
    ],
    targets: [
        .target(name: "ToggleryCore"),
        .target(name: "Switches", dependencies: ["ToggleryCore"], resources: [.process("Resources")]),
        // Developer tool: reads or changes one switch from the terminal, without the app.
        .executableTarget(name: "togglery-probe", dependencies: ["Switches"]),
        .testTarget(name: "ToggleryCoreTests", dependencies: ["ToggleryCore"]),
        .testTarget(name: "SwitchesTests", dependencies: ["Switches"]),
    ]
)
