//
//  UserDoNotDisturbSnoozeApp.swift
//  UserDoNotDisturbSnoozeSwiftUI
//
//  Stop push notifications for a while:
//  - every day at the same time with a weekly Do Not Disturb schedule:
//    `SendbirdChat.setWeeklyDoNotDisturb(schedules:timezone:completionHandler:)`, `getWeeklyDoNotDisturb` and
//    `clearWeeklyDoNotDisturb`,
//  - once, for a period starting now, with `SendbirdChat.setSnoozePeriod(enabled:startTimestamp:endTimestamp:completionHandler:)`
//    and `getSnoozePeriod`.
//
//  Clearing the weekly schedule also resets the push trigger option, the push sound and the time zone (to UTC),
//  but not snoozing.
//
//  To receive notifications, add your APNs certificate or key in the Sendbird Dashboard
//  and the Push Notifications capability to the app.
//

import SwiftUI
import UserNotifications
import SwiftUICommonModule
@preconcurrency import SendbirdChatSDK

@main
struct UserDoNotDisturbSnoozeApp: App {
    @UIApplicationDelegateAdaptor private var appDelegate: PushAppDelegate

    init() {
        SampleEnvironment.initializeSendbirdChat()
    }

    var body: some Scene {
        WindowGroup {
            GroupChannelSampleView(title: "Do Not Disturb")
                .settingsSections {
                    DoNotDisturbSection()
                    SnoozeSection()
                }
                .onWillDisconnect { [registration = appDelegate.registration] in
                    try? await registration.unregister()
                }
        }
    }
}

// MARK: - Do Not Disturb

struct DoNotDisturbSection: View {
    @State private var savedWindow: DndTimeWindow?
    /// The hours of the saved schedule are in this time zone.
    @State private var savedTimeZone = TimeZone.current
    @State private var start = DateComponents(hour: 22, minute: 0)
    @State private var end = DateComponents(hour: 23, minute: 59)
    @State private var isLoaded = false
    @State private var error: Error?

    var body: some View {
        Section {
            Toggle("Do Not Disturb", isOn: Binding(get: { savedWindow != nil }, set: { isOn in
                Task { isOn ? await save() : await clear() }
            }))
            .disabled(isLoaded == false)
            .accessibilityIdentifier("dnd.toggle")
            DatePicker("From", selection: time($start), displayedComponents: .hourAndMinute)
            DatePicker("To", selection: time($end), displayedComponents: .hourAndMinute)
            if savedWindow != nil {
                Button("Update Schedule") { Task { await save() } }
                    .accessibilityIdentifier("dnd.update")
            }
        } header: {
            Text("Do Not Disturb")
        } footer: {
            Text(savedWindow.map { "Every day from \(format($0.startHour, $0.startMinute)) to \(format($0.endHour, $0.endMinute)) (\(savedTimeZone.identifier))" } ?? "Off")
                .accessibilityIdentifier("dnd.status")
        }
        .task { await load() }
        .errorAlert($error)
    }

    private func load() async {
        defer { isLoaded = true }
        do {
            let weekly = try await SendbirdChat.weeklyDoNotDisturb()
            let schedules = weekly.schedules
            savedTimeZone = weekly.timeZone
            savedWindow = schedules.lazy.flatMap(\.timeWindows).first
            if let savedWindow {
                start = DateComponents(hour: savedWindow.startHour, minute: savedWindow.startMinute)
                end = DateComponents(hour: savedWindow.endHour, minute: savedWindow.endMinute)
            }
        } catch {
            self.error = error
        }
    }

    private func save() async {
        let window = DndTimeWindow(startHour: start.hour ?? 0, startMinute: start.minute ?? 0, endHour: end.hour ?? 0, endMinute: end.minute ?? 0)
        // A window must start before it ends on the same day. Split overnight windows into two windows.
        guard window.isTimeRangeValid else {
            error = ScheduleError()
            return
        }
        let schedules = DayOfWeek.allCases.map { DndDayEntry(day: $0, timeWindows: [window]) }
        do {
            try await SendbirdChat.saveWeeklyDoNotDisturb(schedules: schedules, timezone: .current)
            savedWindow = window
            savedTimeZone = .current
        } catch {
            self.error = error
        }
    }

    private func clear() async {
        do {
            try await SendbirdChat.removeWeeklyDoNotDisturb()
            savedWindow = nil
        } catch {
            self.error = error
        }
    }

    private func time(_ components: Binding<DateComponents>) -> Binding<Date> {
        Binding(
            get: { Calendar.current.date(from: components.wrappedValue) ?? .now },
            set: { components.wrappedValue = Calendar.current.dateComponents([.hour, .minute], from: $0) }
        )
    }

    private func format(_ hour: Int, _ minute: Int) -> String {
        String(format: "%02d:%02d", hour, minute)
    }
}

struct ScheduleError: LocalizedError {
    var errorDescription: String? { "The schedule must end after it starts." }
}

// MARK: - Snooze

struct SnoozeSection: View {
    @State private var snoozedUntil: Date?
    @State private var duration: Duration = .seconds(3600)
    @State private var isLoaded = false
    @State private var error: Error?

    var body: some View {
        Section {
            Picker("Snooze For", selection: $duration) {
                Text("1 Hour").tag(Duration.seconds(3600))
                Text("8 Hours").tag(Duration.seconds(8 * 3600))
                Text("1 Day").tag(Duration.seconds(24 * 3600))
            }
            Toggle("Snooze", isOn: Binding(get: { snoozedUntil != nil }, set: { isOn in
                Task { await setSnooze(isOn) }
            }))
            .disabled(isLoaded == false)
            .accessibilityIdentifier("snooze.toggle")
        } header: {
            Text("Snooze")
        } footer: {
            Group {
                if let snoozedUntil {
                    Text("Snoozed until \(snoozedUntil.formatted(date: .abbreviated, time: .shortened))")
                } else {
                    Text("Off")
                }
            }
            .accessibilityIdentifier("snooze.status")
        }
        .task { await load() }
        .errorAlert($error)
    }

    private func load() async {
        defer { isLoaded = true }
        do {
            let period = try await SendbirdChat.snoozePeriod()
            // The server keeps `isEnabled` after the period ends, so the end time decides.
            let end = Date(timeIntervalSince1970: TimeInterval(period.endTimestamp) / 1000)
            snoozedUntil = period.isEnabled && end > .now ? end : nil
        } catch {
            // A user who never snoozed may have no snooze period on the server yet. Shows it as off.
            snoozedUntil = nil
        }
    }

    private func setSnooze(_ isOn: Bool) async {
        let start = Date.now
        let end = start.addingTimeInterval(TimeInterval(duration.components.seconds))
        do {
            // The timestamps are in milliseconds.
            try await SendbirdChat.saveSnoozePeriod(
                enabled: isOn,
                startTimestamp: Int64(start.timeIntervalSince1970 * 1000),
                endTimestamp: Int64(end.timeIntervalSince1970 * 1000)
            )
            snoozedUntil = isOn ? end : nil
        } catch {
            self.error = error
        }
    }
}

// MARK: - Registering the device token

final class PushAppDelegate: NSObject, UIApplicationDelegate {
    /// Registers the device token now and again after every login.
    let registration: PushTokenRegistration = {
        let registration = PushTokenRegistration()
        registration.onRegister = { _, error in
            if let error { print("Registering the device token failed:", error) }
        }
        return registration
    }()


    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        Task {
            let granted = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
            if granted { application.registerForRemoteNotifications() }
        }
        return true
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        registration.setDeviceToken(deviceToken)
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        print("No device token:", error)
    }
}

// MARK: - Async wrappers

/// The hours of the time windows are in `timeZone`.
struct WeeklyDoNotDisturb {
    let schedules: [DndDayEntry]
    let timeZone: TimeZone
}

/// The timestamps are in milliseconds.
struct SnoozePeriod {
    let isEnabled: Bool
    let startTimestamp: Int64
    let endTimestamp: Int64
}

// The SDK calls completion handlers on the main queue by default, so these wrappers are main actor isolated.
@MainActor
extension SendbirdChat {
    static func weeklyDoNotDisturb() async throws -> WeeklyDoNotDisturb {
        try await withCheckedThrowingContinuation { continuation in
            getWeeklyDoNotDisturb { schedules, timeZone, error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: WeeklyDoNotDisturb(schedules: schedules, timeZone: timeZone))
                }
            }
        }
    }

    /// Replaces the weekly Do Not Disturb schedule of the current user.
    static func saveWeeklyDoNotDisturb(schedules: [DndDayEntry], timezone: TimeZone) async throws {
        try await withSendbirdCompletion { completion in
            setWeeklyDoNotDisturb(schedules: schedules, timezone: timezone, completionHandler: completion)
        }
    }

    /// Also resets the push trigger option, the push sound and the time zone (to UTC), but not snoozing.
    static func removeWeeklyDoNotDisturb() async throws {
        try await withSendbirdCompletion { completion in
            clearWeeklyDoNotDisturb(completionHandler: completion)
        }
    }

    static func snoozePeriod() async throws -> SnoozePeriod {
        try await withCheckedThrowingContinuation { continuation in
            getSnoozePeriod { isEnabled, startTimestamp, endTimestamp, error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: SnoozePeriod(isEnabled: isEnabled, startTimestamp: startTimestamp, endTimestamp: endTimestamp))
                }
            }
        }
    }

    static func saveSnoozePeriod(enabled: Bool, startTimestamp: Int64, endTimestamp: Int64) async throws {
        try await withSendbirdCompletion { completion in
            setSnoozePeriod(enabled: enabled, startTimestamp: startTimestamp, endTimestamp: endTimestamp, completionHandler: completion)
        }
    }
}
