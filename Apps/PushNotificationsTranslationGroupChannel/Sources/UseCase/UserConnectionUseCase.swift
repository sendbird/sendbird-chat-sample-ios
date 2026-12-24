//
//  UserConnection.swift
//  CommonModule
//
//  Created by Ernest Hong on 2022/02/08.
//

import Foundation
import SendbirdChatSDK
import CommonModule

public class UserConnectionUseCase {
    
    public static let shared = UserConnectionUseCase()
    
    @UserDefault(key: "sendbird_auto_login", defaultValue: false)
    public private(set) var isAutoLogin: Bool
    
    @UserDefault(key: "sendbird_user_id", defaultValue: nil)
    public private(set) var userId: String?
    
    public var currentUser: User? {
        SendbirdChat.getCurrentUser()
    }
    
    private let pushNotificationTranslationUseCase = PushNotificationTranslationUseCase()
        
    private init() { }
    
    /// - Parameter accessToken: The user's access token. A new Sendbird application requires it. The sample passes it
    ///   to the SDK and does not store it. In production, get the token from your own server, which issues it with
    ///   the Platform API, and get a new one when it expires. Never put a Platform API token in the app.
    public func login(userId: String,
                      accessToken: String?,
                      completion: @escaping (Result<User, SBError>) -> Void) {
        SendbirdChat.connect(userId: userId, authToken: accessToken) { [weak self] user, error in
            if let error = error {
                completion(.failure(error))
                return
            }
            
            guard let user = user else { return }
            
            self?.registerPushTokenIfNeeded()
            self?.updatePreferredLanguages()
            self?.storeUserInfo(user, usedAccessToken: accessToken != nil)
            completion(.success(user))
        }
    }
    
    public func logout(completion: @escaping () -> Void) {
        SendbirdChat.disconnect { [weak self] in
            self?.isAutoLogin = false
            completion()
        }
    }
    
    /// Registers the push token again after every login.
    /// The SDK retries a token it received before the login only for the first login after receiving it,
    /// so logging in again after a logout would otherwise leave the device without push notifications.
    private func registerPushTokenIfNeeded() {
        guard let pushToken = PushNotificationUseCase.deviceToken ?? SendbirdChat.getPendingPushToken() else { return }
        PushNotificationUseCase().registerPushToken(deviceToken: pushToken)
    }
    
    /// Saves the sample's preferred languages on every login. This replaces languages set on other devices,
    /// so a real app saves the languages the user chooses instead.
    private func updatePreferredLanguages() {
        pushNotificationTranslationUseCase.updatePreferredLanguages { result in
            switch result {
            case .success(let languages):
                print("Preferred languages: \(languages)")
            case .failure(let error):
                print("Updating the preferred languages failed. \(error)")
            }
        }
    }
    
    public func updateUserInfo(nickname: String?, profileImage: Data?, completion: @escaping (Result<Void, SBError>) -> Void) {
        let params = UserUpdateParams()
        
        params.nickname = nickname
        params.profileImageData = profileImage
        
        SendbirdChat.updateCurrentUserInfo(params: params, completionHandler:  { error in
            if let error = error {
                completion(.failure(error))
                return
            }
            
            completion(.success(()))
        })
    }
    
    /// A user who logged in with an access token enters it again after the app restarts, because the sample does not store it.
    private func storeUserInfo(_ user: User, usedAccessToken: Bool) {
        userId = user.userId
        isAutoLogin = usedAccessToken == false
    }
            
}
