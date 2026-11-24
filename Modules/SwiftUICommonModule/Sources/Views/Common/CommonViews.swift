//
//  CommonViews.swift
//  SwiftUICommonModule
//

import SwiftUI
@preconcurrency import SendbirdChatSDK

// MARK: - Error alert

public extension View {
    func errorAlert(_ error: Binding<Error?>) -> some View {
        alert(
            "Error",
            isPresented: Binding(get: { error.wrappedValue != nil }, set: { if $0 == false { error.wrappedValue = nil } }),
            presenting: error.wrappedValue
        ) { _ in
            Button("OK", role: .cancel) { }
        } message: { error in
            if let sbError = error as? SBError {
                Text("\(sbError.localizedDescription) (\(sbError.code))")
            } else {
                Text(error.localizedDescription)
            }
        }
    }
}

// MARK: - Avatar

public struct AvatarView: View {
    let url: String?
    let name: String
    let size: CGFloat

    public init(url: String?, name: String, size: CGFloat = 40) {
        self.url = url
        self.name = name
        self.size = size
    }

    public init(user: User?, size: CGFloat = 40) {
        self.init(url: user?.profileURL, name: user?.displayName ?? "", size: size)
    }

    public var body: some View {
        AsyncImage(url: url.flatMap(URL.init(string:))) { image in
            image.resizable().scaledToFill()
        } placeholder: {
            Text(name.prefix(1).uppercased())
                .font(.system(size: size * 0.4, weight: .semibold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.accentColor.gradient)
        }
        .frame(width: size, height: size)
        .clipShape(.circle)
        .accessibilityHidden(true)
    }
}

// MARK: - Helpers

public extension User {
    var displayName: String { nickname.isEmpty ? userId : nickname }
}

public extension BaseMessage {
    var isMine: Bool { sender?.userId == SendbirdChat.getCurrentUser()?.userId }

    /// Unsent messages have no message ID yet, so they use the request ID.
    var listID: String { requestId.isEmpty ? "message-\(messageId)" : requestId }

    var createdDate: Date { Date(timeIntervalSince1970: TimeInterval(createdAt) / 1000) }
}

public extension BaseChannel {
    var displayName: String { name.isEmpty ? "Untitled channel" : name }
}

public extension GroupChannel {
    var title: String {
        if name.isEmpty == false, name != "Group Channel" { return name }
        let others = members.filter { $0.userId != SendbirdChat.getCurrentUser()?.userId }.map(\.displayName)
        return others.isEmpty ? "Group Channel" : others.joined(separator: ", ")
    }
}

public struct EmptyStateView: View {
    let title: String
    let systemImage: String
    let description: String?

    public init(_ title: String, systemImage: String, description: String? = nil) {
        self.title = title
        self.systemImage = systemImage
        self.description = description
    }

    public var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: systemImage)
        } description: {
            if let description { Text(description) }
        }
    }
}

struct TextPromptModifier: ViewModifier {
    let title: String
    @Binding var isPresented: Bool
    let initialText: String
    let onSubmit: (String) -> Void
    @State private var text = ""

    func body(content: Content) -> some View {
        content.alert(title, isPresented: $isPresented) {
            TextField(title, text: $text)
                .accessibilityIdentifier("textPrompt.field")
            Button("Cancel", role: .cancel) { }
            Button("OK") { onSubmit(text) }
                .accessibilityIdentifier("textPrompt.ok")
        }
        .onChange(of: isPresented) { _, isPresented in
            if isPresented { text = initialText }
        }
    }
}

public extension View {
    func textPrompt(
        _ title: String,
        isPresented: Binding<Bool>,
        initialText: String = "",
        onSubmit: @escaping (String) -> Void
    ) -> some View {
        modifier(TextPromptModifier(title: title, isPresented: isPresented, initialText: initialText, onSubmit: onSubmit))
    }
}
