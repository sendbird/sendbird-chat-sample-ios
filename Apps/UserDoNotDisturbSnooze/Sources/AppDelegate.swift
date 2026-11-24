//
//  AppDelegate.swift
//  BasicGruopChannel
//
//  Created by Ernest Hong on 2022/02/08.
//

import UIKit
import SendbirdChatSDK
import CommonModule
import UserNotifications

@main
class AppDelegate: UIResponder, UIApplicationDelegate, UNUserNotificationCenterDelegate {

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        EnvironmentUseCase.initializeSendbirdSDK(applicationId: .sample)
        BaseAppearance.apply()

        UNUserNotificationCenter.current().delegate = self
        UserConnectionUseCase.shared.shouldRegisterPushToken = { PushNotificationUseCase.isPushEnabled }
        registerForPushNotifications()

        return true
    }

    private func registerForPushNotifications() {
        Task { @MainActor in
            let granted = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
            guard granted else { return }
            UIApplication.shared.registerForRemoteNotifications()
        }
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        PushNotificationUseCase().registerPushToken(deviceToken: deviceToken)
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        print("APNs registration failed:", error)
    }

    // MARK: - UNUserNotificationCenterDelegate

    /// Shows notifications while the app is in the foreground.
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound, .badge]
    }

    /// Called when the user taps a notification.
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let userInfo = response.notification.request.content.userInfo
        // Sendbird puts its data under the "sendbird" key. Other notifications don't have it.
        guard let payload = userInfo["sendbird"] as? [String: Any] else { return }
        // Lets Sendbird count the notifications that users open.
        SendbirdChat.markPushNotificationAsClicked(remoteNotificationPayload: userInfo)
        print("Sendbird payload:", payload)
        // Implement your custom way to handle the payload, for example open the channel
        // whose URL is in `payload["channel"]["channel_url"]`.
    }

}
