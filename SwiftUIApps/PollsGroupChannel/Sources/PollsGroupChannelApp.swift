//
//  PollsGroupChannelApp.swift
//  PollsGroupChannelSwiftUI
//
//  Polls in group channels: create a poll with the button next to the message input,
//  vote by tapping an option, add options and close the poll.
//  The results update in real time when other members vote.
//

import SwiftUI
import SwiftUICommonModule

@main
struct PollsGroupChannelApp: App {
    init() {
        SampleEnvironment.initializeSendbirdChat()
    }

    var body: some Scene {
        WindowGroup {
            GroupChannelSampleView(title: "Polls")
                // A message with a poll shows the poll instead of a text bubble.
                .messageContent { message in
                    PollMessageContent(message: message)
                }
                // The message input with a button to create a poll.
                .groupChannelInput { _ in
                    PollMessageInputBar()
                }
        }
    }
}
