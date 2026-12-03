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

struct BanChannelView: View {
    let channel: GroupChannel
    @State private var sheet = BanMembersSheet()
    @Environment(BanNotice.self) private var banNotice
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        GroupChannelView(channel: channel)
            .groupChannelMenuItems(BanMembersChannelMenu())
            .onChange(of: banNotice.bannedChannel) { _, bannedChannel in
                // The message collection usually reports the channel as deleted too, but `GroupChannelView`
                // may not close while the ban alert is presented.
                if bannedChannel?.url == channel.channelURL { dismiss() }
            }
            .environment(sheet)
            .sheet(isPresented: $sheet.isPresented) {
                NavigationStack {
                    BanMembersView(channel: channel)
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
final class BanMembersSheet {
    var isPresented = false
}

struct BanMembersChannelMenu: ContentProvider {
    func makeBody(_ channel: GroupChannel) -> some View {
        if channel.myRole == .operator {
            BanMembersButton()
        }
    }
}

struct BanMembersButton: View {
    @Environment(BanMembersSheet.self) private var sheet

    var body: some View {
        Button("Ban Members", systemImage: "nosign") { sheet.isPresented = true }
    }
}

struct BanMembersView: View {
    enum Page: String, CaseIterable {
        case members = "Members"
        case banned = "Banned"
    }

    /// `-1` bans without an end. The server stores it as ending 10 years later.
    static let banSeconds = 600

    let channel: GroupChannel
    @State private var page = Page.members
    /// Changes after a ban or unban, to reload the lists from the server.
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
                MemberListView(title: "Ban Members", reloadID: reloadID, source: { .members(of: channel) }) { member in
                    if member.userId != SendbirdChat.getCurrentUser()?.userId {
                        Button("Ban", role: .destructive) {
                            run { try await channel.banUser(userId: member.userId, seconds: Self.banSeconds, description: "Banned in the sample") }
                        }
                        .buttonStyle(.bordered)
                    }
                }
            case .banned:
                BannedUserListView(channel: channel, reloadID: reloadID) { user in
                    Button("Unban") {
                        run { try await channel.unbanUser(userId: user.userId) }
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
        .errorAlert($error)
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

/// Only operators can list banned users.
struct BannedUserListView<Accessory: View>: View {
    let reloadID: Int
    let accessory: (RestrictedUser) -> Accessory
    @State private var users: PagedListModel<RestrictedUser>

    /// - Parameter reloadID: Change it to load the banned users again.
    init(channel: GroupChannel, reloadID: Int, @ViewBuilder accessory: @escaping (RestrictedUser) -> Accessory) {
        self.reloadID = reloadID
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
            }
            if users.hasNext, users.items.isEmpty == false {
                NextPageRow(id: users.items.count, hasFailed: users.hasFailedNextPage, load: users.loadNextPage)
            }
        }
        .overlay {
            if users.hasLoaded, users.items.isEmpty {
                ContentUnavailableView("No Banned Users", systemImage: "nosign")
            }
        }
        .navigationTitle("Banned Users")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: reloadID) { await users.reload() }
        .refreshable { await users.reload() }
        .errorAlert($users.error)
    }
}

struct RestrictionText: View {
    let info: RestrictionInfo

    var body: some View {
        Group {
            if info.endAt > 0 {
                // A ban without an end (`seconds: -1`) is stored as ending 10 years later, so the date is shown too.
                let end = Date(timeIntervalSince1970: TimeInterval(info.endAt) / 1000)
                Text("\(info.desc ?? "Banned") until \(end.formatted(date: .abbreviated, time: .shortened))")
            } else {
                Text(info.desc ?? "Banned")
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }
}

// MARK: - Ban events

@MainActor
@Observable
final class BanNotice {
    struct BannedChannel: Equatable {
        let url: String
        let name: String
    }

    var bannedChannel: BannedChannel?

    @ObservationIgnored private let events = BanEvents()
    @ObservationIgnored private let identifier = "BanNotice.\(UUID().uuidString)"

    init() {
        events.onBanned = { [weak self] channel in
            self?.bannedChannel = BannedChannel(url: channel.channelURL, name: channel.name)
        }
    }

    isolated deinit {
        SendbirdChat.removeChannelDelegate(forIdentifier: identifier)
    }

    func start() {
        SendbirdChat.addChannelDelegate(events, identifier: identifier)
    }
}

struct BannedAlertModifier: ViewModifier {
    @State private var notice = BanNotice()

    func body(content: Content) -> some View {
        content
            .environment(notice)
            .alert(
                "You were banned",
                isPresented: $notice.bannedChannel.isPresent,
                presenting: notice.bannedChannel
            ) { _ in
                Button("OK", role: .cancel) { }
            } message: { channel in
                Text("An operator banned you from \(channel.name).")
            }
            .onAppear { notice.start() }
    }
}

/// The SDK calls delegates on the main queue by default.
@MainActor
final class BanEvents: NSObject, @preconcurrency GroupChannelDelegate {
    var onBanned: (BaseChannel) -> Void = { _ in }

    func channel(_ channel: BaseChannel, userWasBanned user: RestrictedUser) {
        guard user.userId == SendbirdChat.getCurrentUser()?.userId else { return }
        onBanned(channel)
    }
}

// MARK: - Async wrappers
// Async wrappers of the SDK's completion handler methods, written for this sample. The SDK doesn't have these methods.

@MainActor
extension BaseChannel {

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

@MainActor
extension BannedUserListQuery {
    func loadNextPage() async throws -> [RestrictedUser] {
        try await withSendbirdResult { completion in loadNextPage(completionHandler: completion) }
    }
}
