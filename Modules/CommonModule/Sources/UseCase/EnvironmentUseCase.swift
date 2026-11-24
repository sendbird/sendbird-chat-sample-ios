//
//  EnvironmentUseCase.swift
//  CommonModule
//
//  Created by Ernest Hong on 2022/02/11.
//

import Foundation
import SendbirdChatSDK

public class EnvironmentUseCase {
    
    public enum ApplicationId {
        case sample
        case custom(String)
        
        var rawValue: String {
            switch self {
            case .sample:
                return "DE295D7F-DCE0-4D86-8F22-D551FD00ADCC"
            case .custom(let value):
                return value
            }
        }
    }
    
    public static func initializeSendbirdSDK(applicationId: ApplicationId) {
        // Logs errors of every Sendbird SDK layer, including the connection layer of the auth SDK.
        SendbirdLogger.setLevel(.error)

        let initParams = InitParams(
            applicationId: applicationId.rawValue,
            isLocalCachingEnabled: true,
            appVersion: "1.0.0"
        )
        SendbirdChat.initialize(params: initParams)
    }
    
}
