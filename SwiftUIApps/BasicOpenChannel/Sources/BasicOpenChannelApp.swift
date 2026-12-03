//
//  BasicOpenChannelApp.swift
//  BasicOpenChannelSwiftUI
//
//  The basic features of open channels: create and enter a channel,
//  send text and file messages, edit, delete and resend them, and list participants.
//

import SwiftUI
import SwiftUICommonModule

@main
struct BasicOpenChannelApp: App {
    init() {
        SampleEnvironment.initializeSendbirdChat()
    }

    var body: some Scene {
        WindowGroup {
            OpenChannelSampleView(title: "Basic Open Channel")
        }
    }
}
