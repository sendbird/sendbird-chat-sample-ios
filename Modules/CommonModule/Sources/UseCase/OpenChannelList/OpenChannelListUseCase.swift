//
//  OpenChannelListUseCase.swift
//  CommonModule
//
//  Created by Ernest Hong on 2022/02/14.
//

import Foundation
import SendbirdChatSDK

public protocol OpenChannelListUseCaseDelegate: AnyObject {
    func openChannelListUseCase(_ openChannelListUseCase: OpenChannelListUseCase, didUpdateChannels channels: [OpenChannel])
    func openChannelListUseCase(_ openChannelListUseCase: OpenChannelListUseCase, didReceiveError error: SBError)
}

// MARK: - OpenChannelListUseCase

open class OpenChannelListUseCase: NSObject {
    
    public weak var delegate: OpenChannelListUseCaseDelegate?
    
    public var channels: [OpenChannel] = []
    
    private lazy var channelListQuery: OpenChannelListQuery = createOpenChannelListQuery()

    /// Lists only the channels whose name contains this text. Call `reloadChannels()` after changing it.
    public var channelNameFilter: String = ""
    
    public override init() {
        super.init()
        
        SendbirdChat.addChannelDelegate(self, identifier: self.description)
    }
    
    deinit {
        SendbirdChat.removeChannelDelegate(forIdentifier: description)
    }
    
    open func reloadChannels() {
        let query = createOpenChannelListQuery()
        channelListQuery = query
        query.loadNextPage { [weak self] channels, error in
            guard let self = self, query === self.channelListQuery else { return }
            
            if let error = error {
                self.delegate?.openChannelListUseCase(self, didReceiveError: error)
                return
            }
            
            guard let channels = channels else { return }
            self.channels = channels
            self.delegate?.openChannelListUseCase(self, didUpdateChannels: self.channels)
        }
    }
    
    open func loadNextPage() {
        guard channelListQuery.isLoading == false, channelListQuery.hasNext else { return }
        
        let query = channelListQuery
        query.loadNextPage { [weak self] channels, error in
            guard let self = self, query === self.channelListQuery else { return }
            
            if let error = error {
                self.delegate?.openChannelListUseCase(self, didReceiveError: error)
                return
            }

            guard let channels = channels else { return }
            self.channels.append(contentsOf: channels)
            self.delegate?.openChannelListUseCase(self, didUpdateChannels: self.channels)
        }
    }
        
    open func createOpenChannelListQuery() -> OpenChannelListQuery {
        let channelNameFilter = channelNameFilter
        let channelListQuery = OpenChannel.createOpenChannelListQuery {
            $0.limit = 20
            if channelNameFilter.isEmpty == false {
                $0.channelNameFilter = channelNameFilter
            }
        }
        return channelListQuery
    }
    
    open func enterChannel(_ channel: OpenChannel, completion: @escaping (Result<Void, SBError>) -> Void) {
        channel.enter { error in
            if let error = error {
                completion(.failure(error))
            } else {
                completion(.success(()))
            }
        }
    }
    
    open func exitChannel(_ channel: OpenChannel, completion: @escaping (Result<Void, SBError>) -> Void) {
        channel.exit { error in
            if let error = error {
                completion(.failure(error))
            } else {
                completion(.success(()))
            }
        }
    }

}

// MARK: - OpenChannelDelegate

/// `addChannelDelegate(_:identifier:)` registers a delegate only for the channel types whose delegate protocol it adopts.
extension OpenChannelListUseCase: OpenChannelDelegate {
    
    open func channelWasDeleted(_ channelURL: String, channelType: ChannelType) {
        guard channelType == .open else { return }
        
        self.channels = self.channels.filter {
            $0.channelURL != channelURL
        }
        
        self.delegate?.openChannelListUseCase(self, didUpdateChannels: self.channels)
    }
    
    open func channelWasChanged(_ sender: BaseChannel) {
        guard let changedOpenChannel = sender as? OpenChannel else { return }
        
        self.channels = self.channels.map { channel in
            channel.channelURL == changedOpenChannel.channelURL ? changedOpenChannel : channel
        }
        
        self.delegate?.openChannelListUseCase(self, didUpdateChannels: self.channels)
    }
        
}
