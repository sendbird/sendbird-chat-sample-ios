//
//  ScheduledMessagesGroupChannelApp.swift
//  ScheduledMessagesGroupChannelSwiftUI
//
//  Scheduled messages in group channels: type a message and tap the clock button to send it later.
//  The bar above the input opens the pending scheduled messages, where you can edit, send now or cancel them
//  until 5 minutes before their time.
//

import SwiftUI
import SwiftUICommonModule

@main
struct ScheduledMessagesGroupChannelApp: App {
    init() {
        SampleEnvironment.initializeSendbirdChat()
    }

    var body: some Scene {
        WindowGroup {
            GroupChannelSampleView(title: "Scheduled Messages") { channel in
                ScheduledMessagesChannelView(channel: channel)
            }
            // The number of pending scheduled messages, above the message input.
            .groupChannelHeader { _ in
                ScheduledMessagesBar()
            }
            // The message input with a button to schedule the message.
            .groupChannelInput { _ in
                ScheduledMessageInputBar()
            }
        }
    }
}
