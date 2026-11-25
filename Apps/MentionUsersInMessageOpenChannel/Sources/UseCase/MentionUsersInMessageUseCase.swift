//
//  MentionUsersInMessageUseCase.swift
//  MentionUsersInMessageOpenChannel
//
//  Created by Yogesh Veeraraj on 02.05.22.
//  Copyright © 2022 Sendbird. All rights reserved.
//

import Foundation
import CommonModule
import SendbirdChatSDK

class MentionUsersInMessageUseCase {
    private let channel: OpenChannel
    
    public init(channel: OpenChannel) {
        self.channel = channel
    }

    func sendMessage(_ message: String, mentionedUsers: [User], completion: @escaping (Result<UserMessage, SendMessageFailure>) -> Void) -> UserMessage? {
        let userParams = UserMessageCreateParams(message: message)
        // Setting the users, not only their IDs, lets the pending message show its mentions.
        // The SDK leaves the current user out of the IDs it sends, but the pending message lists every user set here.
        userParams.mentionedUsers = mentionedUsers.filter { $0.userId != SendbirdChat.getCurrentUser()?.userId }
        userParams.mentionType = .users
        return channel.sendUserMessage(params: userParams, completionHandler: { message, error in
            if let error = error {
                completion(.failure(SendMessageFailure(error: error, failedMessage: message)))
                return
            }
            guard let message = message else { return }
            completion(.success(message))
        })
    }
}
