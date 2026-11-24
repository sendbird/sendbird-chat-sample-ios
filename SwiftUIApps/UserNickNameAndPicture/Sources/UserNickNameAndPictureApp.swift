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

/// The channels and the profile of the current user.
struct MainView: View {
    @State private var isSettingUpProfile = false

    var body: some View {
        TabView {
            Tab("Channels", systemImage: "bubble.left.and.bubble.right") {
                NavigationStack {
                    GroupChannelListView()
                        .navigationDestination(for: GroupChannel.self) { GroupChannelView(channel: $0) }
                }
            }
            Tab("Settings", systemImage: "gearshape") {
                ProfileView()
            }
        }
        .onAppear {
            // A new user has no nickname yet. Ask for one, so other members know who they are talking to.
            if SendbirdChat.getCurrentUser()?.nickname.isEmpty == true { isSettingUpProfile = true }
        }
        .sheet(isPresented: $isSettingUpProfile) {
            ProfileEditor()
        }
    }
}

// MARK: - Profile

/// Shows the nickname and the profile image of the current user, and edits them.
struct ProfileView: View {
    @Environment(ChatSession.self) private var session
    /// The profile the SDK has for the current user. `User` changes in place, so the view keeps a value copy.
    @State private var profile = SendbirdChat.getCurrentUser().map(UserProfile.init)
    @State private var isEditing = false

    var body: some View {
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
            .sheet(isPresented: $isEditing, onDismiss: reloadProfile) {
                ProfileEditor()
            }
            .onAppear(perform: reloadProfile)
        }
    }

    private func reloadProfile() {
        profile = SendbirdChat.getCurrentUser().map(UserProfile.init)
    }
}

/// Edits the nickname and the profile image of the current user.
struct ProfileEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var nickname = SendbirdChat.getCurrentUser()?.nickname ?? ""
    @State private var photo: PhotosPickerItem?
    @State private var isPhotoPickerPresented = false
    @State private var imageData: Data?
    @State private var uploadProgress: Double?
    @State private var isSaving = false
    @State private var error: Error?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button {
                        isPhotoPickerPresented = true
                    } label: {
                        if let imageData, let image = UIImage(data: imageData) {
                            Image(uiImage: image).resizable().scaledToFill()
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
            .onChange(of: photo) { _, photo in
                Task {
                    // Sends a JPEG of avatar size, which every client can show. The picker can return HEIC.
                    let data = try? await photo?.loadTransferable(type: Data.self)
                    imageData = data.flatMap { UIImage(data: $0)?.resizedForProfile().jpegData(compressionQuality: 0.8) }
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
            dismiss()
        } catch {
            self.error = error
        }
    }
}

// MARK: - Async wrappers

@MainActor
extension SendbirdChat {
    /// Updates the nickname and the profile image of the current user, and reports the upload progress (0...1) of the image.
    static func updateCurrentUserInfo(params: UserUpdateParams, progress: @escaping @Sendable @MainActor (Double) -> Void) async throws {
        let progressHandler = makeProgressHandler(progress)
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            updateCurrentUserInfo(
                params: params,
                progressHandler: progressHandler,
                completionHandler: { error in
                    if let error { continuation.resume(throwing: error) } else { continuation.resume() }
                }
            )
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

private extension UIImage {
    /// The image scaled down so that its longer side is at most `maxLength` points.
    func resizedForProfile(maxLength: CGFloat = 512) -> UIImage {
        let scale = min(1, maxLength / max(size.width, size.height))
        guard scale < 1 else { return self }
        let newSize = CGSize(width: size.width * scale, height: size.height * scale)
        return UIGraphicsImageRenderer(size: newSize).image { _ in draw(in: CGRect(origin: .zero, size: newSize)) }
    }
}
