//
//  OpenGraphTagsOpenChannelApp.swift
//  OpenGraphTagsOpenChannelSwiftUI
//
//  Open Graph tags in an open channel: when a user message contains the URL of a web page, the Sendbird server
//  fetches the Open Graph tags of the page and adds them to the message as `ogMetaData`.
//  When the server has not cached the tags of the page yet, the message arrives first without them,
//  then participants receive the message again with `channel(_:didUpdate:)`, which `OpenChannelModel` applies.
//
//  The feature is on by default. If your application does not get Open Graph tags, contact Sendbird support to turn it on.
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
