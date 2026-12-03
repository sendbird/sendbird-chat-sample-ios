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

struct OperatorListChannelView: View {
    let channel: GroupChannel
    @State private var sheet = OperatorsSheet()

    var body: some View {
        GroupChannelView(channel: channel)
            .groupChannelMenuItems(OperatorsChannelMenu())
            .environment(sheet)
            .sheet(isPresented: $sheet.isPresented) {
                NavigationStack {
                    OperatorListView(channel: channel)
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Done") { sheet.isPresented = false }
                            }
                        }
                }
            }
    }
}

@MainActor
@Observable
final class OperatorsSheet {
    var isPresented = false
}

struct OperatorsChannelMenu: ContentProvider {
    func makeBody(_: GroupChannel) -> some View {
        OperatorsButton()
    }
}

struct OperatorsButton: View {
    @Environment(OperatorsSheet.self) private var sheet

    var body: some View {
        Button("Operators", systemImage: "person.badge.key") { sheet.isPresented = true }
    }
}

struct OperatorListView: View {
    @State private var model: OperatorListModel

    init(channel: GroupChannel) {
        _model = State(initialValue: OperatorListModel(channel: channel))
    }

    var body: some View {
        let operators = model.operators
        List {
            ForEach(operators.items, id: \.userId) { user in
                HStack {
                    AvatarView(user: user, size: 36)
                    Text(user.displayName)
                }
                .accessibilityElement(children: .combine)
            }
            if operators.hasNext, operators.items.isEmpty == false {
                NextPageRow(id: operators.items.count, hasFailed: operators.hasFailedNextPage, load: operators.loadNextPage)
            }
        }
        .overlay {
            if operators.hasLoaded, operators.items.isEmpty {
                ContentUnavailableView("No Operators", systemImage: "person.badge.key")
            }
        }
        .navigationTitle("Operators")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await operators.reload() }
        .task { await model.start() }
        .errorAlert(Bindable(operators).error)
    }
}

/// Any member can list them. The list reloads on `channelDidUpdateOperators`, which tells that the operators changed
/// but not who they are.
@MainActor
@Observable
final class OperatorListModel {
    let operators: PagedListModel<User>

    @ObservationIgnored private let events = OperatorEvents()
    @ObservationIgnored private let identifier = UUID().uuidString

    init(channel: GroupChannel) {
        operators = PagedListModel {
            let query = channel.createOperatorListQuery { $0.limit = 20 }
            return PageSource(hasNext: { query?.hasNext ?? false }, loadNext: { try await query?.loadNextPage() ?? [] })
        }
        events.channelURL = channel.channelURL
        events.onOperatorsUpdate = { [weak self] in
            Task { await self?.operators.reload() }
        }
    }

    isolated deinit {
        SendbirdChat.removeChannelDelegate(forIdentifier: identifier)
    }

    func start() async {
        SendbirdChat.addChannelDelegate(events, identifier: identifier)
        await operators.reload()
    }
}

/// The SDK calls delegates on the main queue by default.
@MainActor
final class OperatorEvents: NSObject, @preconcurrency GroupChannelDelegate {
    var channelURL = ""
    var onOperatorsUpdate: () -> Void = { }

    func channelDidUpdateOperators(_ channel: BaseChannel) {
        guard channel.channelURL == channelURL else { return }
        onOperatorsUpdate()
    }
}

// MARK: - Async wrappers
// Async wrappers of the SDK's completion handler methods, written for this sample. The SDK doesn't have these methods.

@MainActor
extension OperatorListQuery {
    func loadNextPage() async throws -> [User] {
        try await withSendbirdResult { completion in loadNextPage(completionHandler: completion) }
    }
}
