//
//  GroupChannelView.swift
//  SwiftUICommonModule
//

import SwiftUI
@preconcurrency import SendbirdChatSDK

/// A group channel: its messages, a message input, and a menu to manage the channel.
///
/// It puts its `GroupChannelModel` in the environment, so views added with the customization
/// modifiers can read it with `@Environment(GroupChannelModel.self)`.
public struct GroupChannelView: View {
    @State private var model: GroupChannelModel
    @State private var editingMessage: UserMessage?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.messageMenuItems) private var messageMenuItems
    @Environment(\.groupChannelHeader) private var header
    @Environment(\.groupChannelInput) private var customInput

    /// - Parameters:
    ///   - channel: The channel to show.
    ///   - makeParams: Builds the parameters of the message collection.
    public init(channel: GroupChannel, makeParams: @escaping () -> MessageListParams = GroupChannelModel.defaultParams) {
        _model = State(initialValue: GroupChannelModel(channel: channel, makeParams: makeParams))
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
        .navigationTitle(model.channel.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                // The SDK updates the channel in place, so pass the revision to redraw the menu on changes.
                // Unlike `.id(_:)`, this keeps the menu's sheets and dialogs open.
                GroupChannelMenu(channel: model.channel, revision: model.channelRevision, onLeave: { dismiss() })
            }
        }
        .textPrompt("Edit Message", isPresented: Binding(get: { editingMessage != nil }, set: { if $0 == false { editingMessage = nil } }), initialText: editingMessage?.message ?? "") { text in
            guard let message = editingMessage else { return }
            Task { await model.update(message, text: text) }
        }
        .environment(model)
        .task {
            await model.start()
            await model.markAsRead()
        }
        .onDisappear { model.dispose() }
        .onChange(of: model.messages.count) { _, _ in
            Task { await model.markAsRead() }
        }
        .onChange(of: model.isChannelDeleted) { _, isDeleted in
            if isDeleted { dismiss() }
        }
        .errorAlert($model.error)
    }
}

/// The channel menu: members, invite, rename, leave and delete. Add items with `.groupChannelMenuItems { }`.
public struct GroupChannelMenu: View {
    let channel: GroupChannel
    /// Changes whenever the channel changes, so the menu redraws the channel updated in place.
    let revision: Int
    let onLeave: () -> Void
    @Environment(\.groupChannelMenuItems) private var extraItems
    @State private var isShowingMembers = false
    @State private var isInviting = false
    @State private var isRenaming = false
    @State private var isConfirmingLeave = false
    @State private var isConfirmingDelete = false
    @State private var error: Error?

    public init(channel: GroupChannel, revision: Int = 0, onLeave: @escaping () -> Void) {
        self.channel = channel
        self.revision = revision
        self.onLeave = onLeave
    }

    public var body: some View {
        Menu {
            Button("Members", systemImage: "person.2") { isShowingMembers = true }
            Button("Invite Members", systemImage: "person.badge.plus") { isInviting = true }
            if channel.myRole == .operator {
                Button("Rename Channel", systemImage: "pencil") { isRenaming = true }
            }
            extraItems?(channel)
            Divider()
            Button("Leave Channel", systemImage: "rectangle.portrait.and.arrow.right", role: .destructive) { isConfirmingLeave = true }
            if channel.myRole == .operator {
                Button("Delete Channel", systemImage: "trash", role: .destructive) { isConfirmingDelete = true }
            }
        } label: {
            Image(systemName: "ellipsis.circle")
        }
        .accessibilityIdentifier("channel.menu")
        .sheet(isPresented: $isShowingMembers) {
            NavigationStack {
                MemberListView(channel: channel)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { isShowingMembers = false }
                                .accessibilityIdentifier("sheet.done")
                        }
                    }
            }
        }
        .sheet(isPresented: $isInviting) {
            InviteMembersView(channel: channel)
        }
        .textPrompt("Rename Channel", isPresented: $isRenaming, initialText: channel.name) { name in
            let params = GroupChannelUpdateParams()
            params.name = name
            run { try await channel.update(params: params) }
        }
        .confirmationDialog("Leave this channel?", isPresented: $isConfirmingLeave, titleVisibility: .visible) {
            Button("Leave", role: .destructive) {
                run {
                    try await channel.leave()
                    onLeave()
                }
            }
        }
        .confirmationDialog("Delete this channel?", isPresented: $isConfirmingDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                run {
                    try await channel.delete()
                    onLeave()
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

/// Invites users who are not members of the channel.
public struct InviteMembersView: View {
    let channel: GroupChannel
    @Environment(\.dismiss) private var dismiss
    @State private var selectedUsers: [User] = []
    @State private var error: Error?

    public init(channel: GroupChannel) {
        self.channel = channel
    }

    public var body: some View {
        NavigationStack {
            UserPickerView(selection: $selectedUsers, excludedUserIds: Set(channel.members.map(\.userId)))
                .navigationTitle("Invite Members")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { dismiss() }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Invite") {
                            Task {
                                do {
                                    try await channel.inviteUsers(selectedUsers)
                                    dismiss()
                                } catch {
                                    self.error = error
                                }
                            }
                        }
                        .disabled(selectedUsers.isEmpty)
                        .accessibilityIdentifier("invite.confirm")
                    }
                }
                .errorAlert($error)
        }
    }
}

/// The members of a group channel. Pass `row` to add actions per member, such as mute or ban.
public struct MemberListView<Accessory: View>: View {
    let channel: GroupChannel
    let title: String
    let accessory: (Member) -> Accessory
    @State private var members: PagedListModel<Member>

    public init(
        channel: GroupChannel,
        title: String = "Members",
        source: @escaping @MainActor () -> PageSource<Member>,
        @ViewBuilder accessory: @escaping (Member) -> Accessory
    ) {
        self.channel = channel
        self.title = title
        self.accessory = accessory
        _members = State(initialValue: PagedListModel(source))
    }

    public var body: some View {
        List {
            ForEach(members.items, id: \.userId) { member in
                HStack {
                    AvatarView(user: member, size: 36)
                    VStack(alignment: .leading) {
                        Text(member.displayName)
                        if member.role == .operator {
                            Text("Operator").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    accessory(member)
                }
                .id(members.revision)
                .accessibilityIdentifier("member.\(member.userId)")
            }
            if members.hasNext {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .task { await members.loadNextPage() }
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await members.reload() }
        .errorAlert($members.error)
    }
}

public extension MemberListView where Accessory == EmptyView {
    /// The members of a group channel.
    init(channel: GroupChannel) {
        self.init(channel: channel, source: { .members(of: channel) }, accessory: { _ in EmptyView() })
    }
}
