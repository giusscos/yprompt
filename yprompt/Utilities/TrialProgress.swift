//
//  TrialProgress.swift
//  yprompt
//
//  What the reader has tried during the free trial. Kept on this device only, never sent
//  anywhere: it ticks off the trial checklist and fills the recap in the trial reminder.
//

import Foundation

@MainActor
enum TrialProgress {
    /// The Pro tools the trial checklist asks people to try.
    enum Goal: String, CaseIterable, Identifiable {
        case voice, cleanVideo, notch, report

        var id: String { rawValue }

        /// Where its count is kept; the checklist reads it with `@AppStorage`.
        var defaultsKey: String { "trial.count.\(rawValue)" }

        var title: String {
            switch self {
            case .voice:      String(localized: "Read with Voice Scroll")
            case .cleanVideo: String(localized: "Save a video without the mark")
            case .notch:      String(localized: "Read from the notch")
            case .report:     String(localized: "Check your Delivery Report")
            }
        }

        /// One line on how to do it, under the title until it's done.
        var howTo: String {
            switch self {
            case .voice:
                #if os(macOS)
                String(localized: "Set Scrolling to Voice, then start reading.")
                #else
                String(localized: "Start reading a script, then tap the microphone.")
                #endif
            case .cleanVideo: String(localized: "Record a take, then save it from the editor.")
            case .notch:      String(localized: "Set Display to Notch, then start reading.")
            case .report:
                #if os(macOS)
                String(localized: "After a take, click Delivery in the editor.")
                #else
                String(localized: "After a take, tap Delivery in the editor.")
                #endif
            }
        }
    }

    /// The three goals on this platform's checklist.
    static var goals: [Goal] {
        #if os(macOS)
        [.voice, .notch, .report]
        #else
        [.voice, .cleanVideo, .report]
        #endif
    }

    static func count(_ goal: Goal) -> Int {
        UserDefaults.standard.integer(forKey: goal.defaultsKey)
    }

    /// Counts one use, while a trial is running, and brings the reminder's recap up to date.
    static func record(_ goal: Goal) {
        guard let trial = StoreKitService.shared.trialPeriod, trial.end > .now else { return }
        UserDefaults.standard.set(count(goal) + 1, forKey: goal.defaultsKey)
        Task { await TrialReminder.update(trial: trial) }
    }

    /// "So far in your trial: 4 reads with Voice Scroll and 1 Delivery Report opened."
    /// Nil until something has been tried.
    static func recap() -> String? {
        var parts: [String] = []
        for goal in Goal.allCases {
            let n = count(goal)
            guard n > 0 else { continue }
            switch goal {
            case .voice:      parts.append(String(localized: "\(n) reads with Voice Scroll"))
            case .cleanVideo: parts.append(String(localized: "\(n) videos saved without the mark"))
            case .notch:      parts.append(String(localized: "\(n) reads from the notch"))
            case .report:     parts.append(String(localized: "\(n) Delivery Reports opened"))
            }
        }
        guard !parts.isEmpty else { return nil }
        let list = ListFormatter.localizedString(byJoining: parts)
        return String(localized: "So far in your trial: \(list).")
    }
}
