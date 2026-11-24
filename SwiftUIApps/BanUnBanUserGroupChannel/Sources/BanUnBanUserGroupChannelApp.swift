//
//  BanUnBanUserGroupChannelApp.swift
//  BanUnBanUserGroupChannelSwiftUI
//
//  Operators can ban members of a group channel with `banUser(userId:seconds:description:)`.
//  A banned user leaves the channel and cannot join it again until the ban ends or an operator
//  calls `unbanUser(userId:)`. The banned user receives `userWasBanned` through `GroupChannelDelegate`.
//

import SwiftUI
import SwiftUICommonModule
@preconcurrency import SendbirdChatSDK

@main
struct BanUnBanUserGroupChannelApp: App {
    init() {
        SampleEnvironment.initializeSendbirdChat()
    }

    var body: some Scene {
        WindowGroup {
            GroupChannelSampleView(title: "Ban/Unban Users") { channel in
                BanChannelView(channel: channel)
            }
            .modifier(BannedAlertModifier())
        }
    }
}

/// The channel screen with a "Ban Members" menu item for operators. It closes when the current user is banned.
struct BanChannelView: View {
    let channel: GroupChannel
    @State private var isManagingBans = false
    @Environment(BanNotice.self) private var banNotice
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        GroupChannelView(channel: channel)
            .groupChannelMenuItems { channel in
                if channel.myRole == .operator {
                    Button("Ban Members", systemImage: "nosign") { isManagingBans = true }
                }
            }
            .onChange(of: banNotice.bannedChannel) { _, bannedChannel in
                // A banned user is no longer a member, so the channel screen closes.
                // The message collection also reports the channel as deleted, but `GroupChannelView` may not
                // close while the ban alert is presented, so this screen closes itself too.
                if bannedChannel?.url == channel.channelURL { dismiss() }
            }
            .sheet(isPresented: $isManagingBans) {
                NavigationStack {
                    BanMembersView(channel: channel)
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Done") { isManagingBans = false }
                                    .accessibilityIdentifier("sheet.done")
                            }
                        }
                }
            }
    }
}

/// Bans members of the channel, and unbans the banned users.
struct BanMembersView: View {
    enum Page: String, CaseIterable {
        case members = "Members"
        case banned = "Banned"
    }

    /// How long a ban lasts. `-1` bans a user until an operator unbans them.
    static let banSeconds = 600

    let channel: GroupChannel
    @State private var page = Page.members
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
            .accessibilityIdentifier("ban.page")

            switch page {
            case .members:
                MemberListView(channel: channel, title: "Ban Members", source: { .members(of: channel) }) { member in
                    if member.userId != SendbirdChat.getCurrentUser()?.userId {
                        Button("Ban", role: .destructive) {
                            run { try await channel.banUser(userId: member.userId, seconds: Self.banSeconds, description: "Banned in the sample") }
                        }
                        .buttonStyle(.bordered)
                    }
                }
                .id(listID)
            case .banned:
                BannedUserListView(channel: channel) { user in
                    Button("Unban") {
                        run { try await channel.unbanUser(userId: user.userId) }
                    }
                    .buttonStyle(.bordered)
                }
                .id(listID)
            }
        }
        .errorAlert($error)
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

/// The banned users of a channel, loaded with a `BannedUserListQuery`. Only operators can list them.
struct BannedUserListView<Accessory: View>: View {
    let accessory: (RestrictedUser) -> Accessory
    @State private var users: PagedListModel<RestrictedUser>

    init(channel: GroupChannel, @ViewBuilder accessory: @escaping (RestrictedUser) -> Accessory) {
        self.accessory = accessory
        _users = State(initialValue: PagedListModel {
            let query = channel.createBannedUserListQuery { $0.limit = 20 }
            return PageSource(hasNext: { query?.hasNext ?? false }, loadNext: { try await query?.loadNextPage() ?? [] })
        })
    }

    var body: some View {
        List {
            ForEach(users.items, id: \.userId) { user in
                HStack {
                    AvatarView(user: user, size: 36)
                    VStack(alignment: .leading) {
                        Text(user.displayName)
                        if let info = user.restrictionInfo {
                            RestrictionText(info: info)
                        }
                    }
                    Spacer()
                    accessory(user)
                }
                .accessibilityIdentifier("banned.\(user.userId)")
            }
            if users.hasNext {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .task { await users.loadNextPage() }
            }
        }
        .overlay {
            if users.items.isEmpty, users.hasNext == false {
                EmptyStateView("No Banned Users", systemImage: "nosign")
            }
        }
        .navigationTitle("Banned Users")
        .navigationBarTitleDisplayMode(.inline)
        .errorAlert($users.error)
    }
}

/// The reason and the end of a ban.
struct RestrictionText: View {
    let info: RestrictionInfo

    var body: some View {
        Group {
            if info.endAt > 0 {
                Text("\(info.desc ?? "Banned") until \(Date(timeIntervalSince1970: TimeInterval(info.endAt) / 1000), style: .time)")
            } else {
                Text(info.desc ?? "Banned")
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }
}

// MARK: - Ban events

/// The channel the current user was last banned from.
@MainActor
@Observable
final class BanNotice {
    struct BannedChannel: Equatable {
        let url: String
        let name: String
    }

    var bannedChannel: BannedChannel?
}

/// Listens to ban events while the app runs, tells the current user when an operator bans them,
/// and puts the `BanNotice` in the environment, so the banned channel's screen can close itself.
struct BannedAlertModifier: ViewModifier {
    @State private var notice = BanNotice()
    @State private var events = BanEvents()
    private let identifier = "BanUnBanUserGroupChannel.BanEvents"

    func body(content: Content) -> some View {
        content
            .environment(notice)
            .alert(
                "You were banned",
                isPresented: Binding(get: { notice.bannedChannel != nil }, set: { if $0 == false { notice.bannedChannel = nil } }),
                presenting: notice.bannedChannel
            ) { _ in
                Button("OK", role: .cancel) { }
            } message: { channel in
                Text("An operator banned you from \(channel.name).")
            }
            .onAppear {
                events.onBanned = { [notice] channel in
                    notice.bannedChannel = BanNotice.BannedChannel(url: channel.channelURL, name: channel.name)
                }
                SendbirdChat.addChannelDelegate(events, identifier: identifier)
            }
            .onDisappear {
                SendbirdChat.removeChannelDelegate(forIdentifier: identifier)
            }
    }
}

/// Receives the ban events of all channels on the main queue, where the SDK calls delegates by default.
@MainActor
final class BanEvents: NSObject, @preconcurrency GroupChannelDelegate {
    var onBanned: (BaseChannel) -> Void = { _ in }

    func channel(_ channel: BaseChannel, userWasBanned user: RestrictedUser) {
        // The delegate also receives the bans of open channels, which this sample does not use.
        guard channel is GroupChannel, user.userId == SendbirdChat.getCurrentUser()?.userId else { return }
        onBanned(channel)
    }
}

// MARK: - Async wrappers

@MainActor
extension BaseChannel {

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

@MainActor
extension BannedUserListQuery {
    /// Loads the next page of banned users.
    func loadNextPage() async throws -> [RestrictedUser] {
        try await withSendbirdResult { completion in loadNextPage(completionHandler: completion) }
    }
}
