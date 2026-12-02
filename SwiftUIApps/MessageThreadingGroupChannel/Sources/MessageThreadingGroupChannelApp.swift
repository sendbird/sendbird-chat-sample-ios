//
//  MessageThreadingGroupChannelApp.swift
//  MessageThreadingGroupChannelSwiftUI
//
//  Message threads in group channels: long-press a message and choose Reply in Thread.
//  The channel shows only top-level messages with their reply count, and the thread screen shows the replies.
//  Replies and reply counts update in real time.
//

import SwiftUI
import SwiftUICommonModule

@main
struct MessageThreadingGroupChannelApp: App {
    init() {
        SampleEnvironment.initializeSendbirdChat()
    }

    var body: some Scene {
        WindowGroup {
            GroupChannelSampleView(title: "Message Threading") { channel in
                ThreadedChannelView(channel: channel)
            }
            .messageAccessory(ThreadSummaryAccessory())
            .messageMenuItems(ReplyInThreadMessageMenu())
        }
    }
}

struct ThreadSummaryAccessory: ContentProvider {
    func makeBody(_ item: MessageItem) -> some View {
        ThreadSummaryButton(item: item)
    }
}

struct ReplyInThreadMessageMenu: ContentProvider {
    func makeBody(_ item: MessageItem) -> some View {
        ReplyInThreadMenuItem(item: item)
    }
}
