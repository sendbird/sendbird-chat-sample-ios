//
//  PinMessageGroupChannelApp.swift
//  PinMessageGroupChannelSwiftUI
//
//  Pinned messages in group channels: long-press a message to pin or unpin it.
//  The latest pinned message shows in a banner on top of the channel, and the banner opens the list of pinned messages.
//  Every member sees pins and unpins in real time.
//

import SwiftUI
import SwiftUICommonModule

@main
struct PinMessageGroupChannelApp: App {
    init() {
        SampleEnvironment.initializeSendbirdChat()
    }

    var body: some Scene {
        WindowGroup {
            GroupChannelSampleView(title: "Pin Message") { channel in
                PinnedMessagesChannelView(channel: channel)
            }
            // Pin and Unpin in the context menu of each message.
            .messageMenuItems { message in
                PinMenuItem(message: message)
            }
            // A "Pinned" label under pinned messages.
            .messageAccessory { message in
                PinnedLabel(message: message)
            }
        }
    }
}
