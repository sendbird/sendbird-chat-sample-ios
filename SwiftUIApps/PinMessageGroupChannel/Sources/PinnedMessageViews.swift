//
//  PinnedMessageViews.swift
//  PinMessageGroupChannelSwiftUI
//

import SwiftUI
import SwiftUICommonModule
@preconcurrency import SendbirdChatSDK

// MARK: - Model

/// The SDK updates `GroupChannel.pinnedMessageIds` and `lastPinnedMessage` in place and calls `channelDidUpdatePinnedMessages(_:)`
/// whenever a member pins or unpins a message, so the model keeps value snapshots of them for the views.
@MainActor
@Observable
final class PinnedMessagesModel {
    let channel: GroupChannel
    private(set) var pinnedMessageIds: [Int64] = []
    private(set) var lastPinnedMessage: BaseMessage?
    var error: (any Error)?
    private var versions = Versions()

    var lastPinnedItem: MessageItem? {
        lastPinnedMessage.map { MessageItem(message: $0, version: versions[$0.listID]) }
    }

    @ObservationIgnored private let events = PinnedMessageEvents()
    /// Unique per model: adding a delegate with the identifier of another one replaces it.
    @ObservationIgnored private let identifier = UUID().uuidString

    init(channel: GroupChannel) {
        self.channel = channel
        events.channelURL = channel.channelURL
        events.onUpdate = { [weak self] in self?.update() }
        events.onMessageUpdate = { [weak self] message in self?.updateLastPinned(message) }
        // No pin event reports the pins changed while disconnected. The message collection refreshes the channel
        // on reconnection, but reports it only to its own delegate, so the model refreshes the channel too.
        events.onReconnect = { [weak self] in
            Task {
                guard let self else { return }
                do {
                    try await self.channel.refresh()
                    self.update()
                } catch {
                    self.error = error
                }
            }
        }
        update()
    }

    isolated deinit {
        SendbirdChat.removeChannelDelegate(forIdentifier: identifier)
        SendbirdChat.removeConnectionDelegate(forIdentifier: identifier)
    }

    func start() {
        SendbirdChat.addChannelDelegate(events, identifier: identifier)
        SendbirdChat.addConnectionDelegate(events, identifier: identifier)
        update()
    }

    func isPinned(_ message: BaseMessage) -> Bool {
        message.messageId > 0 && pinnedMessageIds.contains(message.messageId)
    }

    /// Every member receives the pin event, including the current user.
    func pin(_ message: BaseMessage) async {
        do {
            try await channel.pinMessage(messageId: message.messageId)
        } catch {
            self.error = error
        }
    }

    func unpin(_ message: BaseMessage) async {
        do {
            try await channel.unpinMessage(messageId: message.messageId)
        } catch {
            self.error = error
        }
    }

    private func update() {
        pinnedMessageIds = channel.pinnedMessageIds ?? []
        lastPinnedMessage = channel.lastPinnedMessage
    }

    /// Shows the edits of the last pinned message in the banner.
    private func updateLastPinned(_ message: BaseMessage) {
        guard let lastPinnedMessage, message.messageId == lastPinnedMessage.messageId else { return }
        self.lastPinnedMessage = message
        versions.increase([message.listID])
    }
}

/// The SDK calls delegates on the main queue by default.
@MainActor
final class PinnedMessageEvents: NSObject, @preconcurrency GroupChannelDelegate, @preconcurrency ConnectionDelegate {
    var channelURL = ""
    var onUpdate: () -> Void = { }
    var onMessageUpdate: (BaseMessage) -> Void = { _ in }
    var onReconnect: () -> Void = { }

    func channelDidUpdatePinnedMessages(_ channel: GroupChannel) {
        guard channel.channelURL == channelURL else { return }
        onUpdate()
    }

    func channel(_ channel: BaseChannel, didUpdate message: BaseMessage) {
        guard channel.channelURL == channelURL else { return }
        onMessageUpdate(message)
    }

    func didSucceedReconnection() {
        onReconnect()
    }
}

// MARK: - Channel screen

struct PinnedMessagesChannelView: View {
    @State private var pins: PinnedMessagesModel
    @State private var isShowingPinnedMessages = false

    init(channel: GroupChannel) {
        _pins = State(initialValue: PinnedMessagesModel(channel: channel))
    }

    var body: some View {
        GroupChannelView(channel: pins.channel)
            .safeAreaInset(edge: .top, spacing: 0) {
                if let item = pins.lastPinnedItem, pins.pinnedMessageIds.isEmpty == false {
                    PinnedMessageBanner(item: item, count: pins.pinnedMessageIds.count) {
                        isShowingPinnedMessages = true
                    }
                }
            }
            .sheet(isPresented: $isShowingPinnedMessages) {
                PinnedMessageListView(channel: pins.channel)
            }
            .environment(pins)
            .onAppear { pins.start() }
            .errorAlert($pins.error)
    }
}

struct PinnedMessageBanner: View {
    let item: MessageItem
    let count: Int
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 8) {
                Image(systemName: "pin.fill")
                    .foregroundStyle(.orange)
                VStack(alignment: .leading, spacing: 2) {
                    Text(count > 1 ? "\(count) Pinned Messages" : "Pinned Message")
                        .font(.caption.bold())
                        .foregroundStyle(.secondary)
                    Text(item.message.pinnedPreview)
                        .font(.subheadline)
                        .lineLimit(1)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
            .background(.bar)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("pinnedBanner")
    }
}

struct PinMenuItem: View {
    let item: MessageItem
    @Environment(PinnedMessagesModel.self) private var pins

    var body: some View {
        let message = item.message
        if message.sendingStatus == .succeeded {
            if pins.isPinned(message) {
                Button("Unpin", systemImage: "pin.slash") { Task { await pins.unpin(message) } }
            } else {
                Button("Pin", systemImage: "pin") { Task { await pins.pin(message) } }
            }
        }
    }
}

struct PinnedLabel: View {
    let item: MessageItem
    @Environment(PinnedMessagesModel.self) private var pins

    var body: some View {
        let message = item.message
        if pins.isPinned(message) {
            Label("Pinned", systemImage: "pin.fill")
                .font(.caption2)
                .foregroundStyle(.orange)
                .accessibilityIdentifier("pinned.\(message.message)")
        }
    }
}

// MARK: - Pinned message list

/// Newest message first. Reloads when a member pins or unpins a message.
struct PinnedMessageListView: View {
    @Environment(PinnedMessagesModel.self) private var pins
    @Environment(\.dismiss) private var dismiss
    @State private var list: PagedListModel<PinnedMessage>

    init(channel: GroupChannel) {
        _list = State(initialValue: PagedListModel { .pinnedMessages(of: channel) })
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(list.items.compactMap(\.message), id: \.messageId) { message in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(message.sender?.displayName ?? "")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Text(message.pinnedPreview)
                        }
                        Spacer()
                        Button("Unpin", systemImage: "pin.slash") {
                            Task { await pins.unpin(message) }
                        }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                        .accessibilityIdentifier("pinnedList.unpin.\(message.message)")
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("pinnedList.\(message.message)")
                }
                if list.hasNext, list.items.isEmpty == false {
                    NextPageRow(id: list.items.count, hasFailed: list.hasFailedNextPage, load: list.loadNextPage)
                }
            }
            .overlay {
                if list.hasLoaded == false {
                    ProgressView()
                } else if list.items.isEmpty {
                    ContentUnavailableView("No Pinned Messages", systemImage: "pin.slash")
                }
            }
            .navigationTitle("Pinned Messages")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier("sheet.done")
                }
            }
            .task(id: pins.pinnedMessageIds) { await list.reload() }
            .errorAlert($list.error)
        }
    }
}

extension BaseMessage {
    var pinnedPreview: String {
        (self as? FileMessage)?.name ?? message
    }
}

@MainActor
extension PageSource where Item == PinnedMessage {
    static func pinnedMessages(of channel: GroupChannel) -> PageSource<PinnedMessage> {
        let query = channel.createPinnedMessageListQuery { $0.limit = 20 }
        return PageSource(hasNext: { query?.hasNext ?? false }, loadNext: { try await query?.loadNextPage() ?? [] })
    }
}

// MARK: - Async wrappers
// Async wrappers of the SDK's completion handler methods, written for this sample. The SDK doesn't have these methods.

@MainActor
extension GroupChannel {
    func refresh() async throws {
        try await withSendbirdCompletion { completion in refresh(completionHandler: completion) }
    }
}

@MainActor
extension BaseChannel {
    func pinMessage(messageId: Int64) async throws {
        try await withSendbirdCompletion { completion in pinMessage(messageId: messageId, completionHandler: completion) }
    }

    func unpinMessage(messageId: Int64) async throws {
        try await withSendbirdCompletion { completion in unpinMessage(messageId: messageId, completionHandler: completion) }
    }
}

@MainActor
extension PinnedMessageListQuery {
    func loadNextPage() async throws -> [PinnedMessage] {
        try await withSendbirdResult { completion in loadNextPage(completionHandler: completion) }
    }
}
