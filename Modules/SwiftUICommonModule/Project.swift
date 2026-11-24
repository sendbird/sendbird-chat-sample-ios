import ProjectDescription
import ProjectDescriptionHelpers

// MARK: - Project

let project = Project(
    name: "SwiftUICommonModule",
    organizationName: "Sendbird",
    targets: [
        Target(
            name: "SwiftUICommonModule",
            platform: .iOS,
            product: .framework,
            bundleId: "com.sendbird.chat.SwiftUICommonModule",
            deploymentTarget: .iOS(targetVersion: Project.swiftUIDeploymentTarget, devices: .iphone),
            infoPlist: .default,
            sources: ["Sources/**"],
            dependencies: [
                .external(name: "SendbirdChatSDK"),
            ],
            settings: .settings(
                base: Project.swiftUISwiftSettings,
                defaultSettings: .recommended
            )
        )
    ]
)
