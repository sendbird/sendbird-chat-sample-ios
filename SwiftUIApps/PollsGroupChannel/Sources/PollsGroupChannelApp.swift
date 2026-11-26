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
    @State private var optionPrompt = PollOptionPrompt()

    init() {
        SampleEnvironment.initializeSendbirdChat()
    }

    var body: some Scene {
        WindowGroup {
            GroupChannelSampleView(title: "Polls")
                .messageContent { item in
                    PollMessageContent(item: item)
                }
                .groupChannelInput {
                    PollMessageInputBar()
                }
                .environment(optionPrompt)
                .textPrompt("Add Option", item: $optionPrompt.target, initialText: { _ in "" }) { target, text in
                    Task { await target.model.addOption(text, to: target.poll, in: target.message) }
                }
        }
    }
}
