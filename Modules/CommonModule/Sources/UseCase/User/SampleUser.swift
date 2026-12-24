//
//  SampleUser.swift
//  CommonModule
//

import Foundation
import SendbirdChatSDK

/// What the user views show. Both the SDK's `User` and the local `SampleUser` provide it.
public protocol UserProfileDisplayable {
    var userId: String { get }
    var nickname: String { get }
    var profileURL: String? { get }
}

extension User: UserProfileDisplayable { }

/// A test user in `EnvironmentUseCase.sampleUsers`.
public struct SampleUser: UserProfileDisplayable, Hashable {

    public let userId: String
    public let nickname: String
    public var profileURL: String? { nil }

    public init(userId: String, nickname: String? = nil) {
        self.userId = userId
        self.nickname = nickname ?? userId
    }

}
