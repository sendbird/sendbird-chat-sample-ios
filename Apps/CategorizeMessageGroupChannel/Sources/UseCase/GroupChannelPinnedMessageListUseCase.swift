//
//  GroupChannelPinnedMessageListUseCase.swift
//  CategorizeMessageGroupChannel
//
//  Created by Yogesh Veeraraj on 17.08.22.
//  Copyright © 2022 Sendbird. All rights reserved.
//

import Foundation
import CommonModule
import SendbirdChatSDK

/// The "Pinned" custom type category, not the pinned messages feature of the SDK (`pinMessage(messageId:)`).
class GroupChannelPinnedMessageListUseCase: GroupChannelMessageListUseCase {
    override func createMessageCollection() -> MessageCollection? {
        let params = MessageListParams()
        params.previousResultSize = 20
        params.nextResultSize = 20
        params.replyType = .all
        params.customTypes = ["Pinned"]
        params.includeThreadInfo = true
        params.includeParentMessageInfo = true

        let collection = SendbirdChat.createMessageCollection(
            channel: channel,
            startingPoint: 0,
            params: params
        )

        collection.delegate = self

        return collection
    }

    override func includesUnsentMessage(_ message: BaseMessage) -> Bool {
        message.customType == "Pinned"
    }

    override func messageCollection(_ collection: MessageCollection, context: MessageContext, channel: GroupChannel, addedMessages: [BaseMessage]) {
        // A message categorized later can be older than the loaded ones, so keep the list in chronological order.
        messages = (messages + addedMessages).sorted { $0.createdAt < $1.createdAt }
    }
}
