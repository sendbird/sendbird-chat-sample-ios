//
//  ReactionViews.swift
//  ReactToMessageGroupChannelSwiftUI
//

import SwiftUI
import SwiftUICommonModule
@preconcurrency import SendbirdChatSDK

/// The SDK sends a reaction key as is. To share keys with other Sendbird clients, use the emoji keys of
/// `SendbirdChat.getAllEmojis(_:)`.
enum Reactions {
    static let emojis = ["👍", "❤️", "😂", "😮", "😢"]

    nonisolated static func messageListParams() -> MessageListParams {
        let params = GroupChannelModel.defaultParams()
        params.includeReactions = true
        return params
    }
}

struct ReactionBar: View {
    let message: BaseMessage
    @Environment(\.messageRevision) private var revision
    @Environment(GroupChannelModel.self) private var model

    var body: some View {
        if message.reactions.isEmpty == false {
            HStack(spacing: 4) {
                ForEach(message.reactions, id: \.key) { reaction in
                    Button {
                        Task { await model.toggleReaction(reaction.key, on: message) }
                    } label: {
                        Text("\(reaction.key) \(reaction.count)")
                            .font(.footnote)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(
                                reaction.hasCurrentUserReacted ? Color.accentColor.opacity(0.25) : Color(.secondarySystemBackground),
                                in: .capsule
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("reaction.\(reaction.key)")
                }
            }
        }
    }
}

struct ReactionPicker: View {
    let message: BaseMessage
    @Environment(\.messageRevision) private var revision
    @Environment(GroupChannelModel.self) private var model

    var body: some View {
        if message.sendingStatus == .succeeded {
            Menu("React", systemImage: "face.smiling") {
                ForEach(Reactions.emojis, id: \.self) { emoji in
                    Button {
                        Task { await model.toggleReaction(emoji, on: message) }
                    } label: {
                        if message.hasReacted(with: emoji) {
                            Label(emoji, systemImage: "checkmark")
                        } else {
                            Text(emoji)
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Reacting

extension BaseMessage {
    func hasReacted(with key: String) -> Bool {
        reactions.first { $0.key == key }?.hasCurrentUserReacted ?? false
    }
}

extension GroupChannelModel {
    func toggleReaction(_ key: String, on message: BaseMessage) async {
        do {
            let event = if message.hasReacted(with: key) {
                try await channel.deleteReaction(from: message, key: key)
            } else {
                try await channel.addReaction(to: message, key: key)
            }
            // Before calling this completion, the SDK passes the event to the message collection,
            // which applies it to the message in place and redraws the list.
            // Applying it again is harmless, and the message stays right even without a collection.
            _ = message.apply(event)
            refresh()
        } catch {
            self.error = error
        }
    }
}

// MARK: - Async wrappers

@MainActor
extension BaseChannel {
    /// Online members receive the reaction event.
    func addReaction(to message: BaseMessage, key: String) async throws -> ReactionEvent {
        try await withSendbirdResult { completion in
            addReaction(with: message, key: key, completionHandler: completion)
        }
    }

    func deleteReaction(from message: BaseMessage, key: String) async throws -> ReactionEvent {
        try await withSendbirdResult { completion in
            deleteReaction(with: message, key: key, completionHandler: completion)
        }
    }
}
