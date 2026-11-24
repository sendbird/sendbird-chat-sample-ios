//
//  AddStructuredDataMessageOpenChannelApp.swift
//  AddStructuredDataMessageOpenChannelSwiftUI
//
//  Sends structured data with each message in its `data` field: a JSON string that the app
//  encodes when sending and decodes when showing the message, here to style the message.
//

import SwiftUI
import SwiftUICommonModule
@preconcurrency import SendbirdChatSDK

@main
struct AddStructuredDataMessageOpenChannelApp: App {
    init() {
        SampleEnvironment.initializeSendbirdChat()
    }

    var body: some Scene {
        WindowGroup {
            OpenChannelSampleView(title: "Add Structured Data to Message")
                .openChannelInput { _ in
                    StructuredDataMessageInput()
                }
                .messageAccessory { message in
                    StructuredDataView(message: message)
                }
        }
    }
}

/// The structured data sent with every message of this sample.
/// The JSON has only string values, like the one of the UIKit sample, so both samples can read each other's messages.
struct MessageStyle: Codable, Equatable {
    /// A hex color such as `#6a0dad`.
    var color: String
    /// A font size in points, such as `14`.
    var fontSize: String
    var description: String

    static let sample = MessageStyle(color: "#6a0dad", fontSize: "14", description: "JSON data added with a customized UI for the message")

    /// Encodes the style as the JSON string of `UserMessageCreateParams.data`.
    var jsonString: String? {
        guard let data = try? JSONEncoder().encode(self) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// Decodes the style from the `data` of a message. Messages without structured data return `nil`.
    init?(message: BaseMessage) {
        guard message.data.isEmpty == false,
              let style = try? JSONDecoder().decode(MessageStyle.self, from: Data(message.data.utf8)) else { return nil }
        self = style
    }

    init(color: String, fontSize: String, description: String) {
        self.color = color
        self.fontSize = fontSize
        self.description = description
    }
}

/// The message input of the channel screen. It attaches the structured data to every text message.
struct StructuredDataMessageInput: View {
    @Environment(OpenChannelModel.self) private var model

    var body: some View {
        MessageInputBar(onSendText: send, onSendFile: model.sendFile)
    }

    private func send(_ text: String) async {
        let params = UserMessageCreateParams(message: text)
        params.data = MessageStyle.sample.jsonString
        await model.sendMessage(params: params)
    }
}

/// Shows the description of the structured data, in its color and font size.
struct StructuredDataView: View {
    let message: BaseMessage

    var body: some View {
        if let style = MessageStyle(message: message) {
            Text(style.description)
                .font(.system(size: Double(style.fontSize) ?? 14))
                .foregroundStyle(Color(hex: style.color) ?? .secondary)
                .accessibilityIdentifier("structuredData.\(style.description)")
        }
    }
}

extension Color {
    /// A color from a hex string such as `#6a0dad`.
    init?(hex: String) {
        let digits = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        guard digits.count == 6, let value = UInt32(digits, radix: 16) else { return nil }
        self.init(
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255
        )
    }
}
