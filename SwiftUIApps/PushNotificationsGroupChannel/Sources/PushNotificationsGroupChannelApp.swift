//
//  PushNotificationsGroupChannelApp.swift
//  PushNotificationsGroupChannelSwiftUI
//
//  Receive push notifications for group channel messages:
//  - register the APNs device token with `SendbirdChat.registerDevicePushTokenForMultiDevicePush(_:completionHandler:)`,
//  - choose which messages notify the user, for all channels with `SendbirdChat.setPushTriggerOption(_:completionHandler:)`
//    and per channel with `GroupChannel.setMyPushTriggerOption(_:completionHandler:)`,
//  - open the channel of a tapped notification from the `sendbird` payload,
//  - unregister the token with `SendbirdChat.unregisterPushToken(_:completionHandler:)` before disconnecting.
//
//  To receive notifications, add your APNs certificate or key in the Sendbird Dashboard
//  and the Push Notifications capability to the app.
//

import SwiftUI
import UserNotifications
import SwiftUICommonModule
@preconcurrency import SendbirdChatSDK

@main
struct PushNotificationsGroupChannelApp: App {
    @UIApplicationDelegateAdaptor private var appDelegate: PushAppDelegate

    init() {
        SampleEnvironment.initializeSendbirdChat()
    }

    var body: some Scene {
        WindowGroup {
            GroupChannelSampleView(title: "Push Notifications")
                .settingsSections {
                    PushSettingsSection(push: appDelegate.push)
                }
                .groupChannelMenuItems { channel in
                    ChannelPushTriggerMenu(channel: channel)
                }
                .modifier(OpenTappedNotification(push: appDelegate.push))
                .onWillDisconnect { [push = appDelegate.push] in
                    await push.unregisterForLogout()
                }
        }
    }
}

// MARK: - Registering the device token and handling notifications

@MainActor
@Observable
final class PushNotificationState {
    var tokenStatus = "Waiting for the device token…"
    var deviceToken: Data?
    var isRegistered = false
    var tappedChannelURL: String?

    var wantsPush: Bool {
        get { UserDefaults.standard.object(forKey: Self.wantsPushKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: Self.wantsPushKey) }
    }
    private static let wantsPushKey = "sendbird_swiftui_push_enabled"

    /// Registers the device token now and after every login, unless the user turned push notifications off.
    @ObservationIgnored let registration = PushTokenRegistration()

    init() {
        registration.isEnabled = { [unowned self] in wantsPush }
        registration.onRegister = { [unowned self] status, error in
            if let error {
                tokenStatus = "Registration failed: \(error.localizedDescription)"
            } else {
                tokenStatus = status == .pending ? "Registers when the user connects" : "Registered"
                isRegistered = true
            }
        }
    }

    /// Keeps `wantsPush`, so the token is registered again when the next user connects.
    func unregisterForLogout() async {
        guard isRegistered else { return }
        do {
            try await registration.unregister()
            isRegistered = false
            tokenStatus = "Registers when the user connects"
        } catch {
            tokenStatus = "Unregistration failed: \(error.localizedDescription)"
        }
    }
}

final class PushAppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    let push = PushNotificationState()

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        Task {
            let granted = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
            if granted {
                application.registerForRemoteNotifications()
            } else {
                push.tokenStatus = "Notifications are not allowed"
            }
        }
        return true
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        push.deviceToken = deviceToken
        push.registration.setDeviceToken(deviceToken)
        if push.wantsPush == false {
            push.tokenStatus = "Turned off on this device"
        }
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        push.tokenStatus = "No device token: \(error.localizedDescription)"
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let userInfo = response.notification.request.content.userInfo
        // Sendbird puts its data under the "sendbird" key. Other notifications don't have it.
        guard let payload = userInfo["sendbird"] as? [String: Any] else { return }
        // Lets Sendbird count the notifications that users open.
        SendbirdChat.markPushNotificationAsClicked(remoteNotificationPayload: userInfo)
        guard let channel = payload["channel"] as? [String: Any],
              let channelURL = channel["channel_url"] as? String else { return }
        await MainActor.run {
            push.tappedChannelURL = channelURL
        }
    }
}

struct OpenTappedNotification: ViewModifier {
    let push: PushNotificationState
    @State private var channel: ChannelSelection?
    @State private var error: Error?

    func body(content: Content) -> some View {
        content
            .task(id: push.tappedChannelURL) {
                guard let channelURL = push.tappedChannelURL else { return }
                // A tapped notification can launch the app before the user reconnects. `getChannel(url:)` returns
                // a channel from the local cache without the connection, but requests the server for a channel
                // that isn't cached or is outdated, and that needs the connection.
                await ConnectionWaiter().waitUntilConnected()
                if Task.isCancelled { return }
                do {
                    channel = ChannelSelection(channel: try await GroupChannel.getChannel(url: channelURL))
                } catch {
                    self.error = error
                }
                push.tappedChannelURL = nil
            }
            .sheet(item: $channel) { selection in
                NavigationStack {
                    GroupChannelView(channel: selection.channel)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("Close") { channel = nil }
                                    .accessibilityIdentifier("notificationChannel.close")
                            }
                        }
                }
            }
            .errorAlert($error)
    }
}

/// Waits with `ConnectionDelegate` instead of polling `SendbirdChat.getConnectState()`.
@MainActor
final class ConnectionWaiter: NSObject, @preconcurrency ConnectionDelegate {
    private let identifier = UUID().uuidString
    private var continuation: CheckedContinuation<Void, Never>?

    /// Also returns when the task is canceled.
    func waitUntilConnected() async {
        guard SendbirdChat.getConnectState() != .open else { return }
        await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                self.continuation = continuation
                SendbirdChat.addConnectionDelegate(self, identifier: identifier)
                // The SDK can connect on its own queue before the delegate is added.
                if SendbirdChat.getConnectState() == .open { resume() }
            }
        } onCancel: {
            Task { @MainActor in self.resume() }
        }
    }

    private func resume() {
        SendbirdChat.removeConnectionDelegate(forIdentifier: identifier)
        continuation?.resume()
        continuation = nil
    }

    func didConnect(userId: String) {
        resume()
    }

    func didSucceedReconnection() {
        resume()
    }
}

struct ChannelSelection: Identifiable {
    let channel: GroupChannel
    var id: String { channel.channelURL }
}

// MARK: - Push trigger options

struct PushSettingsSection: View {
    let push: PushNotificationState
    @State private var triggerOption: PushTriggerOption?
    @State private var error: Error?

    var body: some View {
        Section {
            LabeledContent("Device Token", value: push.tokenStatus)
                .accessibilityIdentifier("push.tokenStatus")
            Toggle("This Device", isOn: Binding(get: { push.isRegistered }, set: { isOn in
                Task { await setRegistered(isOn) }
            }))
            .disabled(push.deviceToken == nil)
            .accessibilityIdentifier("push.device")
            Picker("Notify Me About", selection: Binding(get: { triggerOption ?? .all }, set: { option in
                Task { await setTriggerOption(option) }
            })) {
                Text("All Messages").tag(PushTriggerOption.all)
                Text("Mentions Only").tag(PushTriggerOption.mentionOnly)
                Text("Nothing").tag(PushTriggerOption.off)
            }
            .disabled(triggerOption == nil)
            .accessibilityIdentifier("push.triggerOption")
        } header: {
            Text("Push Notifications")
        }
        .task {
            do {
                triggerOption = try await SendbirdChat.pushTriggerOption()
            } catch {
                self.error = error
            }
        }
        .errorAlert($error)
    }

    private func setRegistered(_ isRegistered: Bool) async {
        guard let deviceToken = push.deviceToken else { return }
        do {
            if isRegistered {
                try await SendbirdChat.registerDevicePushToken(deviceToken)
            } else {
                try await push.registration.unregister()
            }
            push.isRegistered = isRegistered
            push.wantsPush = isRegistered
            push.tokenStatus = isRegistered ? "Registered" : "Turned off on this device"
        } catch {
            self.error = error
        }
    }

    private func setTriggerOption(_ option: PushTriggerOption) async {
        do {
            try await SendbirdChat.setPushTriggerOption(option)
            triggerOption = option
        } catch {
            self.error = error
        }
    }
}

/// `.default` follows the option of all channels.
struct ChannelPushTriggerMenu: View {
    let channel: GroupChannel
    /// The SDK updates the channel's `myPushTriggerOption` in place, which SwiftUI does not observe,
    /// so the view keeps its own copy.
    @State private var option: GroupChannelPushTriggerOption?
    @State private var error: Error?

    var body: some View {
        Menu("Notifications: \(title(of: option ?? channel.myPushTriggerOption))", systemImage: "bell") {
            ForEach([GroupChannelPushTriggerOption.default, .all, .mentionOnly, .off], id: \.self) { option in
                Button(title(of: option)) {
                    Task {
                        do {
                            // The SDK updates `myPushTriggerOption` of the channel once the server saves it.
                            try await channel.setMyPushTriggerOption(option)
                            self.option = option
                        } catch {
                            self.error = error
                        }
                    }
                }
            }
        }
        .errorAlert($error)
    }

    private func title(of option: GroupChannelPushTriggerOption) -> String {
        switch option {
        case .all: "All Messages"
        case .mentionOnly: "Mentions Only"
        case .off: "Off"
        default: "Default"
        }
    }
}

// MARK: - Async wrappers

@MainActor
extension SendbirdChat {
    static func pushTriggerOption() async throws -> PushTriggerOption {
        try await withSendbirdResult { completion in
            // The SDK always passes an option, even with an error. `withSendbirdResult` throws the error first.
            getPushTriggerOption { option, error in completion(option, error) }
        }
    }

    static func setPushTriggerOption(_ option: PushTriggerOption) async throws {
        try await withSendbirdCompletion { completion in
            setPushTriggerOption(option, completionHandler: completion)
        }
    }
}

@MainActor
extension SendbirdChat {
    /// Keeps the tokens of the user's other devices.
    static func registerDevicePushToken(_ deviceToken: Data) async throws {
        try await withSendbirdCompletion { completion in
            registerDevicePushTokenForMultiDevicePush(deviceToken) { _, error in completion(error) }
        }
    }
}

@MainActor
extension GroupChannel {
    func setMyPushTriggerOption(_ option: GroupChannelPushTriggerOption) async throws {
        try await withSendbirdCompletion { completion in
            setMyPushTriggerOption(option, completionHandler: completion)
        }
    }
}
