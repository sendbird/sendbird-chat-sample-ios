//
//  SampleRootView.swift
//  SwiftUICommonModule
//

import SwiftUI
@preconcurrency import SendbirdChatSDK

/// Reconnects with the last user ID on launch and injects the `ChatSession` into the environment.
public struct SampleRootView<Content: View>: View {
    let title: String
    let content: () -> Content
    @State private var session = ChatSession()
    @State private var didTryReconnect = false

    public init(title: String, @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.content = content
    }

    public var body: some View {
        Group {
            if session.state == .connected {
                content()
            } else if didTryReconnect == false, session.lastUserId != nil {
                ProgressView("Connecting…")
            } else {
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

/// The sample application allows users to connect without a token.
struct LoginView: View {
    let title: String
    @Environment(ChatSession.self) private var session
    @State private var userId = ""
    @State private var nickname = ""
    @State private var error: (any Error)?

    init(title: String) {
        self.title = title
    }

    var body: some View {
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
            .onAppear {
                userId = session.lastUserId ?? userId
                if let reconnectError = session.reconnectError {
                    error = reconnectError
                    session.reconnectError = nil
                }
            }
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
