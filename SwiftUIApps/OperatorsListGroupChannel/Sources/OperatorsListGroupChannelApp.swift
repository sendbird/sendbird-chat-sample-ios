//
//  OperatorsListGroupChannelApp.swift
//  OperatorsListGroupChannelSwiftUI
//
//  Lists the operators of a group channel with `createOperatorListQuery()`.
//  The user who creates a channel in the samples becomes its operator.
//

import SwiftUI
import SwiftUICommonModule
@preconcurrency import SendbirdChatSDK

@main
struct OperatorsListGroupChannelApp: App {
    init() {
        SampleEnvironment.initializeSendbirdChat()
    }

    var body: some Scene {
        WindowGroup {
            GroupChannelSampleView(title: "Operators List") { channel in
                OperatorListChannelView(channel: channel)
            }
        }
    }
}

/// The channel screen with an "Operators" menu item.
struct OperatorListChannelView: View {
    let channel: GroupChannel
    @State private var isShowingOperators = false

    var body: some View {
        GroupChannelView(channel: channel)
            .groupChannelMenuItems { _ in
                Button("Operators", systemImage: "person.badge.key") { isShowingOperators = true }
            }
            .sheet(isPresented: $isShowingOperators) {
                NavigationStack {
                    OperatorListView(channel: channel)
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Done") { isShowingOperators = false }
                                    .accessibilityIdentifier("sheet.done")
                            }
                        }
                }
            }
    }
}

/// The operators of a channel, loaded page by page with an `OperatorListQuery`. Any member can list them.
/// The list reloads on `channelDidUpdateOperators`, which tells that the operators changed but not who they are.
struct OperatorListView: View {
    let channel: GroupChannel
    @State private var operators: PagedListModel<User>
    @State private var events = OperatorEvents()

    init(channel: GroupChannel) {
        self.channel = channel
        _operators = State(initialValue: PagedListModel {
            let query = channel.createOperatorListQuery { $0.limit = 20 }
            return PageSource(hasNext: { query?.hasNext ?? false }, loadNext: { try await query?.loadNextPage() ?? [] })
        })
    }

    var body: some View {
        List {
            ForEach(operators.items, id: \.userId) { user in
                HStack {
                    AvatarView(user: user, size: 36)
                    Text(user.displayName)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("operator.\(user.userId)")
            }
            if operators.hasNext {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .task { await operators.loadNextPage() }
            }
        }
        .overlay {
            if operators.items.isEmpty, operators.hasNext == false {
                EmptyStateView("No Operators", systemImage: "person.badge.key")
            }
        }
        .navigationTitle("Operators")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await operators.reload() }
        .onAppear {
            events.channelURL = channel.channelURL
            events.onOperatorsUpdate = { Task { await operators.reload() } }
            SendbirdChat.addChannelDelegate(events, identifier: events.identifier)
        }
        .onDisappear {
            SendbirdChat.removeChannelDelegate(forIdentifier: events.identifier)
        }
        .errorAlert($operators.error)
    }
}

/// Receives the operator updates of one channel on the main queue, where the SDK calls delegates by default.
@MainActor
final class OperatorEvents: NSObject, @preconcurrency GroupChannelDelegate {
    let identifier = "OperatorsListGroupChannel.OperatorEvents.\(UUID().uuidString)"
    var channelURL = ""
    var onOperatorsUpdate: () -> Void = { }

    func channelDidUpdateOperators(_ channel: BaseChannel) {
        guard channel.channelURL == channelURL else { return }
        onOperatorsUpdate()
    }
}

// MARK: - Async wrappers

@MainActor
extension OperatorListQuery {
    /// Loads the next page of operators.
    func loadNextPage() async throws -> [User] {
        try await withSendbirdResult { completion in loadNextPage(completionHandler: completion) }
    }
}
