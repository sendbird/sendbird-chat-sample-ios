//
//  OpenGraphTagsGroupChannelApp.swift
//  OpenGraphTagsGroupChannelSwiftUI
//
//  Open Graph tags in a group channel: when a user message contains the URL of a web page, the Sendbird server
//  fetches the Open Graph tags of the page and adds them to the message as `ogMetaData`.
//  If the server has not cached the page's tags yet, the message arrives without them and a message update
//  delivers its `ogMetaData` a moment later, for the sender and the other members.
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
                .messageAccessory(OGMetaDataAccessory())
        }
    }
}

struct OGMetaDataAccessory: ContentProvider {
    func makeBody(_ item: MessageItem) -> some View {
        OGMetaDataView(item: item)
    }
}

/// Shows the Open Graph tags of a message. It takes the message item to redraw when an update adds the tags.
struct OGMetaDataView: View {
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
                        Text(title).font(.subheadline.bold()).lineLimit(2)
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
            .accessibilityElement(children: .combine)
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
