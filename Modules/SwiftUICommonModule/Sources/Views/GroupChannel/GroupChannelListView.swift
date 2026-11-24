//
//  GroupChannelListView.swift
//  SwiftUICommonModule
//

import SwiftUI
@preconcurrency import SendbirdChatSDK

/// The current user's group channels. Selecting a channel pushes `GroupChannel` on the navigation stack.
public struct GroupChannelListView: View {
    @State private var model: GroupChannelListModel
    @State private var isCreatingChannel = false
    @Environment(\.groupChannelRowAccessory) private var rowAccessory
    @Environment(\.groupChannelSwipeActions) private var swipeActions
    @Environment(\.groupChannelListToolbarItems) private var toolbarItems

    /// - Parameter makeQuery: Builds the query of the list. Override it to filter or order channels.
    public init(makeQuery: @escaping () -> GroupChannelListQuery = GroupChannelListModel.defaultQuery) {
        _model = State(initialValue: GroupChannelListModel(makeQuery: makeQuery))
    }

    public var body: some View {
        List {
            ForEach(model.channels, id: \.channelURL) { channel in
                NavigationLink(value: channel) {
                    GroupChannelRow(channel: channel, accessory: rowAccessory)
                        .id(model.revision)
                }
                .swipeActions {
                    Button("Leave", systemImage: "rectangle.portrait.and.arrow.right", role: .destructive) {
                        Task {
                            do { try await channel.leave() } catch { model.error = error }
                        }
                    }
                    swipeActions?(channel)
                }
                .accessibilityIdentifier("channel.\(channel.title)")
            }
            if model.hasNext {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .task { await model.loadNextPage() }
            }
        }
        .listStyle(.plain)
        .overlay {
            if model.channels.isEmpty, model.isLoading == false {
                EmptyStateView("No Channels", systemImage: "bubble.left.and.bubble.right", description: "Create a channel with the + button.")
            }
        }
        .navigationTitle("Group Channels")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Create Channel", systemImage: "plus") { isCreatingChannel = true }
                    .accessibilityIdentifier("channelList.create")
            }
            if let toolbarItems {
                ToolbarItem(placement: .topBarLeading) { toolbarItems() }
            }
        }
        .sheet(isPresented: $isCreatingChannel) {
            CreateGroupChannelView()
        }
        .refreshable { await model.reload() }
        .task { if model.channels.isEmpty { await model.reload() } }
        .errorAlert($model.error)
    }
}

/// A group channel with its cover, name, last message and unread count.
public struct GroupChannelRow: View {
    let channel: GroupChannel
    let accessory: ChannelViewBuilder<GroupChannel>?

    public init(channel: GroupChannel, accessory: ChannelViewBuilder<GroupChannel>? = nil) {
        self.channel = channel
        self.accessory = accessory
    }

    public var body: some View {
        HStack(spacing: 12) {
            AvatarView(url: channel.coverURL, name: channel.title, size: 48)
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(channel.title).font(.headline).lineLimit(1)
                    if channel.memberCount > 2 {
                        Text("\(channel.memberCount)").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if let lastMessage = channel.lastMessage {
                        Text(lastMessage.createdDate, style: .relative)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                HStack {
                    Text(lastMessageText).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                    Spacer()
                    if channel.unreadMessageCount > 0 {
                        Text("\(channel.unreadMessageCount)")
                            .font(.caption.bold())
                            .foregroundStyle(.white)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(.red, in: .capsule)
                    }
                }
                accessory?(channel)
            }
        }
    }

    private var lastMessageText: String {
        guard let lastMessage = channel.lastMessage else { return "No messages yet" }
        if let fileMessage = lastMessage as? FileMessage { return "📎 \(fileMessage.name)" }
        return lastMessage.message
    }
}

/// Creates a group channel with the selected users. The current user becomes its operator.
public struct CreateGroupChannelView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.configureGroupChannelCreateParams) private var configureParams
    @Environment(\.openGroupChannel) private var openGroupChannel
    @State private var name = ""
    @State private var selectedUsers: [User] = []
    @State private var isCreating = false
    @State private var error: Error?

    public init() { }

    public var body: some View {
        NavigationStack {
            UserPickerView(selection: $selectedUsers) {
                Section("Channel Name") {
                    TextField("Name (optional)", text: $name)
                        .accessibilityIdentifier("createChannel.name")
                }
            }
            .navigationTitle("New Channel")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") { Task { await create() } }
                        .disabled(isCreating)
                        .accessibilityIdentifier("createChannel.create")
                }
            }
            .errorAlert($error)
        }
    }

    private func create() async {
        isCreating = true
        defer { isCreating = false }
        let params = GroupChannelCreateParams()
        params.name = name.isEmpty ? nil : name
        params.addUsers(selectedUsers)
        params.operatorUserIds = [SendbirdChat.getCurrentUser()?.userId].compactMap { $0 }
        configureParams?(params)
        do {
            let channel = try await GroupChannel.createChannel(params: params)
            dismiss()
            // A new channel has no message yet, so it is listed last. Open it right away.
            openGroupChannel?(channel)
        } catch {
            self.error = error
        }
    }
}

/// Lists the users of the application and lets the user select some of them.
public struct UserPickerView<Header: View>: View {
    @Binding var selection: [User]
    let excludedUserIds: Set<String>
    let header: Header
    @State private var users = PagedListModel<User> { .applicationUsers() }
    @State private var searchText = ""

    public init(selection: Binding<[User]>, excludedUserIds: Set<String> = [], @ViewBuilder header: () -> Header = { EmptyView() }) {
        _selection = selection
        self.excludedUserIds = excludedUserIds
        self.header = header()
    }

    public var body: some View {
        List {
            header
            Section("Users") {
                TextField("Search by nickname", text: $searchText)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .accessibilityIdentifier("userPicker.search")
                ForEach(visibleUsers, id: \.userId) { user in
                    Button {
                        toggle(user)
                    } label: {
                        HStack {
                            AvatarView(user: user, size: 32)
                            Text(user.displayName).foregroundStyle(Color.primary)
                            Spacer()
                            if isSelected(user) {
                                Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.accentColor)
                            }
                        }
                    }
                    .accessibilityIdentifier("userPicker.\(user.userId)")
                }
                if users.hasNext {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .task { await users.loadNextPage() }
                }
            }
        }
        .task(id: searchText) {
            // Waits for the user to stop typing before querying the server.
            try? await Task.sleep(for: .milliseconds(300))
            guard Task.isCancelled == false else { return }
            let prefix = searchText
            users = PagedListModel { .applicationUsers(nicknamePrefix: prefix) }
            await users.reload()
        }
        .errorAlert($users.error)
    }

    private var visibleUsers: [User] {
        let currentUserId = SendbirdChat.getCurrentUser()?.userId
        return users.items.filter { $0.userId != currentUserId && excludedUserIds.contains($0.userId) == false }
    }

    private func isSelected(_ user: User) -> Bool {
        selection.contains { $0.userId == user.userId }
    }

    private func toggle(_ user: User) {
        if isSelected(user) {
            selection.removeAll { $0.userId == user.userId }
        } else {
            selection.append(user)
        }
    }
}
