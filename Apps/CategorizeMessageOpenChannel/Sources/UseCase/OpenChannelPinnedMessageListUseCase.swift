//
//  OpenChannelPinnedMessageListUseCase.swift
//  CategorizeMessageOpenChannel
//
//  Created by Yogesh Veeraraj on 17.08.22.
//  Copyright © 2022 Sendbird. All rights reserved.
//

import Foundation
import CommonModule
import SendbirdChatSDK

/// Loads the latest 100 messages whose custom type is "Pinned".
/// Only the first load uses `createMessageListParams()`, so paging and the reload after a reconnection
/// are replaced here to keep the custom type filter.
class OpenChannelPinnedMessageListUseCase: OpenChannelMessageListUseCase {
    override func createMessageListParams() -> MessageListParams {
        let params = MessageListParams()
        params.isInclusive = true
        params.previousResultSize = 100
        params.nextResultSize = 0
        params.includeParentMessageInfo = true
        params.replyType = .all
        params.customType = "Pinned"
        params.includeThreadInfo = true
        params.includeMetaArray = true
        return params
    }

    override func loadPreviousMessages() { }

    override func loadNextMessages() { }

    override func didSucceedReconnection() {
        loadInitialMessages()
    }
}
