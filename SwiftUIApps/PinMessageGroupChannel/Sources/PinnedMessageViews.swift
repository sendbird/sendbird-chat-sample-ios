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
    private(set) var revision = 0
    var error: Error?

    @ObservationIgnored private let events = PinnedMessageEvents()
    /// Unique per model: adding a delegate with the identifier of another one replaces it.
    @ObservationIgnored private let identifier = "PinnedMessagesModel.\(UUID().uuidString)"

    init(channel: GroupChannel) {
        self.channel = channel
        events.channelURL = channel.channelURL
        events.onUpdate = { [weak self] in self?.update() }
        update()
    }

    func start() {
        SendbirdChat.addChannelDelegate(events, identifier: identifier)
        update()
    }

    func stop() {
        SendbirdChat.removeChannelDelegate(forIdentifier: identifier)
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
        revision += 1
    }
}

/// The SDK calls delegates on the main queue by default.
@MainActor
final class PinnedMessageEvents: NSObject, @preconcurrency GroupChannelDelegate {
    var channelURL = ""
    var onUpdate: () -> Void = { }

    func channelDidUpdatePinnedMessages(_ channel: GroupChannel) {
        guard channel.channelURL == channelURL else { return }
        onUpdate()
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
                if let message = pins.lastPinnedMessage, pins.pinnedMessageIds.isEmpty == false {
                    PinnedMessageBanner(message: message, count: pins.pinnedMessageIds.count) {
                        isShowingPinnedMessages = true
                    }
                }
            }
            .sheet(isPresented: $isShowingPinnedMessages) {
                PinnedMessageListView()
            }
            .environment(pins)
            .onAppear { pins.start() }
            .onDisappear { pins.stop() }
            .errorAlert($pins.error)
    }
}

struct PinnedMessageBanner: View {
    let message: BaseMessage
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
                    Text(message.pinnedPreview)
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
    let message: BaseMessage
    @Environment(\.messageRevision) private var revision
    @Environment(PinnedMessagesModel.self) private var pins

    var body: some View {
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
    let message: BaseMessage
    @Environment(\.messageRevision) private var revision
    @Environment(PinnedMessagesModel.self) private var pins

    var body: some View {
        if pins.isPinned(message) {
            Label("Pinned", systemImage: "pin.fill")
                .font(.caption2)
                .foregroundStyle(.orange)
                .accessibilityIdentifier("pinned.\(message.message)")
        }
    }
}

// MARK: - Pinned message list

/// Newest message first.
struct PinnedMessageListView: View {
    @Environment(PinnedMessagesModel.self) private var pins
    @Environment(\.dismiss) private var dismiss
    @State private var list: PagedListModel<PinnedMessage>?

    var body: some View {
        NavigationStack {
            List {
                ForEach((list?.items ?? []).compactMap(\.message), id: \.messageId) { message in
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
                if list?.hasNext == true {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .task { await list?.loadNextPage() }
                }
            }
            .overlay {
                if list?.items.isEmpty == true, list?.isLoading == false {
                    EmptyStateView("No Pinned Messages", systemImage: "pin.slash")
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
            .task(id: pins.revision) {
                let channel = pins.channel
                let list = PagedListModel<PinnedMessage> { .pinnedMessages(of: channel) }
                await list.reload()
                self.list = list
            }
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
