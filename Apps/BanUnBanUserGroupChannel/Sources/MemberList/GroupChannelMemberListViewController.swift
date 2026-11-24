//
//  GroupChannelMemberListViewController.swift
//  BanUnBanUserGroupChannel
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
    
    private lazy var banUnBanUseCase = BanAndUnBanUseCase(channel: channel)
    
    private lazy var tableView: UITableView = {
        let tableView = UITableView(frame: .zero, style: .plain)
        tableView.register(GroupChannelMemberCell.self)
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
        loadBannedUsers()
    }
    
    /// Banned users are no longer members, so operators see them in a separate section to unban them.
    private func loadBannedUsers() {
        guard channel.myRole == .operator else { return }
        banUnBanUseCase.loadBannedUsers { [weak self] result in
            switch result {
            case .success:
                self?.tableView.reloadData()
            case .failure(let error):
                self?.presentAlert(error: error)
            }
        }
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
    private enum Section: Int {
        case members
        case bannedUsers
    }
    
    func numberOfSections(in tableView: UITableView) -> Int {
        channel.myRole == .operator ? 2 : 1
    }
    
    func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        guard channel.myRole == .operator else { return nil }
        return Section(rawValue: section) == .bannedUsers ? "Banned Users" : "Members"
    }
    
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        Section(rawValue: section) == .bannedUsers ? banUnBanUseCase.bannedUsers.count : useCase.members.count
    }
    
    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let isMyRow = Section(rawValue: indexPath.section) == .members
            && useCase.members[indexPath.row].userId == SendbirdChat.getCurrentUser()?.userId
        // Operators can ban the other members, not themselves.
        if channel.myRole == .operator, isMyRow == false {
            let cell: GroupChannelMemberCell = tableView.dequeueReusableCell(for: indexPath)
            if Section(rawValue: indexPath.section) == .bannedUsers {
                cell.update(user: banUnBanUseCase.bannedUsers[indexPath.row], isBanned: true, useCase: banUnBanUseCase)
            } else {
                cell.update(user: useCase.members[indexPath.row], isBanned: false, useCase: banUnBanUseCase)
            }
            cell.delegate = self
            return cell
        } else {
            let cell: BasicChannelMemberCell = tableView.dequeueReusableCell(for: indexPath)
            cell.configure(with: useCase.members[indexPath.row])
            return cell
        }
    }

}

// MARK: - UITableViewDelegate

extension GroupMemberListViewController: UITableViewDelegate {
    
    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        if scrollView.contentOffset.y >= (scrollView.contentSize.height - scrollView.frame.size.height) {
            useCase.loadNextPage()
        }
    }
}

// MARK: - GroupChannelMemberCellDelegate

extension GroupMemberListViewController: GroupChannelMemberCellDelegate {
    func groupChannelMemberCell(cell: GroupChannelMemberCell, didUpdateUser: User) {
        useCase.resetAndLoad()
        // `resetAndLoad()` empties the members, so the table must not show the old rows.
        tableView.reloadData()
        loadBannedUsers()
        presentAlert(title: "User", message: "Ban/UnBan successful", closeHandler: nil)
    }
    
    func groupChannelMemberCell(cell: GroupChannelMemberCell, didReceiveError error: Error) {
        presentAlert(error: error)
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
