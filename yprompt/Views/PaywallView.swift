//
//  PaywallView.swift
//  yprompt
//

import SwiftUI
import StoreKit

struct PaywallView: View {
    /// What brought the reader here.
    enum Context {
        case upgrade
        /// Shown once, right after the first finished read.
        case firstRead
        /// From the "Remove" chip on the mark in a recording.
        case removeMark
        /// From the Delivery row in the recording editor.
        case deliveryReport
    }

    var context: Context = .upgrade

    @Environment(\.dismiss) private var dismiss
    @Environment(StoreKitService.self) private var storeKit

    @State private var selectedPlanID = AppConstants.yearlySubscriptionID
    @State private var errorMessage: String?
    @State private var showingTrialWelcome = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    if showingTrialWelcome {
                        ProTrialWelcomeView { dismiss() }
                    } else {
                        headerSection
                        if storeKit.isLoading {
                            ProgressView("Loading products…").padding()
                        } else {
                            productsSection
                        }
                        featuresSection
                        legalSection
                    }
                }
                .padding()
            }
            .navigationTitle("yPrompt Pro")
            #if os(iOS) || os(visionOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
            .onChange(of: storeKit.isPremium) { _, isPremium in
                guard isPremium else { return }
                if storeKit.trialJustStarted {
                    storeKit.trialJustStarted = false
                    withAnimation { showingTrialWelcome = true }
                } else {
                    dismiss()
                }
            }
            .alert("Purchase Error", isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )) {
                Button("OK") { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "")
            }
        }
        .ypScrollEdgeEffect()
    }

    // MARK: - Header

    private var headerSection: some View {
        VStack(spacing: 16) {
            ProHeroCard()
            VStack(spacing: 6) {
                Text(headline)
                    .font(.title2.bold())
                Text(subheadline)
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(.top, 4)
    }

    private var headline: LocalizedStringKey {
        switch context {
        case .upgrade: "Unlock yPrompt Pro"
        case .firstRead: "Nicely Read!"
        case .removeMark: "Your Videos, Without the Mark"
        case .deliveryReport: "See How You Spoke"
        }
    }

    private var subheadline: LocalizedStringKey {
        switch context {
        case .upgrade: "Professional tools for every presenter."
        case .firstRead: "Keep every script moving at your pace, with your voice in control."
        case .removeMark: "Pro saves your videos without the \"Made with yPrompt\" mark, and unlocks every Pro tool."
        case .deliveryReport: "Pro shows your pace, filler words, long pauses and skipped lines after every take, and plays each one back."
        }
    }

    // MARK: - Features

    private var leadFeature: ProFeatureList.Feature? {
        switch context {
        case .upgrade: nil
        case .firstRead: .voice
        case .removeMark: .noMark
        case .deliveryReport: .deliveryReport
        }
    }

    private var featuresSection: some View {
        ProFeatureList(lead: leadFeature)
            .padding(16)
            .ypGlassEffect(cornerRadius: 16)
    }

    // MARK: - Products

    private var productsSection: some View {
        VStack(spacing: 16) {
            PlanPicker(selectedID: $selectedPlanID)
            TrialTimeline(selectedID: selectedPlanID)
            if storeKit.products.isEmpty {
                Text("Products unavailable. Check your connection.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            } else {
                PlanPurchaseButton(selectedID: selectedPlanID) { errorMessage = $0.localizedDescription }
            }
        }
    }

    // MARK: - Legal

    private var legalSection: some View {
        VStack(spacing: 12) {
            Button {
                Task {
                    await storeKit.restorePurchases()
                    if storeKit.isPremium { dismiss() }
                }
            } label: {
                Text("Restore Purchases")
                    .font(.subheadline)
            }
            .buttonStyle(.borderless)

            Text("Payment is charged to your Apple ID. Subscriptions renew automatically until cancelled.")
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)

            HStack(spacing: 16) {
                Link("Privacy Policy", destination: AppConstants.privacyPolicyURL)
                Text("·").foregroundStyle(.tertiary)
                Link("Terms of Use", destination: AppConstants.termsOfUseURL)
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
        }
        .padding(.bottom, 8)
    }
}

extension PaywallView.Context: Identifiable {
    var id: Self { self }
}
