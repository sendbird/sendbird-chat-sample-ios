//
//  AddExtraDataToMessageUseCase.swift
//  AddExtraDataMessageOpenChannel
//
//  Created by Yogesh Veeraraj on 04.05.22.
//  Copyright © 2022 Sendbird. All rights reserved.
//

import Foundation
import SendbirdChatSDK

class AddExtraDataToMessageUseCase {
    private let channel: OpenChannel
    
    init(channel: OpenChannel) {
        self.channel = channel
    }
    
    /// Every participant receives the updated message with `channel(_:didUpdate:)`.
    /// Adding values creates the keys that don't exist yet.
    func addExtraDataToMessage(_ message: BaseMessage, completion: @escaping (Result<BaseMessage, SBError>) -> Void) {
        let valuesToAdd = [
            MessageMetaArray(key: "referees", value: ["John"]),
            MessageMetaArray(key: "games", value: ["soccer"])
        ]
        channel.addMessageMetaArrayValues(message: message, metaArrays: valuesToAdd) { message, error in
            if let error = error {
                completion(.failure(error))
                return
            }
            guard let message = message else { return }
            completion(.success(message))
        }
    }
}
