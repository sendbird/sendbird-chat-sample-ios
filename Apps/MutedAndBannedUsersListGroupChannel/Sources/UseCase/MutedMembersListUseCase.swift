//
//  MutedMembersListUseCase.swift
//  MutedAndBannedUsersListGroupChannel
//
//  Created by Yogesh Veeraraj on 19.04.22.
//  Copyright © 2022 Sendbird. All rights reserved.
//

import Foundation
import SendbirdChatSDK

protocol MutedMembersListUseCaseDelegate: AnyObject {
    func groupChannelMutedMembersListUseCase(_ useCase: MutedMembersListUseCase, didReceiveError error: SBError)
    func groupChannelMutedMembersListUseCase(_ useCase: MutedMembersListUseCase, didUpdateMembers members: [User])
}

class MutedMembersListUseCase {
    
    weak var delegate: MutedMembersListUseCaseDelegate?
    
    private(set) var members: [User] = []
    
    private let channel: GroupChannel
    
    private lazy var membersListQuery: MutedUserListQuery? = {
        let query = channel.createMutedUserListQuery {
            $0.limit = 10
        }
        return query
    }()
    
    public init(channel: GroupChannel) {
        self.channel = channel
    }
    
    /// Loads the list again from the first page, for example after unmuting a user.
    func reload() {
        members = []
        membersListQuery = channel.createMutedUserListQuery {
            $0.limit = 10
        }
        loadNextPage()
    }
    
    func loadNextPage() {
        guard let membersListQuery = membersListQuery,
              membersListQuery.isLoading == false,
              membersListQuery.hasNext else { return }
        
        membersListQuery.loadNextPage { [weak self] users, error in
            // Ignores a page of a query replaced by `reload()` while it was loading.
            guard let self = self, membersListQuery === self.membersListQuery else { return }
            
            if let error = error {
                self.delegate?.groupChannelMutedMembersListUseCase(
                    self,
                    didReceiveError: error
                )
                return
            }
            
            self.members.append(contentsOf: users ?? [])
            self.delegate?.groupChannelMutedMembersListUseCase(
                self,
                didUpdateMembers: self.members
            )
        }
    }
    
}

