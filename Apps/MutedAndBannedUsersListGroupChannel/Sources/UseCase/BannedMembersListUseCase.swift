//
//  BannedMembersListUseCase.swift
//  MutedAndBannedUsersListGroupChannel
//
//  Created by Yogesh Veeraraj on 19.04.22.
//  Copyright © 2022 Sendbird. All rights reserved.
//

import Foundation
import SendbirdChatSDK

protocol BannedMembersListUseCaseDelegate: AnyObject {
    func groupChannelBannedMembersListUseCase(_ useCase: BannedMembersListUseCase, didReceiveError error: SBError)
    func groupChannelBannedMembersListUseCase(_ useCase: BannedMembersListUseCase, didUpdateMembers members: [User])
}

class BannedMembersListUseCase {
    
    weak var delegate: BannedMembersListUseCaseDelegate?
    
    private(set) var members: [User] = []
    
    private let channel: GroupChannel
    
    private lazy var membersListQuery: BannedUserListQuery? = {
        let query = channel.createBannedUserListQuery {
            $0.limit = 10
        }
        return query
    }()
    
    public init(channel: GroupChannel) {
        self.channel = channel
    }
    
    /// Loads the list again from the first page, for example after unbanning a user.
    func reload() {
        members = []
        membersListQuery = channel.createBannedUserListQuery {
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
                self.delegate?.groupChannelBannedMembersListUseCase(
                    self,
                    didReceiveError: error
                )
                return
            }
            
            self.members.append(contentsOf: users ?? [])
            self.delegate?.groupChannelBannedMembersListUseCase(
                self,
                didUpdateMembers: self.members
            )
        }
    }
    
}

