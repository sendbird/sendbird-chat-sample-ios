//
//  MentionUsersInMessageUseCase.swift
//  MentionUsersInMessageOpenChannel
//
//  Created by Yogesh Veeraraj on 02.05.22.
//  Copyright © 2022 Sendbird. All rights reserved.
//

import Foundation
import SendbirdChatSDK

class MentionUsersInMessageUseCase {
    private let channel: GroupChannel
    
    public init(channel: GroupChannel) {
        self.channel = channel
    }

    func sendMessage(_ message: String, mentionedUsers: [User], completion: @escaping (Result<UserMessage, SBError>) -> Void) -> UserMessage? {
        let userParams = UserMessageCreateParams(message: message)
        // Setting the users, not only their IDs, lets the pending message show its mentions.
        // The SDK leaves the current user out of the IDs it sends, but the pending message lists every user set here.
        // By default, only the first ten mentioned users are kept.
        userParams.mentionedUsers = mentionedUsers.filter { $0.userId != SendbirdChat.getCurrentUser()?.userId }
        userParams.mentionType = .users
        return channel.sendUserMessage(params: userParams, completionHandler: { message, error in
            if let error = error {
                completion(.failure(error))
                return
            }
            guard let message = message else { return }
            completion(.success(message))
        })
    }
}
