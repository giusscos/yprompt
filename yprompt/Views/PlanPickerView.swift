//
//  PlanPickerView.swift
//  yprompt
//

import SwiftUI
import StoreKit

/// What Pro adds, shared by the paywall and the onboarding Pro page.
/// Everything listed here is locked for free users; anything free stays off this list.
/// Three rows show at first, the reason the reader came first; the rest are a tap away.
struct ProFeatureList: View {
    enum Feature: CaseIterable {
        case voice, noMark, deliveryReport, notch, remote, lyrics, timed, unlimited, colors, future
    }

    /// Listed first: what brought the reader here.
    var lead: Feature? = nil

    @State private var showsAll = false

    private static let collapsedCount = 3

    /// The ones most worth paying for on this device come first.
    private var ordered: [Feature] {
        #if os(macOS)
        let base: [Feature] = [.voice, .notch, .remote, .deliveryReport, .lyrics, .timed, .unlimited, .colors, .future]
        #else
        let base: [Feature] = [.voice, .noMark, .deliveryReport, .lyrics, .timed, .unlimited, .notch, .remote, .colors, .future]
        #endif
        guard let lead, base.contains(lead) else { return base }
        return [lead] + base.filter { $0 != lead }
    }

    var body: some View {
        let features = ordered
        let shown = showsAll ? features : Array(features.prefix(Self.collapsedCount))
        VStack(alignment: .leading, spacing: 14) {
            ForEach(shown, id: \.self) { row($0) }
            if features.count > Self.collapsedCount {
                Button {
                    withAnimation(.easeInOut(duration: 0.25)) { showsAll.toggle() }
                } label: {
                    HStack(spacing: 6) {
                        Text(showsAll ? "Show Less" : "See All Pro Features")
                        Image(systemName: "chevron.down")
                            .rotationEffect(.degrees(showsAll ? 180 : 0))
                            .font(.caption.weight(.bold))
                    }
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .padding(.top, 2)
            }
        }
    }

    @ViewBuilder
    private func row(_ feature: Feature) -> some View {
        switch feature {
        case .noMark:
            row("sparkles.rectangle.stack.fill", .orange, "No yPrompt Mark", "Save your videos without the \"Made with yPrompt\" mark.")
        case .deliveryReport:
            row("chart.bar.xaxis",   .mint,   "Delivery Report",      "Your pace, filler words, pauses and skipped lines after every take.")
        case .voice:
            row("mic.fill",          .purple, "Voice Scroll",         "Follows your words as you speak and waits when you pause.")
        case .lyrics:
            row("music.note.list",   .green,  "Lyrics Style",         "Every word lights up as you read, like song lyrics.")
        case .timed:
            row("timer",             .teal,   "Timed Mode",           "Paces your script to finish right on time.")
        case .unlimited:
            row("doc.fill",          .blue,   "Unlimited Scripts",    "No cap on how many you can create.")
        case .notch:
            row("camera.fill",       .indigo, "Mac Notch Teleprompter", "Read from the notch, right next to your Mac's camera.")
        case .remote:
            row("appletvremote.gen4.fill", .gray, "iPhone Remote",    "Control your Mac teleprompter from your iPhone.")
        case .colors:
            row("paintpalette.fill", .pink,   "Custom Colors",        "Any text and background color you like.")
        case .future:
            row("sparkles",          .yellow, "All Future Pro Features", "New Pro features are included in every plan.")
        }
    }

    private func row(_ icon: String, _ color: Color, _ title: LocalizedStringKey, _ description: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(color)
                .frame(width: 36, height: 36)
                .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline)
                Text(description).font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }
}

/// Selectable plan cards shared by the paywall and the onboarding Pro page.
/// Yearly (with its free trial) is listed first and pre-selected; Lifetime is last.
struct PlanPicker: View {
    @Binding var selectedID: String
    @Environment(StoreKitService.self) private var storeKit

    var body: some View {
        VStack(spacing: 10) {
            if let p = storeKit.yearlyProduct {
                planCard(p, subtitle: perWeekText(p), badge: yearlyBadge)
            }
            if let p = storeKit.weeklyProduct {
                planCard(p, subtitle: Text(p.description), badge: nil)
            }
            if let p = storeKit.lifetimeProduct {
                planCard(p, subtitle: Text(p.description), badge: nil)
            }
        }
    }

    private var yearlyBadge: Text {
        if let days = storeKit.yearlyTrialDays {
            Text("\(days) Days Free")
        } else {
            Text("Best Value")
        }
    }

    private func perWeekText(_ product: Product) -> Text {
        let perWeek = (product.price / 52).formatted(product.priceFormatStyle)
        return Text("Just \(perWeek) per week")
    }

    /// On the accent-tinted glass of iOS / macOS 26 only white stays readable.
    private func onCard(_ isSelected: Bool, default style: some ShapeStyle) -> AnyShapeStyle {
        if #available(iOS 26.0, macOS 26.0, *), isSelected { return AnyShapeStyle(.white) }
        return AnyShapeStyle(style)
    }

    private func planCard(_ product: Product, subtitle: Text, badge: Text?) -> some View {
        let isSelected = selectedID == product.id
        return Button {
            selectedID = product.id
        } label: {
            HStack(spacing: 12) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(onCard(isSelected, default: isSelected ? .primary : .secondary))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(product.displayName)
                        .font(.headline)
                        .foregroundStyle(onCard(isSelected, default: .primary))
                    subtitle
                        .font(.caption)
                        .foregroundStyle(onCard(isSelected, default: .secondary))
                }
                Spacer()
                Text(product.displayPrice)
                    .font(.title3.bold())
                    .foregroundStyle(onCard(isSelected, default: .primary))
            }
            .padding(14)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
            .ypGlassEffect(cornerRadius: 14, highlighted: isSelected)
            .overlay(alignment: .topTrailing) {
                if let badge {
                    badge
                        .font(.caption2.bold())
                        .foregroundStyle(.black)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(.yellow, in: Capsule())
                        .offset(x: -10, y: -10)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Primary call to action for the plan chosen in `PlanPicker`, with the trial terms underneath.
struct PlanPurchaseButton: View {
    let selectedID: String
    var onError: (Error) -> Void = { _ in }

    @Environment(\.purchase) private var purchase
    @Environment(StoreKitService.self) private var storeKit
    @State private var isPurchasing = false

    private var product: Product? { storeKit.products.first { $0.id == selectedID } }

    private var trialDays: Int? {
        selectedID == AppConstants.yearlySubscriptionID ? storeKit.yearlyTrialDays : nil
    }

    var body: some View {
        VStack(spacing: 8) {
            Button {
                guard let product else { return }
                Task {
                    isPurchasing = true
                    do {
                        try await storeKit.purchase(product) { try await purchase($0) }
                    } catch {
                        onError(error)
                    }
                    isPurchasing = false
                }
            } label: {
                Group {
                    if isPurchasing {
                        ProgressView()
                    } else if let trialDays {
                        Text("Start \(trialDays)-Day Free Trial")
                    } else {
                        Text("Continue")
                    }
                }
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
            }
            .ypGlassProminentButtonStyle()
            .buttonBorderShape(.capsule)
            .tint(Color.accentColor)
            .disabled(product == nil || isPurchasing)

            if let trialDays, let product {
                Text("\(trialDays) days free, then \(product.displayPrice)/year. Cancel anytime.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
    }
}

/// What happens during the free trial, day by day, so starting it feels safe.
/// Shown under the plans while the yearly plan (the one with the trial) is selected.
struct TrialTimeline: View {
    let selectedID: String

    @Environment(StoreKitService.self) private var storeKit

    var body: some View {
        if selectedID == AppConstants.yearlySubscriptionID,
           let days = storeKit.yearlyTrialDays,
           let product = storeKit.yearlyProduct {
            VStack(alignment: .leading, spacing: 0) {
                step("lock.open.fill", .green, Text("Today"),
                     Text("Every Pro tool unlocks. Nothing to pay now."), last: false)
                step("bell.fill", .orange, Text("Day \(TrialReminder.reminderDay(forTrialDays: days))"),
                     Text("We send you a reminder that your trial is ending."), last: false)
                step("star.fill", .accentColor, Text("Day \(days)"),
                     Text("Your plan starts at \(product.displayPrice)/year, unless you cancel before."), last: true)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .ypGlassEffect(cornerRadius: 16)
            .accessibilityElement(children: .combine)
        }
    }

    private func step(_ icon: String, _ color: Color, _ title: Text, _ detail: Text, last: Bool) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: 26, height: 26)
                .background(color, in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                title.font(.subheadline.bold())
                detail.font(.footnote).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.bottom, last ? 0 : 14)
        // The line to the next step: drawn behind, so it never changes the step's height.
        .background(alignment: .topLeading) {
            if !last {
                Capsule()
                    .fill(color.opacity(0.35))
                    .frame(width: 3)
                    .padding(.top, 30)
                    .padding(.bottom, 2)
                    .padding(.leading, 11.5)
            }
        }
    }
}
