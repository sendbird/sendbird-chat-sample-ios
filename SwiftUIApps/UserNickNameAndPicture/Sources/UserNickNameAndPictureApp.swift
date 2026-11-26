//
//  UserNickNameAndPictureApp.swift
//  UserNickNameAndPictureSwiftUI
//
//  Set the nickname and the profile image of the current user with
//  `SendbirdChat.updateCurrentUserInfo(params:progressHandler:completionHandler:)` and `UserUpdateParams`.
//  Other members see them next to the user's messages. A new user without a nickname is asked for one after connecting.
//

import SwiftUI
import PhotosUI
import SwiftUICommonModule
@preconcurrency import SendbirdChatSDK

@main
struct UserNickNameAndPictureApp: App {
    init() {
        SampleEnvironment.initializeSendbirdChat()
    }

    var body: some Scene {
        WindowGroup {
            SampleRootView(title: "Nickname and Picture") {
                MainView()
            }
        }
    }
}

/// Inside `SampleRootView`, so the navigation path goes away with the connected user.
struct MainView: View {
    @State private var path: [ChannelRoute<GroupChannel>] = []
    @State private var isSettingUpProfile = false

    var body: some View {
        TabView {
            Tab("Channels", systemImage: "bubble.left.and.bubble.right") {
                NavigationStack(path: $path) {
                    GroupChannelListView()
                        .navigationDestination(for: ChannelRoute<GroupChannel>.self) { GroupChannelView(channel: $0.channel) }
                }
                .environment(\.openGroupChannel) { path.append(ChannelRoute($0)) }
            }
            Tab("Settings", systemImage: "gearshape") {
                ProfileView()
            }
        }
        .onAppear {
            if SendbirdChat.getCurrentUser()?.nickname.isEmpty == true { isSettingUpProfile = true }
        }
        .sheet(isPresented: $isSettingUpProfile) {
            ProfileEditor()
        }
    }
}

// MARK: - Profile

struct ProfileView: View {
    @Environment(ChatSession.self) private var session
    @State private var isEditing = false

    var body: some View {
        let profile = session.profile
        NavigationStack {
            List {
                Section("Profile") {
                    HStack(spacing: 12) {
                        AvatarView(url: profile?.profileURL, name: profile?.displayName ?? "", size: 64)
                        VStack(alignment: .leading) {
                            Text(profile?.nickname.isEmpty == false ? profile?.nickname ?? "" : "No nickname")
                                .font(.headline)
                                .accessibilityIdentifier("profile.currentNickname")
                            Text(profile?.userId ?? "")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Button("Edit Nickname and Image") { isEditing = true }
                        .accessibilityIdentifier("settings.editProfile")
                }
                Section {
                    Button("Disconnect", role: .destructive) {
                        Task { await session.disconnect() }
                    }
                    .accessibilityIdentifier("settings.disconnect")
                }
            }
            .navigationTitle("Settings")
            .sheet(isPresented: $isEditing) {
                ProfileEditor()
            }
        }
    }
}

struct ProfileEditor: View {
    @Environment(ChatSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    @State private var nickname = ""
    @State private var photo: PhotosPickerItem?
    @State private var isPhotoPickerPresented = false
    @State private var imageData: Data?
    @State private var previewImage: Image?
    @State private var uploadProgress: Double?
    @State private var isSaving = false
    @State private var error: (any Error)?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button {
                        isPhotoPickerPresented = true
                    } label: {
                        if let previewImage {
                            previewImage.resizable().scaledToFill()
                                .frame(width: 96, height: 96).clipShape(.circle)
                        } else {
                            AvatarView(user: SendbirdChat.getCurrentUser(), size: 96)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityLabel("Choose Profile Image")
                    .accessibilityValue(imageData == nil ? "No new image" : "New image selected")
                    .accessibilityIdentifier("profile.photo")
                    if let uploadProgress {
                        ProgressView("Uploading", value: uploadProgress)
                    }
                }
                Section("Nickname") {
                    TextField("Nickname", text: $nickname)
                        .accessibilityIdentifier("profile.nickname")
                }
            }
            .navigationTitle("Nickname and Image")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await save() } }
                        .disabled(nickname.trimmingCharacters(in: .whitespaces).isEmpty || isSaving)
                        .accessibilityIdentifier("profile.save")
                }
            }
            .photosPicker(isPresented: $isPhotoPickerPresented, selection: $photo, matching: .images)
            .onAppear { nickname = SendbirdChat.getCurrentUser()?.nickname ?? "" }
            .task(id: photo) {
                guard let photo else { return }
                do {
                    guard let data = try await photo.loadTransferable(type: Data.self) else { return }
                    let resized = await Self.resizedForProfile(data)
                    // Choosing another photo cancels this task.
                    guard Task.isCancelled == false else { return }
                    imageData = resized
                    previewImage = resized.flatMap(UIImage.init(data:)).map(Image.init(uiImage:))
                } catch {
                    guard Task.isCancelled == false else { return }
                    self.error = error
                }
            }
            .errorAlert($error)
        }
    }

    private func save() async {
        let params = UserUpdateParams()
        params.nickname = nickname.trimmingCharacters(in: .whitespaces)
        // `profileImageData` uploads an image. Use `profileImageURL` instead for an image hosted elsewhere.
        params.profileImageData = imageData
        isSaving = true
        uploadProgress = 0
        defer {
            isSaving = false
            uploadProgress = nil
        }
        do {
            try await SendbirdChat.updateCurrentUserInfo(params: params, progress: { progress in
                // Progress updates hop to the main actor and may arrive after the save finished.
                if isSaving { uploadProgress = progress }
            })
            session.reloadProfile()
            dismiss()
        } catch {
            self.error = error
        }
    }

    /// A JPEG of avatar size, which every client can show. The picker can return HEIC.
    @concurrent
    nonisolated private static func resizedForProfile(_ data: Data) async -> Data? {
        UIImage(data: data)?.jpegDataForUpload(maxDimension: 512)
    }
}

// MARK: - Async wrappers

@MainActor
extension SendbirdChat {
    /// Reports the upload progress of the image, from 0 to 1.
    static func updateCurrentUserInfo(params: UserUpdateParams, progress: @escaping @Sendable @MainActor (Double) -> Void) async throws {
        let progressHandler = makeProgressHandler(progress)
        try await withSendbirdCompletion { completion in
            updateCurrentUserInfo(params: params, progressHandler: progressHandler, completionHandler: completion)
        }
    }

    /// The SDK reports upload progress on a background thread, so the handler is not main actor isolated
    /// and hops to the main actor to report the progress.
    nonisolated private static func makeProgressHandler(_ progress: @escaping @Sendable @MainActor (Double) -> Void) -> ProgressHandler {
        { _, totalBytesSent, totalBytesExpectedToSend in
            guard totalBytesExpectedToSend > 0 else { return }
            let fraction = Double(totalBytesSent) / Double(totalBytesExpectedToSend)
            Task { @MainActor in progress(fraction) }
        }
    }
}
