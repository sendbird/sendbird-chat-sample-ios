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
//  Reports are reviewed by the moderators of the application in the Sendbird Dashboard.
//

import SwiftUI
import SwiftUICommonModule
@preconcurrency import SendbirdChatSDK

@main
struct ReportMessageUserGroupChannelApp: App {
    @State private var reporting = ReportingModel()

    init() {
        SampleEnvironment.initializeSendbirdChat()
    }

    var body: some Scene {
        WindowGroup {
            GroupChannelSampleView(title: "Report Messages and Users")
                .messageMenuItems { message in
                    ReportMessageMenuItems(message: message)
                }
                .groupChannelMenuItems { channel in
                    Button("Report Channel", systemImage: "exclamationmark.bubble") {
                        reporting.target = ReportTarget(kind: .channel, channel: channel)
                    }
                }
                .reportSheet(reporting)
        }
    }
}

/// Report Message and Report User items for the messages of other members.
struct ReportMessageMenuItems: View {
    let message: BaseMessage
    @Environment(GroupChannelModel.self) private var model
    @Environment(ReportingModel.self) private var reporting

    var body: some View {
        if message.isMine == false, message is AdminMessage == false {
            Button("Report Message", systemImage: "exclamationmark.bubble") {
                reporting.target = ReportTarget(kind: .message(message), channel: model.channel)
            }
            if let sender = message.sender {
                Button("Report \(sender.displayName)", systemImage: "person.crop.circle.badge.exclamationmark") {
                    reporting.target = ReportTarget(kind: .user(sender), channel: model.channel)
                }
            }
        }
    }
}
