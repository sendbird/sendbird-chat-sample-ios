//
//  GroupChannelMemberCell.swift
//  MuteAndUnMuteUsersGroupChannel
//
//  Created by Yogesh Veeraraj on 07.04.22.
//  Copyright © 2022 Sendbird. All rights reserved.
//

import UIKit
import CommonModule
import SendbirdChatSDK

protocol GroupChannelMemberCellDelegate: AnyObject {
    func groupChannelMemberCell(
        cell: GroupChannelMemberCell,
        didUpdateMember: Member
    )
    
    func groupChannelMemberCell(
        cell: GroupChannelMemberCell,
        didReceiveError error: Error
    )
}

class GroupChannelMemberCell: BasicChannelMemberCell {
    
    private var useCase: MuteAndUnmuteUseCase?
    private var member: Member?
    
    public weak var delegate: GroupChannelMemberCellDelegate?
    
    private lazy var muteButton: UIButton = {
        let button = UIButton(type: .system)
        button.addTarget(self, action: #selector(muteAction), for: .touchUpInside)
        return button
    }()
    
    override func prepareForReuse() {
        super.prepareForReuse()
        useCase = nil
        member = nil
        muteButton.isEnabled = true
    }
    
    public override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        setupViews()
    }
    
    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupViews()
    }
    
    private func setupViews() {
        let emptyView = UIView()
        emptyView.translatesAutoresizingMaskIntoConstraints = false
        contentStackView.addArrangedSubview(emptyView)
        contentStackView.addArrangedSubview(muteButton)
    }
    
    func update(member: Member, useCase: MuteAndUnmuteUseCase) {
        self.useCase = useCase
        self.member = member
        configure(with: member)
        let buttonTitle = useCase.isMuted(user: member) ? "Unmute" : "Mute"
        muteButton.setTitle(buttonTitle, for: .normal)
    }
    
    @objc func muteAction() {
        guard let useCase = useCase, let member = member else {
            return
        }
        // Prevents a second request while the first one is in flight.
        muteButton.isEnabled = false
        
        if useCase.isMuted(user: member) {
            useCase.unmute(user: member) { [weak self] result in
                self?.handle(result: result, member: member)
            }
        } else {
            useCase.mute(user: member) { [weak self] result in
                self?.handle(result: result, member: member)
            }
        }
    }
    
    private func handle(result: Result<Void, SBError>, member: Member) {
        muteButton.isEnabled = true
        switch result {
        case .success():
            delegate?.groupChannelMemberCell(cell: self, didUpdateMember: member)
        case .failure(let error):
            delegate?.groupChannelMemberCell(cell: self, didReceiveError: error)
            
        }
    }
    
}
