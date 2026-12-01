//
//  SettingsView.swift
//  SwiftUICommonModule
//

import SwiftUI
import PhotosUI
@preconcurrency import SendbirdChatSDK

/// Add sections with `.settingsSections { }`.
public struct SettingsView: View {
    @Environment(ChatSession.self) private var session
    @Environment(\.settingsSections) private var extraSections
    @Environment(\.willDisconnect) private var willDisconnect
    @State private var isEditingProfile = false
    @State private var error: (any Error)?

    public init() { }

    public var body: some View {
        NavigationStack {
            List {
                Section("Profile") {
                    HStack(spacing: 12) {
                        AvatarView(url: session.profile?.profileURL, name: session.profile?.displayName ?? "", size: 56)
                        VStack(alignment: .leading) {
                            Text(session.profile?.displayName ?? "")
                                .font(.headline)
                                .accessibilityIdentifier("settings.nickname")
                            Text(session.profile?.userId ?? "")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Button("Edit Profile") { isEditingProfile = true }
                        .accessibilityIdentifier("settings.editProfile")
                }

                extraSections?()

                Section {
                    Button("Disconnect", role: .destructive) {
                        Task {
                            guard let willDisconnect else { return await session.disconnect() }
                            do {
                                try await session.disconnect(willDisconnect: willDisconnect)
                            } catch {
                                self.error = error
                            }
                        }
                    }
                    .accessibilityIdentifier("settings.disconnect")
                }
            }
            .navigationTitle("Settings")
            .sheet(isPresented: $isEditingProfile) {
                ProfileEditView()
            }
            .errorAlert($error)
        }
    }
}

struct ProfileEditView: View {
    @Environment(ChatSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    @State private var nickname = ""
    @State private var photo: PhotosPickerItem?
    @State private var isPhotoPickerPresented = false
    /// The picked photo, resized for upload.
    @State private var imageData: Data?
    @State private var previewImage: Image?
    @State private var isSaving = false
    @State private var error: (any Error)?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Spacer()
                        Button {
                            isPhotoPickerPresented = true
                        } label: {
                            if let previewImage {
                                previewImage.resizable().scaledToFill()
                                    .frame(width: 96, height: 96).clipShape(.circle)
                            } else {
                                AvatarView(url: session.profile?.profileURL, name: session.profile?.displayName ?? "", size: 96)
                            }
                        }
                        .accessibilityLabel("Change Profile Image")
                        .accessibilityValue(previewImage == nil ? "" : "New image selected")
                        .accessibilityIdentifier("profile.photo")
                        Spacer()
                    }
                }
                Section("Nickname") {
                    TextField("Nickname", text: $nickname)
                        .accessibilityIdentifier("profile.nickname")
                }
            }
            .navigationTitle("Edit Profile")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await save() } }
                        .disabled(isSaving)
                        .accessibilityIdentifier("profile.save")
                }
            }
            .photosPicker(isPresented: $isPhotoPickerPresented, selection: $photo, matching: .images)
            .onAppear { nickname = session.profile?.nickname ?? "" }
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
        isSaving = true
        defer { isSaving = false }
        do {
            try await session.updateProfile(nickname: nickname, profileImage: imageData)
            dismiss()
        } catch {
            self.error = error
        }
    }

    @concurrent
    nonisolated private static func resizedForProfile(_ data: Data) async -> Data? {
        UIImage(data: data)?.jpegDataForUpload(maxDimension: 512)
    }
}
