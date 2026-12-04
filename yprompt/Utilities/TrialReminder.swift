//
//  TrialReminder.swift
//  yprompt
//

import Foundation
import UserNotifications

/// A local notification shortly before the free trial ends, as the paywall promises.
/// People who trust they'll be warned have less reason to cancel the moment they start.
/// It also says what the trial was used for, from the counts kept on this device
/// (`TrialProgress`), or suggests something to try when nothing has been yet.
@MainActor
enum TrialReminder {
    private static let identifier = "yprompt.trialReminder"

    /// The trial day the reminder arrives on, counted from 1: two days before the end of a
    /// trial of five days or more, one day before a shorter one.
    nonisolated static func reminderDay(forTrialDays days: Int) -> Int {
        max(1, days >= 5 ? days - 2 : days - 1)
    }

    /// When the reminder arrives: the same day `reminderDay` promises, however late it's scheduled.
    static func fireDate(for trial: DateInterval) -> Date {
        let lead: TimeInterval = trial.duration >= 4.5 * 86_400 ? 2 * 86_400 : 86_400
        return trial.end.addingTimeInterval(-lead)
    }

    /// Right after the trial starts: asks for notification permission (once) and schedules the reminder.
    static func schedule(trial: DateInterval) async {
        guard fireDate(for: trial).timeIntervalSinceNow > 60 else { return }
        let center = UNUserNotificationCenter.current()
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        guard granted else { return }
        await add(trial: trial)
    }

    /// After something new was tried: the same reminder with an up-to-date recap. Never asks
    /// for permission; without it there's no reminder to update.
    static func update(trial: DateInterval) async {
        guard fireDate(for: trial).timeIntervalSinceNow > 60 else { return }
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        guard [.authorized, .provisional].contains(settings.authorizationStatus) else { return }
        await add(trial: trial)
    }

    private static func add(trial: DateInterval) async {
        let fireIn = fireDate(for: trial).timeIntervalSinceNow
        guard fireIn > 60 else { return }

        let content = UNMutableNotificationContent()
        content.title = String(localized: "Your Pro trial ends soon")
        content.body = body(trialEnd: trial.end)
        content.sound = .default

        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: fireIn, repeats: false)
        try? await center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: trigger))
    }

    /// What the trial was used for (or one thing to try), then the end date and how to cancel.
    static func body(trialEnd: Date) -> String {
        let date = trialEnd.formatted(date: .abbreviated, time: .shortened)
        let ending = String(localized: "Your free trial ends on \(date). Keep Pro, or cancel anytime in your Apple account settings.")
        return (TrialProgress.recap() ?? suggestion) + "\n" + ending
    }

    /// Nothing tried yet: the one thing most worth trying.
    private static var suggestion: String {
        #if os(macOS)
        String(localized: "Before your trial ends, try Voice Scroll: set Scrolling to Voice, then start reading.")
        #else
        String(localized: "Before your trial ends, try Voice Scroll: start reading a script, then tap the microphone.")
        #endif
    }
}
