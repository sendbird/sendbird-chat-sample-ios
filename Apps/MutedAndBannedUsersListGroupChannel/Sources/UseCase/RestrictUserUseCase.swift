//
//  RestrictUserUseCase.swift
//  MutedAndBannedUsersListGroupChannel
//
//  Copyright © 2022 Sendbird. All rights reserved.
//

import Foundation
import SendbirdChatSDK

/// Mutes and bans users so the muted and banned user lists have users to show, and lifts the restrictions.
final class RestrictUserUseCase {
    
    /// How long a mute or a ban lasts, in seconds.
    private let restrictionSeconds = 600
    
    private let channel: GroupChannel
    
    init(channel: GroupChannel) {
        self.channel = channel
    }
    
    func mute(user: User, completion: @escaping (Result<Void, SBError>) -> Void) {
        channel.muteUser(userId: user.userId, seconds: restrictionSeconds, description: "Muted in the sample") { error in
            completion(error.map { .failure($0) } ?? .success(()))
        }
    }
    
    func unmute(user: User, completion: @escaping (Result<Void, SBError>) -> Void) {
        channel.unmuteUser(userId: user.userId) { error in
            completion(error.map { .failure($0) } ?? .success(()))
        }
    }
    
    func ban(user: User, completion: @escaping (Result<Void, SBError>) -> Void) {
        channel.banUser(userId: user.userId, seconds: restrictionSeconds, description: "Banned in the sample") { error in
            completion(error.map { .failure($0) } ?? .success(()))
        }
    }
    
    func unban(user: User, completion: @escaping (Result<Void, SBError>) -> Void) {
        channel.unbanUser(userId: user.userId) { error in
            completion(error.map { .failure($0) } ?? .success(()))
        }
    }
    
}
