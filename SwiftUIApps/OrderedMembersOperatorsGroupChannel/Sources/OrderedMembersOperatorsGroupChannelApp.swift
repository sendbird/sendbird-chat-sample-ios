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

struct OrderedMembersChannelView: View {
    let channel: GroupChannel
    @State private var sheet = OrderedMembersSheet()

    var body: some View {
        GroupChannelView(channel: channel)
            .groupChannelMenuItems(OrderedMembersChannelMenu())
            .environment(sheet)
            .sheet(isPresented: $sheet.isPresented) {
                NavigationStack {
                    OrderedMemberListView(channel: channel)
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
final class OrderedMembersSheet {
    var isPresented = false
}

struct OrderedMembersChannelMenu: ContentProvider {
    func makeBody(_: GroupChannel) -> some View {
        OrderedMembersButton()
    }
}

struct OrderedMembersButton: View {
    @Environment(OrderedMembersSheet.self) private var sheet

    var body: some View {
        Button("Ordered Members", systemImage: "list.number") { sheet.isPresented = true }
    }
}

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
            MemberListView(title: "Members", source: { [order] in .members(of: channel, order: order) }) { _ in
                EmptyView()
            }
            .id(order)
        }
    }
}

@MainActor
extension PageSource where Item == Member {

    static func members(of channel: GroupChannel, order: MemberListOrder) -> PageSource<Member> {
        let query = channel.createMemberListQuery {
            $0.order = order
            $0.limit = 20
        }
        return PageSource(hasNext: { query?.hasNext ?? false }, loadNext: { try await query?.loadNextPage() ?? [] })
    }
}
