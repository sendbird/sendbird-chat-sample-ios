//
//  SampleRootView.swift
//  SwiftUICommonModule
//

import SwiftUI
@preconcurrency import SendbirdChatSDK

/// Shows the login screen until the user connects, then `content`.
/// It reconnects with the last user ID on launch and injects the `ChatSession` into the environment.
public struct SampleRootView<Content: View>: View {
    let title: String
    let content: () -> Content
    @State private var session = ChatSession()
    @State private var didTryReconnect = false

    /// - Parameters:
    ///   - title: The name of the sample, shown on the login screen.
    ///   - content: The main screen, shown once the user connects.
    public init(title: String, @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.content = content
    }

    public var body: some View {
        Group {
            switch session.state {
            case .connected:
                content()
            case .connecting where didTryReconnect == false:
                ProgressView("Connecting…")
            case .disconnected, .connecting:
                LoginView(title: title)
            }
        }
        .environment(session)
        .task {
            await session.reconnectIfPossible()
            didTryReconnect = true
        }
    }
}

/// Connects the user with a user ID. The sample application allows users to connect without a token.
public struct LoginView: View {
    let title: String
    @Environment(ChatSession.self) private var session
    @State private var userId = ""
    @State private var nickname = ""
    @State private var error: Error?

    public init(title: String) {
        self.title = title
    }

    public var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("User ID", text: $userId)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .accessibilityIdentifier("login.userId")
                    TextField("Nickname (optional)", text: $nickname)
                        .accessibilityIdentifier("login.nickname")
                } footer: {
                    Text("The sample application creates the user when the user ID is new.")
                }

                Section {
                    Button {
                        Task { await connect() }
                    } label: {
                        HStack {
                            Text("Connect")
                            if session.state == .connecting {
                                Spacer()
                                ProgressView()
                            }
                        }
                    }
                    .disabled(userId.trimmingCharacters(in: .whitespaces).isEmpty || session.state == .connecting)
                    .accessibilityIdentifier("login.connect")
                }
            }
            .navigationTitle(title)
            .onAppear { userId = session.lastUserId ?? userId }
            .errorAlert($error)
        }
    }

    private func connect() async {
        do {
            try await session.connect(userId: userId.trimmingCharacters(in: .whitespaces), nickname: nickname)
        } catch {
            self.error = error
        }
    }
}
