//
//  CopyMessageUseCase.swift
//  CopyMessageOpenChannel
//
//  Created by Yogesh Veeraraj on 28.04.22.
//  Copyright © 2022 Sendbird. All rights reserved.
//

import Foundation
import SendbirdChatSDK

protocol CopyMessageUseCaseDelegate: AnyObject {
    func copyMessageUseCase(
        _ useCase: CopyMessageUseCase,
        didCopySuccessfully message: BaseMessage?
    )
    
    func copyMessageUseCase(
        _ useCase: CopyMessageUseCase,
        didCopyFailed error: SBError
    )
}


class CopyMessageUseCase {
    
    private let channel: OpenChannel
    
    weak var delegate: CopyMessageUseCaseDelegate?
    
    init(channel: OpenChannel) {
        self.channel = channel
    }

    func copyUserMessage(_ message: UserMessage, toChannel channel: OpenChannel) {
        enter(channel) { [weak self] in
            guard let self = self else { return }
            self.channel.copyUserMessage(message, toTargetChannel: channel) { [weak self] message, error in
                channel.exit(completionHandler: nil)
                guard let self = self else { return }
                if let error =  error {
                    self.delegate?.copyMessageUseCase(self, didCopyFailed: error)
                } else {
                    self.delegate?.copyMessageUseCase(self, didCopySuccessfully: message)
                }
            }
        }
    }
    
    func copyFileMessage(_ message: FileMessage, toChannel channel: OpenChannel) {
        enter(channel) { [weak self] in
            guard let self = self else { return }
            self.channel.copyFileMessage(message, toTargetChannel: channel) { [weak self] message, error in
                channel.exit(completionHandler: nil)
                guard let self = self else { return }
                if let error =  error {
                    self.delegate?.copyMessageUseCase(self, didCopyFailed: error)
                } else {
                    self.delegate?.copyMessageUseCase(self, didCopySuccessfully: message)
                }
            }
        }
    }

    /// Copying sends a new message to the target channel, and only participants can send messages
    /// to an open channel, so the current user enters the target channel for the copy, then exits it.
    private func enter(_ targetChannel: OpenChannel, then copy: @escaping () -> Void) {
        targetChannel.enter { [weak self] error in
            guard let self = self else { return }
            if let error = error {
                self.delegate?.copyMessageUseCase(self, didCopyFailed: error)
                return
            }
            copy()
        }
    }

}
