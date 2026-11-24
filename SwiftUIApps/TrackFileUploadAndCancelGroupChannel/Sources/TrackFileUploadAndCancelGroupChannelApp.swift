//
//  TrackFileUploadAndCancelGroupChannelApp.swift
//  TrackFileUploadAndCancelGroupChannelSwiftUI
//
//  Track the upload progress of a file message and cancel the upload.
//
//  - `sendFileMessage(params:progressHandler:completionHandler:)` returns the pending message right away
//    and calls the progress handler while the file uploads.
//  - `GroupChannel.cancelUploadingFileMessage(requestId:completionHandler:)` cancels the upload with the
//    request ID of the pending message. The completion handler of the send call then receives an error.
//
//  Small photos upload in a moment on a fast network, so the input also offers a generated 10 MB file
//  to watch the progress and cancel the upload.
//

import SwiftUI
import SwiftUICommonModule
@preconcurrency import SendbirdChatSDK

@main
struct TrackFileUploadAndCancelGroupChannelApp: App {
    init() {
        SampleEnvironment.initializeSendbirdChat()
    }

    var body: some Scene {
        WindowGroup {
            GroupChannelSampleView(title: "Track File Upload")
                .groupChannelInput { _ in
                    UploadTrackingInput()
                }
        }
    }
}

// MARK: - Upload

/// One file upload and its progress.
@MainActor
@Observable
final class FileUpload {

    enum State: Equatable {
        case uploading
        case succeeded
        case canceled
        case failed(String)
    }

    let fileName: String
    /// From 0 to 1.
    private(set) var progress: Double = 0
    private(set) var state: State = .uploading
    /// The request ID of the pending message, which identifies the upload to cancel.
    private(set) var requestId: String?

    init(fileName: String) {
        self.fileName = fileName
    }

    /// Sends the file and tracks its upload. The message collection of the channel shows the pending message.
    func start(_ file: SampleFile, in channel: GroupChannel) {
        let params = FileMessageCreateParams(file: file.data)
        params.fileName = file.name
        params.fileSize = UInt(file.data.count)
        params.mimeType = file.mimeType
        if file.mimeType.hasPrefix("image") {
            params.thumbnailSizes = [.make(maxWidth: 320, maxHeight: 320)]
        }

        // The SDK calls both handlers on its completion handler queue, the main queue by default.
        let pendingMessage = channel.sendFileMessage(
            params: params,
            progressHandler: { [weak self] _, _, totalBytesSent, totalBytesExpectedToSend in
                guard let self, totalBytesExpectedToSend > 0 else { return }
                self.progress = Double(totalBytesSent) / Double(totalBytesExpectedToSend)
            },
            completionHandler: { [weak self] message, error in
                guard let self else { return }
                if let error {
                    // A canceled upload ends with the `fileUploadCanceled` error and a message in the `canceled` state.
                    state = message?.sendingStatus == .canceled || error.code == ChatError.fileUploadCanceled.rawValue
                        ? .canceled
                        : .failed(error.localizedDescription)
                } else {
                    progress = 1
                    state = .succeeded
                }
            }
        )
        requestId = pendingMessage?.requestId
    }

    /// Cancels the upload. Files already uploaded cannot be canceled.
    func cancel() {
        guard let requestId, state == .uploading else { return }
        GroupChannel.cancelUploadingFileMessage(requestId: requestId) { _, _ in
            // The completion handler of `sendFileMessage` reports the result.
        }
    }
}

// MARK: - Views

/// The message input with the progress of the last upload above it.
struct UploadTrackingInput: View {
    @Environment(GroupChannelModel.self) private var model
    @State private var upload: FileUpload?

    var body: some View {
        VStack(spacing: 0) {
            if let upload {
                UploadProgressView(upload: upload) { self.upload = nil }
            }
            HStack(spacing: 0) {
                Button("Send 10 MB File", systemImage: "doc.badge.arrow.up") {
                    send(.generated(megabytes: 10))
                }
                .labelStyle(.iconOnly)
                .font(.title2)
                .padding(.leading)
                .disabled(isUploading || canUpload(megabytes: 10) == false)
                .accessibilityIdentifier("upload.sendLargeFile")

                // One upload at a time, so the progress above always belongs to the file being sent.
                MessageInputBar(onSendText: model.sendMessage, onSendFile: isUploading ? nil : { file in send(file) })
            }
            .background(.bar)
        }
    }

    private var isUploading: Bool { upload?.state == .uploading }

    /// The SDK fails a file larger than the upload size limit of the application without uploading it.
    private func canUpload(megabytes: Int) -> Bool {
        guard let limit = SendbirdChat.getAppInfo()?.uploadSizeLimit else { return true }
        return Int64(megabytes) * 1024 * 1024 <= limit
    }

    private func send(_ file: SampleFile) {
        let upload = FileUpload(fileName: file.name)
        upload.start(file, in: model.channel)
        self.upload = upload
    }
}

/// The file name, a progress bar with the percentage, and a Cancel button while uploading.
struct UploadProgressView: View {
    let upload: FileUpload
    let onClose: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(upload.fileName).font(.caption).lineLimit(1)
                ProgressView(value: upload.progress)
                Text(statusText)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("upload.status")
            }
            switch upload.state {
            case .uploading where upload.progress >= 1:
                // The file is uploaded and the message is being sent. It can no longer be canceled.
                ProgressView()
            case .uploading:
                Button("Cancel", role: .cancel) { upload.cancel() }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("upload.cancel")
            default:
                Button("Close", systemImage: "xmark.circle.fill", action: onClose)
                    .labelStyle(.iconOnly)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("upload.close")
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(.bar)
    }

    private var statusText: String {
        switch upload.state {
        case .uploading where upload.progress >= 1: "Sending"
        case .uploading: "Uploading \(upload.progress.formatted(.percent.precision(.fractionLength(0))))"
        case .succeeded: "Uploaded"
        case .canceled: "Canceled"
        case .failed(let message): "Failed: \(message)"
        }
    }
}

extension SampleFile {
    /// A file of zeros, large enough to watch its upload progress.
    static func generated(megabytes: Int) -> SampleFile {
        SampleFile(data: Data(count: megabytes * 1024 * 1024), name: "sample-\(megabytes)MB.bin", mimeType: "application/octet-stream")
    }
}
