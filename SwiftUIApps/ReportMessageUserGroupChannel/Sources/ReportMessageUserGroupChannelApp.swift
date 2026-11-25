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
    @State private var reportTarget: ReportTarget?

    var body: some View {
        GroupChannelView(channel: channel)
            .messageMenuItems { item in
                ReportMessageMenuItems(message: item.message, channel: channel) { reportTarget = $0 }
            }
            .groupChannelMenuItems { channel in
                Button("Report Channel", systemImage: "exclamationmark.bubble") {
                    reportTarget = ReportTarget(kind: .channel, channel: channel)
                }
            }
            .reportSheet(target: $reportTarget)
    }
}

struct ReportMessageMenuItems: View {
    let message: BaseMessage
    let channel: GroupChannel
    let onReport: (ReportTarget) -> Void

    var body: some View {
        if message.isMine == false, message is AdminMessage == false {
            Button("Report Message", systemImage: "exclamationmark.bubble") {
                onReport(ReportTarget(kind: .message(message), channel: channel))
            }
            if let sender = message.sender {
                Button("Report \(sender.displayName)", systemImage: "person.crop.circle.badge.exclamationmark") {
                    onReport(ReportTarget(kind: .user(sender), channel: channel))
                }
            }
        }
    }
}
