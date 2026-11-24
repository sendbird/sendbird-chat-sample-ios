//
//  SettingsView.swift
//  SwiftUICommonModule
//

import SwiftUI
import PhotosUI
@preconcurrency import SendbirdChatSDK

/// Shows the current user, lets the user edit the profile, and disconnects.
/// Add sections with `.settingsSections { }`.
public struct SettingsView: View {
    @Environment(ChatSession.self) private var session
    @Environment(\.settingsSections) private var extraSections
    @State private var isEditingProfile = false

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
                        Task { await session.disconnect() }
                    }
                    .accessibilityIdentifier("settings.disconnect")
                }
            }
            .navigationTitle("Settings")
            .sheet(isPresented: $isEditingProfile) {
                ProfileEditView()
            }
        }
    }
}

/// Updates the nickname and the profile image of the current user.
public struct ProfileEditView: View {
    @Environment(ChatSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    @State private var nickname = ""
    @State private var photo: PhotosPickerItem?
    @State private var isPhotoPickerPresented = false
    @State private var imageData: Data?
    @State private var isSaving = false
    @State private var error: Error?

    public init() { }

    public var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Spacer()
                        Button {
                            isPhotoPickerPresented = true
                        } label: {
                            if let imageData, let image = UIImage(data: imageData) {
                                Image(uiImage: image).resizable().scaledToFill()
                                    .frame(width: 96, height: 96).clipShape(.circle)
                            } else {
                                AvatarView(url: session.profile?.profileURL, name: session.profile?.displayName ?? "", size: 96)
                            }
                        }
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
            .onChange(of: photo) { _, photo in
                Task { imageData = try? await photo?.loadTransferable(type: Data.self) }
            }
            .errorAlert($error)
        }
    }

    private func save() async {
        isSaving = true
        defer { isSaving = false }
        do {
            let jpeg = imageData.flatMap { UIImage(data: $0)?.jpegData(compressionQuality: 0.8) }
            try await session.updateProfile(nickname: nickname, profileImage: jpeg)
            dismiss()
        } catch {
            self.error = error
        }
    }
}
