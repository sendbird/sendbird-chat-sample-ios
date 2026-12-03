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
