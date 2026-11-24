//
//  iOSTrueGroupChannelApp.swift
//  iOSTrueGroupChannelSwiftUI
//
//  Show whether users are online. The channel screen shows the connection state of the current user,
//  which `ConnectionDelegate` reports, and the channel menu lists the members with their
//  `User.connectionStatus` and `User.lastSeenAt`.
//

import SwiftUI
import SwiftUICommonModule
@preconcurrency import SendbirdChatSDK

@main
struct iOSTrueGroupChannelApp: App {
    /// The channel whose members' online status the sheet shows.
    @State private var onlineStatusChannel: ChannelSelection?

    init() {
        SampleEnvironment.initializeSendbirdChat()
    }

    var body: some Scene {
        WindowGroup {
            GroupChannelSampleView(title: "User Online Status")
                .groupChannelHeader { _ in
                    ConnectionStatusBanner()
                }
                .groupChannelMenuItems { channel in
                    Button("Online Status", systemImage: "circle.fill") {
                        onlineStatusChannel = ChannelSelection(channel: channel)
                    }
                }
                .sheet(item: $onlineStatusChannel) { selection in
                    OnlineStatusView(channel: selection.channel)
                }
        }
    }
}

/// A channel shown in a sheet.
struct ChannelSelection: Identifiable {
    let channel: GroupChannel
    var id: String { channel.channelURL }
}

// MARK: - The current user

/// The connection state of the current user, updated by `ConnectionDelegate` events.
struct ConnectionStatusBanner: View {
    @State private var state = ConnectionState.current
    @State private var events: ConnectionEvents?
    @State private var delegateIdentifier = UUID().uuidString

    var body: some View {
        Label(state.title, systemImage: "circle.fill")
            .font(.footnote)
            .foregroundStyle(state.color)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("connectionStatus")
            .onAppear { startListening() }
            .onDisappear { stopListening() }
    }

    private func startListening() {
        let events = ConnectionEvents()
        events.onChange = { state = $0 }
        // The SDK keeps a weak reference to the delegate, so the view keeps it in its state.
        self.events = events
        SendbirdChat.addConnectionDelegate(events, identifier: delegateIdentifier)
        // Reads the state again, in case it changed while the banner was not listening.
        state = .current
    }

    private func stopListening() {
        SendbirdChat.removeConnectionDelegate(forIdentifier: delegateIdentifier)
        events = nil
    }
}

enum ConnectionState {
    case online, reconnecting, offline

    /// The state of this device's connection right now.
    @MainActor
    static var current: ConnectionState {
        switch SendbirdChat.getConnectState() {
        case .open: .online
        case .connecting: .reconnecting
        default: .offline
        }
    }

    var title: String {
        switch self {
        case .online: "You are online"
        case .reconnecting: "Reconnecting…"
        case .offline: "You are offline. Check your connection."
        }
    }

    var color: Color {
        switch self {
        case .online: .green
        case .reconnecting: .orange
        case .offline: .red
        }
    }
}

/// Receives the connection events of the current user on the main queue, where the SDK calls delegates by default.
@MainActor
final class ConnectionEvents: NSObject, @preconcurrency ConnectionDelegate {
    var onChange: (ConnectionState) -> Void = { _ in }

    /// The user connected with `connect(userId:)`. Reconnections call `didSucceedReconnection()` instead.
    func didConnect(userId: String) { onChange(.online) }
    /// The user disconnected with `disconnect()`. A dropped connection calls `didStartReconnection()` instead.
    func didDisconnect(userId: String) { onChange(.offline) }
    func didStartReconnection() { onChange(.reconnecting) }
    func didSucceedReconnection() { onChange(.online) }
    func didFailReconnection() { onChange(.offline) }
    /// The server is busy and asks the SDK to connect again later.
    func didDelayConnection(retryAfter: UInt) { onChange(.reconnecting) }
}

// MARK: - The members

/// The members of a channel with their online status. Pull to refresh: the status comes from the server
/// when the member list loads, and the SDK does not push changes of other users' status.
struct OnlineStatusView: View {
    let channel: GroupChannel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            MemberListView(channel: channel, title: "Online Status", source: { .members(of: channel) }) { member in
                OnlineStatusLabel(user: member)
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier("sheet.done")
                }
            }
        }
    }
}

/// "Online", or "Offline" with the time the user was last seen.
struct OnlineStatusLabel: View {
    let user: User

    var body: some View {
        Group {
            switch user.connectionStatus {
            case .online:
                Label("Online", systemImage: "circle.fill").foregroundStyle(.green)
            case .offline:
                VStack(alignment: .trailing) {
                    Label("Offline", systemImage: "circle").foregroundStyle(.secondary)
                    if user.lastSeenAt > 0 {
                        Text(Date(timeIntervalSince1970: TimeInterval(user.lastSeenAt) / 1000), style: .relative)
                            .foregroundStyle(.secondary)
                    }
                }
            default:
                Label("Unknown", systemImage: "questionmark.circle").foregroundStyle(.secondary)
            }
        }
        .font(.caption)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("onlineStatus.\(user.userId)")
    }
}
