//
//  ReactToMessageGroupChannelApp.swift
//  ReactToMessageGroupChannelSwiftUI
//
//  Reactions on group channel messages: long-press a message to add an emoji reaction,
//  tap a reaction to add or remove yours, and see the reactions of other members update in real time.
//

import SwiftUI
import SwiftUICommonModule

@main
struct ReactToMessageGroupChannelApp: App {
    init() {
        SampleEnvironment.initializeSendbirdChat()
    }

    var body: some Scene {
        WindowGroup {
            GroupChannelSampleView(title: "React to Message") { channel in
                // Messages carry their reactions only when the message list parameters include them.
                GroupChannelView(channel: channel, makeParams: Reactions.messageListParams)
            }
            // The reactions under each message, with their counts.
            .messageAccessory { message in
                ReactionBar(message: message)
            }
            // The reaction picker in the context menu of each message.
            .messageMenuItems { message in
                ReactionPicker(message: message)
            }
        }
    }
}
