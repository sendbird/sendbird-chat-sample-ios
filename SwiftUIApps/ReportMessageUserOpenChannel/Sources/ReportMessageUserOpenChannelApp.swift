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
    @State private var reportTarget: ReportTarget?

    var body: some View {
        OpenChannelView(channel: channel)
            .messageMenuItems { item in
                ReportMessageMenuItems(message: item.message, channel: channel) { reportTarget = $0 }
            }
            .openChannelMenuItems { channel in
                Button("Report Channel", systemImage: "exclamationmark.bubble") {
                    reportTarget = ReportTarget(kind: .channel, channel: channel)
                }
            }
            .reportSheet(target: $reportTarget)
    }
}

struct ReportMessageMenuItems: View {
    let message: BaseMessage
    let channel: OpenChannel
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
