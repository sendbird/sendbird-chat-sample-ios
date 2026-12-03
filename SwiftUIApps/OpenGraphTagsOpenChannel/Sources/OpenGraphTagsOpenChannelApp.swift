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
                .messageAccessory(LinkPreviewAccessory())
        }
    }
}

struct LinkPreviewAccessory: ContentProvider {
    func makeBody(_ item: MessageItem) -> some View {
        LinkPreview(item: item)
    }
}

/// Shows the Open Graph tags of a message. It takes the message item to redraw when an update adds the tags.
struct LinkPreview: View {
    let item: MessageItem

    var body: some View {
        if let ogMetaData = item.message.ogMetaData {
            VStack(alignment: .leading, spacing: 6) {
                if let imageURL = ogMetaData.imageURL {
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
                        Text(title)
                            .font(.subheadline.bold())
                            .lineLimit(2)
                    }
                    if let desc = ogMetaData.desc {
                        Text(desc).font(.caption).foregroundStyle(.secondary).lineLimit(3)
                    }
                    if let pageURL = ogMetaData.pageURL {
                        Link(pageURL.host() ?? pageURL.absoluteString, destination: pageURL)
                            .font(.caption2)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 8)
                .padding(.top, ogMetaData.imageURL == nil ? 8 : 0)
            }
            .frame(width: 240, alignment: .leading)
            .background(Color(.secondarySystemBackground), in: .rect(cornerRadius: 12))
            .clipShape(.rect(cornerRadius: 12))
        }
    }
}

extension OGMetaData {
    var pageURL: URL? {
        url.flatMap(URL.init(string:))
    }

    var imageURL: URL? {
        guard let defaultImage else { return nil }
        return (defaultImage.secureURL ?? defaultImage.url).flatMap(URL.init(string:))
    }
}
