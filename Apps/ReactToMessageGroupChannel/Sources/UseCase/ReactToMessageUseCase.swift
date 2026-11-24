//
//  ReactToMessageUseCase.swift
//  ReactToMessageGroupChannel
//
//  Created by Yogesh Veeraraj on 04.05.22.
//  Copyright © 2022 Sendbird. All rights reserved.
//

import Foundation
import SendbirdChatSDK

class ReactToMessageUseCase {
    
    private let channel: GroupChannel
    
    init(channel: GroupChannel) {
        self.channel = channel
    }
    
    /// Whether the current user already reacted to the message with the key.
    func hasReacted(to message: BaseMessage, with key: String) -> Bool {
        message.reactions.first { $0.key == key }?.hasCurrentUserReacted ?? false
    }
    
    /// Adds the reaction, or removes it when the current user already reacted with the same key.
    /// The SDK passes the reaction event to the message collection, which updates the message.
    func toggleReaction(_ key: String, on message: BaseMessage, completion: @escaping (SBError?) -> Void) {
        let handler: ReactionEventHandler = { _, error in
            completion(error)
        }
        if hasReacted(to: message, with: key) {
            channel.deleteReaction(with: message, key: key, completionHandler: handler)
        } else {
            channel.addReaction(with: message, key: key, completionHandler: handler)
        }
    }
}
