//
//  AddExtraDataMessageOpenChannelApp.swift
//  AddExtraDataMessageOpenChannelSwiftUI
//
//  Adds extra data to sent messages with message meta arrays: lists of values stored under keys
//  on a message. Unlike the `data` of a message, meta arrays can change after the message is sent,
//  and every participant sees the change.
//

import SwiftUI
import SwiftUICommonModule
@preconcurrency import SendbirdChatSDK

@main
struct AddExtraDataMessageOpenChannelApp: App {
    init() {
        SampleEnvironment.initializeSendbirdChat()
    }

    var body: some Scene {
        WindowGroup {
            OpenChannelSampleView(title: "Add Extra Data to Message")
                .messageMenuItems { message in
                    ExtraDataMenuItems(message: message)
                }
                .messageAccessory { message in
                    ExtraDataView(message: message)
                }
        }
    }
}

/// The extra data this sample adds to a message: the referees and the games they referee.
enum ExtraData {
    static let metaArrays: [(key: String, values: [String])] = [
        ("referees", ["John"]),
        ("games", ["soccer"]),
    ]
}

/// Context menu items that add the extra data to a sent message, or remove it.
/// Every participant, including the current user, then receives the updated message with
/// `channel(_:didUpdate:)`, which `OpenChannelModel` applies to the message list.
struct ExtraDataMenuItems: View {
    let message: BaseMessage
    @Environment(OpenChannelModel.self) private var model

    var body: some View {
        if message.isMine, message.sendingStatus == .succeeded {
            // Values added to a key must be new, so the sample adds the data once and removes it to start over.
            if message.metaArrays?.isEmpty ?? true {
                Button("Add Extra Data", systemImage: "tag") {
                    Task { await addExtraData() }
                }
            } else {
                Button("Remove Extra Data", systemImage: "tag.slash") {
                    Task { await removeExtraData() }
                }
            }
        }
    }

    /// Adds the values of the meta arrays. Keys that don't exist yet are created with their values,
    /// so `createMessageMetaArrayKeys(message:keys:)` is needed only to create empty keys.
    private func addExtraData() async {
        do {
            let metaArrays = ExtraData.metaArrays.map { MessageMetaArray(key: $0.key, value: $0.values) }
            _ = try await model.channel.addMessageMetaArrayValues(message: message, metaArrays: metaArrays)
        } catch {
            model.error = error
        }
    }

    /// Deletes every meta array key of the message, with its values.
    private func removeExtraData() async {
        do {
            let keys = message.metaArrays?.map(\.key) ?? []
            _ = try await model.channel.deleteMessageMetaArrayKeys(message: message, keys: keys)
        } catch {
            model.error = error
        }
    }
}

/// Shows the meta arrays of a message under its bubble, one line per key.
struct ExtraDataView: View {
    let message: BaseMessage

    var body: some View {
        if let metaArrays = message.metaArrays, metaArrays.isEmpty == false {
            VStack(alignment: message.isMine ? .trailing : .leading, spacing: 2) {
                ForEach(metaArrays, id: \.key) { metaArray in
                    let text = "\(metaArray.key): \(metaArray.value.joined(separator: ", "))"
                    Label(text, systemImage: "tag")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("extraData.\(text)")
                }
            }
        }
    }
}

// MARK: - Async wrappers

@MainActor
extension BaseChannel {

    /// Adds values to meta array keys of a message, creating the keys that don't exist.
    func addMessageMetaArrayValues(message: BaseMessage, metaArrays: [MessageMetaArray]) async throws -> BaseMessage {
        try await withSendbirdResult { completion in
            addMessageMetaArrayValues(message: message, metaArrays: metaArrays, completionHandler: completion)
        }
    }

    /// Deletes meta array keys, with their values, from a message.
    func deleteMessageMetaArrayKeys(message: BaseMessage, keys: [String]) async throws -> BaseMessage {
        try await withSendbirdResult { completion in
            deleteMessageMetaArrayKeys(message: message, keys: keys, completionHandler: completion)
        }
    }
}
