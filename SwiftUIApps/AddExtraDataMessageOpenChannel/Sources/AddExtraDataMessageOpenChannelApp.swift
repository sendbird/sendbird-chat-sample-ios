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
                .messageMenuItems(ExtraDataMessageMenu())
                .messageAccessory(ExtraDataAccessory())
        }
    }
}

struct ExtraDataMessageMenu: ContentProvider {
    func makeBody(_ item: MessageItem) -> some View {
        ExtraDataMenuItems(item: item)
    }
}

struct ExtraDataAccessory: ContentProvider {
    func makeBody(_ item: MessageItem) -> some View {
        ExtraDataView(item: item)
    }
}

enum ExtraData {
    static let metaArrays: [(key: String, values: [String])] = [
        ("referees", ["John"]),
        ("games", ["soccer"]),
    ]
}

/// Every participant, including the current user, receives the updated message with
/// `channel(_:didUpdate:)`, which `OpenChannelModel` applies to the message list.
struct ExtraDataMenuItems: View {
    let item: MessageItem
    @Environment(OpenChannelModel.self) private var model

    private var message: BaseMessage { item.message }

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

    /// Missing keys are created with their values; `createMessageMetaArrayKeys(message:keys:)` is needed only for empty keys.
    private func addExtraData() async {
        do {
            let metaArrays = ExtraData.metaArrays.map { MessageMetaArray(key: $0.key, value: $0.values) }
            _ = try await model.channel.addMessageMetaArrayValues(message: message, metaArrays: metaArrays)
        } catch {
            model.error = error
        }
    }

    private func removeExtraData() async {
        do {
            let keys = message.metaArrays?.map(\.key) ?? []
            _ = try await model.channel.deleteMessageMetaArrayKeys(message: message, keys: keys)
        } catch {
            model.error = error
        }
    }
}

struct ExtraDataView: View {
    let item: MessageItem

    var body: some View {
        let message = item.message
        if let metaArrays = message.metaArrays, metaArrays.isEmpty == false {
            VStack(alignment: message.isMine ? .trailing : .leading, spacing: 2) {
                ForEach(metaArrays, id: \.key) { metaArray in
                    let text = "\(metaArray.key): \(metaArray.value.joined(separator: ", "))"
                    Label(text, systemImage: "tag")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}

// MARK: - Async wrappers
// Async wrappers of the SDK's completion handler methods, written for this sample. The SDK doesn't have these methods.

@MainActor
extension BaseChannel {

    func addMessageMetaArrayValues(message: BaseMessage, metaArrays: [MessageMetaArray]) async throws -> BaseMessage {
        try await withSendbirdResult { completion in
            addMessageMetaArrayValues(message: message, metaArrays: metaArrays, completionHandler: completion)
        }
    }

    func deleteMessageMetaArrayKeys(message: BaseMessage, keys: [String]) async throws -> BaseMessage {
        try await withSendbirdResult { completion in
            deleteMessageMetaArrayKeys(message: message, keys: keys, completionHandler: completion)
        }
    }
}
