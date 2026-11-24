//
//  ReactionMessageListUseCase.swift
//  ReactToMessageGroupChannel
//
//  Copyright © 2022 Sendbird. All rights reserved.
//

import Foundation
import SendbirdChatSDK
import CommonModule

/// Loads the messages with their reactions. Messages have no reactions unless `includeReactions` is set.
final class ReactionMessageListUseCase: GroupChannelMessageListUseCase {
    
    private let timestampStorage: TimestampStorage
    
    override init(channel: GroupChannel, timestampStorage: TimestampStorage) {
        self.timestampStorage = timestampStorage
        super.init(channel: channel, timestampStorage: timestampStorage)
    }
    
    override func createMessageCollection() -> MessageCollection? {
        let params = MessageListParams()
        params.previousResultSize = 20
        params.nextResultSize = 20
        params.replyType = .all
        params.includeThreadInfo = true
        params.includeParentMessageInfo = true
        params.includeReactions = true
        
        let collection = SendbirdChat.createMessageCollection(
            channel: channel,
            startingPoint: timestampStorage.lastTimestamp(for: channel) ?? .max,
            params: params
        )
        collection.delegate = self
        return collection
    }
}
