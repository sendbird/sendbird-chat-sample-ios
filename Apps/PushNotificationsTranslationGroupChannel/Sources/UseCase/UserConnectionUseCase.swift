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
    
    public func login(userId: String,
                      completion: @escaping (Result<User, SBError>) -> Void) {
        SendbirdChat.connect(userId: userId) { [weak self] user, error in
            if let error = error {
                completion(.failure(error))
                return
            }
            
            guard let user = user else { return }
            
            self?.registerPushTokenIfNeeded()
            self?.updatePreferredLanguages()
            self?.storeUserInfo(user)
            completion(.success(user))
        }
    }
    
    public func logout(completion: @escaping () -> Void) {
        SendbirdChat.disconnect { [weak self] in
            self?.isAutoLogin = false
            completion()
        }
    }
    
    /// Registers the push token again after every login, unless the user turned push notifications off.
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
    
    private func storeUserInfo(_ user: User) {
        userId = user.userId
        isAutoLogin = true
    }
            
}
