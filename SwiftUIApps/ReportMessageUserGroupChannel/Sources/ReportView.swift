//
//  ReportView.swift
//  ReportMessageUserGroupChannelSwiftUI
//
//  The report flow: choose a category, add a description, and send the report.
//

import SwiftUI
import SwiftUICommonModule
@preconcurrency import SendbirdChatSDK

/// What the user reports, in which channel. Reports are sent through the channel.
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

/// The report in progress, shared by the menus that start a report and the sheet that sends it.
@MainActor
@Observable
final class ReportingModel {
    /// Setting it presents the report sheet.
    var target: ReportTarget?
    /// The confirmation shown once the server accepts a report.
    var confirmation: String?
}

extension View {
    /// Presents the report sheet for `reporting.target` and confirms the result.
    func reportSheet(_ reporting: ReportingModel) -> some View {
        @Bindable var reporting = reporting
        return self
            .sheet(item: $reporting.target) { target in
                ReportView(target: target) { confirmation in
                    reporting.target = nil
                    reporting.confirmation = confirmation
                }
            }
            .alert(
                "Reported",
                isPresented: Binding(get: { reporting.confirmation != nil }, set: { if $0 == false { reporting.confirmation = nil } })
            ) {
                Button("OK") { }
            } message: {
                Text(reporting.confirmation ?? "")
            }
            .environment(reporting)
    }
}

/// Lists the report categories of the application and sends the report with the selected one.
struct ReportView: View {
    let target: ReportTarget
    let onReported: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var categories: [ReportCategoryInfo] = []
    @State private var selectedCategory: String?
    @State private var reportDescription = ""
    @State private var isSending = false
    @State private var error: Error?

    var body: some View {
        NavigationStack {
            Form {
                Section("Category") {
                    if categories.isEmpty {
                        ProgressView().frame(maxWidth: .infinity)
                    }
                    ForEach(categories, id: \.name) { category in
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
        do {
            categories = try await SendbirdChat.reportCategories()
        } catch {
            self.error = error
        }
    }

    private func send() async {
        guard isSending == false, let category = categories.first(where: { $0.name == selectedCategory }) else { return }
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

@MainActor
extension SendbirdChat {
    /// The report categories set for the application, such as spam or harassing.
    static func reportCategories() async throws -> [ReportCategoryInfo] {
        try await withSendbirdResult { completion in getReportCategoryInfoList(completionHandler: completion) }
    }
}

@MainActor
extension BaseChannel {
    /// Reports a message of the channel.
    func reportMessage(_ message: BaseMessage, category: ReportCategoryInfo, description: String?) async throws {
        try await withSendbirdCompletion { completion in
            reportMessage(message, reportCategoryInfo: category, reportDescription: description, completionHandler: completion)
        }
    }

    /// Reports a user of the channel.
    func reportUser(_ user: User, category: ReportCategoryInfo, description: String?) async throws {
        try await withSendbirdCompletion { completion in
            reportUser(user, reportCategoryInfo: category, reportDescription: description, completionHandler: completion)
        }
    }

    /// Reports the channel.
    func reportChannel(category: ReportCategoryInfo, description: String?) async throws {
        try await withSendbirdCompletion { completion in
            report(reportCategoryInfo: category, reportDescription: description, completionHandler: completion)
        }
    }
}
