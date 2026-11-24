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

/// The channel screen with a "Manage Operators" menu item and a banner with the current user's role.
struct OperatorsChannelView: View {
    let channel: GroupChannel
    @State private var isManagingOperators = false

    var body: some View {
        GroupChannelView(channel: channel)
            .groupChannelHeader { _ in
                MyRoleBanner()
            }
            .groupChannelMenuItems { _ in
                Button("Manage Operators", systemImage: "person.badge.key") { isManagingOperators = true }
            }
            .sheet(isPresented: $isManagingOperators) {
                NavigationStack {
                    ManageOperatorsView(channel: channel)
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Done") { isManagingOperators = false }
                                    .accessibilityIdentifier("sheet.done")
                            }
                        }
                }
            }
    }
}

/// Shows whether the current user is an operator of the channel.
///
/// The SDK updates `myRole` when an operator adds or removes the current user, and the message collection
/// reports the channel update. The banner reads `revision` to redraw, because the channel is updated in place.
struct MyRoleBanner: View {
    @Environment(GroupChannelModel.self) private var model

    var body: some View {
        let _ = model.revision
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
        .accessibilityIdentifier(isOperator ? "role.operator" : "role.member")
    }
}

/// The members of the channel. Operators can make a member an operator, or remove the operator role.
///
/// `addOperators` and `removeOperators` only report success: the SDK updates `myRole` and the members' roles
/// when the operator update event arrives. The view listens to `channelDidUpdateOperators` to reload the list
/// after its own changes and after changes made by other operators.
struct ManageOperatorsView: View {
    let channel: GroupChannel
    /// Recreates the member list, so it loads the new roles from the server.
    @State private var listID = UUID()
    @State private var isUpdating = false
    @State private var events = OperatorEvents()
    @State private var error: Error?

    var body: some View {
        MemberListView(channel: channel, title: "Operators", source: { .members(of: channel) }) { member in
            if channel.myRole == .operator {
                let isOperator = member.role == .operator
                Button(isOperator ? "Remove Operator" : "Add Operator") {
                    Task { await toggleOperator(member) }
                }
                .buttonStyle(.bordered)
                .tint(isOperator ? .red : .accentColor)
                .disabled(isUpdating)
            }
        }
        .id(listID)
        .onAppear {
            events.channelURL = channel.channelURL
            events.onOperatorsUpdate = { listID = UUID() }
            SendbirdChat.addChannelDelegate(events, identifier: events.identifier)
        }
        .onDisappear {
            SendbirdChat.removeChannelDelegate(forIdentifier: events.identifier)
        }
        .errorAlert($error)
    }

    private func toggleOperator(_ member: Member) async {
        isUpdating = true
        defer { isUpdating = false }
        do {
            if member.role == .operator {
                try await channel.removeOperators(userIds: [member.userId])
            } else {
                try await channel.addOperators(userIds: [member.userId])
            }
            listID = UUID()
        } catch {
            self.error = error
        }
    }
}

/// Receives the operator updates of one channel on the main queue, where the SDK calls delegates by default.
@MainActor
final class OperatorEvents: NSObject, @preconcurrency GroupChannelDelegate {
    let identifier = "AddRemoveOperatorsGroupChannel.OperatorEvents.\(UUID().uuidString)"
    var channelURL = ""
    var onOperatorsUpdate: () -> Void = { }

    func channelDidUpdateOperators(_ channel: BaseChannel) {
        guard channel.channelURL == channelURL else { return }
        onOperatorsUpdate()
    }
}

// MARK: - Async wrappers

@MainActor
extension GroupChannel {

    /// Makes the users operators of the channel. Only operators can add operators.
    func addOperators(userIds: [String]) async throws {
        try await withSendbirdCompletion { completion in
            addOperators(userIds: userIds, completionHandler: completion)
        }
    }

    /// Removes the operator role from the users. Only operators can remove operators.
    func removeOperators(userIds: [String]) async throws {
        try await withSendbirdCompletion { completion in
            removeOperators(userIds: userIds, completionHandler: completion)
        }
    }
}
