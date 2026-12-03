//
//  PushNotificationUseCase.swift
//  PushNotificationsGroupChannel
//
//  Created by Yogesh Veeraraj on 02.05.22.
//  Copyright © 2022 Sendbird. All rights reserved.
//

import Foundation
import SendbirdChatSDK

class PushNotificationUseCase {
    
    private(set) static var deviceToken: Data?
    
    static var isPushEnabled: Bool {
        get { UserDefaults.standard.object(forKey: isPushEnabledKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: isPushEnabledKey) }
    }
    
    private static let isPushEnabledKey = "sendbird_push_enabled"
    
    func registerPushToken(deviceToken: Data) {
        Self.deviceToken = deviceToken
        guard Self.isPushEnabled else { return }
        SendbirdChat.registerDevicePushTokenForMultiDevicePush(deviceToken) { status, error in
            if let error = error {
                print("APNS registration failed. \(error)")
                return
            }
            
            if status == .pending {
                // The user is not connected yet. The SDK keeps the token (`SendbirdChat.getPendingPushToken()`)
                // and `UserConnectionUseCase` registers it after the user connects.
            } else {
                print("APNS Token is registered.")
            }
        }

    }
    
    /// Without this, the device keeps receiving the user's notifications after logout.
    /// The request needs the connection, so call it before disconnecting.
    func unregisterBeforeLogout(completion: @escaping () -> Void) {
        guard let pushToken = Self.deviceToken else {
            completion()
            return
        }
        SendbirdChat.unregisterPushToken(pushToken, completionHandler: { error in
            if let error = error {
                print("Unregistering the device token failed. \(error)")
            }
            completion()
        })
    }
    
    func setPushNotification(enable: Bool, completion: @escaping (Result<Void, Error>) -> Void) {
        guard let pushToken = Self.deviceToken else {
            completion(.failure(PushNotificationError.noDeviceToken))
            return
        }

        if enable {
            SendbirdChat.registerDevicePushTokenForMultiDevicePush(pushToken, completionHandler: { _, error in
                if let error = error {
                    completion(.failure(error))
                    return
                }
                Self.isPushEnabled = true
                completion(.success(()))
            })
        } else {
            SendbirdChat.unregisterPushToken(pushToken, completionHandler: { error in
                if let error = error {
                    completion(.failure(error))
                    return
                }
                Self.isPushEnabled = false
                completion(.success(()))
            })
        }
    }
    

}

enum PushNotificationError: LocalizedError {
    case noDeviceToken

    var errorDescription: String? {
        switch self {
        case .noDeviceToken:
            return "This device has no APNs device token. Allow notifications and run the app on a device with push notifications enabled."
        }
    }
}
