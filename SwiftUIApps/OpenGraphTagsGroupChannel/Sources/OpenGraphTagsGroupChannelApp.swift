//
//  OpenGraphTagsGroupChannelApp.swift
//  OpenGraphTagsGroupChannelSwiftUI
//
//  Open Graph tags in a group channel: when a user message contains the URL of a web page, the Sendbird server
//  fetches the Open Graph tags of the page and adds them to the message as `ogMetaData`.
//  When the server has not cached the tags of the page yet, the message arrives first without them,
//  then a message update delivers the message with its `ogMetaData`. The message collection reports both,
//  so the preview appears a moment after the message, for the sender and the other members.
//
//  The feature is on by default. If your application does not get Open Graph tags, contact Sendbird support to turn it on.
//

import SwiftUI
import SwiftUICommonModule
@preconcurrency import SendbirdChatSDK

@main
struct OpenGraphTagsGroupChannelApp: App {
    init() {
        SampleEnvironment.initializeSendbirdChat()
    }

    var body: some Scene {
        WindowGroup {
            GroupChannelSampleView(title: "Open Graph Tags")
                // The message collection calls its delegate with the updated message when the
                // Open Graph tags arrive, and the shared channel screen redraws its rows.
                .messageAccessory { message in
                    if let ogMetaData = message.ogMetaData {
                        OGMetaDataView(ogMetaData: ogMetaData, messageText: message.message)
                    }
                }
        }
    }
}

/// A link preview built from the Open Graph tags of a message: image, title, description and URL.
/// Tapping it opens the page.
struct OGMetaDataView: View {
    let ogMetaData: OGMetaData
    /// The text of the message, used to identify the preview in UI tests.
    let messageText: String

    var body: some View {
        let content = VStack(alignment: .leading, spacing: 6) {
            if let imageURL {
                AsyncImage(url: imageURL) { image in
                    image.resizable().scaledToFill()
                } placeholder: {
                    Color(.tertiarySystemFill)
                }
                .frame(width: 240, height: 126)
                .clipped()
            }
            VStack(alignment: .leading, spacing: 2) {
                if let title = ogMetaData.title {
                    Text(title).font(.subheadline.bold()).lineLimit(2)
                }
                if let desc = ogMetaData.desc {
                    Text(desc).font(.caption).foregroundStyle(.secondary).lineLimit(3)
                }
                if let host = pageURL?.host() {
                    Text(host).font(.caption2).foregroundStyle(.tint)
                }
            }
            .padding(.horizontal, 10)
            .padding(.bottom, 8)
            .padding(.top, imageURL == nil ? 8 : 0)
        }
        .frame(width: 240, alignment: .leading)
        .background(Color(.secondarySystemBackground), in: .rect(cornerRadius: 12))
        .clipShape(.rect(cornerRadius: 12))
        .multilineTextAlignment(.leading)

        Group {
            if let pageURL {
                Link(destination: pageURL) { content }
                    .buttonStyle(.plain)
            } else {
                content
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("og.\(messageText)")
    }

    /// The page URL from the `og:url` tag.
    private var pageURL: URL? {
        ogMetaData.url.flatMap(URL.init(string:))
    }

    /// The `og:image` tag. Prefers the HTTPS URL when the page provides one.
    private var imageURL: URL? {
        guard let image = ogMetaData.defaultImage else { return nil }
        return (image.secureURL ?? image.url).flatMap(URL.init(string:))
    }
}
