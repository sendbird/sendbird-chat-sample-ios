//
//  PushTokenRegistration.swift
//  SwiftUICommonModule
//

import Foundation
@preconcurrency import SendbirdChatSDK

/// The SDK keeps the last token after a logout, but registers it by itself only once, at the next connection
/// after a registration attempted while disconnected. Without this, the user who logs in after a logout
/// gets no push notifications on this device.
/// Create it after `SendbirdChat.initialize`, which doesn't keep the connection delegates added before.
@MainActor
public final class PushTokenRegistration: NSObject {

    public private(set) var deviceToken: Data?

    /// Whether to register the token, for example `false` while the user has turned push notifications off.
    public var isEnabled: () -> Bool = { true }

    /// The status is `.pending` when no user is connected yet.
    public var onRegister: (PushTokenRegistrationStatus, SBError?) -> Void = { _, _ in }

    private let identifier = UUID().uuidString

    public override init() {
        super.init()
        SendbirdChat.addConnectionDelegate(self, identifier: identifier)
    }

    /// Call it from `application(_:didRegisterForRemoteNotificationsWithDeviceToken:)`.
    public func setDeviceToken(_ deviceToken: Data) {
        self.deviceToken = deviceToken
        register()
    }

    /// Stops the notifications of the current user on this device. Call it before `SendbirdChat.disconnect()`,
    /// because unregistering needs the connection. Otherwise the device keeps receiving the notifications
    /// of the user who logged out.
    public func unregister() async throws {
        guard let deviceToken else { return }
        try await withSendbirdCompletion { completion in
            SendbirdChat.unregisterPushToken(deviceToken, completionHandler: completion)
        }
    }

    private func register() {
        guard isEnabled(), let deviceToken else { return }
        SendbirdChat.registerDevicePushTokenForMultiDevicePush(deviceToken) { [weak self] status, error in
            self?.onRegister(status, error)
        }
    }
}

extension PushTokenRegistration: @preconcurrency ConnectionDelegate {
    /// Called when a user connects with `SendbirdChat.connect(userId:)`, not on reconnection.
    public func didConnect(userId: String) {
        register()
    }
}

/// Unregisters the token when the user disconnects in Settings. The user disconnects even if unregistering fails,
/// and the token then stays registered to that user on the server, so this device keeps receiving their notifications.
extension PushTokenRegistration: DisconnectPreparing {
    public func prepareToDisconnect() async {
        try? await unregister()
    }
}
