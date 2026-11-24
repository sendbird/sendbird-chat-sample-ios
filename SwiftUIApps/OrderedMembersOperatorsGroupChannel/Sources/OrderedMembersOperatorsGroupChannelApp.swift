//
//  OrderedMembersOperatorsGroupChannelApp.swift
//  OrderedMembersOperatorsGroupChannelSwiftUI
//
//  Lists the members of a group channel in a chosen order with `MemberListQueryParams.order`:
//  `.operatorThenMemberNicknameAlphabetical` lists the operators first, `.nicknameAlphabetical` lists everyone by nickname.
//

import SwiftUI
import SwiftUICommonModule
@preconcurrency import SendbirdChatSDK

@main
struct OrderedMembersOperatorsGroupChannelApp: App {
    init() {
        SampleEnvironment.initializeSendbirdChat()
    }

    var body: some Scene {
        WindowGroup {
            GroupChannelSampleView(title: "Ordered Members") { channel in
                OrderedMembersChannelView(channel: channel)
            }
        }
    }
}

/// The channel screen with an "Ordered Members" menu item.
struct OrderedMembersChannelView: View {
    let channel: GroupChannel
    @State private var isShowingMembers = false

    var body: some View {
        GroupChannelView(channel: channel)
            .groupChannelMenuItems { _ in
                Button("Ordered Members", systemImage: "list.number") { isShowingMembers = true }
            }
            .sheet(isPresented: $isShowingMembers) {
                NavigationStack {
                    OrderedMemberListView(channel: channel)
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Done") { isShowingMembers = false }
                                    .accessibilityIdentifier("sheet.done")
                            }
                        }
                }
            }
    }
}

/// The members of a channel in the order picked by the user.
struct OrderedMemberListView: View {
    let channel: GroupChannel
    @State private var order = MemberListOrder.operatorThenMemberNicknameAlphabetical

    var body: some View {
        VStack(spacing: 0) {
            Picker("Order", selection: $order) {
                Text("Operators First").tag(MemberListOrder.operatorThenMemberNicknameAlphabetical)
                Text("By Nickname").tag(MemberListOrder.nicknameAlphabetical)
            }
            .pickerStyle(.segmented)
            .padding()

            // A new order needs a new query, so the list is recreated when the order changes.
            MemberListView(channel: channel, title: "Members", source: { [order] in .members(of: channel, order: order) }) { _ in
                EmptyView()
            }
            .id(order)
        }
    }
}

@MainActor
extension PageSource where Item == Member {

    /// The members of a channel in the given order.
    static func members(of channel: GroupChannel, order: MemberListOrder) -> PageSource<Member> {
        let query = channel.createMemberListQuery {
            $0.order = order
            $0.limit = 20
        }
        return PageSource(hasNext: { query?.hasNext ?? false }, loadNext: { try await query?.loadNextPage() ?? [] })
    }
}
