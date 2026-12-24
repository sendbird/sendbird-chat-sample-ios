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

class iOSTrueUseCase: NSObject {
    
    weak var delegate: iOSTrueUseCaseDelegate?
    
    private let channel: GroupChannel?
    
    /// The SDK clears the current user on disconnect.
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
        
    /// Reads this device's connection state. The delegate methods below report the changes.
    func checkUserConnectionStatus() {
        let isOnline = currentUserId != nil && SendbirdChat.getConnectState() == .open
        delegate?.userConnection(self, didUpdateUserStatus: isOnline)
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
