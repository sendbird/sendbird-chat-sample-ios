//
//  GroupChannelMemberListViewController.swift
//  BasicGroupChannel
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
    
    private lazy var addRemoveOperatorUseCase = AddRemoveOperatorUseCase(channel: channel)
    
    private lazy var tableView: UITableView = {
        let tableView = UITableView(frame: .zero, style: .plain)
        tableView.register(GroupChannelMemberCell.self)
        tableView.register(BasicChannelMemberCell.self)
        tableView.delegate = self
        tableView.dataSource = self
        return tableView
    }()
    
    private lazy var delegateIdentifier = "\(Self.self).\(channel.channelURL)"
    
    init(channel: GroupChannel) {
        self.channel = channel
        super.init(nibName: nil, bundle: nil)
    }
    
    deinit {
        SendbirdChat.removeChannelDelegate(forIdentifier: delegateIdentifier)
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    override func viewDidLoad() {
        super.viewDidLoad()
        
        setupNavigation()
        setupTableView()
        useCase.loadNextPage()
        // On operator updates, also by other operators, the SDK updates only `channel.members`,
        // not the members loaded by the query, so the list loads them again.
        SendbirdChat.addChannelDelegate(self, identifier: delegateIdentifier)
    }
    
    /// Loads the members again with their current roles.
    private func reloadMembers() {
        useCase.resetAndLoad()
        // `resetAndLoad()` empties the members, so the table must not show the old rows.
        tableView.reloadData()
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
        if channel.myRole == .operator {
            let cell: GroupChannelMemberCell = tableView.dequeueReusableCell(for: indexPath)
            cell.update(member: useCase.members[indexPath.row], useCase: addRemoveOperatorUseCase)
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
    func groupChannelMemberCell(cell: GroupChannelMemberCell, didUpdateOperators: [Member]) {
        reloadMembers()
        presentAlert(title: "Operators", message: "Add/Remove Operators successful", closeHandler: nil)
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

// MARK: - GroupChannelDelegate

extension GroupMemberListViewController: GroupChannelDelegate {
    func channelDidUpdateOperators(_ channel: BaseChannel) {
        guard channel.channelURL == self.channel.channelURL else { return }
        reloadMembers()
    }
}
