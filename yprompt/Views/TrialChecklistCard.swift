//
//  TrialChecklistCard.swift
//  yprompt
//
//  At the top of the scripts list during a free trial: the three Pro tools most worth trying,
//  ticked off as they're used. Progress lives on this device only (`TrialProgress`).
//

import SwiftUI

struct TrialChecklistCard: View {
    let trial: DateInterval
    var onHide: () -> Void

    // Read through AppStorage so the card ticks a goal off as soon as it's counted.
    @AppStorage(TrialProgress.Goal.voice.defaultsKey) private var voice = 0
    @AppStorage(TrialProgress.Goal.cleanVideo.defaultsKey) private var cleanVideo = 0
    @AppStorage(TrialProgress.Goal.notch.defaultsKey) private var notch = 0
    @AppStorage(TrialProgress.Goal.report.defaultsKey) private var report = 0

    private func isDone(_ goal: TrialProgress.Goal) -> Bool {
        switch goal {
        case .voice:      voice > 0
        case .cleanVideo: cleanVideo > 0
        case .notch:      notch > 0
        case .report:     report > 0
        }
    }

    private var allDone: Bool { TrialProgress.goals.allSatisfy(isDone) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Your Pro Trial")
                        .font(.headline)
                    Text("Trial ends on \(trial.end.formatted(.dateTime.month(.abbreviated).day()))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button(action: onHide) {
                    Image(systemName: "xmark")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.secondary)
                        .padding(6)
                        .background(.quaternary, in: Circle())
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Hide")
            }

            ForEach(TrialProgress.goals) { goal in
                row(goal)
            }

            if allDone {
                HStack(spacing: 10) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.title3)
                        .frame(width: 26)
                    Text("You've tried the best of Pro.")
                        .font(.subheadline.weight(.semibold))
                }
                .foregroundStyle(.green)
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.vertical, 4)
        .animation(.easeInOut(duration: 0.2), value: allDone)
    }

    private func row(_ goal: TrialProgress.Goal) -> some View {
        let done = isDone(goal)
        return HStack(alignment: .top, spacing: 10) {
            Image(systemName: done ? "checkmark.circle.fill" : "circle")
                .font(.title3)
                .frame(width: 26)
                .foregroundStyle(done ? Color.green : Color.secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text(goal.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(done ? .secondary : .primary)
                if !done {
                    Text(goal.howTo)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityValue(done ? Text("Done") : Text(verbatim: ""))
    }
}
