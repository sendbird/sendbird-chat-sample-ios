//
//  LocalCachingGroupChannelApp.swift
//  LocalCachingGroupChannelSwiftUI
//
//  Local caching stores channels and messages on the device, so the channel list and channel screen
//  show them right away, even without a connection.
//
//  - Enable it with `InitParams(isLocalCachingEnabled: true, localCacheConfig:)`.
//  - `GroupChannelCollection` and `MessageCollection` read the cache first, then sync with the server,
//    and fetch what changed after a reconnection (see `GroupChannelListModel` and `GroupChannelModel`
//    in SwiftUICommonModule).
//  - Messages sent without network stay pending in the cache and are resent when the connection
//    comes back (`LocalCacheConfig.enableAutoResend`).
//  - Manage the cache with `SendbirdChat.getCachedDataSize()`, `clearCachedMessages(channelURL:)`
//    and `clearCachedData()`.
//
//  Go Offline (channel menu) closes only the WebSocket (`SendbirdChat.disconnectWebSocket`): the screens
//  keep showing cached data and real-time events stop until Reconnect. The network is still available,
//  so messages sent meanwhile go through the API.
//

import SwiftUI
import SwiftUICommonModule
@preconcurrency import SendbirdChatSDK

@main
struct LocalCachingGroupChannelApp: App {
    init() {
        SendbirdLogger.setLevel(.error)

        // `maxSize` is in megabytes (64 at least). These are the default values.
        // Over the limit at a `connect` (not a reconnection), the SDK clears cached users, then deletes
        // sent messages, starting with the channel whose message collection was used least recently.
        let cacheConfig = LocalCacheConfig(isEncryptionEnabled: false, enableAutoResend: true)
        cacheConfig.maxSize = 256
        cacheConfig.clearOrder = .messageCollectionAccessedAt

        let params = InitParams(
            applicationId: SampleEnvironment.sampleApplicationId,
            isLocalCachingEnabled: true,
            localCacheConfig: cacheConfig,
            appVersion: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        )
        SendbirdChat.initialize(params: params)
    }

    var body: some Scene {
        WindowGroup {
            LocalCachingSampleView()
        }
    }
}

struct LocalCachingSampleView: View {
    @State private var connection = ConnectionMonitor()

    var body: some View {
        GroupChannelSampleView(title: "Local Caching")
            .groupChannelHeader { _ in
                OfflineBanner()
            }
            .groupChannelMenuItems { channel in
                ConnectionMenuItems()
                ClearCachedMessagesButton(channel: channel)
            }
            .settingsSections {
                LocalCacheSection()
            }
            .environment(connection)
            .task { connection.start() }
    }
}

// MARK: - Connection

@MainActor
@Observable
final class ConnectionMonitor {
    private(set) var isOnline = true

    @ObservationIgnored private let events = ConnectionEvents()
    @ObservationIgnored private let identifier = "ConnectionMonitor.\(UUID().uuidString)"

    init() {
        events.onChange = { [weak self] in self?.update() }
    }

    isolated deinit {
        SendbirdChat.removeConnectionDelegate(forIdentifier: identifier)
    }

    func start() {
        SendbirdChat.addConnectionDelegate(events, identifier: identifier)
        update()
    }

    /// `disconnectWebSocket` calls no `ConnectionDelegate` method, so the state is read in the completion handler.
    func goOffline() {
        SendbirdChat.disconnectWebSocket { [weak self] in
            self?.update()
        }
    }

    /// The SDK calls `didStartReconnection()`, then `didSucceedReconnection()`, and the collections fetch what they missed.
    func reconnect() {
        SendbirdChat.reconnect()
    }

    private func update() {
        isOnline = SendbirdChat.getConnectState() == .open
    }
}

/// The SDK calls delegates on the main queue by default.
@MainActor
final class ConnectionEvents: NSObject, @preconcurrency ConnectionDelegate {
    var onChange: () -> Void = { }

    func didConnect(userId: String) { onChange() }
    func didDisconnect(userId: String) { onChange() }
    func didStartReconnection() { onChange() }
    func didSucceedReconnection() { onChange() }
    func didFailReconnection() { onChange() }
}

struct ConnectionMenuItems: View {
    @Environment(ConnectionMonitor.self) private var connection

    var body: some View {
        if connection.isOnline {
            Button("Go Offline", systemImage: "wifi.slash") { connection.goOffline() }
        } else {
            Button("Reconnect", systemImage: "wifi") { connection.reconnect() }
        }
    }
}

struct OfflineBanner: View {
    @Environment(ConnectionMonitor.self) private var connection

    var body: some View {
        if connection.isOnline == false {
            HStack {
                Label("Offline. Showing cached messages.", systemImage: "wifi.slash")
                    .font(.footnote)
                    .accessibilityIdentifier("offlineBanner")
                Spacer()
                Button("Reconnect") { connection.reconnect() }
                    .font(.footnote.bold())
                    .accessibilityIdentifier("offlineBanner.reconnect")
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
            .background(.orange.opacity(0.2))
        }
    }
}

// MARK: - Cache management

struct ClearCachedMessagesButton: View {
    let channel: GroupChannel
    @Environment(GroupChannelModel.self) private var model

    var body: some View {
        Button("Clear Cached Messages", systemImage: "externaldrive.badge.xmark") {
            // Removes the messages of this channel from the cache. The open collection keeps showing them.
            // Messages waiting for auto resend stay in the resend queue.
            Task {
                do {
                    try await SendbirdChat.clearCachedMessages(channelURL: channel.channelURL)
                } catch {
                    model.error = error
                }
            }
        }
    }
}

struct LocalCacheSection: View {
    enum ClearState {
        case idle
        case clearing
        case cleared
    }

    @State private var cachedDataSize = 0
    @State private var clearState = ClearState.idle
    @State private var error: (any Error)?

    var body: some View {
        Section {
            LabeledContent("Local Caching", value: SendbirdChat.isLocalCachingEnabled ? "On" : "Off")
                .accessibilityIdentifier("cache.enabled")
            LabeledContent("Cached Data Size", value: cachedDataSize.formatted(.byteCount(style: .file)))
                .accessibilityIdentifier("cache.size")
                .onAppear(perform: updateSize)
            Button("Clear Cached Data", role: .destructive) { Task { await clearCachedData() } }
                .disabled(clearState == .clearing)
                .accessibilityIdentifier("cache.clear")
        } header: {
            Text("Local Cache")
        } footer: {
            switch clearState {
            case .idle:
                EmptyView()
            case .clearing:
                Text("Clearing cached data…")
                    .accessibilityIdentifier("cache.clearing")
            case .cleared:
                Text("Cached data cleared.")
                    .accessibilityIdentifier("cache.cleared")
            }
        }
        .errorAlert($error)
    }

    /// Also empties the auto resend queue.
    private func clearCachedData() async {
        clearState = .clearing
        do {
            try await SendbirdChat.clearCachedData()
            clearState = .cleared
        } catch {
            clearState = .idle
            self.error = error
        }
        updateSize()
    }

    private func updateSize() {
        cachedDataSize = SendbirdChat.getCachedDataSize()
    }
}

// MARK: - Async wrappers

@MainActor
extension SendbirdChat {

    static func clearCachedData() async throws {
        try await withSendbirdCompletion { completion in
            clearCachedData(completionHandler: completion)
        }
    }

    static func clearCachedMessages(channelURL: String) async throws {
        try await withSendbirdCompletion { completion in
            clearCachedMessages(channelURL: channelURL, completionHandler: completion)
        }
    }
}
