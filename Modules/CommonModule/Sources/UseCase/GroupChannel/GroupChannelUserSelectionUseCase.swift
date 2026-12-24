//
//  GroupChannelUserSelectionUseCase.swift
//  CommonModule
//
//  Created by Ernest Hong on 2022/02/10.
//

import Foundation
import SendbirdChatSDK

public protocol GroupChannelUserSelectionUseCaseDelegate: AnyObject {
    func userSelectionUseCase(_ userSelectionUseCase: GroupChannelUserSelectionUseCase, didUpdateUsers users: [SampleUser])
    func userSelectionUseCase(_ userSelectionUseCase: GroupChannelUserSelectionUseCase, didUpdateSelectedUsers selectedUsers: [SampleUser])
}

// MARK: - UserSelectionUseCase

/// Offers the test users in `EnvironmentUseCase.sampleUsers`, without the current user and the channel's members.
open class GroupChannelUserSelectionUseCase {
    
    public weak var delegate: GroupChannelUserSelectionUseCaseDelegate?
    
    public private(set) var users: [SampleUser] = []
    
    public private(set) var selectedUsers: Set<SampleUser> = []
    
    private let channel: GroupChannel?

    /// Call `reloadUsers()` after changing it.
    public var nicknamePrefix: String = ""
    
    public init(channel: GroupChannel?) {
        self.channel = channel
    }
        
    open func reloadUsers() {
        users = filterUsers(EnvironmentUseCase.sampleUsers)
        delegate?.userSelectionUseCase(self, didUpdateUsers: users)
            }
            
    public func toggleSelectUser(_ user: SampleUser) {
        if isSelectedUser(user) {
            selectedUsers.remove(user)
        } else {
            selectedUsers.insert(user)
        }
        
        delegate?.userSelectionUseCase(self, didUpdateSelectedUsers: Array(selectedUsers))
    }
    
    public func isSelectedUser(_ user: SampleUser) -> Bool {
        selectedUsers.contains(user)
    }
    
    private func filterUsers(_ users: [SampleUser]) -> [SampleUser] {
        let currentUser = SendbirdChat.getCurrentUser()

        return users.filter {
            $0.userId != currentUser?.userId
            && hasMember(ofUserId: $0.userId) == false
            && (nicknamePrefix.isEmpty || $0.nickname.lowercased().hasPrefix(nicknamePrefix.lowercased()))
        }
    }
    
    private func hasMember(ofUserId userId: String) -> Bool {
        guard let channel = channel else {
            return false
        }

        return channel.hasMember(userId)
    }
    
}
