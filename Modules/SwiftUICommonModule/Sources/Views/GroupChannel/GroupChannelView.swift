//
//  GroupChannelView.swift
//  SwiftUICommonModule
//

import SwiftUI
@preconcurrency import SendbirdChatSDK

/// Views added with the customization modifiers can read its model with `@Environment(GroupChannelModel.self)`.
public struct GroupChannelView: View {
    @State private var model: GroupChannelModel
    @State private var editingMessage: UserMessage?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.messageMenuItems) private var messageMenuItems
    @Environment(\.replacesDefaultMessageMenuItems) private var replacesDefaultMenuItems
    @Environment(\.groupChannelHeader) private var header
    @Environment(\.groupChannelInput) private var customInput

    public init(channel: GroupChannel, makeParams: @escaping () -> MessageListParams = GroupChannelModel.defaultParams) {
        _model = State(initialValue: GroupChannelModel(channel: channel, makeParams: makeParams))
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
        .navigationTitle(model.channel.title)
        .navigationBarTitleDisplayMode(.inline)
        .modifier(GroupChannelMenu(onLeave: { dismiss() }))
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
        // Runs again when the view reappears, such as after a pushed screen closes. The collection keeps receiving
        // events in the meantime, and the model disposes it when the view goes away.
        .task { await model.startIfNeeded() }
        // Marks the messages read when they load, when a new one arrives, and when the app comes back to the foreground.
        .task(id: MarkAsReadTrigger(lastMessageId: model.messages.last?.messageId, scenePhase: scenePhase)) {
            guard scenePhase == .active, model.messages.isEmpty == false else { return }
            await model.markAsRead()
        }
        .onChange(of: model.isChannelDeleted) { _, isDeleted in
            if isDeleted { dismiss() }
        }
        .errorAlert($model.error)
    }
}

private struct MarkAsReadTrigger: Equatable {
    let lastMessageId: Int64?
    let scenePhase: ScenePhase
}

/// Adds the channel menu to the toolbar. The screen presents what the menu opens, because a presentation attached
/// to a toolbar item closes when the toolbar is rebuilt. Add items with `.groupChannelMenuItems { }`.
struct GroupChannelMenu: ViewModifier {
    let onLeave: () -> Void
    @Environment(GroupChannelModel.self) private var model
    @Environment(\.groupChannelMenuItems) private var extraItems
    @State private var isShowingMembers = false
    @State private var isInviting = false
    @State private var isRenaming = false
    @State private var isConfirmingLeave = false
    @State private var isConfirmingDelete = false
    @State private var error: (any Error)?

    func body(content: Content) -> some View {
        let channel = model.channel
        content
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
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
                        Label("More", systemImage: "ellipsis.circle")
                    }
                    .accessibilityIdentifier("channel.menu")
                }
            }
            .sheet(isPresented: $isShowingMembers) {
                NavigationStack {
                    MemberListView(channel: model.channel)
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Done") { isShowingMembers = false }
                                    .accessibilityIdentifier("sheet.done")
                            }
                        }
                }
            }
            .sheet(isPresented: $isInviting) {
                InviteMembersView(channel: model.channel)
            }
            .textPrompt("Rename Channel", isPresented: $isRenaming, initialText: model.channel.name) { name in
                let params = GroupChannelUpdateParams()
                params.name = name
                run { try await model.channel.update(params: params) }
            }
            .confirmationDialog("Leave this channel?", isPresented: $isConfirmingLeave, titleVisibility: .visible) {
                Button("Leave", role: .destructive) {
                    run {
                        try await model.channel.leave()
                        onLeave()
                    }
                }
            }
            .confirmationDialog("Delete this channel?", isPresented: $isConfirmingDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    run {
                        try await model.channel.delete()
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

struct InviteMembersView: View {
    let channel: GroupChannel
    @Environment(\.dismiss) private var dismiss
    @State private var selectedUsers: [User] = []
    @State private var isInviting = false
    @State private var error: (any Error)?

    init(channel: GroupChannel) {
        self.channel = channel
    }

    var body: some View {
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
                                isInviting = true
                                defer { isInviting = false }
                                do {
                                    try await channel.inviteUsers(selectedUsers)
                                    dismiss()
                                } catch {
                                    self.error = error
                                }
                            }
                        }
                        .disabled(selectedUsers.isEmpty || isInviting)
                        .accessibilityIdentifier("invite.confirm")
                    }
                }
                .errorAlert($error)
        }
    }
}

/// Pass `row` to add actions per member, such as mute or ban.
public struct MemberListView<Accessory: View>: View {
    let channel: GroupChannel
    let title: String
    let reloadID: Int
    let accessory: (Member) -> Accessory
    @State private var members: PagedListModel<Member>

    /// - Parameter reloadID: Change it to load the members again, for example after changing a member's role.
    public init(
        channel: GroupChannel,
        title: String = "Members",
        reloadID: Int = 0,
        source: @escaping @MainActor () -> PageSource<Member>,
        @ViewBuilder accessory: @escaping (Member) -> Accessory
    ) {
        self.channel = channel
        self.title = title
        self.reloadID = reloadID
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
                .accessibilityIdentifier("member.\(member.userId)")
            }
            if members.hasNext, members.items.isEmpty == false {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .task(id: members.items.count) { await members.loadNextPage() }
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: reloadID) { await members.reload() }
        .refreshable { await members.reload() }
        .errorAlert($members.error)
    }
}

public extension MemberListView where Accessory == EmptyView {
    init(channel: GroupChannel) {
        self.init(channel: channel, source: { .members(of: channel) }, accessory: { _ in EmptyView() })
    }
}
