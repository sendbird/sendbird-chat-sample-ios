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
    @State private var error: Error?

    init() {
        SampleEnvironment.initializeSendbirdChat()
    }

    var body: some Scene {
        WindowGroup {
            GroupChannelSampleView(title: "Mark As Read")
                .groupChannelRowAccessory { channel in
                    UnreadCountLabel(channel: channel)
                }
                .groupChannelSwipeActions { channel in
                    MarkAsReadButton(channel: channel) { error = $0 }
                }
                .groupChannelListToolbarItems {
                    MarkAllAsReadButton()
                }
                .groupChannelHeader { channel in
                    ReadReceiptBanner(channel: channel)
                }
                .errorAlert($error)
        }
    }
}

// MARK: - Channel list

struct UnreadCountLabel: View {
    let channel: GroupChannel
    @Environment(\.channelRevision) private var revision

    var body: some View {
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
    let onError: (Error) -> Void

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
    @State private var error: Error?

    var body: some View {
        Button("Read All") {
            Task {
                // The SDK fails a call made within a second of the previous one with `markAsReadRateLimitExceeded`.
                isMarking = true
                let start = ContinuousClock.now
                do {
                    try await SendbirdChat.markAllChannelsAsRead()
                } catch {
                    self.error = error
                }
                try? await Task.sleep(until: start + .seconds(1))
                isMarking = false
            }
        }
        .disabled(isMarking)
        .accessibilityIdentifier("channelList.readAll")
        .errorAlert($error)
    }
}

// MARK: - Read receipts

/// Lists the members who read the channel since the current user's last message.
struct ReadReceiptBanner: View {
    let channel: GroupChannel
    @Environment(GroupChannelModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @State private var events: ReadEvents?
    @State private var readerIds: [String] = []
    /// The SDK replaces a delegate added with the same identifier, so each banner uses its own.
    @State private var delegateIdentifier = UUID().uuidString

    var body: some View {
        Group {
            if readerIds.isEmpty == false {
                Label("Read by \(readerNames)", systemImage: "checkmark.circle.fill")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(.bar)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("readReceipt")
            } else {
                // Keeps a view in place while nobody read the channel, so `onAppear` runs.
                Color.clear.frame(height: 0)
            }
        }
        .onAppear { startListening() }
        .onDisappear { stopListening() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await model.markAsRead() } }
        }
        .onChange(of: lastSentMessageId) { readerIds = [] }
    }

    private var lastSentMessageId: Int64? {
        model.messages.last { $0.isMine && $0.sendingStatus == .succeeded }?.messageId
    }

    private var readerNames: String {
        readerIds.map { userId in
            channel.members.first { $0.userId == userId }?.displayName ?? userId
        }
        .joined(separator: ", ")
    }

    private func startListening() {
        let events = ReadEvents(channelURL: channel.channelURL)
        events.onRead = { userIds in
            // The event also arrives when the current user reads the channel. Show only the other members.
            let currentUserId = SendbirdChat.getCurrentUser()?.userId
            for userId in userIds where userId != currentUserId && readerIds.contains(userId) == false {
                readerIds.append(userId)
            }
        }
        // The SDK keeps a weak reference to the delegate, so the view keeps it in its state.
        self.events = events
        SendbirdChat.addChannelDelegate(events, identifier: delegateIdentifier)
    }

    private func stopListening() {
        SendbirdChat.removeChannelDelegate(forIdentifier: delegateIdentifier)
        events = nil
    }
}

/// The SDK calls delegates on the main queue by default.
@MainActor
final class ReadEvents: NSObject, @preconcurrency GroupChannelDelegate {
    let channelURL: String
    var onRead: ([String]) -> Void = { _ in }

    init(channelURL: String) {
        self.channelURL = channelURL
    }

    func channel(_ channel: GroupChannel, userDidMarkAsRead userIds: [String]) {
        guard channel.channelURL == channelURL else { return }
        onRead(userIds)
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
