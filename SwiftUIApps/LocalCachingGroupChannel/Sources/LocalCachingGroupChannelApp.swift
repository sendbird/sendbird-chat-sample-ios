//
//  LocalCachingGroupChannelApp.swift
//  LocalCachingGroupChannelSwiftUI
//
//  Local caching keeps channels and messages in a database on the device, so the channel list and
//  the channel screen show them right away, even without a connection.
//
//  - Turn it on with `InitParams(isLocalCachingEnabled: true, localCacheConfig:)`.
//  - `GroupChannelCollection` and `MessageCollection` read the cache first, then sync with the server
//    (see `GroupChannelListModel` and `GroupChannelModel` in SwiftUICommonModule).
//    After a reconnection, they fetch what changed while the app was disconnected.
//  - When the network is lost, the messages you send stay pending in the cache and the SDK resends them
//    once the connection comes back (auto resend, `LocalCacheConfig.enableAutoResend`).
//  - `SendbirdChat.getCachedDataSize()`, `clearCachedMessages(channelURL:)` and `clearCachedData()`
//    manage the cache.
//
//  Go Offline in the channel menu closes only the WebSocket connection (`SendbirdChat.disconnectWebSocket`):
//  the screens keep showing cached data and real-time events stop until Reconnect.
//  The network is still available, so messages you send meanwhile go through the API.
//

import SwiftUI
import SwiftUICommonModule
@preconcurrency import SendbirdChatSDK

@main
struct LocalCachingGroupChannelApp: App {
    @State private var connection: ConnectionMonitor

    init() {
        SendbirdLogger.setLevel(.error, for: .chat)

        // The cache is limited to 256 MB, in megabytes (64 at least). These are the default values.
        // If the cache is over the limit at a `connect` (not a reconnection), the SDK clears the cached users,
        // then deletes sent messages, starting with the channel whose message collection was used least recently.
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

        // Delegates are registered on the initialized SDK, so the monitor is created after `initialize`.
        _connection = State(initialValue: ConnectionMonitor())
    }

    var body: some Scene {
        WindowGroup {
            GroupChannelSampleView(title: "Local Caching")
                .groupChannelHeader { _ in
                    OfflineBanner()
                }
                .groupChannelMenuItems { channel in
                    ConnectionMenuItems()
                    Button("Clear Cached Messages", systemImage: "externaldrive.badge.xmark") {
                        // Removes the messages of this channel from the cache. The open collection keeps showing them.
                        // Messages waiting for auto resend stay in the resend queue.
                        SendbirdChat.clearCachedMessages(channelURL: channel.channelURL, completionHandler: nil)
                    }
                }
                .settingsSections {
                    LocalCacheSection()
                }
                .environment(connection)
        }
    }
}

// MARK: - Connection

/// The state of the WebSocket connection, updated by the SDK's connection events.
@MainActor
@Observable
final class ConnectionMonitor: NSObject, @preconcurrency ConnectionDelegate {
    private(set) var isOnline = true

    override init() {
        super.init()
        SendbirdChat.addConnectionDelegate(self, identifier: "LocalCachingGroupChannelApp.ConnectionMonitor")
    }

    /// Closes the WebSocket connection. The SDK keeps the session, and the collections keep showing cached data.
    /// It calls no `ConnectionDelegate` method, so the state is read in the completion handler.
    func goOffline() {
        SendbirdChat.disconnectWebSocket { [weak self] in
            self?.update()
        }
    }

    /// Opens the WebSocket connection again. The SDK calls `didStartReconnection()`, then `didSucceedReconnection()`,
    /// and the collections fetch the changes they missed.
    func reconnect() {
        SendbirdChat.reconnect()
    }

    private func update() {
        isOnline = SendbirdChat.getConnectState() == .open
    }

    func didConnect(userId: String) { update() }
    func didDisconnect(userId: String) { update() }
    func didStartReconnection() { update() }
    func didSucceedReconnection() { update() }
    func didFailReconnection() { update() }
}

/// Go Offline or Reconnect in the channel menu.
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

/// Shown above the message input while offline.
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

/// Shows the size of the cache and clears it.
struct LocalCacheSection: View {
    enum ClearState {
        case idle
        case clearing
        case cleared
    }

    @State private var cachedDataSize = 0
    @State private var clearState = ClearState.idle

    var body: some View {
        Section {
            LabeledContent("Local Caching", value: SendbirdChat.isLocalCachingEnabled ? "On" : "Off")
                .accessibilityIdentifier("cache.enabled")
            LabeledContent("Cached Data Size", value: cachedDataSize.formatted(.byteCount(style: .file)))
                .accessibilityIdentifier("cache.size")
                .onAppear(perform: updateSize)
            Button("Clear Cached Data", role: .destructive, action: clearCachedData)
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
    }

    /// Removes every cached channel and message, and empties the auto resend queue.
    /// The next collections load them from the server again.
    private func clearCachedData() {
        clearState = .clearing
        SendbirdChat.clearCachedData { _ in
            Task { @MainActor in
                updateSize()
                clearState = .cleared
            }
        }
    }

    private func updateSize() {
        cachedDataSize = SendbirdChat.getCachedDataSize()
    }
}
