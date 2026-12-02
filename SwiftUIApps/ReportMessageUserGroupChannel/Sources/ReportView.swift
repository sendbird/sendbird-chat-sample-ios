//
//  ReportView.swift
//  ReportMessageUserGroupChannelSwiftUI
//  The same file is in ReportMessageUserOpenChannel, so that each sample builds on its own. Change both.
//

import SwiftUI
import SwiftUICommonModule
@preconcurrency import SendbirdChatSDK

struct ReportTarget: Identifiable {
    enum Kind {
        case message(BaseMessage)
        case user(User)
        case channel
    }

    let id = UUID()
    let kind: Kind
    let channel: BaseChannel

    var title: String {
        switch kind {
        case .message: "Report Message"
        case .user(let user): "Report \(user.displayName)"
        case .channel: "Report Channel"
        }
    }
}

extension View {
    /// Presents the report form while `target` is set, then confirms the report.
    func reportSheet(target: Binding<ReportTarget?>) -> some View {
        modifier(ReportSheet(target: target))
    }
}

struct ReportSheet: ViewModifier {
    @Binding var target: ReportTarget?
    @State private var confirmation: String?

    func body(content: Content) -> some View {
        content
            .sheet(item: $target) { target in
                ReportView(target: target) { confirmation in
                    self.target = nil
                    self.confirmation = confirmation
                }
            }
            .alert(
                "Reported",
                isPresented: $confirmation.isPresent,
                presenting: confirmation
            ) { _ in
                Button("OK") { }
            } message: { confirmation in
                Text(confirmation)
            }
    }
}

struct ReportView: View {
    let target: ReportTarget
    let onReported: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    /// `nil` until the categories load.
    @State private var categories: [ReportCategoryInfo]?
    @State private var categoriesLoadFailed = false
    @State private var selectedCategory: String?
    @State private var reportDescription = ""
    @State private var isSending = false
    @State private var error: (any Error)?

    var body: some View {
        NavigationStack {
            Form {
                Section("Category") {
                    if let categories {
                        if categories.isEmpty {
                            Text("No report categories").foregroundStyle(.secondary)
                        }
                    } else if categoriesLoadFailed {
                        HStack {
                            Text("Couldn't load the report categories.").foregroundStyle(.secondary)
                            Spacer()
                            Button("Retry") { Task { await loadCategories() } }
                                .accessibilityIdentifier("report.retry")
                        }
                    } else {
                        ProgressView().frame(maxWidth: .infinity)
                    }
                    ForEach(categories ?? [], id: \.name) { category in
                        Button {
                            selectedCategory = category.name
                        } label: {
                            HStack {
                                Text(category.name.capitalized).foregroundStyle(Color.primary)
                                Spacer()
                                if selectedCategory == category.name {
                                    Image(systemName: "checkmark").foregroundStyle(.tint)
                                }
                            }
                        }
                        .accessibilityIdentifier("report.category.\(category.name)")
                    }
                }
                Section("Description") {
                    TextField("Optional", text: $reportDescription, axis: .vertical)
                        .accessibilityIdentifier("report.description")
                }
            }
            .navigationTitle(target.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Report") { Task { await send() } }
                        .disabled(selectedCategory == nil || isSending)
                        .accessibilityIdentifier("report.submit")
                }
            }
            .task { await loadCategories() }
            .errorAlert($error)
        }
    }

    private func loadCategories() async {
        categoriesLoadFailed = false
        do {
            categories = try await SendbirdChat.reportCategories()
        } catch {
            categoriesLoadFailed = true
            self.error = error
        }
    }

    private func send() async {
        guard isSending == false, let category = categories?.first(where: { $0.name == selectedCategory }) else { return }
        isSending = true
        defer { isSending = false }
        let description = reportDescription.isEmpty ? nil : reportDescription
        do {
            switch target.kind {
            case .message(let message):
                try await target.channel.reportMessage(message, category: category, description: description)
                onReported("The message was reported as \(category.name).")
            case .user(let user):
                try await target.channel.reportUser(user, category: category, description: description)
                onReported("\(user.displayName) was reported as \(category.name).")
            case .channel:
                try await target.channel.reportChannel(category: category, description: description)
                onReported("\(target.channel.displayName) was reported as \(category.name).")
            }
        } catch {
            self.error = error
        }
    }
}

// MARK: - Async wrappers
// Async wrappers of the SDK's completion handler methods, written for this sample. The SDK doesn't have these methods.

@MainActor
extension SendbirdChat {
    /// The report categories set for the application, such as spam or harassing.
    static func reportCategories() async throws -> [ReportCategoryInfo] {
        try await withSendbirdResult { completion in getReportCategoryInfoList(completionHandler: completion) }
    }
}

@MainActor
extension BaseChannel {
    func reportMessage(_ message: BaseMessage, category: ReportCategoryInfo, description: String?) async throws {
        try await withSendbirdCompletion { completion in
            reportMessage(message, reportCategoryInfo: category, reportDescription: description, completionHandler: completion)
        }
    }

    func reportUser(_ user: User, category: ReportCategoryInfo, description: String?) async throws {
        try await withSendbirdCompletion { completion in
            reportUser(user, reportCategoryInfo: category, reportDescription: description, completionHandler: completion)
        }
    }

    func reportChannel(category: ReportCategoryInfo, description: String?) async throws {
        try await withSendbirdCompletion { completion in
            report(reportCategoryInfo: category, reportDescription: description, completionHandler: completion)
        }
    }
}
