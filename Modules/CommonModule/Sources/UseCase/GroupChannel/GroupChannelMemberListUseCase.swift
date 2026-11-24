//
//  GroupChannelMemberListUseCase.swift
//  CommonModule
//
//  Created by Ernest Hong on 2022/03/04.
//

import Foundation
import SendbirdChatSDK

public protocol GroupChannelMemberListUseCaseDelegate: AnyObject {
    func groupChannelMemberListUseCase(_ useCase: GroupChannelMemberListUseCase, didReceiveError error: SBError)
    func groupChannelMemberListUseCase(_ useCase: GroupChannelMemberListUseCase, didUpdateMembers members: [Member])
}

open class GroupChannelMemberListUseCase {
    
    public weak var delegate: GroupChannelMemberListUseCaseDelegate?
    
    public private(set) var members: [Member] = []
    
    private let channel: GroupChannel
    
    private lazy var memberListQuery = channel.createMemberListQuery()
    
    public init(channel: GroupChannel) {
        self.channel = channel
    }
    
    open func loadNextPage() {
        guard let memberListQuery = memberListQuery,
              memberListQuery.isLoading == false,
              memberListQuery.hasNext else { return }
        
        memberListQuery.loadNextPage { [weak self] members, error in
            // Ignore a page of a query replaced by `resetAndLoad()` in the meantime.
            guard let self = self, memberListQuery === self.memberListQuery else { return }
            
            if let error = error {
                self.delegate?.groupChannelMemberListUseCase(self, didReceiveError: error)
                return
            }
            
            self.members.append(contentsOf: members ?? [])
            self.delegate?.groupChannelMemberListUseCase(self, didUpdateMembers: self.members)
        }
    }
  
    open func resetAndLoad() {
        members = []
        memberListQuery = channel.createMemberListQuery()
        // Tell the delegate right away, so a table view never shows rows of the previous list.
        delegate?.groupChannelMemberListUseCase(self, didUpdateMembers: members)
        loadNextPage()
    }
}
