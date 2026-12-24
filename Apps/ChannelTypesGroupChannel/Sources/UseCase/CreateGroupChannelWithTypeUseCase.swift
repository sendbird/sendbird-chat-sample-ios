//
//  CreateGroupChannelWithTypeUseCase.swift
//  ChannelTypesGroupChannel
//
//  Created by Yogesh Veeraraj on 04.05.22.
//  Copyright © 2022 Sendbird. All rights reserved.
//

import Foundation
import CommonModule
import SendbirdChatSDK

class CreateGroupChannelWithTypeUseCase {
    
    private let users: [SampleUser]
    
    init(users: [SampleUser]) {
        self.users = users
    }
    
    func createGroupChannel(channelName: String?, channelType: ChannelType, imageData: Data?, completion: @escaping (Result<GroupChannel, SBError>) -> Void) {
        let params = GroupChannelCreateParams()
        
        params.coverImage = imageData
        params.addUserIds(users.map(\.userId))
        params.name = channelName
        
        switch channelType {
        case .publicGroup:
            params.isPublic = true
        case .privateGroup:
            params.isPublic = false
        case .superGroup:
            params.isSuper = true
        }
        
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
