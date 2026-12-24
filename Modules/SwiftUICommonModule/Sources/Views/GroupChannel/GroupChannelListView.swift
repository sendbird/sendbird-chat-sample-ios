//
//  GroupChannelListView.swift
//  SwiftUICommonModule
//

import SwiftUI
@preconcurrency import SendbirdChatSDK

public struct GroupChannelListView: View {
    @State private var model: GroupChannelListModel
    @State private var isCreatingChannel = false
    @Environment(\.groupChannelRowAccessory) private var rowAccessory
    @Environment(\.groupChannelSwipeActions) private var swipeActions
    @Environment(\.groupChannelListToolbarItems) private var toolbarItems

    public init(makeQuery: @escaping () -> GroupChannelListQuery = GroupChannelListModel.defaultQuery) {
        _model = State(initialValue: GroupChannelListModel(makeQuery: makeQuery))
    }

    public var body: some View {
        List {
            ForEach(model.items) { item in
                let channel = item.channel
                NavigationLink(value: ChannelRoute(channel)) {
                    GroupChannelRow(item: item) { rowAccessory?.body($0) }
                }
                .swipeActions {
                    Button("Leave", systemImage: "rectangle.portrait.and.arrow.right", role: .destructive) {
                        Task {
                            do { try await channel.leave() } catch { model.error = error }
                        }
                    }
                    swipeActions?.body(channel)
                }
            }
            if model.hasNext, model.channels.isEmpty == false {
                NextPageRow(id: model.channels.count, hasFailed: model.hasFailedNextPage, load: model.loadNextPage)
            }
        }
        .listStyle(.plain)
        .overlay {
            if model.hasLoaded, model.channels.isEmpty {
                ContentUnavailableView("No Channels", systemImage: "bubble.left.and.bubble.right", description: Text("Create a channel with the + button."))
            }
        }
        .navigationTitle("Group Channels")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Create Channel", systemImage: "plus") { isCreatingChannel = true }
            }
            if let toolbarItems {
                ToolbarItem(placement: .topBarLeading) { AnyView(toolbarItems) }
            }
        }
        .sheet(isPresented: $isCreatingChannel) {
            CreateGroupChannelView()
        }
        .refreshable { await model.reload() }
        .task { if model.hasLoaded == false { await model.reload() } }
        .errorAlert($model.error)
    }
}

public struct GroupChannelRow<Accessory: View>: View {
    let item: ChannelItem
    let accessory: (ChannelItem) -> Accessory

    public init(item: ChannelItem, @ViewBuilder accessory: @escaping (ChannelItem) -> Accessory) {
        self.item = item
        self.accessory = accessory
    }

    public var body: some View {
        let channel = item.channel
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
                        Text(lastMessage.createdDate, format: .relative(presentation: .named))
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
                            .accessibilityLabel("\(channel.unreadMessageCount) unread")
                    }
                }
                accessory(item)
            }
        }
    }

    private var lastMessageText: String {
        guard let lastMessage = item.channel.lastMessage else { return "No messages yet" }
        if let fileMessage = lastMessage as? FileMessage { return "📎 \(fileMessage.name)" }
        return lastMessage.message
    }
}

public extension GroupChannelRow where Accessory == EmptyView {
    init(item: ChannelItem) {
        self.init(item: item) { _ in EmptyView() }
    }
}

struct CreateGroupChannelView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.groupChannelCreateParamsConfiguration) private var paramsConfiguration
    @Environment(GroupChannelNavigation.self) private var navigation: GroupChannelNavigation?
    @State private var name = ""
    @State private var selectedUserIds: [String] = []
    @State private var isCreating = false
    @State private var error: (any Error)?

    var body: some View {
        NavigationStack {
            UserPickerView(selection: $selectedUserIds) {
                Section("Channel Name") {
                    TextField("Name (optional)", text: $name)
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
        params.addUserIds(selectedUserIds)
        params.operatorUserIds = [SendbirdChat.getCurrentUser()?.userId].compactMap { $0 }
        paramsConfiguration?.configure(params)
        do {
            let channel = try await GroupChannel.createChannel(params: params)
            dismiss()
            navigation?.open(channel)
        } catch {
            self.error = error
        }
    }
}

/// Shows the test users in `SampleEnvironment.sampleUserIds`, without the current user.
struct UserPickerView<Header: View>: View {
    @Binding var selection: [String]
    let excludedUserIds: Set<String>
    let header: Header

    init(selection: Binding<[String]>, excludedUserIds: Set<String> = [], @ViewBuilder header: () -> Header = { EmptyView() }) {
        _selection = selection
        self.excludedUserIds = excludedUserIds
        self.header = header()
    }

    var body: some View {
        List {
            header
            Section {
                ForEach(visibleUserIds, id: \.self) { userId in
                    Button {
                        toggle(userId)
                    } label: {
                        HStack {
                            AvatarView(url: nil, name: userId, size: 32)
                            Text(userId).foregroundStyle(Color.primary)
                            Spacer()
                            if selection.contains(userId) {
                                Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.accentColor)
                            }
                        }
                    }
                }
            } header: {
                Text("Users")
            } footer: {
                Text("The test users in SampleEnvironment.swift.")
            }
        }
    }

    private var visibleUserIds: [String] {
        let currentUserId = SendbirdChat.getCurrentUser()?.userId
        return SampleEnvironment.sampleUserIds.filter { $0 != currentUserId && excludedUserIds.contains($0) == false }
    }

    private func toggle(_ userId: String) {
        if selection.contains(userId) {
            selection.removeAll { $0 == userId }
        } else {
            selection.append(userId)
        }
    }
}
