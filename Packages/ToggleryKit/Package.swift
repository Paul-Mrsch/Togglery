// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "ToggleryKit",
    defaultLocalization: "en",
    platforms: [.macOS(.v26)],
    products: [
        .library(name: "ToggleryCore", targets: ["ToggleryCore"]),
        .library(name: "Switches", targets: ["Switches"]),
        .library(name: "HomeAssistant", targets: ["HomeAssistant"]),
    ],
    targets: [
        .target(name: "ToggleryCore"),
        // Objective-C: undocumented macOS features, looked up while running.
        .target(name: "SystemBridge"),
        // Network client only: no text for the user, nothing saved.
        .target(name: "HomeAssistant"),
        .target(
            name: "Switches", dependencies: ["ToggleryCore", "SystemBridge", "HomeAssistant"],
            resources: [.process("Resources/en.lproj"), .process("Resources/fr.lproj"), .copy("Resources/Shortcuts")]
        ),
        // Developer tool: reads or changes one switch from the terminal, without the app.
        .executableTarget(name: "togglery-probe", dependencies: ["Switches"]),
        .testTarget(name: "ToggleryCoreTests", dependencies: ["ToggleryCore"]),
        .testTarget(name: "HomeAssistantTests", dependencies: ["HomeAssistant", "Switches"]),
        .testTarget(name: "SwitchesTests", dependencies: ["Switches"]),
    ]
)
