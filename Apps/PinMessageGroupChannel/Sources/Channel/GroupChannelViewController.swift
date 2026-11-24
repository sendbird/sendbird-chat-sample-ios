//
//  GroupChannelViewController.swift
//  BasicGruopChannel
//
//  Created by Ernest Hong on 2022/02/09.
//

import UIKit
import CommonModule
import SendbirdChatSDK

class GroupChannelViewController: UIViewController {
    
    private enum Constant {
        static let loadMoreThreshold: CGFloat = 100
    }
    
    private lazy var tableView: UITableView = {
        let tableView: UITableView = UITableView(frame: .zero, style: .plain)
        tableView.register(PinMessageCell.self)
        tableView.register(PinFileCell.self)
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = 140.0
        tableView.delegate = self
        tableView.dataSource = self
        let longPress = UILongPressGestureRecognizer(target: self, action: #selector(handleLongPress(sender:)))
        tableView.addGestureRecognizer(longPress)
        return tableView
    }()
    
    private lazy var messageInputView: MessageInputView = {
        let messageInputView = MessageInputView()
        messageInputView.delegate = self
        return messageInputView
    }()
    
    
    var targetMessageForScrolling: BaseMessage?
    
    let channel: GroupChannel
    
    private let timestampStorage: TimestampStorage
    var showPinnedMessages:Bool = false{
        didSet{
            if showPinnedMessages {
                loadPinnedMessages()
            }
            tableView.reloadData()
        }
    }
    
    /// All pinned messages of the channel, loaded with a `PinnedMessageListQuery`.
    /// They can be older than the messages loaded in the table.
    private var pinnedMessages: [BaseMessage] = []
    
    /// The messages shown in the table: all messages, or only the pinned ones.
    private var displayedMessages: [BaseMessage] {
        showPinnedMessages ? pinnedMessages : messageListUseCase.messages
    }
    
    /// Whether the message is pinned in the channel.
    func isPinned(_ message: BaseMessage) -> Bool {
        channel.pinnedMessageIds?.contains(message.messageId) ?? false
    }
    
    public private(set) lazy var messageListUseCase: GroupChannelMessageListUseCase = {
        let messageListUseCase = GroupChannelMessageListUseCase(channel: channel, timestampStorage: timestampStorage)
        messageListUseCase.delegate = self
        return messageListUseCase
    }()
    
    public private(set) lazy var userMessageUseCase = GroupChannelUserMessageUseCase(channel: channel)
    
    public private(set) lazy var fileMessageUseCase = GroupChannelFileMessageUseCase(channel: channel)
    
    public private(set) lazy var settingUseCase = GroupChannelSettingUseCase(channel: channel)
    
    public private(set) lazy var imagePickerRouter: ImagePickerRouter = {
        let imagePickerRouter = ImagePickerRouter(target: self, sourceTypes: [.photoLibrary, .photoCamera, .videoCamera])
        imagePickerRouter.delegate = self
        return imagePickerRouter
    }()
    
    init(channel: GroupChannel, timestampStorage: TimestampStorage) {
        self.channel = channel
        self.timestampStorage = timestampStorage
        super.init(nibName: nil, bundle: nil)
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
            tableView.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor)
        ])
        
        view.addSubview(messageInputView)
        messageInputView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            messageInputView.topAnchor.constraint(equalTo: tableView.bottomAnchor),
            messageInputView.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
            messageInputView.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
            // The keyboard layout guide moves the input above the keyboard.
            messageInputView.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),
            messageInputView.heightAnchor.constraint(equalToConstant: 50)
        ])
        
        setupNavigation()
        
        messageListUseCase.loadInitialMessages()
    }
    
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        
    }
    
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        
        messageListUseCase.markAsRead()
    }
    
    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        
    }
    
    private func setupNavigation() {
        title = channel.name
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: "Setting", style: .plain, target: self, action: #selector(didTouchSettingButton))
    }
    
    @objc private func handleLongPress(sender: UILongPressGestureRecognizer) {
        guard sender.state == .began else { return }
        
        let touchPoint = sender.location(in: tableView)
        guard let indexPath = tableView.indexPathForRow(at: touchPoint) else { return }
        
        let message = displayedMessages[indexPath.row]
        
        handleLongPress(for: message)
    }
    
}

// MARK: - UITableViewDataSource

extension GroupChannelViewController: UITableViewDataSource {
    
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        displayedMessages.count
    }
    
    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let message = displayedMessages[indexPath.row]
        let isPinned = isPinned(message)
        if let fileMessage = message as? FileMessage {
            let cell: PinFileCell = tableView.dequeueReusableCell(for: indexPath)
            cell.configure(with: fileMessage, isPinned: isPinned)
            return cell
        } else {
            let cell: PinMessageCell = tableView.dequeueReusableCell(for: indexPath)
            cell.configure(with: message, isPinned: isPinned)
            return cell
        }
    }
    
}

// MARK: - UITableViewDelegate

extension GroupChannelViewController: UITableViewDelegate {
    
    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
    }
    
    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        if scrollView.contentOffset.y - Constant.loadMoreThreshold <= 0 {
            messageListUseCase.loadPreviousMessages()
        }
        
        if scrollView.contentOffset.y + Constant.loadMoreThreshold >= (scrollView.contentSize.height - scrollView.frame.size.height) {
            messageListUseCase.loadNextMessages()
        }
    }
    
}

// MARK: - GroupChannelMessageListUseCaseDelegate

extension GroupChannelViewController: GroupChannelMessageListUseCaseDelegate {
    
    
    func groupChannelMessageListUseCase(_ useCase: GroupChannelMessageListUseCase, didReceiveError error: SBError) {
        presentAlert(error: error)
    }
    
    func groupChannelMessageListUseCase(_ useCase: GroupChannelMessageListUseCase, didUpdateMessages messages: [BaseMessage]) {
        tableView.reloadData()
        scrollToFocusMessage()
    }
    
    private func scrollToFocusMessage() {
        guard let focusMessage = targetMessageForScrolling,
              focusMessage.messageId == messageListUseCase.messages.last?.messageId else { return }
        self.targetMessageForScrolling = nil
        
        let focusMessageIndexPath = IndexPath(row: messageListUseCase.messages.count - 1, section: 0)
        
        tableView.scrollToRow(at: focusMessageIndexPath, at: .bottom, animated: false)
    }
    
    func groupChannelMessageListUseCase(_ useCase: GroupChannelMessageListUseCase, didUpdateChannel channel: GroupChannel) {
        // A pin or an unpin updates `pinnedMessageIds` of the channel, then the collection reports the channel update.
        title = channel.name
        if showPinnedMessages {
            loadPinnedMessages()
        }
        tableView.reloadData()
    }
    
    func groupChannelMessageListUseCase(_ useCase: GroupChannelMessageListUseCase, didDeleteChannel channel: GroupChannel) {
        presentAlert(title: "This channel has been deleted", message: nil) { [weak self] in
            self?.navigationController?.popViewController(animated: true)
        }
    }
    
}

// MARK: - MessageInputViewDelegate

extension GroupChannelViewController: MessageInputViewDelegate {
    
    func messageInputView(_ messageInputView: MessageInputView, didTouchUserMessageButton sender: UIButton, message: String) {
        targetMessageForScrolling = userMessageUseCase.sendMessage(message) { [weak self] result in
            switch result {
            case .success(let sendedMessage):
                self?.targetMessageForScrolling = sendedMessage
            case .failure(let error):
                self?.presentAlert(error: error)
            }
        }
    }
    
    func messageInputView(_ messageInputView: MessageInputView, didTouchSendFileMessageButton sender: UIButton) {
        presentAttachFileAlert()
    }
    
}

//MARK: -PinUnpinMessage

extension GroupChannelViewController{
    // The completion only reports the result of the request. `pinnedMessageIds` changes when
    // the pin event arrives, and the message collection then calls `didUpdateChannel`.
    func pinMessage(messageId:Int64){
        channel.pinMessage(messageId: messageId, completionHandler: {[weak self] error in
            if let error = error {
                self?.presentAlert(error: error)
            }
        })
    }
    
    func unpinMessage(messageId:Int64){
        channel.unpinMessage(messageId: messageId, completionHandler: {[weak self] error in
            if let error = error{
                self?.presentAlert(error: error)
            }
        })
    }
    
    /// Loads the pinned messages of the channel, newest message first.
    func loadPinnedMessages() {
        let query = channel.createPinnedMessageListQuery { params in
            params.limit = 50
        }
        query?.loadNextPage { [weak self] pinnedMessages, error in
            guard let self else { return }
            if let error {
                self.presentAlert(error: error)
                return
            }
            self.pinnedMessages = pinnedMessages?.compactMap(\.message) ?? []
            if self.showPinnedMessages {
                self.tableView.reloadData()
            }
        }
    }
}
