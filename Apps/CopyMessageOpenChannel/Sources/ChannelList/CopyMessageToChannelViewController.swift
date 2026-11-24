//
//  OpenChannelSelectionViewController.swift
//  CopyMessageOpenChannel
//
//  Created by Yogesh Veeraraj on 28.04.22.
//  Copyright © 2022 Sendbird. All rights reserved.
//

import UIKit
import CommonModule
import SendbirdChatSDK

protocol CopyMessageToChannelViewControllerDelegate: AnyObject {
    func didSelect(channel: OpenChannel, forMessage message: BaseMessage)
}

final class CopyMessageToChannelViewController: UIViewController {
    
    private lazy var tableView: UITableView = {
        let tableView: UITableView = UITableView(frame: .zero, style: .plain)
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "OpenChannelListCell")
        
        let refreshControl = UIRefreshControl()
        refreshControl.addTarget(self, action: #selector(refreshTableView), for: .valueChanged)
        tableView.refreshControl = refreshControl
        
        return tableView
    }()
    
    private lazy var searchBar: UISearchBar = {
        let searchBar = UISearchBar()
        searchBar.placeholder = "Search by channel name"
        searchBar.delegate = self
        searchBar.sizeToFit()
        return searchBar
    }()

    private var pendingSearch: DispatchWorkItem?

    weak var delegate: CopyMessageToChannelViewControllerDelegate?
    
    private let message: BaseMessage
        
    private lazy var useCase: OpenChannelListUseCase = {
        let useCase = OpenChannelListUseCase()
        useCase.delegate = self
        return useCase
    }()
    
    /// The channels to copy to. The SDK doesn't report the user's own new messages back to the device
    /// that sent them, so a copy into the current channel would not show up there: the list leaves it out.
    private var targetChannels: [OpenChannel] {
        useCase.channels.filter { $0.channelURL != message.channelURL }
    }

    init(with message: BaseMessage) {
        self.message = message
        super.init(nibName: nil, bundle: nil)
        title = "Choose Channel"
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    override func viewDidLoad() {
        super.viewDidLoad()
        
        view.backgroundColor = .systemBackground
        
        view.addSubview(tableView)
        tableView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor)
        ])
        tableView.tableHeaderView = searchBar
        
        useCase.reloadChannels()
    }
        
    @objc private func refreshTableView() {
        useCase.reloadChannels()
    }
}

// MARK: - UITableViewDataSource

extension CopyMessageToChannelViewController: UITableViewDataSource {
    
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        targetChannels.count
    }
    
    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "OpenChannelListCell", for: indexPath)
        let channel = targetChannels[indexPath.row]
        
        var content = cell.defaultContentConfiguration()
        content.text = channel.name
        cell.contentConfiguration = content
        
        cell.accessoryType = .disclosureIndicator
        
        return cell
    }
    
}

// MARK: - UITableViewDelegate

extension CopyMessageToChannelViewController: UITableViewDelegate {

    func tableView(_ tableView: UITableView, willDisplay cell: UITableViewCell, forRowAt indexPath: IndexPath) {
        guard indexPath.row == targetChannels.count - 1 else { return }
        useCase.loadNextPage()
    }
    
    public func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let channel = targetChannels[indexPath.row]
        delegate?.didSelect(channel: channel, forMessage: message)
        self.dismiss(animated: true, completion: nil)
    }
}

// MARK: - OpenChannelListUseCaseDelegate

extension CopyMessageToChannelViewController: OpenChannelListUseCaseDelegate {
    
    func openChannelListUseCase(_ openChannelListUseCase: OpenChannelListUseCase, didReceiveError error: SBError) {
        DispatchQueue.main.async { [weak self] in
            self?.presentAlert(error: error)
        }
    }
    
    func openChannelListUseCase(_ openChannelListUseCase: OpenChannelListUseCase, didUpdateChannels channels: [OpenChannel]) {
        DispatchQueue.main.async { [weak self] in
            self?.tableView.refreshControl?.endRefreshing()
            self?.tableView.reloadData()
        }
    }
    
}

// MARK: - UISearchBarDelegate

extension CopyMessageToChannelViewController: UISearchBarDelegate {

    func searchBar(_ searchBar: UISearchBar, textDidChange searchText: String) {
        // Waits for the user to stop typing before querying the server.
        pendingSearch?.cancel()
        let search = DispatchWorkItem { [weak self] in
            self?.useCase.channelNameFilter = searchText
            self?.useCase.reloadChannels()
        }
        pendingSearch = search
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: search)
    }

}
