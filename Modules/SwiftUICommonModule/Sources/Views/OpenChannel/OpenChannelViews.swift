//
//  OpenChannelViews.swift
//  SwiftUICommonModule
//

import SwiftUI
@preconcurrency import SendbirdChatSDK

/// All open channels of the application. Selecting a channel pushes `OpenChannel` on the navigation stack.
public struct OpenChannelListView: View {
    @State private var channels: PagedListModel<OpenChannel>
    @State private var isCreatingChannel = false
    @State private var searchText = ""
    private let source: @MainActor (String) -> PageSource<OpenChannel>
    @Environment(\.openChannelListToolbarItems) private var toolbarItems

    /// - Parameter source: The channels to list for a search text. Override it to filter channels, for example by custom type.
    public init(source: @escaping @MainActor (_ searchText: String) -> PageSource<OpenChannel> = { .openChannels(named: $0) }) {
        self.source = source
        _channels = State(initialValue: PagedListModel { source("") })
    }

    public var body: some View {
        List {
            ForEach(channels.items, id: \.channelURL) { channel in
                NavigationLink(value: channel) {
                    HStack(spacing: 12) {
                        AvatarView(url: channel.coverURL, name: channel.displayName, size: 44)
                        VStack(alignment: .leading) {
                            Text(channel.displayName).font(.headline).lineLimit(1)
                            Text("\(channel.participantCount) participants")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .id(channels.revision)
                .accessibilityIdentifier("openChannel.\(channel.displayName)")
            }
            if channels.hasNext {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .task { await channels.loadNextPage() }
            }
        }
        .listStyle(.plain)
        .navigationTitle("Open Channels")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Create Channel", systemImage: "plus") { isCreatingChannel = true }
                    .accessibilityIdentifier("openChannelList.create")
            }
            if let toolbarItems {
                ToolbarItem(placement: .topBarLeading) { toolbarItems() }
            }
        }
        .sheet(isPresented: $isCreatingChannel, onDismiss: { Task { await channels.reload() } }) {
            CreateOpenChannelView()
        }
        .searchable(text: $searchText, prompt: "Search by channel name")
        .task(id: searchText) {
            // Waits for the user to stop typing before querying the server.
            if searchText.isEmpty == false { try? await Task.sleep(for: .milliseconds(300)) }
            guard Task.isCancelled == false else { return }
            let name = searchText
            channels = PagedListModel { source(name) }
            await channels.reload()
        }
        .refreshable { await channels.reload() }
        .errorAlert($channels.error)
    }
}

/// Creates an open channel. The current user becomes its operator.
public struct CreateOpenChannelView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var isCreating = false
    @State private var error: Error?

    public init() { }

    public var body: some View {
        NavigationStack {
            Form {
                TextField("Channel Name", text: $name)
                    .accessibilityIdentifier("createOpenChannel.name")
            }
            .navigationTitle("New Open Channel")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") { Task { await create() } }
                        .disabled(name.isEmpty || isCreating)
                        .accessibilityIdentifier("createOpenChannel.create")
                }
            }
            .errorAlert($error)
        }
    }

    private func create() async {
        isCreating = true
        defer { isCreating = false }
        let params = OpenChannelCreateParams()
        params.name = name
        params.operatorUserIds = [SendbirdChat.getCurrentUser()?.userId].compactMap { $0 }
        do {
            _ = try await OpenChannel.createChannel(params: params)
            dismiss()
        } catch {
            self.error = error
        }
    }
}

/// An open channel: its messages, a message input, and a menu to manage the channel.
///
/// It puts its `OpenChannelModel` in the environment, so views added with the customization
/// modifiers can read it with `@Environment(OpenChannelModel.self)`.
public struct OpenChannelView: View {
    @State private var model: OpenChannelModel
    @State private var editingMessage: UserMessage?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.messageMenuItems) private var messageMenuItems
    @Environment(\.openChannelHeader) private var header
    @Environment(\.openChannelInput) private var customInput

    /// - Parameters:
    ///   - channel: The channel to show.
    ///   - makeParams: Builds the parameters used to load messages.
    public init(channel: OpenChannel, makeParams: @escaping () -> MessageListParams = OpenChannelModel.defaultParams) {
        _model = State(initialValue: OpenChannelModel(channel: channel, makeParams: makeParams))
    }

    public var body: some View {
        MessageListView(messages: model.messages, revision: model.revision, hasPrevious: model.hasPrevious, loadPrevious: model.loadPrevious) { message in
            MessageRow(message: message)
                .contextMenu {
                    DefaultMessageMenuItems(
                        message: message,
                        onEdit: { editingMessage = $0 },
                        onResend: { message in Task { await model.resend(message) } },
                        onDelete: { message in Task { await model.delete(message) } }
                    )
                    messageMenuItems?(message)
                }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                header?(model.channel)
                if let customInput {
                    customInput(model.channel)
                } else {
                    MessageInputBar(onSendText: model.sendMessage, onSendFile: model.sendFile)
                }
            }
        }
        .navigationTitle(model.channel.displayName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                // The SDK updates the channel in place, so pass the revision to redraw the menu on changes.
                // Unlike `.id(_:)`, this keeps the menu's sheets and dialogs open.
                OpenChannelMenu(channel: model.channel, revision: model.revision, onExit: { dismiss() })
            }
        }
        .textPrompt("Edit Message", isPresented: Binding(get: { editingMessage != nil }, set: { if $0 == false { editingMessage = nil } }), initialText: editingMessage?.message ?? "") { text in
            guard let message = editingMessage else { return }
            Task { await model.update(message, text: text) }
        }
        .environment(model)
        .task { await model.start() }
        .onDisappear { Task { await model.stop() } }
        .onChange(of: model.isChannelDeleted) { _, isDeleted in
            if isDeleted { dismiss() }
        }
        .errorAlert($model.error)
    }
}

/// The channel menu: participants, rename and delete. Add items with `.openChannelMenuItems { }`.
public struct OpenChannelMenu: View {
    let channel: OpenChannel
    /// Changes whenever the channel changes, so the menu redraws the channel updated in place.
    let revision: Int
    let onExit: () -> Void
    @Environment(\.openChannelMenuItems) private var extraItems
    @State private var isShowingParticipants = false
    @State private var isRenaming = false
    @State private var isConfirmingDelete = false
    @State private var error: Error?

    public init(channel: OpenChannel, revision: Int = 0, onExit: @escaping () -> Void) {
        self.channel = channel
        self.revision = revision
        self.onExit = onExit
    }

    private var isOperator: Bool {
        guard let currentUser = SendbirdChat.getCurrentUser() else { return false }
        return channel.isOperator(user: currentUser)
    }

    public var body: some View {
        Menu {
            Button("Participants", systemImage: "person.2") { isShowingParticipants = true }
            if isOperator {
                Button("Rename Channel", systemImage: "pencil") { isRenaming = true }
            }
            extraItems?(channel)
            Divider()
            Button("Exit Channel", systemImage: "rectangle.portrait.and.arrow.right") { onExit() }
            if isOperator {
                Button("Delete Channel", systemImage: "trash", role: .destructive) { isConfirmingDelete = true }
            }
        } label: {
            Image(systemName: "ellipsis.circle")
        }
        .accessibilityIdentifier("channel.menu")
        .sheet(isPresented: $isShowingParticipants) {
            NavigationStack {
                ParticipantListView(channel: channel)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { isShowingParticipants = false }
                                .accessibilityIdentifier("sheet.done")
                        }
                    }
            }
        }
        .textPrompt("Rename Channel", isPresented: $isRenaming, initialText: channel.name) { name in
            let params = OpenChannelUpdateParams()
            params.name = name
            Task {
                do { try await channel.update(params: params) } catch { self.error = error }
            }
        }
        .confirmationDialog("Delete this channel?", isPresented: $isConfirmingDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                Task {
                    do {
                        try await channel.delete()
                        onExit()
                    } catch {
                        self.error = error
                    }
                }
            }
        }
        .errorAlert($error)
    }
}

/// The participants of an open channel. Pass `accessory` to add actions per participant, such as mute or ban.
public struct ParticipantListView<Accessory: View>: View {
    let title: String
    let accessory: (User) -> Accessory
    @State private var participants: PagedListModel<User>

    public init(
        title: String = "Participants",
        source: @escaping @MainActor () -> PageSource<User>,
        @ViewBuilder accessory: @escaping (User) -> Accessory
    ) {
        self.title = title
        self.accessory = accessory
        _participants = State(initialValue: PagedListModel(source))
    }

    public var body: some View {
        List {
            ForEach(participants.items, id: \.userId) { user in
                HStack {
                    AvatarView(user: user, size: 36)
                    Text(user.displayName)
                    Spacer()
                    accessory(user)
                }
                .id(participants.revision)
                .accessibilityIdentifier("participant.\(user.userId)")
            }
            if participants.hasNext {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .task { await participants.loadNextPage() }
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await participants.reload() }
        .errorAlert($participants.error)
    }
}

public extension ParticipantListView where Accessory == EmptyView {
    /// The participants of an open channel.
    init(channel: OpenChannel) {
        self.init(source: { .participants(of: channel) }, accessory: { _ in EmptyView() })
    }
}
