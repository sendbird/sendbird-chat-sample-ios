//
//  OpenGraphTagsOpenChannelApp.swift
//  OpenGraphTagsOpenChannelSwiftUI
//
//  Shows link previews built from Open Graph tags. When a user message contains a URL,
//  the server reads the Open Graph tags of the page and sets `ogMetaData` on the message.
//  The message first arrives without it; participants then receive the message again
//  with `channel(_:didUpdate:)`, which `OpenChannelModel` applies to the list.
//  Open Graph tags must be enabled for the application in the Sendbird Dashboard.
//

import SwiftUI
import SwiftUICommonModule
@preconcurrency import SendbirdChatSDK

@main
struct OpenGraphTagsOpenChannelApp: App {
    init() {
        SampleEnvironment.initializeSendbirdChat()
    }

    var body: some Scene {
        WindowGroup {
            OpenChannelSampleView(title: "Open Graph Tags")
                .messageAccessory { message in
                    if let ogMetaData = message.ogMetaData {
                        LinkPreview(ogMetaData: ogMetaData)
                    }
                }
        }
    }
}

/// A link preview: the image, title, description and URL of the page.
struct LinkPreview: View {
    let ogMetaData: OGMetaData

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let imageURL = ogMetaData.defaultImage?.secureURL ?? ogMetaData.defaultImage?.url {
                AsyncImage(url: URL(string: imageURL)) { image in
                    image.resizable().scaledToFill()
                } placeholder: {
                    Color(.secondarySystemBackground)
                }
                .frame(width: 220, height: 120)
                .clipped()
            }
            VStack(alignment: .leading, spacing: 2) {
                if let title = ogMetaData.title {
                    Text(title)
                        .font(.subheadline.bold())
                        .lineLimit(2)
                        .accessibilityIdentifier("og.title")
                }
                if let desc = ogMetaData.desc {
                    Text(desc)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(3)
                }
                if let url = ogMetaData.url, let link = URL(string: url) {
                    Link(link.host() ?? url, destination: link)
                        .font(.caption2)
                }
            }
            .padding(.horizontal, 8)
            .padding(.bottom, 8)
        }
        .frame(width: 220, alignment: .leading)
        .background(Color(.secondarySystemBackground), in: .rect(cornerRadius: 12))
        .clipShape(.rect(cornerRadius: 12))
    }
}
