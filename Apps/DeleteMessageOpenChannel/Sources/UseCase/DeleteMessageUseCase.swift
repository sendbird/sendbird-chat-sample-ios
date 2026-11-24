//
//  DeleteMessageUseCase.swift
//  DeleteMessageOpenChannel
//
//  Created by Yogesh Veeraraj on 22.04.22.
//  Copyright © 2022 Sendbird. All rights reserved.
//

import Foundation
import SendbirdChatSDK

final class DeleteMessageUseCase {
    
    private let channel: OpenChannel
    
    init(channel: OpenChannel) {
        self.channel = channel
    }

    /// Every participant, including the current user,
    /// receives `channel(_:messageWasDeleted:)`, which `OpenChannelMessageListUseCase` handles to remove the message.
    func deleteMessage(_ message: BaseMessage, completion: @escaping (Result<Void, SBError>) -> Void) {
        channel.deleteMessage(message) { error in
            if let error = error {
                completion(.failure(error))
                return
            }
            
            completion(.success(()))
        }
    }
}
