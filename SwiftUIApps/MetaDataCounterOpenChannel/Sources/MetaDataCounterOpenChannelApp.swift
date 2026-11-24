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
            OpenChannelSampleView(title: "Channel Meta Data and Counters")
                .openChannelHeader { channel in
                    ChannelMetaHeader(channel: channel)
                }
        }
    }
}

/// The like counter and the color of the channel, with buttons to change them.
struct ChannelMetaHeader: View {
    @State private var meta: ChannelMetaModel

    init(channel: OpenChannel) {
        _meta = State(initialValue: ChannelMetaModel(channel: channel))
    }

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

            Button {
                Task { await meta.unlike() }
            } label: {
                Image(systemName: "heart.slash")
            }
            .disabled(meta.likes == 0)
            .accessibilityLabel("Unlike")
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
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(meta.color.opacity(0.25))
        .task { await meta.start() }
        .onDisappear { meta.stop() }
        .errorAlert($meta.error)
    }
}

/// Loads and changes the meta counters and meta data of one channel, and applies the changes made by others.
@MainActor
@Observable
final class ChannelMetaModel: NSObject, @preconcurrency OpenChannelDelegate {
    static let likesKey = "likes"
    static let colorKey = "color"
    static let colors: [(name: String, hex: String)] = [("Blue", "#0000FF"), ("Gray", "#808080")]

    let channel: OpenChannel
    /// The value of the "likes" meta counter.
    private(set) var likes = 0
    /// The value of the "color" meta data, a hex color.
    private(set) var colorHex: String?
    var error: Error?
    @ObservationIgnored private let identifier = UUID().uuidString

    init(channel: OpenChannel) {
        self.channel = channel
    }

    var colorName: String {
        Self.colors.first { $0.hex == colorHex }?.name ?? "No color"
    }

    var color: Color {
        colorHex.flatMap(Color.init(hex:)) ?? .clear
    }

    /// Loads the current values and starts listening to changes.
    func start() async {
        SendbirdChat.addChannelDelegate(self, identifier: identifier)
        do {
            likes = try await channel.getAllMetaCounters()[Self.likesKey] ?? 0
            colorHex = try await channel.getAllMetaData()[Self.colorKey]
        } catch {
            self.error = error
        }
    }

    func stop() {
        SendbirdChat.removeChannelDelegate(forIdentifier: identifier)
    }

    /// Increases the like counter by one, atomically on the server. `increaseMetaCounters` doesn't create
    /// a missing key (error 400201), so the first like creates the counter. If another participant created it
    /// in the meantime (error 400202), the like increases it after all.
    func like() async {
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

    private static let keyNotFoundCode = 400201
    private static let keyExistsCode = 400202

    private func increaseLikes() async throws -> Int {
        try await channel.increaseMetaCounters([Self.likesKey: 1])[Self.likesKey] ?? likes
    }

    /// Decreases the like counter by one.
    func unlike() async {
        do {
            let updated = try await channel.decreaseMetaCounters([Self.likesKey: 1])
            likes = updated[Self.likesKey] ?? likes
        } catch {
            self.error = error
        }
    }

    /// Switches the channel color between blue and gray.
    /// `updateMetaData` also creates the keys that don't exist yet (it upserts), so it works the first time too.
    func toggleColor() async {
        let next = colorHex == Self.colors[0].hex ? Self.colors[1].hex : Self.colors[0].hex
        do {
            let updated = try await channel.updateMetaData([Self.colorKey: next])
            colorHex = updated[Self.colorKey] ?? colorHex
        } catch {
            self.error = error
        }
    }

    // MARK: OpenChannelDelegate

    func channel(_ channel: BaseChannel, createdMetaCounters: [String: Int]?) {
        apply(counters: createdMetaCounters, of: channel)
    }

    func channel(_ channel: BaseChannel, updatedMetaCounters: [String: Int]?) {
        apply(counters: updatedMetaCounters, of: channel)
    }

    func channel(_ channel: BaseChannel, createdMetaData: [String: String]?) {
        apply(metaData: createdMetaData, of: channel)
    }

    func channel(_ channel: BaseChannel, updatedMetaData: [String: String]?) {
        apply(metaData: updatedMetaData, of: channel)
    }

    func channel(_ channel: BaseChannel, deletedMetaCountersKeys: [String]?) {
        guard channel.channelURL == self.channel.channelURL, deletedMetaCountersKeys?.contains(Self.likesKey) == true else { return }
        likes = 0
    }

    func channel(_ channel: BaseChannel, deletedMetaDataKeys: [String]?) {
        guard channel.channelURL == self.channel.channelURL, deletedMetaDataKeys?.contains(Self.colorKey) == true else { return }
        colorHex = nil
    }

    private func apply(counters: [String: Int]?, of channel: BaseChannel) {
        guard channel.channelURL == self.channel.channelURL, let value = counters?[Self.likesKey] else { return }
        likes = value
    }

    private func apply(metaData: [String: String]?, of channel: BaseChannel) {
        guard channel.channelURL == self.channel.channelURL, let value = metaData?[Self.colorKey] else { return }
        colorHex = value
    }
}

extension Color {
    /// A color from a hex string such as `#0000FF`.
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
