//
//  PushNotificationTranslationUseCase.swift
//  PushNotificationsTranslationGroupChannel
//
//  Created by Yogesh Veeraraj on 02.05.22.
//  Copyright © 2022 Sendbird. All rights reserved.
//

import Foundation
import SendbirdChatSDK

class PushNotificationTranslationUseCase {
    
    /// The preferred languages of the current user, at most four. When a message is in none of them, Sendbird translates
    /// its push notification into the first one and adds the others in `sendbird.translations` of the payload.
    /// Push translation must be turned on in the Sendbird Dashboard.
    static let preferredLanguages = ["fr", "de", "es"]
    
    /// The preferred languages saved for the current user.
    var currentPreferredLanguages: [String] {
        SendbirdChat.getCurrentUser()?.preferredLanguages ?? []
    }
    
    /// Saves the preferred languages of the current user, and returns the languages the SDK keeps for the user.
    func updatePreferredLanguages(completion: @escaping (Result<[String], SBError>) -> Void) {
        SendbirdChat.updateCurrentUserInfo(preferredLanguages: Self.preferredLanguages, completionHandler: { error in
            if let error = error {
                completion(.failure(error))
                return
            }
            // The SDK updates the current user with the saved languages before calling back.
            completion(.success(SendbirdChat.getCurrentUser()?.preferredLanguages ?? []))
        })
    }
}
