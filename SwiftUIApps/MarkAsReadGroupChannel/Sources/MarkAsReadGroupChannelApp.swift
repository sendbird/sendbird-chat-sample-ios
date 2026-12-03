//
//  MarkAsReadGroupChannelApp.swift
//  MarkAsReadGroupChannelSwiftUI
//
//  Mark the messages of group channels as read: one channel with `GroupChannel.markAsRead`,
//  or every channel with `SendbirdChat.markAsReadAll`, and see which members read your last message
//  with `GroupChannel.getReadMembers(message:includeAllMembers:)`.
//
//  The shared channel screen marks the channel as read when messages load, when a new one arrives,
//  and when the app returns to the foreground.
//

import SwiftUI
import SwiftUICommonModule
@preconcurrency import SendbirdChatSDK

@main
struct MarkAsReadGroupChannelApp: App {
    @State private var swipeActionError = SwipeActionError()

    init() {
        SampleEnvironment.initializeSendbirdChat()
    }

    var body: some Scene {
        WindowGroup {
            GroupChannelSampleView(title: "Mark As Read") { channel in
                MarkAsReadChannelView(channel: channel)
            }
            .groupChannelRowAccessory(UnreadCountRowAccessory())
            .groupChannelSwipeActions(MarkAsReadSwipeActions())
            .groupChannelListToolbarItems(MarkAllAsReadButton())
            .environment(swipeActionError)
            .errorAlert($swipeActionError.error)
        }
    }
}

// MARK: - Channel list

/// The swipe action's view goes away when the swipe closes, so the app shows its error.
@MainActor
@Observable
final class SwipeActionError {
    var error: (any Error)?
}

struct UnreadCountRowAccessory: ContentProvider {
    func makeBody(_ item: ChannelItem) -> some View {
        UnreadCountLabel(item: item)
    }
}

struct MarkAsReadSwipeActions: ContentProvider {
    func makeBody(_ channel: GroupChannel) -> some View {
        MarkAsReadButton(channel: channel)
    }
}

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
    @Environment(SwipeActionError.self) private var swipeActionError

    var body: some View {
        Button("Mark as Read", systemImage: "envelope.open") {
            Task {
                do {
                    try await channel.markAsRead()
                } catch {
                    swipeActionError.error = error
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
                // `markAsReadAll` fails with `markAsReadRateLimitExceeded` when called less than a second
                // after the previous call, so the button stays disabled a little over a second.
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
        .errorAlert($error)
    }
}

// MARK: - Channel screen

struct MarkAsReadChannelView: View {
    let channel: GroupChannel

    var body: some View {
        GroupChannelView(channel: channel)
            .groupChannelHeader(ReadReceiptBanner())
    }
}

// MARK: - Read receipts

/// Lists the other members who read the current user's last sent message. The channel object keeps every member's
/// read status, including reads before the screen opened. The message collection reports read and unread events
/// as channel updates, which redraw the views that read `model.channel`. Supergroup channels don't keep read receipts.
struct ReadReceiptBanner: View {
    @Environment(GroupChannelModel.self) private var model

    var body: some View {
        let readers = readMembers
        if readers.isEmpty == false {
            Label("Read by \(readers.map(\.displayName).joined(separator: ", "))", systemImage: "checkmark.circle.fill")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                .background(.bar)
                .accessibilityElement(children: .combine)
        }
    }

    private var readMembers: [Member] {
        guard let lastSentMessage = model.messages.last(where: { $0.isMine && $0.sendingStatus == .succeeded }) else { return [] }
        // `includeAllMembers: false` leaves out the current user and the sender.
        return model.channel.getReadMembers(message: lastSentMessage, includeAllMembers: false)
    }
}

// MARK: - Async wrappers
// Async wrappers of the SDK's completion handler methods, written for this sample. The SDK doesn't have these methods.

@MainActor
extension SendbirdChat {
    static func markAllChannelsAsRead() async throws {
        try await withSendbirdCompletion { completion in
            markAsReadAll(completionHandler: completion)
        }
    }
}
