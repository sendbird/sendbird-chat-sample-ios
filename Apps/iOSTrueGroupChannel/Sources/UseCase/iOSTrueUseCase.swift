//
//  iOSTrueUseCase.swift
//  iOSTrueGroupChannel
//
//  Created by Yogesh Veeraraj on 25.04.22.
//  Copyright © 2022 Sendbird. All rights reserved.
//

import Foundation
import SendbirdChatSDK

protocol iOSTrueUseCaseDelegate: AnyObject {
    func userConnection(_ useCase: iOSTrueUseCase, didUpdateUserStatus isOnline: Bool)
}

// MARK: - iOSTrueUseCase

/// Checks whether the current user is online, and follows the connection events of the current user.
class iOSTrueUseCase: NSObject {
    
    weak var delegate: iOSTrueUseCaseDelegate?
    
    private let channel: GroupChannel?
    
    private var userListQuery: ApplicationUserListQuery?
    
    /// The ID of the user connected when the use case was created. The SDK clears the current user on disconnect.
    private let currentUserId: String?
    
    private let delegateIdentifier = UUID().uuidString
    
    init(channel: GroupChannel?) {
        self.channel = channel
        self.currentUserId = SendbirdChat.getCurrentUser()?.userId
        super.init()
        SendbirdChat.addConnectionDelegate(self as ConnectionDelegate, identifier: delegateIdentifier)
    }
    
    deinit {
        SendbirdChat.removeConnectionDelegate(forIdentifier: delegateIdentifier)
    }
        
    /// Asks the server whether the current user is online. The application user list needs
    /// "Allow retrieving user list" in the Sendbird Dashboard. When the request fails, for example without
    /// a network connection, this device's connection state answers instead.
    func checkUserConnectionStatus() {
        guard let currentUserId else {
            delegate?.userConnection(self, didUpdateUserStatus: false)
            return
        }
        userListQuery = createApplicationUserListQuery(userId: currentUserId)
        
        guard let userListQuery = userListQuery, userListQuery.hasNext else { return }
        
        userListQuery.loadNextPage { [weak self] users, error in
            guard let self = self else { return }
            guard error == nil, let user = users?.first else {
                self.delegate?.userConnection(self, didUpdateUserStatus: SendbirdChat.getConnectState() == .open)
                return
            }
            
            self.delegate?.userConnection(self, didUpdateUserStatus: user.connectionStatus == .online)
        }
    }
        
    private func createApplicationUserListQuery(userId: String) -> ApplicationUserListQuery {
        SendbirdChat.createApplicationUserListQuery {
            $0.userIdsFilter = [userId]
        }
    }
}

extension iOSTrueUseCase: ConnectionDelegate {
    
    /// Called when the current user connects with `SendbirdChat.connect(userId:)`, not on reconnection.
    func didConnect(userId: String) {
        if userId == currentUserId {
            self.delegate?.userConnection(self, didUpdateUserStatus: true)
        }
    }
    
    /// Called when the current user disconnects with `SendbirdChat.disconnect()`, not when the network drops.
    func didDisconnect(userId: String) {
        if userId == currentUserId {
            self.delegate?.userConnection(self, didUpdateUserStatus: false)
        }
    }
    
    /// Called when the connection drops, for example without a network, and the SDK starts reconnecting.
    func didStartReconnection() {
        delegate?.userConnection(self, didUpdateUserStatus: false)
    }
    
    func didSucceedReconnection() {
        delegate?.userConnection(self, didUpdateUserStatus: true)
    }
    
    func didFailReconnection() {
        delegate?.userConnection(self, didUpdateUserStatus: false)
    }
}
