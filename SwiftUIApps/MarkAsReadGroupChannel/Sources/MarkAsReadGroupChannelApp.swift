//
//  MarkAsReadGroupChannelApp.swift
//  MarkAsReadGroupChannelSwiftUI
//
//  Mark the messages of group channels as read: one channel with `GroupChannel.markAsRead`,
//  or every channel with `SendbirdChat.markAsReadAll`, and see in real time when other members
//  read the channel with `GroupChannelDelegate.channel(_:userDidMarkAsRead:)`.
//
//  Mark a channel as read when the user sees its messages: the shared channel screen does it when it opens
//  and when new messages arrive, and this sample also does it when the app returns to the foreground.
//

import SwiftUI
import SwiftUICommonModule
@preconcurrency import SendbirdChatSDK

@main
struct MarkAsReadGroupChannelApp: App {
    /// An error of the swipe action. The swipe action's view goes away when the swipe closes,
    /// so the error is shown here.
    @State private var error: Error?

    init() {
        SampleEnvironment.initializeSendbirdChat()
    }

    var body: some Scene {
        WindowGroup {
            GroupChannelSampleView(title: "Mark As Read")
                // The unread message count of each channel, which marking as read resets.
                .groupChannelRowAccessory { channel in
                    UnreadCountLabel(channel: channel)
                }
                // Marks one channel as read without opening it.
                .groupChannelSwipeActions { channel in
                    MarkAsReadButton(channel: channel) { error = $0 }
                }
                // Marks all channels of the current user as read.
                .groupChannelListToolbarItems {
                    MarkAllAsReadButton()
                }
                // Shows who read the channel, in real time.
                .groupChannelHeader { channel in
                    ReadReceiptBanner(channel: channel)
                }
                .errorAlert($error)
        }
    }
}

// MARK: - Channel list

/// The number of unread messages of the current user in a channel.
struct UnreadCountLabel: View {
    let channel: GroupChannel

    var body: some View {
        if channel.unreadMessageCount > 0 {
            Label("\(channel.unreadMessageCount) unread", systemImage: "envelope.badge")
                .font(.caption)
                .foregroundStyle(.red)
        }
    }
}

/// Marks all messages of a channel as read. The SDK resets the unread count of the channel once the server
/// confirms, and the channel list shows it.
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

/// Marks all messages of all channels of the current user as read.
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

/// Shows the members who marked the channel as read since the screen opened,
/// and marks the channel as read when the app returns to the foreground.
struct ReadReceiptBanner: View {
    let channel: GroupChannel
    @Environment(GroupChannelModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @State private var events: ReadEvents?
    @State private var readerIds: [String] = []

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
    }

    private var readerNames: String {
        readerIds.map { userId in
            channel.members.first { $0.userId == userId }?.displayName ?? userId
        }
        .joined(separator: ", ")
    }

    private var delegateIdentifier: String { "MarkAsRead.\(channel.channelURL)" }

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

/// Receives the read events of one group channel on the main queue, where the SDK calls delegates by default.
@MainActor
final class ReadEvents: NSObject, @preconcurrency GroupChannelDelegate {
    let channelURL: String
    var onRead: ([String]) -> Void = { _ in }

    init(channelURL: String) {
        self.channelURL = channelURL
    }

    /// Called when members, including the current user, mark the channel as read.
    func channel(_ channel: GroupChannel, userDidMarkAsRead userIds: [String]) {
        guard channel.channelURL == channelURL else { return }
        onRead(userIds)
    }
}

// MARK: - Async wrappers

@MainActor
extension SendbirdChat {
    /// Marks all messages of all group channels of the current user as read.
    static func markAllChannelsAsRead() async throws {
        try await withSendbirdCompletion { completion in
            markAsReadAll(completionHandler: completion)
        }
    }
}
