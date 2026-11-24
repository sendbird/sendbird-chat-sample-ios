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
        // Up to three sizes, for images and videos. The server keeps the aspect ratio, so a thumbnail fits in its maximum size.
        params.thumbnailSizes = [
            .make(maxWidth: 100, maxHeight: 100),
            .make(maxWidth: 320, maxHeight: 320),
        ]
        await model.sendFile(params: params, data: file.data)
    }
}

struct ThumbnailsView: View {
    let message: FileMessage
    @Environment(\.messageRevision) private var revision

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
                        // The real size is -1 when the server omits it.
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
