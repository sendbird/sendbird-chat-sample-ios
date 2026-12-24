//
//  EnvironmentUseCase.swift
//  CommonModule
//
//  Created by Ernest Hong on 2022/02/11.
//

import Foundation
import SendbirdChatSDK

public class EnvironmentUseCase {
    
    /// The test users that the samples offer when you create a channel or invite members.
    /// Replace them with the user IDs of test users in your own application. Never put an access token here.
    ///
    /// The samples do not request the application's user list, so **Allow retrieving user list** can stay off
    /// in the Sendbird Dashboard. In production, get the users that a user can chat with from your own server.
    public static let sampleUsers: [SampleUser] = [
        SampleUser(userId: "sample-alice"),
        SampleUser(userId: "sample-bob"),
    ]
    
    public enum ApplicationId {
        case sample
        case custom(String)
        
        var rawValue: String {
            switch self {
            case .sample:
                return "9636C4B7-4F4E-4024-A076-B531C21EF4AF"
            case .custom(let value):
                return value
            }
        }
    }
    
    public static func initializeSendbirdSDK(applicationId: ApplicationId) {
        // Covers every Sendbird SDK layer, including the auth SDK's connection layer.
        SendbirdLogger.setLevel(.error)

        let initParams = InitParams(
            applicationId: applicationId.rawValue,
            isLocalCachingEnabled: true,
            appVersion: "1.0.0"
        )
        SendbirdChat.initialize(params: initParams)
    }
    
}
