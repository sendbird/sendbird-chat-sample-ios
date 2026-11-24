//
//  GroupChannelMutedMemberListViewController.swift
//  MutedAndBannedUsersListGroupChannel
//
//  Created by Yogesh Veeraraj on 19.04.22.
//  Copyright © 2022 Sendbird. All rights reserved.
//

import UIKit
import CommonModule
import SendbirdChatSDK

class GroupChannelMutedMemberListViewController: UITableViewController {
    
    private let channel: GroupChannel
    
    private lazy var useCase: MutedMembersListUseCase = {
        let useCase = MutedMembersListUseCase(channel: channel)
        useCase.delegate = self
        return useCase
    }()
    
    private lazy var restrictUserUseCase = RestrictUserUseCase(channel: channel)
    
    init(channel: GroupChannel) {
        self.channel = channel
        super.init(nibName: nil, bundle: nil)
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.register(BasicChannelMemberCell.self)
        setupNavigation()
        useCase.loadNextPage()
    }
    
    private func setupNavigation() {
        title = "Muted User List"
    }
    
}

extension GroupChannelMutedMemberListViewController {
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        useCase.members.count
    }
    
    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell: BasicChannelMemberCell = tableView.dequeueReusableCell(for: indexPath)
        cell.configure(with: useCase.members[indexPath.row])
        return cell
    }
    
    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        return useCase.members.count == 0 ? "No Muted Members" : "Muted Members"
    }
    
}

// MARK: - UITableViewDelegate

extension GroupChannelMutedMemberListViewController {
    /// Unmutes the user, then loads the list again.
    override func tableView(_ tableView: UITableView, trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath) -> UISwipeActionsConfiguration? {
        let user = useCase.members[indexPath.row]
        let unmuteAction = UIContextualAction(style: .normal, title: "Unmute") { [weak self] _, _, completion in
            self?.restrictUserUseCase.unmute(user: user) { result in
                self?.handle(result, completion: completion)
            }
        }
        return UISwipeActionsConfiguration(actions: [unmuteAction])
    }
    
    private func handle(_ result: Result<Void, SBError>, completion: (Bool) -> Void) {
        switch result {
        case .success:
            completion(true)
            useCase.reload()
            tableView.reloadData()
        case .failure(let error):
            completion(false)
            presentAlert(error: error)
        }
    }
    
    override func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        if scrollView.contentOffset.y >= (scrollView.contentSize.height - scrollView.frame.size.height) {
            useCase.loadNextPage()
        }
    }
}

// MARK: - MutedMembersListUseCaseDelegate

extension GroupChannelMutedMemberListViewController: MutedMembersListUseCaseDelegate {
    
    func groupChannelMutedMembersListUseCase(_ useCase: MutedMembersListUseCase, didReceiveError error: SBError) {
        presentAlert(error: error)
    }
    
    func groupChannelMutedMembersListUseCase(_ useCase: MutedMembersListUseCase, didUpdateMembers members: [User]) {
        tableView.reloadData()
    }
}
