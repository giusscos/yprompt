//
//  ProTrialWelcomeView.swift
//  yprompt
//

import SwiftUI

/// Shown in place of the paywall right after a free trial starts, so the first thing
/// people do with Pro is try the tools that make it worth keeping.
struct ProTrialWelcomeView: View {
    var onDone: () -> Void

    var body: some View {
        VStack(spacing: 20) {
            VStack(spacing: 10) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.largeTitle)
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(.green)
                Text("Your Pro Trial Has Started")
                    .font(.title2.bold())
                    .multilineTextAlignment(.center)
                Text("Try these first to see what Pro can do.")
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(.top, 4)

            // The same three tools the trial checklist on the scripts list ticks off.
            VStack(alignment: .leading, spacing: 14) {
                row("mic.fill", .purple, "Voice Scroll", "Follows your words as you speak and waits when you pause.")
                #if os(macOS)
                row("camera.fill", .indigo, "Mac Notch Teleprompter", "Read from the notch, right next to your Mac's camera.")
                #else
                row("sparkles.rectangle.stack.fill", .orange, "No yPrompt Mark", "Save your videos without the \"Made with yPrompt\" mark.")
                #endif
                row("chart.bar.xaxis", .mint, "Delivery Report", "Your pace, filler words, pauses and skipped lines after every take.")
                Label("A checklist on your Scripts list keeps track as you try them.", systemImage: "checklist")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.top, 2)
            }
            .padding(16)
            .ypGlassEffect(cornerRadius: 16)

            Text("Cancel anytime in your Apple account settings.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            Button(action: onDone) {
                Text("Start Using Pro")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
            }
            .ypGlassProminentButtonStyle()
            .buttonBorderShape(.capsule)
            .tint(Color.accentColor)
        }
    }

    private func row(_ icon: String, _ color: Color, _ title: LocalizedStringKey, _ description: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(color)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(description).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
