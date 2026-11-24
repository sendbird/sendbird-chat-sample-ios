//
//  HideArchiveChannelListUsecase.swift
//  HideOrArchiveGroupChannel
//
//  Created by Yogesh Veeraraj on 03.05.22.
//  Copyright © 2022 Sendbird. All rights reserved.
//

import Foundation
import SendbirdChatSDK

protocol HideArchiveChannelListUsecaseDelegate: AnyObject {
    func groupChannelListUseCase(_ groupChannelListUseCase: HideArchiveChannelListUsecase, didUpdateChannels channels: [GroupChannel])
    func groupChannelListUseCase(_ groupChannelListUseCase: HideArchiveChannelListUsecase, didReceiveError error: SBError)
}

// MARK: - HideArchiveChannelListUsecase

class HideArchiveChannelListUsecase: NSObject {
    
    weak var delegate: HideArchiveChannelListUsecaseDelegate?
    
    var channels: [GroupChannel] = []
    
    private var channelListCollection: GroupChannelCollection?
    
    override init() {
        super.init()
    }
    
    func reloadChannels() {
        channelListCollection?.dispose()
        channelListCollection = createGroupChannelListCollection()
        channelListCollection?.loadMore { [weak self] channels, error in
            guard let self = self else { return }
            
            if let error = error {
                self.delegate?.groupChannelListUseCase(self, didReceiveError: error)
                return
            }
            
            guard let channels = channels else { return }
            self.channels = channels
            self.delegate?.groupChannelListUseCase(self, didUpdateChannels: self.channels)
        }
    }
    
    func loadNextPage() {
        guard let channelListCollection = channelListCollection,
              channelListCollection.hasNext else { return }
        
        channelListCollection.loadMore { [weak self] channels, error in
            guard let self = self else { return }
            
            if let error = error {
                self.delegate?.groupChannelListUseCase(self, didReceiveError: error)
                return
            }

            guard let channels = channels else { return }
            self.channels.append(contentsOf: channels)
            self.delegate?.groupChannelListUseCase(self, didUpdateChannels: self.channels)
        }
    }
        
    func createGroupChannelListCollection() -> GroupChannelCollection? {
        let channelListQuery = GroupChannel.createMyGroupChannelListQuery {
            $0.order = .latestLastMessage
            $0.limit = 20
            $0.channelHiddenStateFilter = .hiddenOnly
        }
        
        let collection = SendbirdChat.createGroupChannelCollection(query: channelListQuery)
        collection?.delegate = self

        return collection
    }
}

// MARK: - GroupChannelCollectionDelegate

extension HideArchiveChannelListUsecase:  GroupChannelCollectionDelegate {
    
    // The collection keeps its channels filtered and sorted, so the list takes them from the collection.
    // A channel that is unhidden, by `unhide()` or by a new message, is deleted from this hidden-only collection.
    
    func channelCollection(_ collection: GroupChannelCollection, context: ChannelContext, addedChannels channels: [GroupChannel]) {
        self.channels = collection.channelList
        self.delegate?.groupChannelListUseCase(self, didUpdateChannels: self.channels)
    }
    
    func channelCollection(_ collection: GroupChannelCollection, context: ChannelContext, updatedChannels channels: [GroupChannel]) {
        self.channels = collection.channelList
        self.delegate?.groupChannelListUseCase(self, didUpdateChannels: self.channels)
    }
    
    func channelCollection(_ collection: GroupChannelCollection, context: ChannelContext, deletedChannelURLs: [String]) {
        self.channels = collection.channelList
        self.delegate?.groupChannelListUseCase(self, didUpdateChannels: self.channels)
    }
}
    
