//
//  LocalCachingMessageListUseCase.swift
//  LocalCachingGroupChannel
//
//  Created by Yogesh Veeraraj on 07.05.22.
//  Copyright © 2022 Sendbird. All rights reserved.
//

import Foundation
import SendbirdChatSDK
import CommonModule

protocol LocalCachingMessageListUseCaseDelegate: AnyObject {
    func localCachingMessageListUseCase(_ useCase: LocalCachingMessageListUseCase, didReceiveError error: SBError)
    func localCachingMessageListUseCase(_ useCase: LocalCachingMessageListUseCase, didUpdateMessages messages: [BaseMessage])
    func localCachingMessageListUseCase(_ useCase: LocalCachingMessageListUseCase, didUpdateChannel channel: GroupChannel)
    func localCachingMessageListUseCase(_ useCase: LocalCachingMessageListUseCase, didDeleteChannel channel: GroupChannel)
}

class LocalCachingMessageListUseCase: NSObject {
    
    weak var delegate: LocalCachingMessageListUseCaseDelegate?
    
    var messages: [BaseMessage] = [] {
        didSet {
            notifyChangeMessages()
        }
    }
    
    var isLoading: Bool = false

    public private(set) var channel: GroupChannel

    private let timestampStorage: TimestampStorage
    
    private var messageCollection: MessageCollection?
    
    public init(channel: GroupChannel, timestampStorage: TimestampStorage) {
        self.channel = channel
        self.timestampStorage = timestampStorage
        super.init()
    }
    
    deinit {
        messageCollection?.dispose()
        // The leave event can arrive after this screen closes, and the disposed collection no longer receives it.
        GroupChannelSettingUseCase.didHandleLeave(of: channel.channelURL)
    }
    
    open func loadInitialMessages() {
        messageCollection = createMessageCollection()

        messageCollection?.startCollection(initPolicy: .cacheAndReplaceByApi, cacheResultHandler: { [weak self] messages, error in
            // Messages will be retrieved from the local cache.
            // They might be too outdated compared to the startingPoint.
            self?.handleInitialMessages(messages: messages, error: error)
        }, apiResultHandler: { [weak self] messages, error in
            // Messages will be retrieved from the Sendbird server through API.
            // According to the MessageCollectionInitPolicy.cacheAndReplaceByApi,
            // the existing data source needs to be cleared
            // before adding retrieved messages to the local cache.
            self?.handleInitialMessages(messages: messages, error: error)
        })
    }
    
    private func handleInitialMessages(messages: [BaseMessage]?, error: SBError?) {
        if let error = error {
            delegate?.localCachingMessageListUseCase(self, didReceiveError: error)
            return
        }
        
        guard let messages = messages else { return }
        // The handlers return only sent messages. The collection keeps the unsent ones apart:
        // failed messages, and pending messages that wait for auto resend.
        let unsentMessages = (messageCollection?.failedMessages ?? []) + (messageCollection?.pendingMessages ?? [])
        self.messages = (messages + unsentMessages).sorted { $0.createdAt < $1.createdAt }
    }
        
    open func loadPreviousMessages() {
        guard isLoading == false,
              let messageCollection = messageCollection,
              messageCollection.hasPrevious else { return }
        
        isLoading = true
        messageCollection.loadPrevious { [weak self] messages, error in
            defer { self?.isLoading = false }
            guard let self = self else { return }
            
            if let error = error {
                self.delegate?.localCachingMessageListUseCase(self, didReceiveError: error)
                return
            }
            
            guard let messages = messages else { return }
            
            self.appendPreviousMessages(messages)
        }
    }
    
    open func loadNextMessages() {
        guard isLoading == false,
              let messageCollection = messageCollection,
              messageCollection.hasNext else { return }
        
        isLoading = true
        messageCollection.loadNext { [weak self] messages, error in
            defer { self?.isLoading = false }
            guard let self = self else { return }
            
            if let error = error {
                self.delegate?.localCachingMessageListUseCase(self, didReceiveError: error)
                return
            }
            
            guard let messages = messages else { return }
            
            self.appendNextMessages(messages)
        }
    }
    
    open func createMessageCollection() -> MessageCollection? {
        // You can use a MessageListParams instance for the MessageCollection.
        let params = MessageListParams()
        params.previousResultSize = 20
        params.nextResultSize = 20
        
        let collection = SendbirdChat.createMessageCollection(
            channel: channel,
            startingPoint: timestampStorage.lastTimestamp(for: channel) ?? .max,
            params: params
        )
        
        collection.delegate = self
        
        return collection
    }
    
    func markAsRead() {
        channel.markAsRead { error in
            if let error = error {
                print("[localCachingMessageListUseCase] markAsRead error: \(error)")
            }
        }
    }
    
    private func appendPreviousMessages(_ newMessages: [BaseMessage]) {
        guard newMessages.isEmpty == false else { return }
        
        messages.insert(contentsOf: newMessages, at: 0)
    }
    
    private func appendNextMessages(_ newMessages: [BaseMessage]) {
        guard newMessages.isEmpty == false else { return }
        
        messages.append(contentsOf: newMessages)
    }
                
    private func replaceMessages(_ newMessages: [BaseMessage]) {
        newMessages.forEach { newMessage in
            if let index = messages.firstIndex(where: { isSameMessage($0, newMessage) }) {
                messages[index] = newMessage
            } else {
                // For example, a message resent automatically after reconnecting, which the list did not show.
                messages = (messages + [newMessage]).sorted { $0.createdAt < $1.createdAt }
            }
        }
    }
    
    /// Unsent messages have no message ID yet, so they are matched by their request ID.
    private func isSameMessage(_ lhs: BaseMessage, _ rhs: BaseMessage) -> Bool {
        if lhs.messageId != 0, lhs.messageId == rhs.messageId {
            return true
        }
        return lhs.requestId.isEmpty == false && lhs.requestId == rhs.requestId
    }
    
    private func notifyChangeMessages() {
        if let lastTimestamp = messages.last?.createdAt {
            timestampStorage.update(timestamp: lastTimestamp, for: channel)
        }
        
        delegate?.localCachingMessageListUseCase(self, didUpdateMessages: messages)
    }
    
}

// MARK: - MessageCollectionDelegate

extension LocalCachingMessageListUseCase: MessageCollectionDelegate {
    
    func messageCollection(_ collection: MessageCollection, context: MessageContext, channel: GroupChannel, addedMessages: [BaseMessage]) {
        appendNextMessages(addedMessages)
    }
    
    func messageCollection(_ collection: MessageCollection, context: MessageContext, channel: GroupChannel, updatedMessages: [BaseMessage]) {
        replaceMessages(updatedMessages)
    }
   
    func messageCollection(_ collection: MessageCollection, context: MessageContext, channel: GroupChannel, deletedMessages: [BaseMessage]) {
        switch context.sendingStatus {
        case .succeeded:
            self.messages = self.messages.filter { oldMessage in
                deletedMessages.map { $0.messageId }.contains(oldMessage.messageId) == false
            }
        default:
            // Pending and failed messages have no message ID, so remove them by their request ID.
            self.messages = self.messages.filter { oldMessage in
                deletedMessages.contains { isSameMessage(oldMessage, $0) } == false
            }
        }
    }

    func messageCollection(_ collection: MessageCollection, channelContext: ChannelContext, updatedChannel channel: GroupChannel) {
        // Change the chat view with the updated channel information.
        self.channel = channel
        delegate?.localCachingMessageListUseCase(self, didUpdateChannel: channel)
    }

    func messageCollection(_ collection: MessageCollection, channelContext: ChannelContext, deletedChannel channelURL: String) {
        // This is called when the channel was deleted, or when the current user is no longer a member of it.
        // So the current chat view should be cleared.
        guard channel.channelURL == channelURL else { return }
        // When the current user leaves the channel from this screen, the screen closes itself after `leave` succeeds.
        // A removal for another reason, like leaving on another device or a ban, still notifies the delegate.
        if GroupChannelSettingUseCase.leavingChannelURLs.contains(channelURL) {
            GroupChannelSettingUseCase.didHandleLeave(of: channelURL)
            return
        }
        delegate?.localCachingMessageListUseCase(self, didDeleteChannel: channel)
    }

    func didDetectHugeGap(_ collection: MessageCollection) {
        // The Chat SDK detects more than 300 messages missing.
        messageCollection?.dispose()
        loadInitialMessages()
    }

}
