//
//  VoiceTryViews.swift
//  yprompt
//
//  Voice Scroll you can try before paying: the onboarding page where the reader says a line
//  aloud and the script follows, and the moving card at the top of the paywall.
//

import SwiftUI

/// The line every voice preview reads: already translated, and a natural thing to say aloud.
let voicePreviewLine = String(localized: "Good morning, everyone. Thank you for being here today. Let's get started.")

// MARK: - Try it

/// Listens while the reader says `words` aloud, and lights them up as they're read, the way
/// Voice Scroll follows a real script. Without speech recognition (declined, or a language it
/// doesn't know) it moves on loudness alone, as the teleprompter does.
@Observable @MainActor
final class VoiceTryModel {
    enum Phase: Equatable {
        case idle, listening, finished
        /// The microphone was declined.
        case denied
        /// The microphone couldn't be started, e.g. a Mac with none connected.
        case failed
    }

    let words: ScriptWords
    private(set) var phase: Phase = .idle
    /// Words lit so far; fractional, so the fill glides from one word into the next.
    private(set) var litWords: Double = 0

    /// Made on first use, so building the page doesn't set up an audio engine.
    @ObservationIgnored private var service: VoiceScrollService?
    @ObservationIgnored private var aligner: WordAligner
    @ObservationIgnored private var lastHeard: Date?
    @ObservationIgnored private var loop: Task<Void, Never>?

    init(line: String = voicePreviewLine) {
        words = ScriptWords(text: line)
        aligner = WordAligner(words: words)
    }

    /// Microphone loudness, 0…1, while listening.
    var level: Float { phase == .listening ? service?.normalizedLevel ?? 0 : 0 }

    func start() async {
        guard phase != .listening else { return }
        stopListening()
        litWords = 0
        aligner = WordAligner(words: words)
        lastHeard = nil

        let service = service ?? VoiceScrollService()
        self.service = service
        service.onSpokenWords = { [weak self] in self?.heard($0) }
        guard await service.requestPermission() else {
            phase = .denied
            return
        }
        service.prepareTracking(for: words)
        guard service.start() else {
            phase = .failed
            return
        }
        phase = .listening
        loop = Task { [weak self] in
            var last = Date()
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(33))
                guard let self else { return }
                let now = Date()
                self.step(seconds: now.timeIntervalSince(last), now: now)
                last = now
            }
        }
    }

    /// Leaving the page: stop listening. A finished read stays finished.
    func stop() {
        stopListening()
        if phase == .listening {
            phase = .idle
            litWords = 0
        }
    }

    private func stopListening() {
        loop?.cancel()
        loop = nil
        service?.stop()
    }

    private func heard(_ spoken: [String]) {
        guard phase == .listening, aligner.update(spoken: spoken) else { return }
        lastHeard = Date()
    }

    private func step(seconds: Double, now: Date) {
        guard phase == .listening, let service else { return }
        let count = Double(words.count)
        if service.isTrackingWords {
            // Recognition reports words a moment after they're said: while the reader is
            // still speaking, run a little ahead of the last word heard, as the teleprompter does.
            var target = Double(aligner.position + 1)
            if service.isSpeaking, let lastHeard {
                target += min(1.2, AppConstants.wordsPerSecond * now.timeIntervalSince(lastHeard))
            }
            target = min(count, target)
            if target > litWords {
                litWords += max(0.01, (target - litWords) * min(1, seconds * 8))
                litWords = min(litWords, target)
            }
        } else if service.isSpeaking {
            litWords = min(count, litWords + AppConstants.wordsPerSecond * seconds)
        }
        if aligner.position >= words.count - 1 || litWords >= count - 0.05 {
            stopListening()
            withAnimation(.easeOut(duration: 0.25)) {
                litWords = count
                phase = .finished
            }
        }
    }
}

/// The line on the teleprompter's black page, lit word by word as it's read.
struct VoiceTryCard: View {
    let model: VoiceTryModel

    var body: some View {
        Text(litText)
            .font(.title2.weight(.semibold))
            .lineSpacing(5)
            .frame(maxWidth: .infinity, minHeight: 120, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.top, 48)
            .padding(.bottom, 28)
            .background(Color.black)
            .overlay(alignment: .topTrailing) {
                VoiceLevelPill(level: model.level, isActive: model.phase == .listening)
                    .padding(12)
            }
            .clipShape(RoundedRectangle(cornerRadius: 20))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(model.words.text)
    }

    private var litText: AttributedString {
        var result = AttributedString()
        for (index, word) in model.words.words.enumerated() {
            let amount = min(max(0, model.litWords - Double(index)), 1)
            var piece = AttributedString(word.text + (word.spaceAfter ? " " : ""))
            piece.swiftUI.foregroundColor = Color.white.opacity(0.32 + 0.68 * amount)
            result.append(piece)
        }
        return result
    }
}

/// What the try-it page says under the card: listening, done, or why it can't listen.
struct VoiceTryStatus: View {
    let model: VoiceTryModel

    var body: some View {
        Group {
            switch model.phase {
            case .idle:
                EmptyView()
            case .listening:
                Label("Listening…", systemImage: "waveform")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
            case .finished:
                VStack(spacing: 6) {
                    Label("Nicely Read!", systemImage: "checkmark.circle.fill")
                        .font(.headline)
                        .foregroundStyle(.green)
                    Text("That's Voice Scroll, one of the Pro tools.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            case .denied:
                VStack(spacing: 6) {
                    Text("Microphone Access Required")
                        .font(.headline)
                    Text("Voice Scroll needs microphone access to detect when you are speaking.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Button("Open Settings", action: openMicrophoneSettings)
                        .font(.subheadline.weight(.semibold))
                        .buttonStyle(.borderless)
                        .padding(.top, 2)
                }
            case .failed:
                Text("yPrompt couldn't use the microphone. Check that one is connected, then try again.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .transition(.opacity)
        .animation(.easeInOut(duration: 0.2), value: model.phase)
    }

    private func openMicrophoneSettings() {
        #if os(iOS)
        if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
        #elseif os(macOS)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone") {
            NSWorkspace.shared.open(url)
        }
        #endif
    }
}

// MARK: - Moving previews

/// A microphone and a few bars that rise with the voice.
struct VoiceLevelPill: View {
    /// Loudness, 0…1.
    var level: Float
    var isActive: Bool

    private static let shape: [CGFloat] = [0.55, 1, 0.75, 0.9]

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "mic.fill")
                .font(.caption2.weight(.bold))
            HStack(spacing: 2) {
                ForEach(Self.shape.indices, id: \.self) { index in
                    Capsule()
                        .frame(width: 3, height: 3 + 11 * loudness * Self.shape[index])
                }
            }
            .frame(height: 14)
            .animation(.easeOut(duration: 0.12), value: level)
        }
        .foregroundStyle(isActive ? Color.white : Color.white.opacity(0.6))
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(isActive ? Color.accentColor.opacity(0.9) : Color.white.opacity(0.12), in: Capsule())
        .accessibilityHidden(true)
    }

    /// Room noise stays flat; a speaking voice fills the bars.
    private var loudness: CGFloat {
        guard isActive else { return 0 }
        return CGFloat(min(max(0, (level - 0.35) / 0.4), 1))
    }
}

/// The top of the paywall: Voice Scroll at work, the line lighting up while the voice bars
/// move, then a pause where both wait, and again.
struct ProHeroCard: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date()

    var body: some View {
        Group {
            if reduceMotion {
                card(lit: AttributedString(voicePreviewLine), level: 0, speaking: false)
            } else {
                TimelineView(.periodic(from: .now, by: 1.0 / 30)) { context in
                    let elapsed = context.date.timeIntervalSince(start)
                    let speaking = LyricsPreviewText.isReading(voicePreviewLine, elapsed: elapsed)
                    card(
                        lit: LyricsPreviewText.lit(voicePreviewLine, elapsed: elapsed),
                        level: speaking ? Float(0.6 + 0.3 * sin(elapsed * 11) * sin(elapsed * 4.3)) : 0,
                        speaking: speaking
                    )
                }
            }
        }
        .frame(height: 132)
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .shadow(color: .black.opacity(0.18), radius: 16, y: 8)
        .accessibilityHidden(true)
    }

    private func card(lit: AttributedString, level: Float, speaking: Bool) -> some View {
        ZStack(alignment: .topTrailing) {
            Color.black
            Text(lit)
                .font(.title3.weight(.semibold))
                .lineSpacing(4)
                .lineLimit(3)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .padding(.horizontal, 18)
                .padding(.top, 22)
            VoiceLevelPill(level: level, isActive: speaking)
                .padding(10)
        }
    }
}

/// Lights up a short text the way Lyrics Style does, then starts over.
struct LyricsPreviewText: View {
    let text: String

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date()

    private static let secondsPerCharacter = 0.055
    private static let holdSeconds = 1.4
    /// How many characters the soft edge of the fill spans.
    private static let edge = 6.0

    var body: some View {
        if reduceMotion {
            Text(text).foregroundStyle(.white)
        } else {
            TimelineView(.periodic(from: .now, by: 1.0 / 30)) { context in
                Text(Self.lit(text, elapsed: context.date.timeIntervalSince(start)))
            }
        }
    }

    private static func cycle(of text: String) -> Double {
        Double(text.count) * secondsPerCharacter + holdSeconds
    }

    /// True while the fill is moving, false during the pause before it starts over.
    static func isReading(_ text: String, elapsed: TimeInterval) -> Bool {
        elapsed.truncatingRemainder(dividingBy: cycle(of: text)) < Double(text.count) * secondsPerCharacter
    }

    static func lit(_ text: String, elapsed: TimeInterval) -> AttributedString {
        let filled = elapsed.truncatingRemainder(dividingBy: cycle(of: text)) / secondsPerCharacter
        var result = AttributedString()
        for (index, character) in text.enumerated() {
            var piece = AttributedString(String(character))
            let amount = min(max(0, (filled - Double(index)) / edge), 1)
            piece.swiftUI.foregroundColor = Color.white.opacity(0.35 + 0.65 * amount)
            result.append(piece)
        }
        return result
    }
}
