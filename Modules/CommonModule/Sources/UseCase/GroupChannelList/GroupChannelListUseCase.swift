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
    
    private(set) var channelListCollection: GroupChannelCollection?
    
    var channelsFromEvents: [String: GroupChannel] = [:]
    
    public override init() {
        super.init()
        SendbirdChat.addChannelDelegate(self, identifier: description)
    }
    
    deinit {
        SendbirdChat.removeChannelDelegate(forIdentifier: description)
        channelListCollection?.dispose()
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
    
    func updateChannels(from collection: GroupChannelCollection) {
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
