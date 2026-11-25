//
//  MarkAsReadGroupChannelApp.swift
//  MarkAsReadGroupChannelSwiftUI
//
//  Mark the messages of group channels as read: one channel with `GroupChannel.markAsRead`,
//  or every channel with `SendbirdChat.markAsReadAll`, and see in real time when other members
//  read the channel with `GroupChannelDelegate.channel(_:userDidMarkAsRead:)`.
//
//  The shared channel screen marks the channel as read when it opens and when new messages arrive;
//  this sample also does it when the app returns to the foreground.
//

import SwiftUI
import SwiftUICommonModule
@preconcurrency import SendbirdChatSDK

@main
struct MarkAsReadGroupChannelApp: App {
    /// The swipe action's view goes away when the swipe closes, so its error is shown here.
    @State private var error: (any Error)?

    init() {
        SampleEnvironment.initializeSendbirdChat()
    }

    var body: some Scene {
        WindowGroup {
            GroupChannelSampleView(title: "Mark As Read") { channel in
                MarkAsReadChannelView(channel: channel)
            }
            .groupChannelRowAccessory { item in
                UnreadCountLabel(item: item)
            }
            .groupChannelSwipeActions { channel in
                MarkAsReadButton(channel: channel) { error = $0 }
            }
            .groupChannelListToolbarItems {
                MarkAllAsReadButton()
            }
            .errorAlert($error)
        }
    }
}

// MARK: - Channel list

struct UnreadCountLabel: View {
    let item: ChannelItem

    var body: some View {
        let channel = item.channel
        if channel.unreadMessageCount > 0 {
            Label("\(channel.unreadMessageCount) unread", systemImage: "envelope.badge")
                .font(.caption)
                .foregroundStyle(.red)
        }
    }
}

/// The SDK resets the channel's unread count once the server confirms, and the list shows it.
struct MarkAsReadButton: View {
    let channel: GroupChannel
    let onError: (any Error) -> Void

    var body: some View {
        Button("Mark as Read", systemImage: "envelope.open") {
            Task {
                do {
                    try await channel.markAsRead()
                } catch {
                    onError(error)
                }
            }
        }
        .tint(.blue)
    }
}

/// The channel list updates when the server reports the changed channels.
struct MarkAllAsReadButton: View {
    @State private var isMarking = false
    @State private var error: (any Error)?

    var body: some View {
        Button("Read All") {
            Task {
                // The SDK fails a call made within a second of the previous one with `markAsReadRateLimitExceeded`.
                // It records the time of the call slightly after `start`, so the button waits a little longer.
                isMarking = true
                let start = ContinuousClock.now
                do {
                    try await SendbirdChat.markAllChannelsAsRead()
                } catch {
                    self.error = error
                }
                try? await Task.sleep(until: start + .milliseconds(1100))
                isMarking = false
            }
        }
        .disabled(isMarking)
        .accessibilityIdentifier("channelList.readAll")
        .errorAlert($error)
    }
}

// MARK: - Channel screen

struct MarkAsReadChannelView: View {
    let channel: GroupChannel
    @State private var readReceipts: ReadReceiptsModel

    init(channel: GroupChannel) {
        self.channel = channel
        _readReceipts = State(initialValue: ReadReceiptsModel(channelURL: channel.channelURL))
    }

    var body: some View {
        GroupChannelView(channel: channel)
            .groupChannelHeader { _ in
                ReadReceiptBanner()
            }
            .environment(readReceipts)
            .markAsReadOnForeground(channel)
            .task { readReceipts.start() }
    }
}

extension View {
    func markAsReadOnForeground(_ channel: GroupChannel) -> some View {
        modifier(MarkAsReadOnForeground(channel: channel))
    }
}

struct MarkAsReadOnForeground: ViewModifier {
    let channel: GroupChannel
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        content
            .task(id: scenePhase) {
                guard scenePhase == .active else { return }
                try? await channel.markAsRead()
            }
    }
}

// MARK: - Read receipts

/// Collects the other members who read the channel, from `channel(_:userDidMarkAsRead:)`.
@MainActor
@Observable
final class ReadReceiptsModel {
    private(set) var readerIds: [String] = []

    /// The SDK keeps a weak reference to the delegate, so the model keeps it.
    @ObservationIgnored private let events = ReadEvents()
    @ObservationIgnored private let identifier = "ReadReceiptsModel.\(UUID().uuidString)"

    init(channelURL: String) {
        events.channelURL = channelURL
        events.onRead = { [weak self] userIds in self?.add(userIds) }
    }

    isolated deinit {
        SendbirdChat.removeChannelDelegate(forIdentifier: identifier)
    }

    func start() {
        SendbirdChat.addChannelDelegate(events, identifier: identifier)
    }

    func reset() {
        readerIds = []
    }

    private func add(_ userIds: [String]) {
        // The event also arrives when the current user reads the channel. Keep only the other members.
        let currentUserId = SendbirdChat.getCurrentUser()?.userId
        for userId in userIds where userId != currentUserId && readerIds.contains(userId) == false {
            readerIds.append(userId)
        }
    }
}

/// The SDK calls delegates on the main queue by default.
@MainActor
final class ReadEvents: NSObject, @preconcurrency GroupChannelDelegate {
    var channelURL = ""
    var onRead: ([String]) -> Void = { _ in }

    func channel(_ channel: GroupChannel, userDidMarkAsRead userIds: [String]) {
        guard channel.channelURL == channelURL else { return }
        onRead(userIds)
    }
}

/// Lists the members who read the channel since the current user's last message.
struct ReadReceiptBanner: View {
    @Environment(GroupChannelModel.self) private var model
    @Environment(ReadReceiptsModel.self) private var readReceipts

    var body: some View {
        VStack(spacing: 0) {
            if readReceipts.readerIds.isEmpty == false {
                Label("Read by \(readerNames)", systemImage: "checkmark.circle.fill")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(.bar)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("readReceipt")
            }
        }
        .onChange(of: lastSentMessageId) { readReceipts.reset() }
    }

    private var lastSentMessageId: Int64? {
        model.messages.last { $0.isMine && $0.sendingStatus == .succeeded }?.messageId
    }

    private var readerNames: String {
        let members = model.channel.members
        return readReceipts.readerIds.map { userId in
            members.first { $0.userId == userId }?.displayName ?? userId
        }
        .joined(separator: ", ")
    }
}

// MARK: - Async wrappers

@MainActor
extension SendbirdChat {
    static func markAllChannelsAsRead() async throws {
        try await withSendbirdCompletion { completion in
            markAsReadAll(completionHandler: completion)
        }
    }
}
