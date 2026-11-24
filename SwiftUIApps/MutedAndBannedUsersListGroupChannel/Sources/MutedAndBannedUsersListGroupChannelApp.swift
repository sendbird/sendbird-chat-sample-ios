//
//  MutedAndBannedUsersListGroupChannelApp.swift
//  MutedAndBannedUsersListGroupChannelSwiftUI
//
//  Operators can list the muted users of a group channel with `createMutedUserListQuery()`
//  and the banned users with `createBannedUserListQuery()`. Both queries return `RestrictedUser`s,
//  whose `restrictionInfo` holds the reason and the end of the restriction.
//  To have users to list, the sample also mutes and bans members, and lifts the restrictions.
//

import SwiftUI
import SwiftUICommonModule
@preconcurrency import SendbirdChatSDK

@main
struct MutedAndBannedUsersListGroupChannelApp: App {
    init() {
        SampleEnvironment.initializeSendbirdChat()
    }

    var body: some Scene {
        WindowGroup {
            GroupChannelSampleView(title: "Muted and Banned Users") { channel in
                RestrictedUsersChannelView(channel: channel)
            }
        }
    }
}

/// The channel screen with a "Muted and Banned Users" menu item for operators.
struct RestrictedUsersChannelView: View {
    let channel: GroupChannel
    @State private var isShowingRestrictedUsers = false

    var body: some View {
        GroupChannelView(channel: channel)
            .groupChannelMenuItems { channel in
                if channel.myRole == .operator {
                    Button("Muted and Banned Users", systemImage: "person.crop.circle.badge.xmark") {
                        isShowingRestrictedUsers = true
                    }
                }
            }
            .sheet(isPresented: $isShowingRestrictedUsers) {
                NavigationStack {
                    RestrictedUsersView(channel: channel)
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Done") { isShowingRestrictedUsers = false }
                                    .accessibilityIdentifier("sheet.done")
                            }
                        }
                }
            }
    }
}

/// The members, the muted users and the banned users of a channel.
struct RestrictedUsersView: View {
    enum Page: String, CaseIterable {
        case members = "Members"
        case muted = "Muted"
        case banned = "Banned"
    }

    /// How long a mute or a ban lasts, in seconds. For a ban, `-1` bans a user until an operator unbans them.
    static let restrictionSeconds = 600

    let channel: GroupChannel
    @State private var page = Page.muted
    /// Recreates the lists after a change, so they load the new state from the server.
    @State private var listID = UUID()
    @State private var error: Error?

    var body: some View {
        VStack(spacing: 0) {
            Picker("List", selection: $page) {
                ForEach(Page.allCases, id: \.self) { Text($0.rawValue) }
            }
            .pickerStyle(.segmented)
            .padding()

            Group {
                switch page {
                case .members:
                    MemberListView(channel: channel, title: "Members", source: { .members(of: channel) }) { member in
                        if member.userId != SendbirdChat.getCurrentUser()?.userId {
                            memberActions(member)
                        }
                    }
                case .muted:
                    RestrictedUserListView(title: "Muted Users", emptyTitle: "No Muted Users", source: { .mutedUsers(of: channel) }) { user in
                        Button("Unmute") { run { try await channel.unmuteUser(userId: user.userId) } }
                            .buttonStyle(.bordered)
                    }
                case .banned:
                    RestrictedUserListView(title: "Banned Users", emptyTitle: "No Banned Users", source: { .bannedUsers(of: channel) }) { user in
                        Button("Unban") { run { try await channel.unbanUser(userId: user.userId) } }
                            .buttonStyle(.bordered)
                    }
                }
            }
            .id(listID)
        }
        .errorAlert($error)
    }

    /// Mute and Ban buttons, so the sample has users to list.
    @ViewBuilder
    private func memberActions(_ member: Member) -> some View {
        HStack {
            if member.isMuted == false {
                Button("Mute") {
                    run { try await channel.muteUser(userId: member.userId, seconds: Self.restrictionSeconds, description: "Muted in the sample") }
                }
            }
            Button("Ban", role: .destructive) {
                run { try await channel.banUser(userId: member.userId, seconds: Self.restrictionSeconds, description: "Banned in the sample") }
            }
        }
        .buttonStyle(.bordered)
    }

    private func run(_ action: @escaping @MainActor () async throws -> Void) {
        Task {
            do {
                try await action()
                listID = UUID()
            } catch {
                self.error = error
            }
        }
    }
}

/// A list of muted or banned users with the reason and the end of each restriction.
struct RestrictedUserListView<Accessory: View>: View {
    let title: String
    let emptyTitle: String
    let accessory: (RestrictedUser) -> Accessory
    @State private var users: PagedListModel<RestrictedUser>

    init(
        title: String,
        emptyTitle: String,
        source: @escaping @MainActor () -> PageSource<RestrictedUser>,
        @ViewBuilder accessory: @escaping (RestrictedUser) -> Accessory
    ) {
        self.title = title
        self.emptyTitle = emptyTitle
        self.accessory = accessory
        _users = State(initialValue: PagedListModel(source))
    }

    var body: some View {
        List {
            ForEach(users.items, id: \.userId) { user in
                HStack {
                    AvatarView(user: user, size: 36)
                    VStack(alignment: .leading) {
                        Text(user.displayName)
                        if let info = user.restrictionInfo {
                            Text(restrictionDescription(info))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    accessory(user)
                }
                .accessibilityIdentifier("restricted.\(user.userId)")
            }
            if users.hasNext {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .task { await users.loadNextPage() }
            }
        }
        .overlay {
            if users.items.isEmpty, users.hasNext == false {
                EmptyStateView(emptyTitle, systemImage: "person.crop.circle.badge.checkmark")
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await users.reload() }
        .errorAlert($users.error)
    }

    /// `endAt` is in milliseconds, and -1 for a mute without an end. The server stores a ban without an end
    /// (`seconds: -1`) as ending 10 years later.
    private func restrictionDescription(_ info: RestrictionInfo) -> String {
        let reason = info.desc ?? (info.restrictionType == .muted ? "Muted" : "Banned")
        guard info.endAt > 0 else { return reason }
        let end = Date(timeIntervalSince1970: TimeInterval(info.endAt) / 1000)
        return "\(reason), until \(end.formatted(date: .abbreviated, time: .shortened))"
    }
}

// MARK: - Queries

@MainActor
extension PageSource where Item == RestrictedUser {

    /// The muted users of a channel. Only operators can list them.
    static func mutedUsers(of channel: GroupChannel) -> PageSource<RestrictedUser> {
        restrictedUsers(channel.createMutedUserListQuery { $0.limit = 20 })
    }

    /// The banned users of a channel. Only operators can list them.
    static func bannedUsers(of channel: GroupChannel) -> PageSource<RestrictedUser> {
        restrictedUsers(channel.createBannedUserListQuery { $0.limit = 20 })
    }

    private static func restrictedUsers(_ query: (any RestrictedUserListQuery)?) -> PageSource<RestrictedUser> {
        PageSource(hasNext: { query?.hasNext ?? false }, loadNext: { try await query?.loadNextPage() ?? [] })
    }
}

@MainActor
extension RestrictedUserListQuery {
    /// Loads the next page of muted or banned users.
    func loadNextPage() async throws -> [RestrictedUser] {
        try await withSendbirdResult { completion in loadNextPage(completionHandler: completion) }
    }
}

// MARK: - Async wrappers

@MainActor
extension BaseChannel {

    /// Mutes a user for `seconds`. The user can read but not send messages until the mute ends.
    func muteUser(userId: String, seconds: Int, description: String?) async throws {
        try await withSendbirdCompletion { completion in
            muteUser(userId: userId, seconds: seconds, description: description, completionHandler: completion)
        }
    }

    /// Lifts the mute of a user.
    func unmuteUser(userId: String) async throws {
        try await withSendbirdCompletion { completion in
            unmuteUser(userId: userId, completionHandler: completion)
        }
    }

    /// Bans a user for `seconds`. The user leaves the channel and cannot join it until the ban ends.
    func banUser(userId: String, seconds: Int, description: String?) async throws {
        try await withSendbirdCompletion { completion in
            banUser(userId: userId, seconds: seconds, description: description, completionHandler: completion)
        }
    }

    /// Lifts the ban of a user. The user can join the channel again when invited.
    func unbanUser(userId: String) async throws {
        try await withSendbirdCompletion { completion in
            unbanUser(userId: userId, completionHandler: completion)
        }
    }
}
