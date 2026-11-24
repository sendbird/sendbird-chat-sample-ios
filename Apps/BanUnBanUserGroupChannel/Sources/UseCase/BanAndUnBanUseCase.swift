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
    
    /// A banned user is no longer a member of the channel.
    private(set) var bannedUsers: [RestrictedUser] = []
    
    private var query: BannedUserListQuery?
    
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
    
    /// Only operators can list the banned users.
    /// Loads every page and replaces `bannedUsers` once, when the last page arrives.
    func loadBannedUsers(completion: @escaping(Result<[RestrictedUser], SBError>) -> Void) {
        guard let query = channel.createBannedUserListQuery(paramsBuilder: { $0.limit = 20 }) else { return }
        self.query = query
        loadNextPage(of: query, loadedUsers: [], completion: completion)
    }
    
    private func loadNextPage(of query: BannedUserListQuery, loadedUsers: [RestrictedUser], completion: @escaping(Result<[RestrictedUser], SBError>) -> Void) {
        query.loadNextPage { [weak self] users, error in
            // A newer `loadBannedUsers` call replaced this query.
            guard let self, query === self.query else { return }
            if let error = error {
                completion(.failure(error))
                return
            }
            let loadedUsers = loadedUsers + (users ?? [])
            if query.hasNext {
                self.loadNextPage(of: query, loadedUsers: loadedUsers, completion: completion)
                return
            }
            self.bannedUsers = loadedUsers
            completion(.success(loadedUsers))
        }
    }
}
