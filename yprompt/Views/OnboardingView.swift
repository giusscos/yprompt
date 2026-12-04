//
//  OnboardingView.swift
//  yprompt
//

import SwiftUI
import StoreKit

struct OnboardingView: View {
    var isOnDemand: Bool = false

    @AppStorage("hasSeenOnboarding") private var hasSeenOnboarding = false
    @Environment(\.dismiss) private var dismiss
    @Environment(StoreKitService.self) private var storeKit

    @State private var selectedPlanID = AppConstants.yearlySubscriptionID
    @State private var purchaseError: String?
    @State private var voiceTry = VoiceTryModel()
    @State private var path: [Step] = []
    /// A free trial just started here: the Pro page becomes its welcome.
    @State private var showingTrialWelcome = false

    private enum Step: Hashable {
        case voice, scripts, modes, platform, pro
    }

    var body: some View {
        NavigationStack(path: $path) {
            welcomePage
                .navigationDestination(for: Step.self) { step in
                    switch step {
                    case .voice:    voicePage
                    case .scripts:  scriptsPage
                    case .modes:    modesPage
                    case .platform: platformPage
                    case .pro:      proPage
                    }
                }
        }
        .ypScrollEdgeEffect()
        .presentationBackground(.ultraThinMaterial)
        .interactiveDismissDisabled(!isOnDemand)
        // Only a purchase made here ends the tour. Pro can also switch on by itself a moment
        // after launch (a subscription found on this Apple ID), and that mustn't close it.
        .onChange(of: storeKit.lastPurchaseDate) { _, date in
            guard date != nil else { return }
            if storeKit.trialJustStarted {
                storeKit.trialJustStarted = false
                withAnimation { showingTrialWelcome = true }
            } else {
                close()
            }
        }
        .alert("Purchase Error", isPresented: Binding(
            get: { purchaseError != nil },
            set: { if !$0 { purchaseError = nil } }
        )) {
            Button("OK") { purchaseError = nil }
        } message: {
            Text(purchaseError ?? "")
        }
    }

    /// First run: the onboarding is shown while `hasSeenOnboarding` is false, so mark it seen.
    /// Opened again from Settings: a regular dismissal.
    private func close() {
        if isOnDemand { dismiss() } else { hasSeenOnboarding = true }
    }

    // MARK: - Shared bottom bar

    private func navCTABar(next: Step) -> some View {
        NavigationLink(value: next) {
            Text("Continue")
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
        }
        .ypGlassProminentButtonStyle()
        .buttonBorderShape(.capsule)
        .tint(Color.accentColor)
        .padding(.horizontal, 24)
        .padding(.top, 12)
        .padding(.bottom)
        .background { blurFade }
    }

    private var proBottomBar: some View {
        VStack(spacing: 12) {
            if !storeKit.products.isEmpty && !storeKit.isPremium {
                PlanPurchaseButton(selectedID: selectedPlanID) { purchaseError = $0.localizedDescription }
            }

            Button {
                close()
            } label: {
                Text(storeKit.isPremium ? "Continue" : "Get Started for Free")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderless)

            HStack(spacing: 0) {
                Link("Privacy Policy", destination: URL(string: "https://yprompt.app/privacy")!)
                Text(" & ").foregroundStyle(.tertiary)
                Link("Terms of Use", destination: URL(string: "https://yprompt.app/terms")!)
                Spacer()
                Button("Restore Purchases") {
                    Task { await storeKit.restorePurchases() }
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 24)
        .padding(.top, 12)
        .padding(.bottom, 8)
        .background { blurFade }
    }

    private var blurFade: some View {
        Rectangle()
            .fill(.ultraThinMaterial)
            .padding(.top, -56)
            .mask {
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0),
                        .init(color: .black, location: 0.45)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
            .ignoresSafeArea()
    }

    // MARK: - Page 1: Welcome with live teleprompter preview

    private var welcomePage: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 20) {
                teleprompterPreviewCard
                    .frame(height: 140)
                    .clipShape(RoundedRectangle(cornerRadius: 18))
                    .shadow(color: .black.opacity(0.18), radius: 16, y: 8)
                VStack(spacing: 10) {
                    Text("Read with Confidence.\nEvery Time.")
                        .font(.largeTitle.bold())
                        .multilineTextAlignment(.center)
                    Text("The professional teleprompter for creators, speakers, and broadcasters on every Apple platform.")
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
            }
            .padding(.horizontal, 28)
            .padding(.top, 32)
            .padding(.bottom, 16)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { navCTABar(next: .voice) }
        .navigationTitle("")
        .toolbarTitleDisplayMode(.inline)
#if os(iOS) || os(visionOS)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button { close() } label: {
                    Label("Close", systemImage: "xmark")
                        .labelStyle(.iconOnly)
                        .fontWeight(.semibold)
                }
            }
        }
#endif
    }

    private var teleprompterPreviewCard: some View {
        ZStack {
            Color.black
            LyricsPreviewText(text: voicePreviewLine)
                .font(.title3.weight(.semibold))
                .lineSpacing(4)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 18)
            VStack {
                HStack {
                    Spacer()
                    HStack(spacing: 4) {
                        Image(systemName: "play.fill").font(.caption2)
                        Text("1.0×").font(.caption2.bold())
                    }
                    .foregroundStyle(.white.opacity(0.7))
                    .padding(.horizontal, 7).padding(.vertical, 4)
                    .background(Color.white.opacity(0.12), in: Capsule())
                    .padding(10)
                }
                Spacer()
            }
        }
    }

    // MARK: - Page 2: Try Voice Scroll

    /// The one page to do something on: read a line aloud and watch it follow.
    private var voicePage: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 24) {
                VStack(spacing: 10) {
                    Text("Say It Out Loud")
                        .font(.largeTitle.bold())
                    Text("Read the line below. yPrompt follows your voice and waits when you pause.")
                        .font(.body)
                        .foregroundStyle(.secondary)
                }
                .multilineTextAlignment(.center)
                VoiceTryCard(model: voiceTry)
                    .shadow(color: .black.opacity(0.18), radius: 16, y: 8)
                VoiceTryStatus(model: voiceTry)
            }
            .frame(maxWidth: 520)
            .padding(.horizontal, 28)
            .padding(.top, 32)
            .padding(.bottom, 16)
            .frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { voiceBottomBar }
        .navigationTitle("")
        .toolbarTitleDisplayMode(.inline)
        .onDisappear { voiceTry.stop() }
    }

    /// Start Reading until it's been read (or skipped); then Continue.
    private var voiceBottomBar: some View {
        VStack(spacing: 12) {
            switch voiceTry.phase {
            case .idle, .failed:
                Button {
                    Task { await voiceTry.start() }
                } label: {
                    Label(voiceTry.phase == .failed ? "Try Again" : "Start Reading", systemImage: "mic.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                }
                .ypGlassProminentButtonStyle()
                .buttonBorderShape(.capsule)
                .tint(Color.accentColor)
                Button { path.append(.scripts) } label: {
                    Text("Skip")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderless)
            case .listening, .finished, .denied:
                Button { path.append(.scripts) } label: {
                    Text("Continue")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                }
                .ypGlassProminentButtonStyle()
                .buttonBorderShape(.capsule)
                .tint(Color.accentColor)
                if voiceTry.phase == .finished {
                    Button("Try Again") {
                        Task { await voiceTry.start() }
                    }
                    .font(.subheadline.weight(.semibold))
                    .buttonStyle(.borderless)
                }
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 12)
        .padding(.bottom)
        .background { blurFade }
    }

    // MARK: - Page 3: Scripts list preview

    private var scriptsPage: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 0) {
                VStack(spacing: 8) {
                    Text("All Your Scripts,")
                        .font(.largeTitle.bold())
                    Text("One Place.")
                        .font(.largeTitle.bold())
                        .foregroundStyle(.blue)
                    (ScriptWriter.isAvailable
                        ? Text("Write from scratch, paste any text, import a file, or let Apple Intelligence write a first draft. Organised with tags and search.")
                        : Text("Write from scratch, paste any text, or import a file. Organised with tags and search."))
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.top, 2)
                }
                .padding(.top, 36)
                .padding(.horizontal, 24)

                if ScriptWriter.isAvailable {
                    draftPromptMockup
                        .padding(.horizontal, 16)
                        .padding(.top, 18)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        dummyTagPill("All", selected: true)
                        dummyTagPill("Work", selected: false)
                        dummyTagPill("Podcast", selected: false)
                        dummyTagPill("Personal", selected: false)
                    }
                    .padding(.horizontal, 16)
                }
                .padding(.top, 14)
                .padding(.bottom, 6)

                VStack(spacing: 0) {
                    let dummyScripts: [(title: String, preview: String, date: String, tag: String?)] = [
                        ("Product Launch Keynote", "Good morning everyone, and welcome to today's...", "Today", "Work"),
                        ("Podcast Intro — Ep. 42", "Hey listeners! Welcome back to The Weekly Drop...", "Yesterday", "Podcast"),
                        ("Wedding Toast for Sarah", "To Sarah and Michael — two people who found...", "Jun 1", "Personal"),
                        ("Morning News Briefing", "Good morning. Here are today's top headlines...", "May 30", "Work"),
                    ]
                    ForEach(Array(dummyScripts.enumerated()), id: \.offset) { i, script in
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 6) {
                                    Text(script.title)
                                        .font(.subheadline.bold())
                                        .lineLimit(1)
                                    if let tag = script.tag {
                                        Text(tag)
                                            .font(.caption2.bold())
                                            .padding(.horizontal, 6).padding(.vertical, 2)
                                            .background(Color.blue.opacity(0.12))
                                            .foregroundStyle(.blue)
                                            .clipShape(Capsule())
                                    }
                                }
                                Text(script.preview)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 4) {
                                Text(script.date)
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                                Image(systemName: "chevron.right")
                                    .font(.caption2)
                                    .foregroundStyle(.quaternary)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 11)
                        if i < dummyScripts.count - 1 {
                            Divider().padding(.leading, 16)
                        }
                    }
                }
                .ypGlassEffect(cornerRadius: 14)
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { navCTABar(next: .modes) }
        .navigationTitle("")
        .toolbarTitleDisplayMode(.inline)
    }

    /// Write Script in a line: a topic typed in, and the length and tone it's asked for.
    private var draftPromptMockup: some View {
        HStack(spacing: 12) {
            Image(systemName: "sparkles")
                .font(.title3)
                .foregroundStyle(.purple)
                .frame(width: 36, height: 36)
                .background(Color.purple.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 2) {
                Text("A one-minute intro for my cooking channel")
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2)
                Text("1 min · Conversational")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Image(systemName: "arrow.up.circle.fill")
                .font(.title2)
                .foregroundStyle(Color.accentColor)
        }
        .padding(12)
        .ypGlassEffect(cornerRadius: 16)
        .accessibilityHidden(true)
    }

    private func dummyTagPill(_ title: String, selected: Bool) -> some View {
        Text(title)
            .font(.caption.bold())
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(selected ? Color.accentColor : Color.secondary.opacity(0.15))
            .foregroundStyle(selected ? .white : .primary)
            .clipShape(Capsule())
    }

    // MARK: - Page 4: Modes with selector preview

    private var modesPage: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Read on")
                        .font(.largeTitle.bold())
                    Text("Your Terms.")
                        .font(.largeTitle.bold())
                        .foregroundStyle(.blue)
                }
                #if os(iOS)
                ReadingModeStrip(
                    selection: .auto,
                    highlight: .accentColor,
                    isLocked: { $0 == .voice || $0 == .timed },
                    onSelect: { _ in }
                )
                .allowsHitTesting(false)
                .accessibilityHidden(true)
                #else
                modeSelectorPreview
                #endif
                VStack(alignment: .leading, spacing: 20) {
                    featureRow("scroll",        .blue,   "Auto",   "Smooth continuous scroll at your chosen pace.")
                    featureRow("hand.tap.fill", .orange, "Tap",    "Advance each line manually with a tap.")
                    featureRow("mic.fill",      .purple, "Voice",  "Follows your words as you speak and waits when you pause.", badge: "Pro")
                    #if !os(macOS)
                    featureRow("video.fill",    .red,    "Camera", "Record with your script right under the camera, then edit and caption your takes.")
                    #endif
                    featureRow("timer",         .teal,   "Timed",  "Auto-pace to hit your target duration.", badge: "Pro")
                    featureRow("music.note.list", .green, "Lyrics Style", "Every word lights up as you read, like song lyrics.", badge: "Pro")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(28)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { navCTABar(next: .platform) }
        .navigationTitle("")
        .toolbarTitleDisplayMode(.inline)
    }

    private var modeSelectorPreview: some View {
        let modes: [(icon: String, label: String, isActive: Bool)] = [
            ("scroll",        "Auto",   true),
            ("hand.tap.fill", "Tap",    false),
            ("mic",           "Voice",  false),
            ("timer",         "Timed",  false),
        ]
        return HStack(spacing: 2) {
            ForEach(Array(modes.enumerated()), id: \.offset) { _, mode in
                VStack(spacing: 4) {
                    Image(systemName: mode.icon).font(.caption)
                    Text(mode.label).font(.caption2)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(mode.isActive ? Color.accentColor.opacity(0.15) : Color.clear)
                .foregroundStyle(mode.isActive ? Color.accentColor : Color.secondary)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }
        }
        .padding(4)
        .ypGlassEffect(cornerRadius: 12)
    }

    // MARK: - Page 5: Platform-specific preview

#if os(macOS)
    private var platformPage: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 20) {
                floatingWindowMockup
                    .frame(height: 130)
                VStack(spacing: 10) {
                    Text("Float Near\nYour Camera")
                        .font(.largeTitle.bold())
                        .multilineTextAlignment(.center)
                    Text("A floating window hovers just below your webcam so you look straight into the lens while delivering every word.")
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
            }
            .padding(.horizontal, 32)
            .padding(.top, 32)
            .padding(.bottom, 16)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { navCTABar(next: .pro) }
        .navigationTitle("")
        .toolbarTitleDisplayMode(.inline)
    }

    private var floatingWindowMockup: some View {
        ZStack(alignment: .bottom) {
            RoundedRectangle(cornerRadius: 14)
                .fill(Color(nsColor: .windowBackgroundColor))
                .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color.primary.opacity(0.08), lineWidth: 1))
            VStack(spacing: 0) {
                HStack(spacing: 5) {
                    Circle().fill(Color.red.opacity(0.8)).frame(width: 8, height: 8)
                    Circle().fill(Color.yellow.opacity(0.8)).frame(width: 8, height: 8)
                    Circle().fill(Color.green.opacity(0.8)).frame(width: 8, height: 8)
                    Spacer()
                    Text("Floating Teleprompter")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(Color.primary.opacity(0.04))
                Divider()
                Text("Good morning everyone, and welcome to today's keynote. I'm honored to share what we've built...")
                    .font(.caption)
                    .foregroundStyle(.white)
                    .lineSpacing(3)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(Color.black)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .frame(width: 280)
            .shadow(color: .black.opacity(0.25), radius: 14, y: 6)
            .offset(y: -10)
        }
    }
#else
    private var platformPage: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 28) {
                VStack(spacing: 12) {
                    cameraMockup
                        .frame(height: 200)
                        .clipShape(RoundedRectangle(cornerRadius: 18))
                        .shadow(color: .black.opacity(0.18), radius: 16, y: 8)
                    editorMockup
                }
                .frame(maxWidth: 460)
                VStack(spacing: 10) {
                    Text("Record, Edit\nand Share")
                        .font(.largeTitle.bold())
                        .multilineTextAlignment(.center)
                    Text("Read right under the camera, then trim your takes, add clips and captions, and see how you spoke.")
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
            }
            .padding(.horizontal, 28)
            .padding(.top, 32)
            .padding(.bottom, 24)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { navCTABar(next: .pro) }
        .navigationTitle("")
        .toolbarTitleDisplayMode(.inline)
    }

    /// The recording editor in small: a caption boxing the word being said, the timeline with
    /// an added clip, and the delivery report's pace, filler words and pauses.
    private var editorMockup: some View {
        VStack(alignment: .leading, spacing: 12) {
            captionMockup
                .frame(maxWidth: .infinity)
            GeometryReader { geometry in
                let width = geometry.size.width - 12
                HStack(spacing: 4) {
                    clipTile([.orange, .pink], width: width * 0.34)
                    clipTile([.pink, .purple], width: width * 0.22)
                    // An added clip, from Photos.
                    clipTile([.teal, .blue], width: width * 0.18, icon: "photo.on.rectangle")
                    clipTile([.purple, .indigo], width: width * 0.26)
                }
                .overlay(alignment: .leading) {
                    // The playhead.
                    Capsule()
                        .fill(.white)
                        .frame(width: 3)
                        .padding(.vertical, -3)
                        .shadow(color: .black.opacity(0.3), radius: 2)
                        .offset(x: width * 0.45)
                }
            }
            .frame(height: 40)
            HStack(spacing: 14) {
                Label { Text("\(138) wpm") } icon: { Image(systemName: "gauge.with.dots.needle.50percent") }
                Label { Text(verbatim: "2") } icon: { Image(systemName: "text.bubble") }
                Label { Text(verbatim: "1") } icon: { Image(systemName: "pause.circle") }
                Spacer(minLength: 0)
            }
            .font(.caption.weight(.semibold).monospacedDigit())
            .foregroundStyle(.secondary)
        }
        .padding(14)
        .ypGlassEffect(cornerRadius: 18)
        .accessibilityHidden(true)
    }

    /// A caption with the Word background on the third word.
    private var captionMockup: some View {
        let words = String(localized: "Thank you for being here").split(separator: " ").map(String.init)
        return HStack(spacing: 5) {
            ForEach(Array(words.enumerated()), id: \.offset) { index, word in
                Text(word)
                    .font(.subheadline.weight(.heavy))
                    .foregroundStyle(index == min(2, words.count - 1) ? .black : .white)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background {
                        if index == min(2, words.count - 1) {
                            RoundedRectangle(cornerRadius: 5).fill(.yellow)
                        }
                    }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color.black.opacity(0.85), in: RoundedRectangle(cornerRadius: 10))
    }

    private func clipTile(_ colors: [Color], width: CGFloat, icon: String? = nil) -> some View {
        RoundedRectangle(cornerRadius: 6)
            .fill(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing))
            .overlay {
                if let icon {
                    Image(systemName: icon)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white)
                }
            }
            .frame(width: max(0, width))
    }

    /// The Under the Camera layout: a few lines right below the lens, over a clear picture.
    private var cameraMockup: some View {
        Color.clear
            .overlay(alignment: .top) {
                Image("CameraDemoBackground")
                    .resizable()
                    .scaledToFill()
            }
            .overlay(alignment: .top) {
                LinearGradient(
                    colors: [.black.opacity(0.8), .black.opacity(0.6), .clear],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 120)
            }
            .overlay(alignment: .top) {
                VStack(spacing: 10) {
                    Capsule()
                        .fill(.black)
                        .frame(width: 84, height: 24)
                    LyricsPreviewText(text: voicePreviewLine)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 16)
                }
                .padding(.top, 8)
            }
            .overlay(alignment: .bottomLeading) {
                HStack(spacing: 5) {
                    Circle().fill(.red).frame(width: 7, height: 7)
                    Text(verbatim: "00:12")
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(.white)
                }
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(.black.opacity(0.45), in: Capsule())
                .padding(12)
            }
            .clipped()
            .accessibilityHidden(true)
    }
#endif

    // MARK: - Page 6: Pro with inline pricing

    private var proPage: some View {
        ScrollView(.vertical, showsIndicators: false) {
            if showingTrialWelcome {
                ProTrialWelcomeView { close() }
                    .padding(24)
                    .transition(.opacity)
            } else {
                proOffer
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !showingTrialWelcome { proBottomBar }
        }
        .navigationTitle("")
        .toolbarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
#if os(iOS) || os(visionOS)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button { close() } label: {
                    Label("Close", systemImage: "xmark")
                        .labelStyle(.iconOnly)
                        .fontWeight(.semibold)
                }
            }
        }
#endif
    }

    private var proOffer: some View {
        VStack(spacing: 24) {
            ProHeroCard()
            VStack(spacing: 8) {
                Text("yPrompt Pro")
                    .font(.largeTitle.bold())
                Text("Unlock everything. No limits.")
                    .font(.body)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .multilineTextAlignment(.center)

            if storeKit.isLoading {
                ProgressView("Loading products…").padding()
            } else {
                inlinePricingCards
            }

            ProFeatureList(lead: .voice)
                .padding(16)
                .ypGlassEffect(cornerRadius: 16)
        }
        .padding(24)
    }

    private var inlinePricingCards: some View {
        VStack(spacing: 10) {
            PlanPicker(selectedID: $selectedPlanID)
            TrialTimeline(selectedID: selectedPlanID)
                .padding(.top, 6)
            if storeKit.products.isEmpty {
                Text("Products unavailable — check your connection.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.vertical, 8)
            }
        }
    }

    // MARK: - Shared helpers

    private func featureRow(_ icon: String, _ color: Color, _ title: LocalizedStringKey, _ desc: LocalizedStringKey, badge: LocalizedStringKey? = nil) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(color)
                .frame(width: 36, height: 36)
                .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(title).font(.headline)
                    if let badge {
                        Text(badge)
                            .font(.caption2.bold())
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(Color.yellow.opacity(0.15), in: Capsule())
                            .foregroundStyle(.orange)
                    }
                }
                Text(desc).font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }
}
