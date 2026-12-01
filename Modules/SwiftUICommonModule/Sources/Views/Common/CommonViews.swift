//
//  CommonViews.swift
//  SwiftUICommonModule
//

import SwiftUI
@preconcurrency import SendbirdChatSDK

// MARK: - Error alert

public extension View {
    func errorAlert(_ error: Binding<(any Error)?>) -> some View {
        alert(
            "Error",
            isPresented: error.isPresent,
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

// MARK: - Next page

/// Loads the next page while it shows. A page that fails to load doesn't change `id`, so the row shows a Retry button
/// instead of loading again by itself.
public struct NextPageRow<ID: Hashable>: View {
    let id: ID
    let hasFailed: Bool
    let load: () async -> Void

    public init(id: ID, hasFailed: Bool, load: @escaping () async -> Void) {
        self.id = id
        self.hasFailed = hasFailed
        self.load = load
    }

    public var body: some View {
        Group {
            if hasFailed {
                Button("Retry") { Task { await load() } }
                    .accessibilityIdentifier("nextPage.retry")
            } else {
                ProgressView()
                    .task(id: id) { await load() }
            }
        }
        .frame(maxWidth: .infinity)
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

    /// The request ID when there is one, so a message keeps its identity from pending to sent.
    /// Unsent messages have no message ID yet.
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

struct TextPromptModifier<Item>: ViewModifier {
    let title: String
    @Binding var item: Item?
    let initialText: (Item) -> String
    let onSubmit: (Item, String) -> Void
    @State private var text = ""

    func body(content: Content) -> some View {
        content.alert(title, isPresented: $item.isPresent, presenting: item) { item in
            TextField(title, text: $text)
                .accessibilityIdentifier("textPrompt.field")
            Button("Cancel", role: .cancel) { }
            Button("OK") { onSubmit(item, text) }
                .accessibilityIdentifier("textPrompt.ok")
        }
        .onChange(of: item != nil) { _, isPresented in
            if isPresented, let item { text = initialText(item) }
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
        let item = Binding<Void?>(get: { isPresented.wrappedValue ? () : nil }, set: { isPresented.wrappedValue = $0 != nil })
        return modifier(TextPromptModifier(title: title, item: item, initialText: { _ in initialText }, onSubmit: { _, text in onSubmit(text) }))
    }

    /// Shows the prompt while `item` has a value, and passes that value to `onSubmit` with the text.
    func textPrompt<Item>(
        _ title: String,
        item: Binding<Item?>,
        initialText: @escaping (Item) -> String,
        onSubmit: @escaping (Item, String) -> Void
    ) -> some View {
        modifier(TextPromptModifier(title: title, item: item, initialText: initialText, onSubmit: onSubmit))
    }
}

public extension Optional {
    /// Whether there's a value, for presenting with a binding such as `$item.isPresent`.
    /// Setting it to `false`, as a closing alert does, sets the value to `nil`.
    var isPresent: Bool {
        get { self != nil }
        set { if newValue == false { self = nil } }
    }
}
