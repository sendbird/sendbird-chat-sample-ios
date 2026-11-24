import ProjectDescription

/// Project helpers are functions that simplify the way you define your project.
/// Share code to create targets, settings, dependencies,
/// Create your own conventions, e.g: a func that makes sure all shared targets are "static frameworks"
/// See https://docs.tuist.io/guides/helpers/

extension Project {
    
    /// Helper function to create the Project for this ExampleApp
    /// - Parameters:
    ///   - name: The feature name, also the folder name in `Apps`.
    ///   - entitlements: The entitlements file in the app folder, for example to receive push notifications.
    public static func app(name: String, entitlements: String? = nil) -> Project {
        Project(
            name: name,
            organizationName: "Sendbird",
            targets: [
                makeAppTarget(
                    name: name,
                    platform: .iOS,
                    entitlements: entitlements,
                    dependencies: [
                        .project(
                            target: "CommonModule",
                            path: .relativeToRoot("Modules/CommonModule")
                        )
                    ]
                )
            ]
        )
    }

    /// Helper function to create the Project for a SwiftUI sample app.
    ///
    /// The app lives in `SwiftUIApps/{name}` and its target is named `{name}SwiftUI`,
    /// so it never clashes with the UIKit sample of the same feature in `Apps/{name}`.
    /// - Parameters:
    ///   - name: The feature name, also the folder name in `SwiftUIApps`.
    ///   - hasResources: Whether the sample bundles files from its `Resources` folder.
    ///     Git doesn't keep empty folders, so samples without resources have no such folder.
    ///   - entitlements: The entitlements file in the app folder, for example to receive push notifications.
    public static func swiftUIApp(name: String, hasResources: Bool = false, entitlements: String? = nil) -> Project {
        let targetName = "\(name)SwiftUI"
        let infoPlist: [String: InfoPlist.Value] = [
            "CFBundleShortVersionString": "1.0",
            "CFBundleVersion": "1",
            "CFBundleDisplayName": .string(name),
            "UILaunchScreen": .dictionary([:]),
            "UIApplicationSceneManifest": .dictionary([
                "UIApplicationSupportsMultipleScenes": .boolean(false),
            ]),
            "NSCameraUsageDescription": "Take a photo to send it in a channel.",
            "NSPhotoLibraryUsageDescription": "Choose a photo to send it in a channel.",
        ]

        return Project(
            name: targetName,
            organizationName: "Sendbird",
            targets: [
                Target(
                    name: targetName,
                    platform: .iOS,
                    product: .app,
                    bundleId: "com.sendbird.chat.swiftui.\(name)",
                    deploymentTarget: .iOS(targetVersion: swiftUIDeploymentTarget, devices: .iphone),
                    infoPlist: .extendingDefault(with: infoPlist),
                    sources: [.glob(.relativeToManifest("Sources/**"))],
                    resources: hasResources ? [.glob(pattern: .relativeToManifest("Resources/**"))] : nil,
                    entitlements: entitlements.map { .relativeToManifest($0) },
                    dependencies: [
                        .project(
                            target: "SwiftUICommonModule",
                            path: .relativeToRoot("Modules/SwiftUICommonModule")
                        )
                    ],
                    settings: .settings(
                        base: SettingsDictionary()
                            .automaticCodeSigning(devTeam: "RM4A5PXTUX")
                            .merging(swiftUISwiftSettings),
                        defaultSettings: .recommended
                    )
                )
            ]
        )
    }

    /// The minimum iOS version of the UIKit samples and `CommonModule`.
    public static let uiKitDeploymentTarget = "16.0"

    /// The minimum iOS version of the SwiftUI samples: the latest iOS, so the samples use the latest SwiftUI APIs.
    /// Lower it here if you need to run the samples on older devices.
    public static let swiftUIDeploymentTarget = "26.0"

    /// Swift 6 language mode with complete concurrency checking for the SwiftUI samples.
    public static let swiftUISwiftSettings: SettingsDictionary = [
        "SWIFT_VERSION": "6.0",
        "SWIFT_STRICT_CONCURRENCY": "complete",
        "ENABLE_USER_SCRIPT_SANDBOXING": "YES",
    ]

    // MARK: - Private

    /// Helper function to create the application target and the unit test target.
    private static func makeAppTarget(name: String, platform: Platform, entitlements: String?, dependencies: [TargetDependency]) -> Target {
        let platform: Platform = platform
        let infoPlist: [String: InfoPlist.Value] = [
            "CFBundleShortVersionString": "1.0",
            "CFBundleVersion": "1",
            "UILaunchStoryboardName": "LaunchScreen",
            "UIApplicationSceneManifest": .dictionary([
                "UIApplicationSupportsMultipleScenes": .boolean(false),
                "UISceneConfigurations": .dictionary([
                    "UIWindowSceneSessionRoleApplication": .array([
                        .dictionary([
                            "UISceneConfigurationName": "Default Configuration",
                            "UISceneDelegateClassName": "$(PRODUCT_MODULE_NAME).SceneDelegate",
                        ])
                    ])
                ])
            ]),
            "NSCameraUsageDescription": "Take a photo or a video to send it in a channel.",
            "NSMicrophoneUsageDescription": "Record a video with sound to send it in a channel.",
            "NSPhotoLibraryUsageDescription": "Choose a photo or a video to send it in a channel.",
        ]

        let mainTarget = Target(
            name: name,
            platform: platform,
            product: .app,
            bundleId: "com.sendbird.chat.\(name)",
            deploymentTarget: .iOS(targetVersion: uiKitDeploymentTarget, devices: .iphone),
            infoPlist: .extendingDefault(with: infoPlist),
            sources: [.glob(.relativeToManifest("Sources/**"))],
            resources: [.glob(pattern: .relativeToManifest("Resources/**"))],
            entitlements: entitlements.map { .relativeToManifest($0) },
            dependencies: dependencies,
            settings: .settings(
                base: SettingsDictionary().automaticCodeSigning(devTeam: "RM4A5PXTUX"),
                debug: SettingsDictionary().automaticCodeSigning(devTeam: "RM4A5PXTUX"),
                release: SettingsDictionary().automaticCodeSigning(devTeam: "RM4A5PXTUX"),
                defaultSettings: .recommended
            )
        )
        
        return mainTarget
    }
    
}

