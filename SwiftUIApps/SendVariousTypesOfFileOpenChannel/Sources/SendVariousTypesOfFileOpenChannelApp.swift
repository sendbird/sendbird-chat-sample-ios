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
                .openChannelInput { _ in
                    VariousFilesInput()
                }
                .messageAccessory { message in
                    if let fileMessage = message as? FileMessage {
                        FileInfoView(message: fileMessage)
                    }
                }
        }
    }
}

/// The message input, with a menu of sample files next to it.
/// Photos, videos and files from the Files app are in the attachment menu of `MessageInputBar`.
struct VariousFilesInput: View {
    @Environment(OpenChannelModel.self) private var model

    var body: some View {
        HStack(spacing: 0) {
            Menu {
                Button("PDF Document", systemImage: "doc.richtext") {
                    Task { await sendBundledPDF() }
                }
                Button("Text File", systemImage: "doc.text") {
                    Task { await sendTextFile() }
                }
            } label: {
                Image(systemName: "doc.badge.plus").font(.title2)
            }
            .accessibilityLabel("Sample Files")
            .accessibilityIdentifier("messageInput.sampleFiles")
            .padding(.leading)
            MessageInputBar(onSendText: model.sendMessage, onSendFile: send)
        }
        .background(.bar)
    }

    /// Sends the PDF bundled with the app.
    private func sendBundledPDF() async {
        guard let url = Bundle.main.url(forResource: "Sample_Sendbird", withExtension: "pdf"),
              let data = try? Data(contentsOf: url) else { return }
        await send(SampleFile(data: data, name: "Sample_Sendbird.pdf", mimeType: UTType.pdf.preferredMIMEType ?? "application/pdf"))
    }

    /// Sends a plain text file created on the fly.
    private func sendTextFile() async {
        let text = "Sent from the Sendbird Chat SwiftUI sample on \(Date.now.formatted())."
        await send(SampleFile(data: Data(text.utf8), name: "note.txt", mimeType: UTType.plainText.preferredMIMEType ?? "text/plain"))
    }

    /// Sends a file with its name, size and MIME type. Only images get a thumbnail.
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

/// The MIME type and the size of a file message.
struct FileInfoView: View {
    let message: FileMessage

    var body: some View {
        Label("\(message.type) · \(Int64(message.size).formatted(.byteCount(style: .file)))", systemImage: symbol)
            .font(.caption)
            .foregroundStyle(.secondary)
            .accessibilityValue(message.sendingStatus == .succeeded ? "sent" : "sending")
            .accessibilityIdentifier("fileInfo.\(message.name)")
    }

    /// A symbol for the kind of file, from its MIME type.
    private var symbol: String {
        switch UTType(mimeType: message.type) {
        case let type? where type.conforms(to: .image): "photo"
        case let type? where type.conforms(to: .movie): "film"
        case let type? where type.conforms(to: .pdf): "doc.richtext"
        case let type? where type.conforms(to: .text): "doc.text"
        default: "doc"
        }
    }
}
