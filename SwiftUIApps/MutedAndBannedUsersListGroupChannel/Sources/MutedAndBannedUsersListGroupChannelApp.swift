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

struct RestrictedUsersChannelView: View {
    let channel: GroupChannel
    @State private var sheet = RestrictedUsersSheet()

    var body: some View {
        GroupChannelView(channel: channel)
            .groupChannelMenuItems(RestrictedUsersChannelMenu())
            .environment(sheet)
            .sheet(isPresented: $sheet.isPresented) {
                NavigationStack {
                    RestrictedUsersView(channel: channel)
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Done") { sheet.isPresented = false }
                            }
                        }
                }
            }
    }
}

@MainActor
@Observable
final class RestrictedUsersSheet {
    var isPresented = false
}

struct RestrictedUsersChannelMenu: ContentProvider {
    func makeBody(_ channel: GroupChannel) -> some View {
        if channel.myRole == .operator {
            RestrictedUsersButton()
        }
    }
}

struct RestrictedUsersButton: View {
    @Environment(RestrictedUsersSheet.self) private var sheet

    var body: some View {
        Button("Muted and Banned Users", systemImage: "person.crop.circle.badge.xmark") { sheet.isPresented = true }
    }
}

struct RestrictedUsersView: View {
    enum Page: String, CaseIterable {
        case members = "Members"
        case muted = "Muted"
        case banned = "Banned"
    }

    /// In seconds. For a ban, `-1` bans without an end, which the server stores as ending 10 years later.
    static let restrictionSeconds = 600

    let channel: GroupChannel
    @State private var page = Page.muted
    /// Changing it reloads the lists, which shows the new state from the server.
    @State private var reloadID = 0
    @State private var error: (any Error)?

    var body: some View {
        VStack(spacing: 0) {
            Picker("List", selection: $page) {
                ForEach(Page.allCases, id: \.self) { Text($0.rawValue) }
            }
            .pickerStyle(.segmented)
            .padding()

            switch page {
            case .members:
                MemberListView(title: "Members", reloadID: reloadID, source: { .members(of: channel) }) { member in
                    if member.userId != SendbirdChat.getCurrentUser()?.userId {
                        memberActions(member)
                    }
                }
            case .muted:
                RestrictedUserListView(title: "Muted Users", emptyTitle: "No Muted Users", reloadID: reloadID, source: { .mutedUsers(of: channel) }) { user in
                    Button("Unmute") { run { try await channel.unmuteUser(userId: user.userId) } }
                        .buttonStyle(.bordered)
                }
            case .banned:
                RestrictedUserListView(title: "Banned Users", emptyTitle: "No Banned Users", reloadID: reloadID, source: { .bannedUsers(of: channel) }) { user in
                    Button("Unban") { run { try await channel.unbanUser(userId: user.userId) } }
                        .buttonStyle(.bordered)
                }
            }
        }
        .errorAlert($error)
    }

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
                reloadID += 1
            } catch {
                self.error = error
            }
        }
    }
}

struct RestrictedUserListView<Accessory: View>: View {
    let title: String
    let emptyTitle: String
    let reloadID: Int
    let accessory: (RestrictedUser) -> Accessory
    @State private var users: PagedListModel<RestrictedUser>

    /// - Parameter reloadID: Change it to load the users again, for example after lifting a restriction.
    init(
        title: String,
        emptyTitle: String,
        reloadID: Int,
        source: @escaping @MainActor () -> PageSource<RestrictedUser>,
        @ViewBuilder accessory: @escaping (RestrictedUser) -> Accessory
    ) {
        self.title = title
        self.emptyTitle = emptyTitle
        self.reloadID = reloadID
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
            }
            if users.hasNext, users.items.isEmpty == false {
                NextPageRow(id: users.items.count, hasFailed: users.hasFailedNextPage, load: users.loadNextPage)
            }
        }
        .overlay {
            if users.hasLoaded, users.items.isEmpty {
                ContentUnavailableView(emptyTitle, systemImage: "person.crop.circle.badge.checkmark")
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: reloadID) { await users.reload() }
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

    /// Only operators can list them.
    static func mutedUsers(of channel: GroupChannel) -> PageSource<RestrictedUser> {
        restrictedUsers(channel.createMutedUserListQuery { $0.limit = 20 })
    }

    /// Only operators can list them.
    static func bannedUsers(of channel: GroupChannel) -> PageSource<RestrictedUser> {
        restrictedUsers(channel.createBannedUserListQuery { $0.limit = 20 })
    }

    private static func restrictedUsers(_ query: (any RestrictedUserListQuery)?) -> PageSource<RestrictedUser> {
        PageSource(hasNext: { query?.hasNext ?? false }, loadNext: { try await query?.loadNextPage() ?? [] })
    }
}

@MainActor
extension RestrictedUserListQuery {
    func loadNextPage() async throws -> [RestrictedUser] {
        try await withSendbirdResult { completion in loadNextPage(completionHandler: completion) }
    }
}

// MARK: - Async wrappers
// Async wrappers of the SDK's completion handler methods, written for this sample. The SDK doesn't have these methods.

@MainActor
extension BaseChannel {

    func muteUser(userId: String, seconds: Int, description: String?) async throws {
        try await withSendbirdCompletion { completion in
            muteUser(userId: userId, seconds: seconds, description: description, completionHandler: completion)
        }
    }

    func unmuteUser(userId: String) async throws {
        try await withSendbirdCompletion { completion in
            unmuteUser(userId: userId, completionHandler: completion)
        }
    }

    /// The user leaves the channel and cannot join it until the ban ends.
    func banUser(userId: String, seconds: Int, description: String?) async throws {
        try await withSendbirdCompletion { completion in
            banUser(userId: userId, seconds: seconds, description: description, completionHandler: completion)
        }
    }

    /// The user can join the channel again when invited.
    func unbanUser(userId: String) async throws {
        try await withSendbirdCompletion { completion in
            unbanUser(userId: userId, completionHandler: completion)
        }
    }
}
