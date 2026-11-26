//
//  MessageViews.swift
//  SwiftUICommonModule
//

import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
@preconcurrency import SendbirdChatSDK

// MARK: - Message list

public struct MessageListView<Row: View>: View {
    let items: [MessageItem]
    let hasPrevious: Bool
    let loadPrevious: () async -> Void
    let row: (MessageItem) -> Row
    @State private var position = ScrollPosition(edge: .bottom)
    @State private var isNearBottom = true
    @State private var visibleHeight: CGFloat = 0

    /// - Parameter items: The messages, oldest first.
    public init(
        items: [MessageItem],
        hasPrevious: Bool,
        loadPrevious: @escaping () async -> Void,
        @ViewBuilder row: @escaping (MessageItem) -> Row
    ) {
        self.items = items
        self.hasPrevious = hasPrevious
        self.loadPrevious = loadPrevious
        self.row = row
    }

    public var body: some View {
        ScrollView {
            LazyVStack(spacing: 8) {
                if hasPrevious {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        // Loads again while the spinner stays on screen after a page.
                        .task(id: items.first?.id) { await loadPrevious() }
                }
                ForEach(items) { item in
                    row(item)
                }
            }
            .scrollTargetLayout()
            .padding(.horizontal)
            .padding(.vertical, 8)
            // Fills the visible height so that a short conversation sits at the bottom.
            // `defaultScrollAnchor(.bottom, for: .alignment)` does the same, but each new message then scrolls
            // the list past the newest message, by the height of the new message.
            .frame(minHeight: visibleHeight, alignment: .bottom)
        }
        .scrollPosition($position)
        .defaultScrollAnchor(.bottom, for: .initialOffset)
        .defaultScrollAnchor(.bottom, for: .sizeChanges)
        .scrollDismissesKeyboard(.interactively)
        .accessibilityIdentifier("messageList")
        .onScrollGeometryChange(for: CGFloat.self) { geometry in
            geometry.containerSize.height
        } action: { _, height in
            visibleHeight = height
        }
        .onScrollGeometryChange(for: Bool.self) { geometry in
            // `visibleRect` includes the area under the input bar and the keyboard.
            geometry.visibleRect.maxY - geometry.contentInsets.bottom >= geometry.contentSize.height - 80
        } action: { _, isNearBottom in
            self.isNearBottom = isNearBottom
        }
        // Follows new messages, unless the user scrolled up to read older ones.
        .onChange(of: items.last?.id) {
            guard isNearBottom || items.last?.message.isMine == true else { return }
            withAnimation { position.scrollTo(edge: .bottom) }
        }
    }
}

// MARK: - Message row

public struct MessageRow: View {
    let item: MessageItem
    @Environment(\.messageContent) private var customContent
    @Environment(\.messageAccessory) private var accessory

    public init(item: MessageItem) {
        self.item = item
    }

    public var body: some View {
        let message = item.message
        let isMine = message.isMine
        if let adminMessage = message as? AdminMessage {
            Text(adminMessage.message)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
        } else {
            HStack(alignment: .bottom, spacing: 8) {
                if isMine {
                    Spacer(minLength: 48)
                } else {
                    AvatarView(user: message.sender, size: 28)
                }
                VStack(alignment: isMine ? .trailing : .leading, spacing: 4) {
                    if isMine == false {
                        Text(message.sender?.displayName ?? "")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if let customContent {
                        customContent(item)
                    } else {
                        MessageBubble(item: item)
                    }
                    accessory?(item)
                    MessageStatusView(item: item)
                }
                if isMine == false {
                    Spacer(minLength: 48)
                }
            }
        }
    }
}

public struct MessageBubble: View {
    let item: MessageItem

    public init(item: MessageItem) {
        self.item = item
    }

    public var body: some View {
        let message = item.message
        Group {
            if message is FileMessage {
                FileMessageContent(item: item)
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

struct FileMessageContent: View {
    let item: MessageItem

    init(item: MessageItem) {
        self.item = item
    }

    var body: some View {
        if let message = item.message as? FileMessage {
            content(of: message)
        }
    }

    @ViewBuilder
    private func content(of message: FileMessage) -> some View {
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

struct MessageStatusView: View {
    let item: MessageItem

    init(item: MessageItem) {
        self.item = item
    }

    var body: some View {
        let message = item.message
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

public struct MessageInputBar<Accessory: View>: View {
    let placeholder: String
    let externalText: Binding<String>?
    let onSendText: (String) async -> Void
    let onSendFile: ((SampleFile) async -> Void)?
    let accessory: Accessory
    @State private var localText = ""
    @State private var photo: PhotosPickerItem?
    @State private var isPhotoPickerPresented = false
    @State private var isFileImporterPresented = false
    @State private var error: (any Error)?

    /// - Parameters:
    ///   - text: The text being typed, for a sample that follows it, such as for typing indicators or mentions.
    ///   - onSendFile: `nil` hides the attach button.
    ///   - accessory: Shows before the send button, such as a button that sends the text another way.
    public init(
        placeholder: String = "Message",
        text: Binding<String>? = nil,
        onSendText: @escaping (String) async -> Void,
        onSendFile: ((SampleFile) async -> Void)? = nil,
        @ViewBuilder accessory: () -> Accessory
    ) {
        self.placeholder = placeholder
        self.externalText = text
        self.onSendText = onSendText
        self.onSendFile = onSendFile
        self.accessory = accessory()
    }

    private var text: Binding<String> { externalText ?? $localText }

    public var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            if onSendFile != nil {
                Menu {
                    Button("Photo or Video", systemImage: "photo") { isPhotoPickerPresented = true }
                    Button("File", systemImage: "doc") { isFileImporterPresented = true }
                } label: {
                    Label("Attach", systemImage: "plus.circle.fill")
                        .labelStyle(.iconOnly)
                        .font(.title2)
                }
                .accessibilityIdentifier("messageInput.attach")
            }

            TextField(placeholder, text: text, axis: .vertical)
                .lineLimit(1...5)
                .textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("messageInput.text")

            accessory

            Button {
                let message = text.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines)
                text.wrappedValue = ""
                Task { await onSendText(message) }
            } label: {
                Label("Send", systemImage: "arrow.up.circle.fill")
                    .labelStyle(.iconOnly)
                    .font(.title2)
            }
            .disabled(text.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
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
        .task(id: photo) {
            guard let photo else { return }
            await send(photo)
            // Choosing another photo cancels this task, and the new choice must stay.
            guard Task.isCancelled == false else { return }
            self.photo = nil
        }
        .errorAlert($error)
    }

    private func send(_ item: PhotosPickerItem) async {
        guard let onSendFile else { return }
        do {
            guard let data = try await item.loadTransferable(type: Data.self) else { return }
            let file = await SampleFile.make(from: data, type: item.supportedContentTypes.first ?? .jpeg)
            guard Task.isCancelled == false else { return }
            await onSendFile(file)
        } catch {
            guard Task.isCancelled == false else { return }
            self.error = error
        }
    }

    private func sendFile(at url: URL) async {
        guard let onSendFile else { return }
        do {
            await onSendFile(try await SampleFile.make(contentsOf: url))
        } catch {
            self.error = error
        }
    }
}

extension SampleFile {
    /// Converts an image to a JPEG small enough to upload. Runs off the main actor.
    @concurrent
    nonisolated static func make(from data: Data, type: UTType) async -> SampleFile {
        if type.conforms(to: .image), let jpeg = UIImage(data: data)?.jpegDataForUpload() {
            return SampleFile(data: jpeg, name: "\(UUID().uuidString).jpg", mimeType: "image/jpeg")
        }
        let name = "\(UUID().uuidString).\(type.preferredFilenameExtension ?? "dat")"
        return SampleFile(data: data, name: name, mimeType: type.preferredMIMEType ?? "application/octet-stream")
    }

    /// Reads a file picked with the file importer. Runs off the main actor.
    @concurrent
    nonisolated static func make(contentsOf url: URL) async throws -> SampleFile {
        let didAccess = url.startAccessingSecurityScopedResource()
        defer { if didAccess { url.stopAccessingSecurityScopedResource() } }
        let data = try Data(contentsOf: url)
        let mimeType = UTType(filenameExtension: url.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
        return SampleFile(data: data, name: url.lastPathComponent, mimeType: mimeType)
    }
}

public extension MessageInputBar where Accessory == EmptyView {
    init(
        placeholder: String = "Message",
        text: Binding<String>? = nil,
        onSendText: @escaping (String) async -> Void,
        onSendFile: ((SampleFile) async -> Void)? = nil
    ) {
        self.init(placeholder: placeholder, text: text, onSendText: onSendText, onSendFile: onSendFile) { EmptyView() }
    }
}

// MARK: - Message actions

struct DefaultMessageMenuItems: View {
    let message: BaseMessage
    let onEdit: (UserMessage) -> Void
    let onResend: (BaseMessage) -> Void
    let onDelete: (BaseMessage) -> Void

    init(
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

    var body: some View {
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
    nonisolated func jpegDataForUpload(maxDimension: CGFloat = 1600, compressionQuality: CGFloat = 0.8) -> Data? {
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
