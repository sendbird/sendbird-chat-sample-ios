//
//  OpenChannelViews.swift
//  SwiftUICommonModule
//

import SwiftUI
@preconcurrency import SendbirdChatSDK

struct OpenChannelListView: View {
    @State private var channels: PagedListModel<OpenChannel>
    @State private var isCreatingChannel = false
    @State private var searchText = ""
    private let source: @MainActor (String) -> PageSource<OpenChannel>
    @Environment(\.openChannelListToolbarItems) private var toolbarItems

    init(source: @escaping @MainActor (_ searchText: String) -> PageSource<OpenChannel> = { .openChannels(named: $0) }) {
        self.source = source
        _channels = State(initialValue: PagedListModel { source("") })
    }

    var body: some View {
        List {
            ForEach(channels.items, id: \.channelURL) { channel in
                NavigationLink(value: ChannelRoute(channel)) {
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
                .accessibilityIdentifier("openChannel.\(channel.displayName)")
            }
            // The first page comes from `.task(id: searchText)`.
            if channels.hasNext, channels.items.isEmpty == false {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .task(id: channels.items.count) { await channels.loadNextPage() }
            }
        }
        .listStyle(.plain)
        .overlay {
            if channels.hasLoaded, channels.items.isEmpty {
                if searchText.isEmpty {
                    ContentUnavailableView("No Channels", systemImage: "bubble.left.and.bubble.right", description: Text("Create a channel with the + button."))
                } else {
                    ContentUnavailableView.search(text: searchText)
                }
            }
        }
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
            if searchText.isEmpty == false { try? await Task.sleep(for: .milliseconds(300)) }
            guard Task.isCancelled == false else { return }
            let name = searchText
            await channels.reload { source(name) }
        }
        .refreshable { await channels.reload() }
        .errorAlert($channels.error)
    }
}

struct CreateOpenChannelView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var isCreating = false
    @State private var error: (any Error)?

    init() { }

    var body: some View {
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

/// Views added with the customization modifiers can read its model with `@Environment(OpenChannelModel.self)`.
public struct OpenChannelView: View {
    @State private var model: OpenChannelModel
    @State private var editingMessage: UserMessage?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.messageMenuItems) private var messageMenuItems
    @Environment(\.replacesDefaultMessageMenuItems) private var replacesDefaultMenuItems
    @Environment(\.openChannelHeader) private var header
    @Environment(\.openChannelInput) private var customInput

    public init(channel: OpenChannel, makeParams: @escaping () -> MessageListParams = OpenChannelModel.defaultParams) {
        _model = State(initialValue: OpenChannelModel(channel: channel, makeParams: makeParams))
    }

    public var body: some View {
        MessageListView(items: model.items, hasPrevious: model.hasPrevious, loadPrevious: model.loadPrevious) { item in
            MessageRow(item: item)
                .contextMenu {
                    if replacesDefaultMenuItems == false {
                        DefaultMessageMenuItems(
                            message: item.message,
                            onEdit: { editingMessage = $0 },
                            onResend: { message in Task { await model.resend(message) } },
                            onDelete: { message in Task { await model.delete(message) } }
                        )
                    }
                    messageMenuItems?(item)
                }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                header?()
                if let customInput {
                    customInput()
                } else {
                    MessageInputBar(onSendText: model.sendMessage, onSendFile: model.sendFile)
                }
            }
        }
        .navigationTitle(model.channel.displayName)
        .navigationBarTitleDisplayMode(.inline)
        .modifier(OpenChannelMenu(onExit: { dismiss() }))
        .textPrompt("Edit Message", item: $editingMessage, initialText: \.message) { message, text in
            Task { await model.update(message, text: text) }
        }
        .environment(model)
        .overlay {
            if model.messages.isEmpty {
                if model.isLoading {
                    ProgressView()
                } else {
                    ContentUnavailableView("No Messages", systemImage: "bubble.left.and.bubble.right")
                }
            }
        }
        // Runs again when the view reappears, such as after a pushed screen closes. The user stays in the channel
        // in the meantime, and the model exits it when the view goes away.
        .task { await model.startIfNeeded() }
        .onChange(of: model.isChannelDeleted) { _, isDeleted in
            if isDeleted { dismiss() }
        }
        .errorAlert($model.error)
    }
}

/// Adds the channel menu to the toolbar. The screen presents what the menu opens, because a presentation attached
/// to a toolbar item closes when the toolbar is rebuilt. Add items with `.openChannelMenuItems { }`.
struct OpenChannelMenu: ViewModifier {
    let onExit: () -> Void
    @Environment(OpenChannelModel.self) private var model
    @Environment(\.openChannelMenuItems) private var extraItems
    @State private var isShowingParticipants = false
    @State private var isRenaming = false
    @State private var isConfirmingDelete = false
    @State private var error: (any Error)?

    func body(content: Content) -> some View {
        let channel = model.channel
        let isOperator = SendbirdChat.getCurrentUser().map { channel.isOperator(user: $0) } ?? false
        content
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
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
                        Label("More", systemImage: "ellipsis.circle")
                    }
                    .accessibilityIdentifier("channel.menu")
                }
            }
            .sheet(isPresented: $isShowingParticipants) {
                NavigationStack {
                    ParticipantListView(channel: model.channel)
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Done") { isShowingParticipants = false }
                                    .accessibilityIdentifier("sheet.done")
                            }
                        }
                }
            }
            .textPrompt("Rename Channel", isPresented: $isRenaming, initialText: model.channel.name) { name in
                let params = OpenChannelUpdateParams()
                params.name = name
                run { try await model.channel.update(params: params) }
            }
            .confirmationDialog("Delete this channel?", isPresented: $isConfirmingDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    run {
                        try await model.channel.delete()
                        onExit()
                    }
                }
            }
            .errorAlert($error)
    }

    private func run(_ action: @escaping @MainActor () async throws -> Void) {
        Task {
            do { try await action() } catch { self.error = error }
        }
    }
}

/// Pass `accessory` to add actions per participant, such as mute or ban.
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
                .accessibilityIdentifier("participant.\(user.userId)")
            }
            if participants.hasNext, participants.items.isEmpty == false {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .task(id: participants.items.count) { await participants.loadNextPage() }
            }
        }
        .overlay {
            if participants.hasLoaded, participants.items.isEmpty {
                ContentUnavailableView("No Participants", systemImage: "person.2")
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .task { await participants.reload() }
        .refreshable { await participants.reload() }
        .errorAlert($participants.error)
    }
}

public extension ParticipantListView where Accessory == EmptyView {
    init(channel: OpenChannel) {
        self.init(source: { .participants(of: channel) }, accessory: { _ in EmptyView() })
    }
}
