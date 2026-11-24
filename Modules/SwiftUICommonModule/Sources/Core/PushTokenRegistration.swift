//
//  PushTokenRegistration.swift
//  SwiftUICommonModule
//

import Foundation
@preconcurrency import SendbirdChatSDK

/// Gives the APNs device token of this device to Sendbird, and gives it again after every login.
///
/// The SDK keeps a token received before the user connects, but registers it by itself only at the next login.
/// After a logout and a new login, the device would no longer receive push notifications, so this registers
/// the token whenever a user connects.
@MainActor
public final class PushTokenRegistration: NSObject {

    /// The APNs device token of this device, once the app receives it.
    public private(set) var deviceToken: Data?

    /// Whether to register the token, for example `false` while the user has turned push notifications off.
    public var isEnabled: () -> Bool = { true }

    /// Called with the result of each registration. The status is `.pending` when no user is connected yet.
    public var onRegister: (PushTokenRegistrationStatus, SBError?) -> Void = { _, _ in }

    private let identifier = UUID().uuidString

    public override init() {
        super.init()
        SendbirdChat.addConnectionDelegate(self, identifier: identifier)
    }

    /// Keeps the token and registers it. Call it from `application(_:didRegisterForRemoteNotificationsWithDeviceToken:)`.
    public func setDeviceToken(_ deviceToken: Data) {
        self.deviceToken = deviceToken
        register()
    }

    private func register() {
        guard isEnabled(), let deviceToken else { return }
        SendbirdChat.registerDevicePushTokenForMultiDevicePush(deviceToken) { [weak self] status, error in
            Task { @MainActor in self?.onRegister(status, error) }
        }
    }
}

extension PushTokenRegistration: @preconcurrency ConnectionDelegate {
    /// Called when a user connects with `SendbirdChat.connect(userId:)`, not on reconnection.
    public func didConnect(userId: String) {
        register()
    }
}
