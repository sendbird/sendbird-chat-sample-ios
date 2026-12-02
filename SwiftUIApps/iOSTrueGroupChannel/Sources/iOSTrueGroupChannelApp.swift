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
    init() {
        SampleEnvironment.initializeSendbirdChat()
    }

    var body: some Scene {
        WindowGroup {
            GroupChannelSampleView(title: "User Online Status") { channel in
                OnlineStatusChannelView(channel: channel)
            }
        }
    }
}

struct OnlineStatusChannelView: View {
    let channel: GroupChannel
    @State private var sheet = OnlineStatusSheet()

    var body: some View {
        GroupChannelView(channel: channel)
            .groupChannelHeader(ConnectionStatusBanner())
            .groupChannelMenuItems(OnlineStatusChannelMenu())
            .environment(sheet)
            .sheet(isPresented: $sheet.isPresented) {
                OnlineStatusView(channel: channel)
            }
    }
}

@MainActor
@Observable
final class OnlineStatusSheet {
    var isPresented = false
}

struct OnlineStatusChannelMenu: ContentProvider {
    func makeBody(_: GroupChannel) -> some View {
        OnlineStatusButton()
    }
}

struct OnlineStatusButton: View {
    @Environment(OnlineStatusSheet.self) private var sheet

    var body: some View {
        Button("Online Status", systemImage: "circle.fill") { sheet.isPresented = true }
    }
}

// MARK: - The current user

struct ConnectionStatusBanner: View {
    @State private var model = ConnectionStatusModel()

    var body: some View {
        let state = model.state
        Label(state.title, systemImage: "circle.fill")
            .font(.footnote)
            .foregroundStyle(state.color)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
            .accessibilityElement(children: .combine)
            .onAppear { model.start() }
    }
}

@MainActor
@Observable
final class ConnectionStatusModel {
    private(set) var state = ConnectionState.current

    /// The SDK keeps a weak reference to the delegate, so the model keeps it.
    @ObservationIgnored private let events = ConnectionEvents()
    @ObservationIgnored private let identifier = "ConnectionStatusModel.\(UUID().uuidString)"

    init() {
        events.onChange = { [weak self] in self?.state = $0 }
    }

    isolated deinit {
        SendbirdChat.removeConnectionDelegate(forIdentifier: identifier)
    }

    func start() {
        SendbirdChat.addConnectionDelegate(events, identifier: identifier)
        // Reads the state again, in case it changed before the model started listening.
        state = .current
    }
}

enum ConnectionState {
    case online, reconnecting, offline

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

/// The SDK calls delegates on the main queue by default.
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

/// Pull to refresh: the status comes from the server when the member list loads, and the SDK does not push
/// changes of other users' status.
struct OnlineStatusView: View {
    let channel: GroupChannel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            MemberListView(title: "Online Status", source: { .members(of: channel) }) { member in
                OnlineStatusLabel(user: member)
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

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
    }
}
