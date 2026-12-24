//
//  UserConnection.swift
//  CommonModule
//
//  Created by Ernest Hong on 2022/02/08.
//

import Foundation
import SendbirdChatSDK

public class UserConnectionUseCase {
    
    public static let shared = UserConnectionUseCase()
    
    @UserDefault(key: "sendbird_auto_login", defaultValue: false)
    public private(set) var isAutoLogin: Bool
    
    @UserDefault(key: "sendbird_user_id", defaultValue: nil)
    public private(set) var userId: String?
    
    public var currentUser: User? {
        SendbirdChat.getCurrentUser()
    }
    
    public var shouldRegisterPushToken: () -> Bool = { true }
        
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
    
    /// The SDK keeps the last token after a logout (`getPendingPushToken()`), but registers it by itself only once,
    /// at the next connection after a registration attempted while disconnected. Without this, the user who logs in
    /// after a logout gets no push notifications on this device.
    private func registerPushTokenIfNeeded() {
        guard shouldRegisterPushToken(), let pushToken = SendbirdChat.getPendingPushToken() else {
            return
        }
        
        SendbirdChat.registerDevicePushTokenForMultiDevicePush(pushToken) { status, error in
            if let error = error {
                print("APNS registration failed. \(error)")
                return
            }
            
            if status == .pending {
                print("Push registration is pending.")
            } else {
                print("APNS Token is registered.")
            }
        }
    }
        
    /// A user who logged in with an access token enters it again after the app restarts, because the sample does not store it.
    private func storeUserInfo(_ user: User, usedAccessToken: Bool) {
        userId = user.userId
        isAutoLogin = usedAccessToken == false
    }
            
}
