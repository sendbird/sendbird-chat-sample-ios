//
//  MessageViews.swift
//  SwiftUICommonModule
//

import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
@preconcurrency import SendbirdChatSDK

// MARK: - Message list

/// A scrollable list of messages that starts at the newest one and loads older ones at the top.
public struct MessageListView<Row: View>: View {
    let messages: [BaseMessage]
    let revision: Int
    let hasPrevious: Bool
    let loadPrevious: () async -> Void
    let row: (BaseMessage) -> Row

    /// - Parameters:
    ///   - messages: The messages, oldest first.
    ///   - revision: The `revision` of the model. Rows redraw when it changes, because the SDK updates messages in place.
    ///   - hasPrevious: Whether older messages can be loaded.
    ///   - loadPrevious: Loads older messages when the top of the list appears.
    ///   - row: The view of a message.
    public init(
        messages: [BaseMessage],
        revision: Int,
        hasPrevious: Bool,
        loadPrevious: @escaping () async -> Void,
        @ViewBuilder row: @escaping (BaseMessage) -> Row
    ) {
        self.messages = messages
        self.revision = revision
        self.hasPrevious = hasPrevious
        self.loadPrevious = loadPrevious
        self.row = row
    }

    public var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 8) {
                    if hasPrevious {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                            .task { await loadPrevious() }
                    }
                    ForEach(messages, id: \.listID) { message in
                        VStack {
                            row(message).id(revision)
                        }
                        .id(message.listID)
                    }
                }
                .padding(.horizontal)
                .padding(.vertical, 8)
            }
            .defaultScrollAnchor(.bottom)
            .scrollDismissesKeyboard(.interactively)
            .accessibilityIdentifier("messageList")
            .onChange(of: messages.last?.listID) { _, lastID in
                // Follow new messages, like the ones the user sends.
                guard let lastID else { return }
                withAnimation { proxy.scrollTo(lastID, anchor: .bottom) }
            }
        }
    }
}

// MARK: - Message row

/// A message row: the sender for others' messages, the bubble, and the accessory set with `.messageAccessory { }`.
public struct MessageRow: View {
    let message: BaseMessage
    @Environment(\.messageContent) private var customContent
    @Environment(\.messageAccessory) private var accessory

    public init(message: BaseMessage) {
        self.message = message
    }

    public var body: some View {
        if message is AdminMessage {
            Text((message as? AdminMessage)?.message ?? "")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
        } else {
            HStack(alignment: .bottom, spacing: 8) {
                if message.isMine {
                    Spacer(minLength: 48)
                } else {
                    AvatarView(user: message.sender, size: 28)
                }
                VStack(alignment: message.isMine ? .trailing : .leading, spacing: 4) {
                    if message.isMine == false {
                        Text(message.sender?.displayName ?? "")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if let customContent {
                        customContent(message)
                    } else {
                        MessageBubble(message: message)
                    }
                    accessory?(message)
                    MessageStatusView(message: message)
                }
                if message.isMine == false {
                    Spacer(minLength: 48)
                }
            }
        }
    }
}

/// The content of a user or file message in a bubble.
public struct MessageBubble: View {
    let message: BaseMessage

    public init(message: BaseMessage) {
        self.message = message
    }

    public var body: some View {
        Group {
            if let fileMessage = message as? FileMessage {
                FileMessageContent(message: fileMessage)
            } else {
                Text(message.message)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .foregroundStyle(message.isMine ? .white : .primary)
                    .background(message.isMine ? Color.accentColor : Color(.secondarySystemBackground), in: .rect(cornerRadius: 16))
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("message.\(message.message.isEmpty ? (message as? FileMessage)?.name ?? "" : message.message)")
    }
}

/// An image preview for image files, or the file name for other files.
public struct FileMessageContent: View {
    let message: FileMessage

    public init(message: FileMessage) {
        self.message = message
    }

    public var body: some View {
        if message.type.hasPrefix("image") {
            let url = message.thumbnails?.first?.url ?? message.url
            AsyncImage(url: URL(string: url)) { image in
                image.resizable().scaledToFit()
            } placeholder: {
                Color(.secondarySystemBackground).overlay(ProgressView())
            }
            .frame(maxWidth: 220, maxHeight: 220)
            .clipShape(.rect(cornerRadius: 12))
        } else {
            Label(message.name, systemImage: "doc")
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color(.secondarySystemBackground), in: .rect(cornerRadius: 16))
        }
    }
}

/// The time of a sent message, or its pending or failed state.
public struct MessageStatusView: View {
    let message: BaseMessage

    public init(message: BaseMessage) {
        self.message = message
    }

    public var body: some View {
        switch message.sendingStatus {
        case .pending:
            ProgressView().controlSize(.mini)
        case .failed:
            Label("Failed", systemImage: "exclamationmark.circle")
                .font(.caption2)
                .foregroundStyle(.red)
        default:
            HStack(spacing: 4) {
                if message.updatedAt > 0 {
                    Text("Edited")
                }
                Text(message.createdDate, style: .time)
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
        }
    }
}

// MARK: - Message input

/// A text field with a send button and an attachment menu for photos, videos and files.
public struct MessageInputBar: View {
    let placeholder: String
    let onSendText: (String) async -> Void
    let onSendFile: ((SampleFile) async -> Void)?
    @State private var text = ""
    @State private var photo: PhotosPickerItem?
    @State private var isPhotoPickerPresented = false
    @State private var isFileImporterPresented = false

    public init(
        placeholder: String = "Message",
        onSendText: @escaping (String) async -> Void,
        onSendFile: ((SampleFile) async -> Void)? = nil
    ) {
        self.placeholder = placeholder
        self.onSendText = onSendText
        self.onSendFile = onSendFile
    }

    public var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            if onSendFile != nil {
                Menu {
                    Button("Photo or Video", systemImage: "photo") { isPhotoPickerPresented = true }
                    Button("File", systemImage: "doc") { isFileImporterPresented = true }
                } label: {
                    Image(systemName: "plus.circle.fill").font(.title2)
                }
                .accessibilityIdentifier("messageInput.attach")
            }

            TextField(placeholder, text: $text, axis: .vertical)
                .lineLimit(1...5)
                .textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("messageInput.text")

            Button {
                let message = text.trimmingCharacters(in: .whitespacesAndNewlines)
                text = ""
                Task { await onSendText(message) }
            } label: {
                Image(systemName: "arrow.up.circle.fill").font(.title2)
            }
            .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .accessibilityIdentifier("messageInput.send")
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(.bar)
        .photosPicker(isPresented: $isPhotoPickerPresented, selection: $photo, matching: .any(of: [.images, .videos]))
        .fileImporter(isPresented: $isFileImporterPresented, allowedContentTypes: [.item]) { result in
            guard case .success(let url) = result else { return }
            Task { await sendFile(at: url) }
        }
        .onChange(of: photo) { _, photo in
            guard let photo else { return }
            self.photo = nil
            Task { await send(photo) }
        }
    }

    private func send(_ item: PhotosPickerItem) async {
        guard let onSendFile, let data = try? await item.loadTransferable(type: Data.self) else { return }
        let type = item.supportedContentTypes.first ?? .jpeg
        // Photos from the camera are several megabytes. Send a smaller JPEG, like most chat apps do.
        if type.conforms(to: .image), let image = UIImage(data: data), let jpeg = image.jpegDataForUpload() {
            await onSendFile(SampleFile(data: jpeg, name: "\(UUID().uuidString).jpg", mimeType: "image/jpeg"))
            return
        }
        let name = "\(UUID().uuidString).\(type.preferredFilenameExtension ?? "dat")"
        await onSendFile(SampleFile(data: data, name: name, mimeType: type.preferredMIMEType ?? "application/octet-stream"))
    }

    private func sendFile(at url: URL) async {
        guard let onSendFile else { return }
        let didAccess = url.startAccessingSecurityScopedResource()
        defer { if didAccess { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else { return }
        let mimeType = UTType(filenameExtension: url.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
        await onSendFile(SampleFile(data: data, name: url.lastPathComponent, mimeType: mimeType))
    }
}

// MARK: - Message actions

/// The default context menu items of a message: Copy, Edit, Resend and Delete.
public struct DefaultMessageMenuItems: View {
    let message: BaseMessage
    let onEdit: (UserMessage) -> Void
    let onResend: (BaseMessage) -> Void
    let onDelete: (BaseMessage) -> Void

    public init(
        message: BaseMessage,
        onEdit: @escaping (UserMessage) -> Void,
        onResend: @escaping (BaseMessage) -> Void,
        onDelete: @escaping (BaseMessage) -> Void
    ) {
        self.message = message
        self.onEdit = onEdit
        self.onResend = onResend
        self.onDelete = onDelete
    }

    public var body: some View {
        if message.message.isEmpty == false {
            Button("Copy", systemImage: "doc.on.doc") { UIPasteboard.general.string = message.message }
        }
        if message.isMine {
            if message.sendingStatus == .failed {
                Button("Resend", systemImage: "arrow.clockwise") { onResend(message) }
            }
            if let userMessage = message as? UserMessage, message.sendingStatus == .succeeded {
                Button("Edit", systemImage: "pencil") { onEdit(userMessage) }
            }
            if message.sendingStatus != .pending {
                Button("Delete", systemImage: "trash", role: .destructive) { onDelete(message) }
            }
        }
    }
}

// MARK: - Image upload

public extension UIImage {
    /// Scales the image down to fit `maxDimension` points on its longer side and encodes it as JPEG,
    /// so photos upload quickly. Returns `nil` if the image cannot be encoded.
    func jpegDataForUpload(maxDimension: CGFloat = 1600, compressionQuality: CGFloat = 0.8) -> Data? {
        let longerSide = max(size.width, size.height)
        guard longerSide > maxDimension else { return jpegData(compressionQuality: compressionQuality) }
        let scale = maxDimension / longerSide
        let targetSize = CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let resized = UIGraphicsImageRenderer(size: targetSize, format: format).image { _ in
            draw(in: CGRect(origin: .zero, size: targetSize))
        }
        return resized.jpegData(compressionQuality: compressionQuality)
    }
}
