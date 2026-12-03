//
//  ReportMessageUserOpenChannelApp.swift
//  ReportMessageUserOpenChannelSwiftUI
//
//  Report a message, a user or an open channel.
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
struct ReportMessageUserOpenChannelApp: App {
    init() {
        SampleEnvironment.initializeSendbirdChat()
    }

    var body: some Scene {
        WindowGroup {
            OpenChannelSampleView(title: "Report Messages and Users") { channel in
                ReportOpenChannelView(channel: channel)
            }
        }
    }
}

struct ReportOpenChannelView: View {
    let channel: OpenChannel
    @State private var presenter = ReportPresenter()

    var body: some View {
        OpenChannelView(channel: channel)
            .messageMenuItems(ReportMessageMenu())
            .openChannelMenuItems(ReportChannelMenu())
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
    func makeBody(_ channel: OpenChannel) -> some View {
        ReportChannelButton(channel: channel)
    }
}

struct ReportChannelButton: View {
    let channel: OpenChannel
    @Environment(ReportPresenter.self) private var presenter

    var body: some View {
        Button("Report Channel", systemImage: "exclamationmark.bubble") {
            presenter.target = ReportTarget(kind: .channel, channel: channel)
        }
    }
}

struct ReportMessageMenuItems: View {
    let message: BaseMessage
    @Environment(OpenChannelModel.self) private var model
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
