//
//  GroupChannelMemberCell.swift
//  BanUnBanUserGroupChannel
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
        didUpdateUser: User
    )
    
    func groupChannelMemberCell(
        cell: GroupChannelMemberCell,
        didReceiveError error: Error
    )
}

class GroupChannelMemberCell: BasicChannelMemberCell {
    
    private var useCase: BanAndUnBanUseCase?
    private var user: User?
    private var isBanned = false
    
    public weak var delegate: GroupChannelMemberCellDelegate?
    
    private lazy var banUnbanButton: UIButton = {
        let button = UIButton(type: .system)
        button.addTarget(self, action: #selector(banUnbanAction), for: .touchUpInside)
        return button
    }()
    
    override func prepareForReuse() {
        super.prepareForReuse()
        useCase = nil
        user = nil
        isBanned = false
        banUnbanButton.isEnabled = true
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
        contentStackView.addArrangedSubview(banUnbanButton)
    }
    
    /// Shows a member with a Ban button, or a banned user with an Unban button.
    func update(user: User, isBanned: Bool, useCase: BanAndUnBanUseCase) {
        self.useCase = useCase
        self.user = user
        self.isBanned = isBanned
        configure(with: user)
        let buttonTitle = isBanned ? "Unban" : "Ban"
        banUnbanButton.setTitle(buttonTitle, for: .normal)
    }
    
    @objc func banUnbanAction() {
        guard let useCase = useCase, let user = user else {
            return
        }
        // Prevents a second request while the first one is in flight.
        banUnbanButton.isEnabled = false
        
        if isBanned {
            useCase.unBan(user: user) { [weak self] result in
                self?.handle(result: result, user: user)
            }
        } else {
            useCase.ban(user: user) { [weak self] result in
                self?.handle(result: result, user: user)
            }
        }
    }
    
    private func handle(result: Result<Void, SBError>, user: User) {
        banUnbanButton.isEnabled = true
        switch result {
        case .success():
            delegate?.groupChannelMemberCell(cell: self, didUpdateUser: user)
        case .failure(let error):
            delegate?.groupChannelMemberCell(cell: self, didReceiveError: error)
        }
    }
    
}
