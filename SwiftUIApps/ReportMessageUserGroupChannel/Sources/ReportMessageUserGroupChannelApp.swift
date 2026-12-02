//
//  ReportMessageUserGroupChannelApp.swift
//  ReportMessageUserGroupChannelSwiftUI
//
//  Report a message, a user or a group channel.
//
//  1. Load the report categories of your application with `SendbirdChat.getReportCategoryInfoList`.
//  2. Report with a category and an optional description:
//     `reportMessage(_:reportCategoryInfo:reportDescription:)`, `reportUser(_:reportCategoryInfo:reportDescription:)`
//     or `report(reportCategoryInfo:reportDescription:)` for the channel.
//  List the reports with the Platform API to review them.
//

import SwiftUI
import SwiftUICommonModule
@preconcurrency import SendbirdChatSDK

@main
struct ReportMessageUserGroupChannelApp: App {
    init() {
        SampleEnvironment.initializeSendbirdChat()
    }

    var body: some Scene {
        WindowGroup {
            GroupChannelSampleView(title: "Report Messages and Users") { channel in
                ReportGroupChannelView(channel: channel)
            }
        }
    }
}

struct ReportGroupChannelView: View {
    let channel: GroupChannel
    @State private var presenter = ReportPresenter()

    var body: some View {
        GroupChannelView(channel: channel)
            .messageMenuItems(ReportMessageMenu())
            .groupChannelMenuItems(ReportChannelMenu())
            .environment(presenter)
            .reportSheet(target: $presenter.target)
    }
}

@MainActor
@Observable
final class ReportPresenter {
    var target: ReportTarget?
}

struct ReportMessageMenu: ContentProvider {
    func makeBody(_ item: MessageItem) -> some View {
        ReportMessageMenuItems(message: item.message)
    }
}

struct ReportChannelMenu: ContentProvider {
    func makeBody(_ channel: GroupChannel) -> some View {
        ReportChannelButton(channel: channel)
    }
}

struct ReportChannelButton: View {
    let channel: GroupChannel
    @Environment(ReportPresenter.self) private var presenter

    var body: some View {
        Button("Report Channel", systemImage: "exclamationmark.bubble") {
            presenter.target = ReportTarget(kind: .channel, channel: channel)
        }
    }
}

struct ReportMessageMenuItems: View {
    let message: BaseMessage
    @Environment(GroupChannelModel.self) private var model
    @Environment(ReportPresenter.self) private var presenter

    var body: some View {
        if message.isMine == false, message is AdminMessage == false {
            Button("Report Message", systemImage: "exclamationmark.bubble") {
                presenter.target = ReportTarget(kind: .message(message), channel: model.channel)
            }
            if let sender = message.sender {
                Button("Report \(sender.displayName)", systemImage: "person.crop.circle.badge.exclamationmark") {
                    presenter.target = ReportTarget(kind: .user(sender), channel: model.channel)
                }
            }
        }
    }
}
