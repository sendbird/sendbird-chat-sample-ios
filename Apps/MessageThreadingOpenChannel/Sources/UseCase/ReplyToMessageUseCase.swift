//
//  ReplyToMessageUseCase.swift
//  MessageThreadingGroupChannel
//
//  Created by Yogesh Veeraraj on 09.05.22.
//  Copyright © 2022 Sendbird. All rights reserved.
//

import Foundation
import CommonModule
import SendbirdChatSDK

class ReplyToMessageUseCase {
    let channel: OpenChannel
    
    init(channel: OpenChannel) {
        self.channel = channel
    }
    
    func replyToMessage(_ message: BaseMessage, reply: String, completion: @escaping (Result<UserMessage, SendMessageFailure>) -> Void) -> UserMessage? {
        let params = UserMessageCreateParams(message: reply)
        params.parentMessageId = message.messageId
        
        return channel.sendUserMessage(params: params) { message, error in
            if let error = error {
                completion(.failure(SendMessageFailure(error: error, failedMessage: message)))
                return
            }
            
            guard let message = message else { return }
            
            completion(.success(message))
        }
    }
    
}
