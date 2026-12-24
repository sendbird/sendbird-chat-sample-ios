//
//  CreateGroupChannelUseCase.swift
//  CommonModule
//
//  Created by Ernest Hong on 2022/02/10.
//

import UIKit
import SendbirdChatSDK

open class CreateGroupChannelUseCase {
    
    private let users: [SampleUser]
    
    public init(users: [SampleUser]) {
        self.users = users
    }
    
    open func createGroupChannel(channelName: String?, imageData: Data?, completion: @escaping (Result<GroupChannel, SBError>) -> Void) {
        let params = GroupChannelCreateParams()
        
        params.coverImage = imageData
        params.addUserIds(users.map(\.userId))
        params.name = channelName
        
        if let operatorUserId = SendbirdChat.getCurrentUser()?.userId {
            params.operatorUserIds = [operatorUserId]
        }
        
        GroupChannel.createChannel(params: params) { channel, error in
            if let error = error {
                completion(.failure(error))
                return
            }
            
            guard let channel = channel else { return }
            
            completion(.success(channel))
        }
    }
    
}
