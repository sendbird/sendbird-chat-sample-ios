//
//  GroupChannelList.swift
//  CommonModule
//
//  Created by Ernest Hong on 2022/02/09.
//

import Foundation
import SendbirdChatSDK

public protocol GroupChannelListUseCaseDelegate: AnyObject {
    func groupChannelListUseCase(_ groupChannelListUseCase: GroupChannelListUseCase, didUpdateChannels channels: [GroupChannel])
    func groupChannelListUseCase(_ groupChannelListUseCase: GroupChannelListUseCase, didReceiveError error: SBError)
}

// MARK: - GroupChannelListUseCase

open class GroupChannelListUseCase: NSObject {
    
    public weak var delegate: GroupChannelListUseCaseDelegate?
    
    public var channels: [GroupChannel] = []
    
    private var channelListCollection: GroupChannelCollection?
    
    private var channelsFromEvents: [String: GroupChannel] = [:]
    
    public override init() {
        super.init()
        SendbirdChat.addChannelDelegate(self, identifier: description)
    }
    
    deinit {
        SendbirdChat.removeChannelDelegate(forIdentifier: description)
    }
    
    open func reloadChannels() {
        channelListCollection?.dispose()
        channelListCollection = createGroupChannelListCollection()
        channelsFromEvents = [:]
        loadNextPage()
    }
    
    open func loadNextPage() {
        guard let channelListCollection = channelListCollection,
              channelListCollection.hasNext else { return }
        
        channelListCollection.loadMore { [weak self] _, error in
            guard let self = self, channelListCollection === self.channelListCollection else { return }
            
            if let error = error {
                self.delegate?.groupChannelListUseCase(self, didReceiveError: error)
                return
            }

            self.updateChannels(from: channelListCollection)
        }
    }
    
    private func updateChannels(from collection: GroupChannelCollection) {
        guard collection === channelListCollection else { return }
        let listedURLs = Set(collection.channelList.map(\.channelURL))
        channelsFromEvents = channelsFromEvents.filter { listedURLs.contains($0.key) == false }
        channels = collection.sortedChannelList(adding: Array(channelsFromEvents.values))
        delegate?.groupChannelListUseCase(self, didUpdateChannels: channels)
    }
        
    open func createGroupChannelListCollection() -> GroupChannelCollection? {
        let channelListQuery = GroupChannel.createMyGroupChannelListQuery {
            $0.order = .latestLastMessage
            $0.limit = 20
            $0.includeEmptyChannel = true
        }
        
        let collection = SendbirdChat.createGroupChannelCollection(query: channelListQuery)
        collection?.delegate = self

        return collection
    }
    
    open func leaveChannel(_ channel: GroupChannel, completion: @escaping (Result<Void, SBError>) -> Void) {
        channel.leave { error in
            if let error = error {
                completion(.failure(error))
            } else {
                completion(.success(()))
            }
        }
    }

}

// MARK: - GroupChannelCollectionDelegate

extension GroupChannelListUseCase: GroupChannelCollectionDelegate {
    
    open func channelCollection(_ collection: GroupChannelCollection, context: ChannelContext, addedChannels channels: [GroupChannel]) {
        updateChannels(from: collection)
    }
    
    open func channelCollection(_ collection: GroupChannelCollection, context: ChannelContext, updatedChannels channels: [GroupChannel]) {
        updateChannels(from: collection)
    }
    
    open func channelCollection(_ collection: GroupChannelCollection, context: ChannelContext, deletedChannelURLs: [String]) {
        updateChannels(from: collection)
    }
    
}

// MARK: - GroupChannelDelegate

/// Workaround for the Chat SDK (4.39.15): the collection doesn't add a new channel without messages, such as
/// a channel the current user was just invited to, while it has more pages and its last listed channel has
/// a message. It compares the channel's creation time in seconds with message times in milliseconds.
/// The SDK still reports the channel in real time to channel delegates, so the list adds it from these events
/// when it matches the query, and follows its changes until the collection lists it.
extension GroupChannelListUseCase: GroupChannelDelegate {
    
    open func channel(_ channel: GroupChannel, didReceiveInvitation invitees: [User]?, inviter: User?) {
        guard invitees?.contains(where: { isCurrentUser($0) }) == true else { return }
        addChannelFromEvent(channel)
    }
    
    open func channel(_ channel: GroupChannel, userDidJoin user: User) {
        guard isCurrentUser(user) else { return }
        addChannelFromEvent(channel)
    }
    
    open func channel(_ channel: GroupChannel, didDeclineInvitation invitee: User, inviter: User?) {
        guard isCurrentUser(invitee) else { return }
        removeChannelFromEvent(channel.channelURL)
    }
    
    // `query.belongsTo(channel:)` stays true for a private channel the user left or was banned from.
    open func channel(_ channel: GroupChannel, userDidLeave user: User) {
        guard isCurrentUser(user) else { return }
        removeChannelFromEvent(channel.channelURL)
    }
    
    open func channel(_ channel: BaseChannel, userWasBanned user: RestrictedUser) {
        guard isCurrentUser(user) else { return }
        removeChannelFromEvent(channel.channelURL)
    }
    
    open func channelWasDeleted(_ channelURL: String, channelType: ChannelType) {
        removeChannelFromEvent(channelURL)
    }
    
    open func channelWasHidden(_ channel: GroupChannel) {
        updateChannelFromEvent(channel)
    }
    
    open func channelWasChanged(_ channel: BaseChannel) {
        guard let channel = channel as? GroupChannel else { return }
        updateChannelFromEvent(channel)
    }
    
    private func isCurrentUser(_ user: User) -> Bool {
        user.userId == SendbirdChat.getCurrentUser()?.userId
    }
    
    /// The invitation and the join of a new channel both arrive.
    private func addChannelFromEvent(_ channel: GroupChannel) {
        guard let collection = channelListCollection,
              collection.query.belongsTo(channel: channel),
              collection.channelList.contains(where: { $0.channelURL == channel.channelURL }) == false else { return }
        channelsFromEvents[channel.channelURL] = channel
        updateChannels(from: collection)
    }
    
    private func updateChannelFromEvent(_ channel: GroupChannel) {
        guard let collection = channelListCollection, channelsFromEvents[channel.channelURL] != nil else { return }
        channelsFromEvents[channel.channelURL] = collection.query.belongsTo(channel: channel) ? channel : nil
        updateChannels(from: collection)
    }
    
    private func removeChannelFromEvent(_ channelURL: String) {
        guard let collection = channelListCollection, channelsFromEvents.removeValue(forKey: channelURL) != nil else { return }
        updateChannels(from: collection)
    }
    
}

// MARK: - Channel order

extension GroupChannelCollection {

    /// Workaround for the Chat SDK (4.39.15): with the `.latestLastMessage` order, the collection lists
    /// channels without messages last, and compares their creation time in seconds with the time of the
    /// last message of other channels in milliseconds. This sorts the list again by the latest activity,
    /// with both times in milliseconds.
    public var sortedChannelList: [GroupChannel] {
        sortedChannelList(adding: [])
    }

    public func sortedChannelList(adding otherChannels: [GroupChannel]) -> [GroupChannel] {
        let listedURLs = Set(channelList.map(\.channelURL))
        let channels = channelList + otherChannels.filter { listedURLs.contains($0.channelURL) == false }
        guard query.order == .latestLastMessage else {
            guard otherChannels.isEmpty == false else { return channels }
            return channels.sorted { GroupChannel.compare(channelA: $0, channelB: $1, order: query.order) }
        }
        func latestActivity(_ channel: GroupChannel) -> Int64 {
            channel.lastMessage?.createdAt ?? channel.createdAt * 1000
        }
        return channels.enumerated()
            .sorted { lhs, rhs in
                let lhsTime = latestActivity(lhs.element), rhsTime = latestActivity(rhs.element)
                return lhsTime != rhsTime ? lhsTime > rhsTime : lhs.offset < rhs.offset
            }
            .map(\.element)
    }
}
