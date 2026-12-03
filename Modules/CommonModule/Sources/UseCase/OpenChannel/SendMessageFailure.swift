//
//  SendMessageFailure.swift
//  CommonModule
//

import SendbirdChatSDK

/// The SDK doesn't change the pending message when sending fails. It passes a copy with the `.failed`
/// sending status instead, which replaces the pending message in the list.
public struct SendMessageFailure: Error {
    public let error: SBError
    public let failedMessage: BaseMessage?

    public init(error: SBError, failedMessage: BaseMessage?) {
        self.error = error
        self.failedMessage = failedMessage
    }
}
