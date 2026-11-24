//
//  PollUseCase.swift
//  PollsGroupChannel
//
//  Copyright © 2022 Sendbird. All rights reserved.
//

import Foundation
import SendbirdChatSDK

/// Creates polls and changes them. The message collection of the channel receives the poll events,
/// including the current user's votes, and updates the poll messages, so this use case needs no channel delegate.
class PollUseCase {
    
    private let channel:GroupChannel
    
    init(channel: GroupChannel) {
        self.channel = channel
    }
    
    func createPoll(pollTitle:String, pollOptions:[String], closeAt:Int64?, allowUserSuggestions:Bool, allowMultipleVotes:Bool, onPollCreated: @escaping (SBError?) -> Void){
        let params = PollCreateParams(builder: { builder in
            builder.title = pollTitle
            builder.optionTexts = pollOptions
            if let closeAt = closeAt{
                builder.closeAt = closeAt
            }
            builder.allowMultipleVotes = allowMultipleVotes
            builder.allowUserSuggestion = allowUserSuggestions
        })
        Poll.create(params: params, completionHandler: { [weak self] poll, error in
            if let error = error {
                DispatchQueue.main.async { onPollCreated(error) }
                return
            }
            guard let poll = poll else { return }
            // A poll shows in the channel once it is attached to a user message.
            let userMessageParams = UserMessageCreateParams(message: pollTitle)
            userMessageParams.pollId = poll.pollId
            self?.channel.sendUserMessage(params: userMessageParams, completionHandler: { message, error in
                if let error = error{
                    DispatchQueue.main.async { onPollCreated(error) }
                    return
                }
                onPollCreated(nil)
            })
        })
    }
    
    func closePoll(poll:Poll, onPollClosed: @escaping (SBError?) -> Void){
        channel.closePoll(pollId: poll.pollId, completionHandler: { _, error in
            onPollClosed(error)
        })
    }
    
    func votePollOptions(_ poll:Poll, _  pollOptionIds: [Int64], _ onOptionVoted: @escaping (SBError?) -> Void){
        channel.votePoll(pollId: poll.pollId, pollOptionIds: pollOptionIds, completionHandler: { _, error in
            onOptionVoted(error)
        })
    }
    
    func addPollOption(_ poll: Poll, _ optionText:String, onOptionAdded: @escaping(SBError) -> Void){
        channel.addPollOption(pollId: poll.pollId, optionText: optionText, completionHandler: { _, error in
            if let error = error {
                onOptionAdded(error)
            }
        })
    }
}
