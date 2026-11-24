//
//  BasicGroupChannelApp.swift
//  BasicGroupChannelSwiftUI
//
//  The basic features of group channels: create a channel with other users,
//  send text and file messages, edit, delete and resend them, and manage members.
//

import SwiftUI
import SwiftUICommonModule

@main
struct BasicGroupChannelApp: App {
    init() {
        SampleEnvironment.initializeSendbirdChat()
    }

    var body: some Scene {
        WindowGroup {
            GroupChannelSampleView(title: "Basic Group Channel")
        }
    }
}
