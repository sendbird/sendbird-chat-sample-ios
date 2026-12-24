//
//  SampleEnvironment.swift
//  SwiftUICommonModule
//

import Foundation
@preconcurrency import SendbirdChatSDK

public enum SampleEnvironment {

    /// Replace it with your own Application ID from the Sendbird Dashboard.
    public static let sampleApplicationId = "9636C4B7-4F4E-4024-A076-B531C21EF4AF"

    /// The test users that the samples offer when you create a channel or invite members.
    /// Replace them with the user IDs of test users in your own application. Never put an access token here.
    ///
    /// The samples do not request the application's user list, so **Allow retrieving user list** can stay off
    /// in the Sendbird Dashboard. In production, get the users that a user can chat with from your own server.
    public static let sampleUserIds = ["sample-alice", "sample-bob"]

    /// Call it once, before any other SDK call, typically in `App.init()`.
    @MainActor
    public static func initializeSendbirdChat(
        applicationId: String = sampleApplicationId,
        isLocalCachingEnabled: Bool = true,
        localCacheConfig: LocalCacheConfig? = nil
    ) {
        // Covers every Sendbird SDK layer, including the auth SDK's connection layer.
        SendbirdLogger.setLevel(.error)

        let params = InitParams(
            applicationId: applicationId,
            isLocalCachingEnabled: isLocalCachingEnabled,
            localCacheConfig: localCacheConfig,
            appVersion: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        )
        SendbirdChat.initialize(params: params)
    }
}
