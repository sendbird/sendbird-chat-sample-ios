//
//  OpenChannelUserMessageUseCase.swift
//  CommonModule
//
//  Created by Ernest Hong on 2022/02/10.
//

import Foundation
import SendbirdChatSDK

open class OpenChannelUserMessageUseCase {
    
    public let channel: OpenChannel
    
    public init(channel: OpenChannel) {
        self.channel = channel
    }
    
    open func sendMessage(_ message: String, completion: @escaping (Result<UserMessage, SendMessageFailure>) -> Void) -> UserMessage? {
        return channel.sendUserMessage(message) { message, error in
            if let error = error {
                completion(.failure(SendMessageFailure(error: error, failedMessage: message)))
                return
            }
            
            guard let message = message else { return }
            
            completion(.success(message))
        }
    }
    
    /// Returns the pending message that replaces the failed one until sending ends.
    @discardableResult
    open func resendMessage(_ message: UserMessage, completion: @escaping (Result<BaseMessage, SendMessageFailure>) -> Void) -> UserMessage? {
        return channel.resendUserMessage(message) { message, error in
            if let error = error {
                completion(.failure(SendMessageFailure(error: error, failedMessage: message)))
                return
            }
            
            guard let message = message else { return }
            
            completion(.success(message))
        }
    }
    
    open func updateMessage(_ message: UserMessage, to newMessage: String, completion: @escaping (Result<UserMessage, SBError>) -> Void) {
        let params = UserMessageUpdateParams(message: newMessage)

        channel.updateUserMessage(messageId: message.messageId, params: params) { message, error in
            if let error = error {
                completion(.failure(error))
                return
            }
            
            guard let message = message else { return }
            
            completion(.success(message))
        }
    }
    
    open func deleteMessage(_ message: BaseMessage, completion: @escaping (Result<Void, SBError>) -> Void) {
        channel.deleteMessage(message) { error in
            if let error = error {
                completion(.failure(error))
                return
            }
            
            completion(.success(()))
        }
    }
    
}
