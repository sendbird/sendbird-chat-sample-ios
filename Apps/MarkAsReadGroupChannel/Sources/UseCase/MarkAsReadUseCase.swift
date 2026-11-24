//
//  MarkAsReadUseCase.swift
//  MarkAsReadGroupChannel
//
//  Created by Yogesh Veeraraj on 18.04.22.
//  Copyright © 2022 Sendbird. All rights reserved.
//

import Foundation
import SendbirdChatSDK

protocol MarkAsReadUseCaseDelegate: AnyObject {
    func markAsReadUseCaseUseCase(
        _ useCase: MarkAsReadUseCase,
        didMarkAsRead channel: GroupChannel,
        userIds: [String]
    )
    
    func markAsReadUseCaseUseCase(
        _ useCase: MarkAsReadUseCase,
        didUpdateFailed error: SBError
    )
}

class MarkAsReadUseCase: GroupChannelDelegate {
    private let channel: GroupChannel
    
    weak var delegate: MarkAsReadUseCaseDelegate?
    
    private let delegateIdentifier = UUID().uuidString
    
    /// When the last read request was sent. Marking as read on every message update would flood the server,
    /// so the use case sends at most one request per second, and sends a skipped one once the second is over.
    private var lastMarkAsReadDate: Date?
    private var isMarkAsReadScheduled = false

    init(channel: GroupChannel) {
        self.channel = channel
        subscribeToGroupChannelDelegate()
    }
    
    deinit {
        SendbirdChat.removeChannelDelegate(forIdentifier: delegateIdentifier)
    }
    
    private func subscribeToGroupChannelDelegate() {
        SendbirdChat.addChannelDelegate(self, identifier: delegateIdentifier)
    }

    /// Marks all messages of the channel as read. Call it when the user sees the messages:
    /// when the channel screen appears, when new messages arrive, and when the app returns to the foreground.
    func markAsRead() {
        if let lastMarkAsReadDate, Date().timeIntervalSince(lastMarkAsReadDate) < 1 {
            guard isMarkAsReadScheduled == false else { return }
            isMarkAsReadScheduled = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
                self?.isMarkAsReadScheduled = false
                self?.markAsRead()
            }
            return
        }
        lastMarkAsReadDate = Date()
        channel.markAsRead { [weak self] error in
            guard let error = error, let self = self else {
                return
            }
            self.delegate?.markAsReadUseCaseUseCase(self, didUpdateFailed: error)
        }
    }
    
    /// Called when members, including the current user, mark the channel as read.
    func channel(_ channel: GroupChannel, userDidMarkAsRead userIds: [String]) {
        guard self.channel.channelURL == channel.channelURL else { return }
        // The event also arrives for the current user's own `markAsRead()`. Report only the other members.
        let otherUserIds = userIds.filter { $0 != SendbirdChat.getCurrentUser()?.userId }
        guard otherUserIds.isEmpty == false else { return }
        delegate?.markAsReadUseCaseUseCase(self, didMarkAsRead: channel, userIds: otherUserIds)
    }
}
