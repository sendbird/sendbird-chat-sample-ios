//
//  MentionedUserMessageCell.swift
//  MentionUsersInMessageOpenChannel
//
//  Created by Yogesh Veeraraj on 07.05.22.
//  Copyright © 2022 Sendbird. All rights reserved.
//

import UIKit
import CommonModule
import SendbirdChatSDK

class MentionedUserMessageCell: BasicMessageCell {
    
    lazy var usersLabel: UILabel = {
        let usersLabel: UILabel = UILabel()
        usersLabel.translatesAutoresizingMaskIntoConstraints = false
        usersLabel.font = .systemFont(ofSize: 12)
        usersLabel.textAlignment = .right
        usersLabel.textColor = .systemBlue
        usersLabel.accessibilityIdentifier = "mentionedUsers"
        return usersLabel
    }()
    
    public override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        setupViews()
    }
    
    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupViews()
    }
    
    private func setupViews() {
        contentStackView.addArrangedSubview(usersLabel)
    }
    
    func updateMessageDetails(
        with message: BaseMessage
    ) {
        configure(with: message)
        // Users without a nickname show their user ID.
        let userNames: [String] = message.mentionedUsers.map {
            $0.nickname.isEmpty ? $0.userId : $0.nickname
        }
        usersLabel.text = userNames.joined(separator: ",")
    }
}
