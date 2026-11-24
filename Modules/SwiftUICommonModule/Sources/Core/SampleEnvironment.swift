//
//  SampleEnvironment.swift
//  SwiftUICommonModule
//

import Foundation
@preconcurrency import SendbirdChatSDK

/// Initializes the Sendbird Chat SDK for the SwiftUI samples.
public enum SampleEnvironment {

    /// The Application ID of the public sample application.
    /// Replace it with your own Application ID from the Sendbird Dashboard.
    public static let sampleApplicationId = "DE295D7F-DCE0-4D86-8F22-D551FD00ADCC"

    /// Initializes the SDK. Call it once, before any other SDK call, typically in `App.init()`.
    ///
    /// - Parameters:
    ///   - applicationId: Your Application ID.
    ///   - isLocalCachingEnabled: Whether the SDK keeps channels and messages in a local cache.
    @MainActor
    public static func initializeSendbirdChat(
        applicationId: String = sampleApplicationId,
        isLocalCachingEnabled: Bool = true
    ) {
        // Logs errors of every Sendbird SDK layer, including the connection layer of the auth SDK.
        SendbirdLogger.setLevel(.error)

        let params = InitParams(
            applicationId: applicationId,
            isLocalCachingEnabled: isLocalCachingEnabled,
            appVersion: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        )
        SendbirdChat.initialize(params: params)
    }
}
