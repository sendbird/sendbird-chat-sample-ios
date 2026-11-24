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
    
    public override init() {
        super.init()
    }
    
    open func reloadChannels() {
        channelListCollection?.dispose()
        channelListCollection = createGroupChannelListCollection()
        loadNextPage()
    }
    
    open func loadNextPage() {
        guard let channelListCollection = channelListCollection,
              channelListCollection.hasNext else { return }
        
        channelListCollection.loadMore { [weak self] _, error in
            // Ignore the result of a collection replaced by `reloadChannels()` in the meantime.
            guard let self = self, channelListCollection === self.channelListCollection else { return }
            
            if let error = error {
                self.delegate?.groupChannelListUseCase(self, didReceiveError: error)
                return
            }

            self.updateChannels(from: channelListCollection)
        }
    }
    
    /// The collection keeps `channelList` sorted by the query's order and without duplicates,
    /// so the list always shows it instead of patching a copy (see `sortedChannelList`).
    private func updateChannels(from collection: GroupChannelCollection) {
        guard collection === channelListCollection else { return }
        channels = collection.sortedChannelList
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

// MARK: - Channel order

extension GroupChannelCollection {

    /// `channelList`, with channels without messages placed by their creation time.
    ///
    /// Workaround for the Chat SDK (4.39.15): with the `.latestLastMessage` order, the collection lists
    /// channels without messages last, and compares their creation time in seconds with the time of the
    /// last message of other channels in milliseconds. So a new empty channel is listed last, or not at all
    /// while the collection has more pages (`hasNext`); the samples open a channel right after creating it.
    /// This sorts the list again by the latest activity, with both times in milliseconds.
    public var sortedChannelList: [GroupChannel] {
        let channels = channelList
        guard query.order == .latestLastMessage else { return channels }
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
