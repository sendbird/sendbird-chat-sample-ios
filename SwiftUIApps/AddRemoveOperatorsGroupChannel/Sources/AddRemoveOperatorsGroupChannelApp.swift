//
//  AddRemoveOperatorsGroupChannelApp.swift
//  AddRemoveOperatorsGroupChannelSwiftUI
//
//  Operators of a group channel can moderate it: rename or delete it, mute or ban members,
//  and make other members operators. This sample adds and removes operators with
//  `addOperators(userIds:)` and `removeOperators(userIds:)`, and shows the current user's role.
//

import SwiftUI
import SwiftUICommonModule
@preconcurrency import SendbirdChatSDK

@main
struct AddRemoveOperatorsGroupChannelApp: App {
    init() {
        SampleEnvironment.initializeSendbirdChat()
    }

    var body: some Scene {
        WindowGroup {
            GroupChannelSampleView(title: "Add/Remove Operators") { channel in
                OperatorsChannelView(channel: channel)
            }
        }
    }
}

struct OperatorsChannelView: View {
    let channel: GroupChannel
    @State private var sheet = ManageOperatorsSheet()

    var body: some View {
        GroupChannelView(channel: channel)
            .groupChannelHeader(MyRoleBanner())
            .groupChannelMenuItems(ManageOperatorsChannelMenu())
            .environment(sheet)
            .sheet(isPresented: $sheet.isPresented) {
                NavigationStack {
                    ManageOperatorsView(channel: channel)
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
final class ManageOperatorsSheet {
    var isPresented = false
}

struct ManageOperatorsChannelMenu: ContentProvider {
    func makeBody(_: GroupChannel) -> some View {
        ManageOperatorsButton()
    }
}

struct ManageOperatorsButton: View {
    @Environment(ManageOperatorsSheet.self) private var sheet

    var body: some View {
        Button("Manage Operators", systemImage: "person.badge.key") { sheet.isPresented = true }
    }
}

/// The SDK updates `myRole` when an operator adds or removes the current user, and the message collection
/// reports the channel update.
struct MyRoleBanner: View {
    @Environment(GroupChannelModel.self) private var model

    var body: some View {
        let isOperator = model.channel.myRole == .operator
        Label(
            isOperator ? "You are an operator" : "You are a member",
            systemImage: isOperator ? "person.badge.key.fill" : "person"
        )
        .font(.footnote)
        .foregroundStyle(isOperator ? Color.accentColor : .secondary)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .background(.bar)
    }
}

/// `addOperators` and `removeOperators` only report success: the SDK updates `myRole` and the members' roles
/// when the operator update event arrives. The model reloads the list after its own changes, without waiting for
/// the event, and listens to `channelDidUpdateOperators` for changes made by other operators.
@MainActor
@Observable
final class OperatorsModel {
    let channel: GroupChannel
    /// Changes when the operators change, to reload the members with their new roles.
    private(set) var reloadID = 0
    private(set) var isUpdating = false
    var error: (any Error)?

    @ObservationIgnored private let events = OperatorEvents()
    @ObservationIgnored private let identifier = "OperatorsModel.\(UUID().uuidString)"

    init(channel: GroupChannel) {
        self.channel = channel
        events.channelURL = channel.channelURL
        events.onOperatorsUpdate = { [weak self] in self?.reloadID += 1 }
    }

    isolated deinit {
        SendbirdChat.removeChannelDelegate(forIdentifier: identifier)
    }

    func start() {
        SendbirdChat.addChannelDelegate(events, identifier: identifier)
    }

    func toggleOperator(_ member: Member) async {
        isUpdating = true
        defer { isUpdating = false }
        do {
            if member.role == .operator {
                try await channel.removeOperators(userIds: [member.userId])
            } else {
                try await channel.addOperators(userIds: [member.userId])
            }
            reloadID += 1
        } catch {
            self.error = error
        }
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

struct ManageOperatorsView: View {
    @State private var model: OperatorsModel

    init(channel: GroupChannel) {
        _model = State(initialValue: OperatorsModel(channel: channel))
    }

    var body: some View {
        let channel = model.channel
        MemberListView(title: "Operators", reloadID: model.reloadID, source: { .members(of: channel) }) { member in
            if channel.myRole == .operator {
                let isOperator = member.role == .operator
                Button(isOperator ? "Remove Operator" : "Add Operator") {
                    Task { await model.toggleOperator(member) }
                }
                .buttonStyle(.bordered)
                .tint(isOperator ? .red : .accentColor)
                .disabled(model.isUpdating)
            }
        }
        .onAppear { model.start() }
        .errorAlert($model.error)
    }
}

// MARK: - Async wrappers
// Async wrappers of the SDK's completion handler methods, written for this sample. The SDK doesn't have these methods.

@MainActor
extension GroupChannel {

    func addOperators(userIds: [String]) async throws {
        try await withSendbirdCompletion { completion in
            addOperators(userIds: userIds, completionHandler: completion)
        }
    }

    func removeOperators(userIds: [String]) async throws {
        try await withSendbirdCompletion { completion in
            removeOperators(userIds: userIds, completionHandler: completion)
        }
    }
}
