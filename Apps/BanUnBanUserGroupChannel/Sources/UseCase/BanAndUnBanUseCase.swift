//
//  BanAndUnBanUseCase.swift
//  BanUnBanUserGroupChannel
//
//  Created by Yogesh Veeraraj on 07.04.22.
//  Copyright © 2022 Sendbird. All rights reserved.
//

import Foundation
import SendbirdChatSDK

final class BanAndUnBanUseCase {
    private let channel: GroupChannel
    
    /// The users banned from the channel. A banned user is no longer a member of the channel.
    private(set) var bannedUsers: [RestrictedUser] = []
    
    init(channel: GroupChannel) {
        self.channel = channel
    }
    
    func ban(user: User, completion: @escaping(Result<Void, SBError>) -> Void) {
        channel.banUser(userId: user.userId, seconds: 120, description: nil, completionHandler: { error in
            guard let error = error else {
                completion(.success(()))
                return
            }
            completion(.failure(error))
        })
    }
    
    func unBan(user: User, completion: @escaping(Result<Void, SBError>) -> Void) {
        channel.unbanUser(userId: user.userId, completionHandler: { error in
            guard let error = error else {
                completion(.success(()))
                return
            }
            completion(.failure(error))
        })
    }
    
    /// Loads the first page of the banned users. Only operators can list them.
    func loadBannedUsers(completion: @escaping(Result<[RestrictedUser], SBError>) -> Void) {
        let query = channel.createBannedUserListQuery { $0.limit = 20 }
        query?.loadNextPage { [weak self] users, error in
            if let error = error {
                completion(.failure(error))
                return
            }
            self?.bannedUsers = users ?? []
            completion(.success(users ?? []))
        }
    }
}
