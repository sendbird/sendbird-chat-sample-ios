//
//  MetaDataCounterOpenChannelApp.swift
//  MetaDataCounterOpenChannelSwiftUI
//
//  Stores extra data on a channel: meta counters (integers that participants increase and decrease
//  atomically, here a like count) and meta data (strings, here a channel color).
//  Participants receive the changes with `OpenChannelDelegate` events.
//

import SwiftUI
import SwiftUICommonModule
@preconcurrency import SendbirdChatSDK

@main
struct MetaDataCounterOpenChannelApp: App {
    init() {
        SampleEnvironment.initializeSendbirdChat()
    }

    var body: some Scene {
        WindowGroup {
            OpenChannelSampleView(title: "Channel Meta Data and Counters") { channel in
                ChannelMetaChannelView(channel: channel)
            }
        }
    }
}

struct ChannelMetaChannelView: View {
    @State private var meta: ChannelMetaModel

    init(channel: OpenChannel) {
        _meta = State(initialValue: ChannelMetaModel(channel: channel))
    }

    var body: some View {
        OpenChannelView(channel: meta.channel)
            .openChannelHeader {
                ChannelMetaHeader()
            }
            .environment(meta)
            .task { await meta.start() }
            .errorAlert($meta.error)
    }
}

struct ChannelMetaHeader: View {
    @Environment(ChannelMetaModel.self) private var meta

    var body: some View {
        HStack(spacing: 12) {
            Button {
                Task { await meta.like() }
            } label: {
                Label("\(meta.likes)", systemImage: "heart.fill")
            }
            .accessibilityLabel("Like")
            .accessibilityValue("\(meta.likes)")
            .accessibilityIdentifier("meta.like")

            Button("Unlike", systemImage: "heart.slash") {
                Task { await meta.unlike() }
            }
            .labelStyle(.iconOnly)
            .disabled(meta.likes == 0)
            .accessibilityIdentifier("meta.unlike")

            Spacer()

            Button {
                Task { await meta.toggleColor() }
            } label: {
                Label(meta.colorName, systemImage: "paintpalette")
            }
            .accessibilityIdentifier("meta.color")
        }
        .font(.subheadline)
        .disabled(meta.isUpdating)
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(meta.color.opacity(0.25))
    }
}

@MainActor
@Observable
final class ChannelMetaModel {
    static let likesKey = "likes"
    static let colorKey = "color"
    static let colors: [(name: String, hex: String)] = [("Blue", "#0000FF"), ("Gray", "#808080")]

    let channel: OpenChannel
    private(set) var likes = 0
    private(set) var colorHex: String?
    /// Each response replaces `likes` or `colorHex`, so the buttons send one request at a time.
    private(set) var isUpdating = false
    var error: (any Error)?

    @ObservationIgnored private let events = ChannelMetaEvents()
    @ObservationIgnored private let identifier = UUID().uuidString

    init(channel: OpenChannel) {
        self.channel = channel
        events.channelURL = channel.channelURL
        events.onCountersChange = { [weak self] counters in
            guard let value = counters[Self.likesKey] else { return }
            self?.likes = value
        }
        events.onCountersDelete = { [weak self] keys in
            if keys.contains(Self.likesKey) { self?.likes = 0 }
        }
        events.onMetaDataChange = { [weak self] metaData in
            guard let value = metaData[Self.colorKey] else { return }
            self?.colorHex = value
        }
        events.onMetaDataDelete = { [weak self] keys in
            if keys.contains(Self.colorKey) { self?.colorHex = nil }
        }
        events.onReconnect = { [weak self] in Task { await self?.fetch() } }
    }

    isolated deinit {
        SendbirdChat.removeChannelDelegate(forIdentifier: identifier)
        SendbirdChat.removeConnectionDelegate(forIdentifier: identifier)
    }

    var colorName: String {
        Self.colors.first { $0.hex == colorHex }?.name ?? "No color"
    }

    var color: Color {
        colorHex.flatMap(Color.init(hex:)) ?? .clear
    }

    func start() async {
        SendbirdChat.addChannelDelegate(events, identifier: identifier)
        SendbirdChat.addConnectionDelegate(events, identifier: identifier)
        await fetch()
    }

    private func fetch() async {
        do {
            likes = try await channel.getAllMetaCounters()[Self.likesKey] ?? 0
        } catch {
            self.error = error
        }
        do {
            colorHex = try await channel.getAllMetaData()[Self.colorKey]
        } catch {
            self.error = error
        }
    }

    /// Increases the like counter by one, atomically on the server. `increaseMetaCounters` doesn't create
    /// a missing key (`ChatError.notFoundInDatabase`), so the first like creates the counter. If another participant created it
    /// in the meantime (`ChatError.duplicatedData`), the like increases it after all.
    func like() async {
        guard isUpdating == false else { return }
        isUpdating = true
        defer { isUpdating = false }
        do {
            likes = try await increaseLikes()
        } catch let error as SBError where error.code == Self.keyNotFoundCode {
            do {
                likes = try await channel.createMetaCounters([Self.likesKey: 1])[Self.likesKey] ?? likes
            } catch let error as SBError where error.code == Self.keyExistsCode {
                likes = (try? await increaseLikes()) ?? likes
            } catch {
                self.error = error
            }
        } catch {
            self.error = error
        }
    }

    private static let keyNotFoundCode = ChatError.notFoundInDatabase.rawValue
    private static let keyExistsCode = ChatError.duplicatedData.rawValue

    private func increaseLikes() async throws -> Int {
        try await channel.increaseMetaCounters([Self.likesKey: 1])[Self.likesKey] ?? likes
    }

    func unlike() async {
        guard isUpdating == false else { return }
        isUpdating = true
        defer { isUpdating = false }
        do {
            let updated = try await channel.decreaseMetaCounters([Self.likesKey: 1])
            likes = updated[Self.likesKey] ?? likes
        } catch {
            self.error = error
        }
    }

    /// `updateMetaData` also creates the keys that don't exist yet (it upserts), so it works the first time too.
    func toggleColor() async {
        guard isUpdating == false else { return }
        isUpdating = true
        defer { isUpdating = false }
        let next = colorHex == Self.colors[0].hex ? Self.colors[1].hex : Self.colors[0].hex
        do {
            let updated = try await channel.updateMetaData([Self.colorKey: next])
            colorHex = updated[Self.colorKey] ?? colorHex
        } catch {
            self.error = error
        }
    }
}

/// The SDK calls delegates on the main queue by default.
@MainActor
final class ChannelMetaEvents: NSObject, @preconcurrency OpenChannelDelegate, @preconcurrency ConnectionDelegate {
    var channelURL = ""
    var onCountersChange: ([String: Int]) -> Void = { _ in }
    var onCountersDelete: ([String]) -> Void = { _ in }
    var onMetaDataChange: ([String: String]) -> Void = { _ in }
    var onMetaDataDelete: ([String]) -> Void = { _ in }
    var onReconnect: () -> Void = { }

    func channel(_ channel: BaseChannel, createdMetaCounters: [String: Int]?) {
        guard channel.channelURL == channelURL, let createdMetaCounters else { return }
        onCountersChange(createdMetaCounters)
    }

    func channel(_ channel: BaseChannel, updatedMetaCounters: [String: Int]?) {
        guard channel.channelURL == channelURL, let updatedMetaCounters else { return }
        onCountersChange(updatedMetaCounters)
    }

    func channel(_ channel: BaseChannel, deletedMetaCountersKeys: [String]?) {
        guard channel.channelURL == channelURL, let deletedMetaCountersKeys else { return }
        onCountersDelete(deletedMetaCountersKeys)
    }

    func channel(_ channel: BaseChannel, createdMetaData: [String: String]?) {
        guard channel.channelURL == channelURL, let createdMetaData else { return }
        onMetaDataChange(createdMetaData)
    }

    func channel(_ channel: BaseChannel, updatedMetaData: [String: String]?) {
        guard channel.channelURL == channelURL, let updatedMetaData else { return }
        onMetaDataChange(updatedMetaData)
    }

    func channel(_ channel: BaseChannel, deletedMetaDataKeys: [String]?) {
        guard channel.channelURL == channelURL, let deletedMetaDataKeys else { return }
        onMetaDataDelete(deletedMetaDataKeys)
    }

    /// The SDK enters the open channel again after a reconnection, but no delegate event reports
    /// the meta counters and meta data changed while disconnected, so the model fetches them again.
    func didSucceedReconnection() {
        onReconnect()
    }
}

extension Color {
    init?(hex: String) {
        let digits = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        guard digits.count == 6, let value = UInt32(digits, radix: 16) else { return nil }
        self.init(
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255
        )
    }
}

// MARK: - Async wrappers
// Async wrappers of the SDK's completion handler methods, written for this sample. The SDK doesn't have these methods.

@MainActor
extension BaseChannel {

    func getAllMetaCounters() async throws -> [String: Int] {
        try await withSendbirdResult { completion in getAllMetaCounters(completionHandler: completion) }
    }

    func createMetaCounters(_ counters: [String: Int]) async throws -> [String: Int] {
        try await withSendbirdResult { completion in createMetaCounters(counters, completionHandler: completion) }
    }

    func increaseMetaCounters(_ counters: [String: Int]) async throws -> [String: Int] {
        try await withSendbirdResult { completion in increaseMetaCounters(counters, completionHandler: completion) }
    }

    func decreaseMetaCounters(_ counters: [String: Int]) async throws -> [String: Int] {
        try await withSendbirdResult { completion in decreaseMetaCounters(counters, completionHandler: completion) }
    }

    func getAllMetaData() async throws -> [String: String] {
        try await withSendbirdResult { completion in getAllMetaData(completionHandler: completion) }
    }

    func updateMetaData(_ metaData: [String: String]) async throws -> [String: String] {
        try await withSendbirdResult { completion in updateMetaData(metaData, completionHandler: completion) }
    }
}
