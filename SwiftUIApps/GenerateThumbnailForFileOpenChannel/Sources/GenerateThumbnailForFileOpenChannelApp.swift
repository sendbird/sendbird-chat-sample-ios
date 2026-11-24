//
//  GenerateThumbnailForFileOpenChannelApp.swift
//  GenerateThumbnailForFileOpenChannelSwiftUI
//
//  Asks the server to generate thumbnails of an image when sending it as a file message,
//  with `FileMessageCreateParams.thumbnailSizes`, and shows the generated thumbnails.
//

import SwiftUI
import SwiftUICommonModule
@preconcurrency import SendbirdChatSDK

@main
struct GenerateThumbnailForFileOpenChannelApp: App {
    init() {
        SampleEnvironment.initializeSendbirdChat()
    }

    var body: some Scene {
        WindowGroup {
            OpenChannelSampleView(title: "Generate Thumbnails")
                .openChannelInput { _ in
                    ThumbnailMessageInput()
                }
                .messageAccessory { message in
                    if let fileMessage = message as? FileMessage {
                        ThumbnailsView(message: fileMessage)
                    }
                }
        }
    }
}

/// The thumbnail sizes requested for each image, up to three. The server keeps the aspect ratio of the image,
/// so a thumbnail fits in its maximum size. The SDK documents thumbnails for images only.
let requestedThumbnailSizes: [ThumbnailSize] = [
    .make(maxWidth: 100, maxHeight: 100),
    .make(maxWidth: 320, maxHeight: 320),
]

/// The message input of the channel screen. It requests thumbnails for every file it sends.
struct ThumbnailMessageInput: View {
    @Environment(OpenChannelModel.self) private var model

    var body: some View {
        MessageInputBar(onSendText: model.sendMessage, onSendFile: send)
    }

    private func send(_ file: SampleFile) async {
        let params = FileMessageCreateParams(file: file.data)
        params.fileName = file.name
        params.fileSize = UInt(file.data.count)
        params.mimeType = file.mimeType
        params.thumbnailSizes = requestedThumbnailSizes
        await model.sendFile(params: params, data: file.data)
    }
}

/// The thumbnails generated for a file message, each with its real size.
struct ThumbnailsView: View {
    let message: FileMessage

    var body: some View {
        if let thumbnails = message.thumbnails, thumbnails.isEmpty == false {
            HStack(alignment: .bottom, spacing: 8) {
                ForEach(thumbnails, id: \.self) { thumbnail in
                    let maxSize = "\(Int(thumbnail.maxSize.width))x\(Int(thumbnail.maxSize.height))"
                    VStack(spacing: 2) {
                        AsyncImage(url: URL(string: thumbnail.url)) { image in
                            image.resizable().scaledToFit()
                        } placeholder: {
                            Color(.secondarySystemBackground)
                        }
                        .frame(width: 60, height: 60)
                        .clipShape(.rect(cornerRadius: 6))
                        // The real size keeps the aspect ratio of the image. It is -1 when the server omits it.
                        if thumbnail.realSize.width > 0 {
                            Text("\(Int(thumbnail.realSize.width))x\(Int(thumbnail.realSize.height))")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("thumbnail.\(maxSize)")
                }
            }
        }
    }
}
