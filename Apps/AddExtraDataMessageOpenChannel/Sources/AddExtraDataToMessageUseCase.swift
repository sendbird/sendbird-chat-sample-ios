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
    
    /// Creates the meta array keys of the message, then adds their values.
    /// Every participant receives the updated message with `channel(_:didUpdate:)`.
    func addExtraDataToMessage(_ message: BaseMessage, completion: @escaping (Result<BaseMessage, SBError>) -> Void) {
        channel.createMessageMetaArrayKeys(message: message, keys: ["referees", "games"]) { [weak self] _, error in
            if let error = error {
                completion(.failure(error))
                return
            }
            let valuesToAdd = [
                MessageMetaArray(key: "referees", value: ["John"]),
                MessageMetaArray(key: "games", value: ["soccer"])
            ]
            self?.channel.addMessageMetaArrayValues(message: message, metaArrays: valuesToAdd) { message, error in
                if let error = error {
                    completion(.failure(error))
                    return
                }
                guard let message = message else { return }
                completion(.success(message))
            }
        }
    }
}
