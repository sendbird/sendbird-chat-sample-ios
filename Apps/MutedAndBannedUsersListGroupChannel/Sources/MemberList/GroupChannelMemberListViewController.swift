//
//  GroupChannelMemberListViewController.swift
//  MutedAndBannedUsersListGroupChannel
//
//  Created by Ernest Hong on 2022/03/04.
//

import UIKit
import CommonModule
import SendbirdChatSDK

class GroupMemberListViewController: UIViewController {

    private let channel: GroupChannel

    private lazy var useCase: GroupChannelMemberListUseCase = {
        let useCase = GroupChannelMemberListUseCase(channel: channel)
        useCase.delegate = self
        return useCase
    }()
    
    private lazy var restrictUserUseCase = RestrictUserUseCase(channel: channel)
    
    private lazy var tableView: UITableView = {
        let tableView = UITableView(frame: .zero, style: .plain)
        tableView.register(BasicChannelMemberCell.self)
        tableView.delegate = self
        tableView.dataSource = self
        return tableView
    }()
    
    init(channel: GroupChannel) {
        self.channel = channel
        super.init(nibName: nil, bundle: nil)
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    override func viewDidLoad() {
        super.viewDidLoad()
        
        setupNavigation()
        setupTableView()
        useCase.loadNextPage()
    }
    
    private func setupNavigation() {
        title = "Member List"
    }
    
    private func setupTableView() {
        view.addSubview(tableView)
        tableView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
        ])
    }

}

// MARK: - UITableViewDataSource

extension GroupMemberListViewController: UITableViewDataSource {
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        useCase.members.count
    }
    
    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell: BasicChannelMemberCell = tableView.dequeueReusableCell(for: indexPath)
        cell.configure(with: useCase.members[indexPath.row])
        return cell
    }

}

// MARK: - UITableViewDelegate

extension GroupMemberListViewController: UITableViewDelegate {
    
    /// Operators can mute or ban the other members. The muted and banned users are listed in the channel settings.
    func tableView(_ tableView: UITableView, trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath) -> UISwipeActionsConfiguration? {
        let member = useCase.members[indexPath.row]
        guard channel.myRole == .operator, member.userId != SendbirdChat.getCurrentUser()?.userId else { return nil }
        
        let muteAction = UIContextualAction(style: .normal, title: "Mute") { [weak self] _, _, completion in
            self?.restrictUserUseCase.mute(user: member) { result in
                self?.handle(result, successMessage: "\(member.nickname) is muted.", completion: completion)
            }
        }
        
        let banAction = UIContextualAction(style: .destructive, title: "Ban") { [weak self] _, _, completion in
            self?.restrictUserUseCase.ban(user: member) { result in
                self?.handle(result, successMessage: "\(member.nickname) is banned.", completion: completion)
            }
        }
        
        return UISwipeActionsConfiguration(actions: member.isMuted ? [banAction] : [banAction, muteAction])
    }
    
    private func handle(_ result: Result<Void, SBError>, successMessage: String, completion: (Bool) -> Void) {
        switch result {
        case .success:
            completion(true)
            useCase.resetAndLoad()
            // `resetAndLoad()` empties the members, so the table must not show the old rows.
            tableView.reloadData()
            presentAlert(title: "Success", message: successMessage)
        case .failure(let error):
            completion(false)
            presentAlert(error: error)
        }
    }
    
    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        if scrollView.contentOffset.y >= (scrollView.contentSize.height - scrollView.frame.size.height) {
            useCase.loadNextPage()
        }
    }
}

// MARK: - GroupChannelMemberListUseCaseDelegate

extension GroupMemberListViewController: GroupChannelMemberListUseCaseDelegate {
    func groupChannelMemberListUseCase(_ useCase: GroupChannelMemberListUseCase, didReceiveError error: SBError) {
        presentAlert(error: error)
    }
    
    func groupChannelMemberListUseCase(_ useCase: GroupChannelMemberListUseCase, didUpdateMembers members: [Member]) {
        tableView.reloadData()
    }
}
