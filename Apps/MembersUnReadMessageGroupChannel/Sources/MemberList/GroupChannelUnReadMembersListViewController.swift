//
//  GroupChannelUnReadMembersListViewController.swift
//  MembersUnReadMessageGroupChannel
//
//  Created by Yogesh Veeraraj on 03.04.22.
//  Copyright © 2022 Sendbird. All rights reserved.
//

import UIKit
import CommonModule
import SendbirdChatSDK

class GroupChannelUnReadMembersListViewController: UITableViewController {
    
    private let channel: GroupChannel
    private let message: BaseMessage

    private lazy var useCase = MembersUnReadMessageUseCase(channel: channel)
    
    /// A snapshot of the members, taken when the screen loads. The SDK updates the read status in place,
    /// so the table keeps its own copy to stay consistent while it shows the rows.
    private var members: [Member] = []
        
    init(channel: GroupChannel, message: BaseMessage) {
        self.channel = channel
        self.message = message
        super.init(nibName: nil, bundle: nil)
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    override func viewDidLoad() {
        super.viewDidLoad()
        
        setupNavigation()
        tableView.register(BasicChannelMemberCell.self)
        members = useCase.getUnReadMembers(for: message)
    }
    
    private func setupNavigation() {
        title = "Message Info"
    }
    
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return members.count
    }
    
    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell: BasicChannelMemberCell = tableView.dequeueReusableCell(for: indexPath)
        cell.configure(with: members[indexPath.row])
        return cell
    }
    
    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        // Supergroup channels don't keep read receipts, so the SDK returns no members for them.
        if channel.isSuper { return "Read receipts aren't available in Supergroup channels" }
        return members.count == 0 ? "All members read the message" : "Unread By"
    }
    
}
