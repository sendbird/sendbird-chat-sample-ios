//
//  SendVariousTypesOfFileOpenChannelApp.swift
//  SendVariousTypesOfFileOpenChannelSwiftUI
//
//  Sends files of any type as file messages: photos and videos, files from the Files app,
//  a PDF bundled with the app and a generated text file. The MIME type set in
//  `FileMessageCreateParams.mimeType` tells receivers how to show the file.
//

import SwiftUI
import UniformTypeIdentifiers
import SwiftUICommonModule
@preconcurrency import SendbirdChatSDK

@main
struct SendVariousTypesOfFileOpenChannelApp: App {
    init() {
        SampleEnvironment.initializeSendbirdChat()
    }

    var body: some Scene {
        WindowGroup {
            OpenChannelSampleView(title: "Send Various Types of File")
                .openChannelInput {
                    VariousFilesInput()
                }
                .messageAccessory { item in
                    FileInfoView(item: item)
                }
        }
    }
}

/// Photos, videos and files from the Files app are in the attachment menu of `MessageInputBar`.
struct VariousFilesInput: View {
    @Environment(OpenChannelModel.self) private var model

    var body: some View {
        HStack(spacing: 0) {
            Menu("Sample Files", systemImage: "doc.badge.plus") {
                Button("PDF Document", systemImage: "doc.richtext") {
                    Task { await sendBundledPDF() }
                }
                Button("Text File", systemImage: "doc.text") {
                    Task { await sendTextFile() }
                }
            }
            .labelStyle(.iconOnly)
            .font(.title2)
            .accessibilityIdentifier("messageInput.sampleFiles")
            .padding(.leading)
            MessageInputBar(onSendText: model.sendMessage, onSendFile: send)
        }
        .background(.bar)
    }

    private func sendBundledPDF() async {
        guard let url = Bundle.main.url(forResource: "Sample_Sendbird", withExtension: "pdf"),
              let data = try? Data(contentsOf: url) else { return }
        await send(SampleFile(data: data, name: "Sample_Sendbird.pdf", mimeType: UTType.pdf.preferredMIMEType ?? "application/pdf"))
    }

    private func sendTextFile() async {
        let text = "Sent from the Sendbird Chat SwiftUI sample on \(Date.now.formatted())."
        await send(SampleFile(data: Data(text.utf8), name: "note.txt", mimeType: UTType.plainText.preferredMIMEType ?? "text/plain"))
    }

    private func send(_ file: SampleFile) async {
        let params = FileMessageCreateParams(file: file.data)
        params.fileName = file.name
        params.fileSize = UInt(file.data.count)
        params.mimeType = file.mimeType
        if file.mimeType.hasPrefix("image/") {
            params.thumbnailSizes = [.make(maxWidth: 320, maxHeight: 320)]
        }
        await model.sendFile(params: params, data: file.data)
    }
}

struct FileInfoView: View {
    let item: MessageItem

    var body: some View {
        if let message = item.message as? FileMessage {
            Label("\(message.type) · \(Int64(message.size).formatted(.byteCount(style: .file)))", systemImage: symbol(for: message))
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityValue(status(of: message))
                .accessibilityIdentifier("fileInfo.\(message.name)")
        }
    }

    private func status(of message: FileMessage) -> String {
        switch message.sendingStatus {
        case .succeeded: "sent"
        case .failed: "failed"
        default: "sending"
        }
    }

    private func symbol(for message: FileMessage) -> String {
        switch UTType(mimeType: message.type) {
        case let type? where type.conforms(to: .image): "photo"
        case let type? where type.conforms(to: .movie): "film"
        case let type? where type.conforms(to: .pdf): "doc.richtext"
        case let type? where type.conforms(to: .text): "doc.text"
        default: "doc"
        }
    }
}
