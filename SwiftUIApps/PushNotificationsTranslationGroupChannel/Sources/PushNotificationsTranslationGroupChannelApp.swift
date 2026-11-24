//
//  PushNotificationsTranslationGroupChannelApp.swift
//  PushNotificationsTranslationGroupChannelSwiftUI
//
//  Receive push notifications translated into the user's languages. Save up to four preferred languages
//  of the current user with `SendbirdChat.updateCurrentUserInfo(preferredLanguages:completionHandler:)`
//  (or `UserUpdateParams.preferredLanguages`), and read them back with `User.preferredLanguages`.
//  When a message is in none of them, Sendbird translates its push notification into the first one.
//  When the application includes it, `sendbird.translations` of the payload holds the message's translations
//  keyed by language code, for the languages of all members.
//
//  Push notification translation is a premium feature.
//  To receive notifications, add your APNs certificate or key in the Dashboard and the Push Notifications
//  capability to the app.
//

import SwiftUI
import UserNotifications
import SwiftUICommonModule
@preconcurrency import SendbirdChatSDK

@main
struct PushNotificationsTranslationGroupChannelApp: App {
    @UIApplicationDelegateAdaptor private var appDelegate: PushAppDelegate

    init() {
        SampleEnvironment.initializeSendbirdChat()
    }

    var body: some Scene {
        WindowGroup {
            GroupChannelSampleView(title: "Push Translation")
                .settingsSections {
                    PreferredLanguagesSection()
                }
        }
    }
}

// MARK: - Preferred languages

/// Lets the user choose the languages of their push notifications.
struct PreferredLanguagesSection: View {
    /// Language codes, such as "fr", in the order the user selected them.
    @State private var selection: [String] = []
    /// The languages Sendbird has for the current user.
    @State private var savedLanguages: [String] = []
    @State private var isSaving = false
    @State private var error: Error?

    /// Sendbird accepts up to four preferred languages.
    private let maxLanguageCount = 4
    /// Some of the languages Sendbird can translate into.
    private let languages = [("fr", "French"), ("de", "German"), ("es", "Spanish"), ("ko", "Korean"), ("ja", "Japanese")]

    var body: some View {
        Section {
            ForEach(languages, id: \.0) { code, name in
                Toggle(name, isOn: Binding(
                    get: { selection.contains(code) },
                    set: { isOn in
                        if isOn { selection.append(code) } else { selection.removeAll { $0 == code } }
                    }
                ))
                .disabled(selection.contains(code) == false && selection.count >= maxLanguageCount)
                .accessibilityIdentifier("translation.language.\(code)")
            }
            Button("Save Languages") { Task { await save() } }
                .disabled(isSaving || selection == savedLanguages)
                .accessibilityIdentifier("translation.save")
        } header: {
            Text("Push Notification Languages")
        } footer: {
            VStack(alignment: .leading) {
                Text("Choose up to four languages. Notifications use the first one.")
                Text("Saved: \(savedLanguages.isEmpty ? "none" : savedLanguages.joined(separator: ", "))")
                    .accessibilityIdentifier("translation.saved")
            }
        }
        .onAppear {
            // The SDK gets the preferred languages with the user when the user connects.
            savedLanguages = SendbirdChat.getCurrentUser()?.preferredLanguages ?? []
            selection = savedLanguages
        }
        .errorAlert($error)
    }

    private func save() async {
        isSaving = true
        defer { isSaving = false }
        do {
            try await SendbirdChat.updateCurrentUserInfo(preferredLanguages: selection)
            savedLanguages = SendbirdChat.getCurrentUser()?.preferredLanguages ?? selection
        } catch {
            self.error = error
        }
    }
}

// MARK: - Registering the device token

/// Asks for permission, gets the APNs device token and gives it to Sendbird.
final class PushAppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    /// Registers the device token now and again after every login.
    private let registration: PushTokenRegistration = {
        let registration = PushTokenRegistration()
        registration.onRegister = { _, error in
            if let error { print("Registering the device token failed:", error) }
        }
        return registration
    }()


    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        Task {
            let granted = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
            if granted { application.registerForRemoteNotifications() }
        }
        return true
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        registration.setDeviceToken(deviceToken)
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        print("No device token:", error)
    }

    /// Shows notifications while the app is in the foreground. Sendbird translates their text when push translation is on.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }
}

// MARK: - Async wrappers

@MainActor
extension SendbirdChat {
    /// Saves the preferred languages of the current user, most preferred first.
    static func updateCurrentUserInfo(preferredLanguages: [String]) async throws {
        try await withSendbirdCompletion { completion in
            updateCurrentUserInfo(preferredLanguages: preferredLanguages, completionHandler: completion)
        }
    }
}
