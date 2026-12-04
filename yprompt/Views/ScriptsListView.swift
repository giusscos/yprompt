//
//  ScriptsListView.swift
//  yprompt
//

import SwiftUI
import TipKit
import SwiftData

struct ScriptsListView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(StoreKitService.self) private var storeKit
    @Query(sort: \Script.modifiedAt, order: .reverse) private var scripts: [Script]
    private let newScriptTip = NewScriptTip()
    private let writeScriptTip = WriteScriptTip()
    /// Offered once a script of one's own has been made and read, where Apple Intelligence can write.
    @State private var offersWriteTip = false

    /// From iOS 26 a tip points at its toolbar button; before that the New Script tip sits in the list.
    private static var tipsPointAtToolbar: Bool {
        #if os(iOS)
        if #available(iOS 26.0, *) { true } else { false }
        #else
        false
        #endif
    }
    @Query private var settingsArray: [AppSettings]
    @AppStorage("hasSeenOnboarding") private var hasSeenOnboarding = false
    @AppStorage("trial.checklistHidden") private var trialChecklistHidden = false

    // macOS uses a selection binding; iOS navigates via NavigationLink
    #if os(macOS)
    @Binding var selectedScript: Script?
    @State private var macSelectedIDs: Set<UUID> = []
    @State private var macSelectionOrder: [UUID] = []
    init(selectedScript: Binding<Script?>) {
        self._selectedScript = selectedScript
    }
    #else
    init() {}
    #endif

    @State private var searchText = ""
    /// The Write with Apple Intelligence sheet.
    @State private var showingDraft = false
    @State private var showingPaywall = false
    @State private var scriptToDelete: Script?
    @State private var showDeleteConfirm = false

    @State private var showingNewScriptAlert = false
    @State private var newScriptTitle = ""

    @State private var scriptToRename: Script?
    @State private var renameTitle = ""
    @State private var showRenameAlert = false

    @State private var selectedTag: String? = nil
    @State private var scriptForTags: Script? = nil
    @State private var showTagQueueOrderSheet = false
    @State private var tagQueueOrdered: [Script] = []
    @State private var pendingPlay = false

    #if os(iOS) || os(visionOS)
    @State private var editMode: EditMode = .inactive
    @State private var selectedIDs: Set<UUID> = []
    @State private var selectionOrder: [UUID] = []
    @State private var showingQueuePlayer = false
    @State private var queueToPlay: [Script] = []
    @State private var showDeleteSelectedConfirm = false
    @State private var scriptToOpen: Script?
    #endif

    private var allTags: [String] {
        let scriptTags = Set(scripts.flatMap { $0.tags })
        let definedTags = Set(settingsArray.first?.definedTags ?? [])
        return Array(scriptTags.union(definedTags)).sorted()
    }

    private var filtered: [Script] {
        var result = scripts
        if !searchText.isEmpty {
            result = result.filter { $0.title.localizedCaseInsensitiveContains(searchText) }
        }
        if let tag = selectedTag {
            result = result.filter { $0.tags.contains(tag) }
        }
        return result
    }

    /// The sample script doesn't count towards the free limit.
    private var canCreateScript: Bool {
        storeKit.isPremium
            || scripts.filter { $0.id != AppConstants.welcomeScriptID }.count < AppConstants.freeScriptLimit
    }

    private var emptyFilterMessage: String {
        if !searchText.isEmpty {
            return String(localized: "No results for \"\(searchText)\"")
        } else if let tag = selectedTag {
            return String(localized: "No scripts tagged \"\(tag)\"")
        }
        return String(localized: "No scripts found")
    }

    var body: some View {
        Group {
            if scripts.isEmpty {
                emptyState
            } else {
                listContent
            }
        }
        .navigationTitle("Scripts")
        #if os(iOS) || os(visionOS)
        .searchable(text: $searchText, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search")
        #else
        .searchable(text: $searchText, prompt: "Search")
        #endif
        .toolbar {
            #if os(iOS) || os(visionOS)
            if editMode == .active {
                ToolbarItem(placement: .primaryAction) {
                    Button(role: .destructive) { showDeleteSelectedConfirm = true } label: {
                        Label("Delete Selected", systemImage: "trash")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
                    .disabled(selectedIDs.isEmpty)
                }
            } else {
                ToolbarItem(placement: .primaryAction) {
                    Button(action: requestCreateScript) {
                        Label("New Script", systemImage: "plus")
                    }
                }
            }
            #else
            ToolbarItem(placement: .primaryAction) {
                Button(action: requestCreateScript) {
                    Label("New Script", systemImage: "plus")
                }
                .popoverTip(newScriptTip, action: newScriptTipAction)
            }
            #endif
            if ScriptWriter.isAvailable {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        writeScriptTip.done()
                        guard canCreateScript else { showingPaywall = true; return }
                        showingDraft = true
                    } label: {
                        Label("Write with Apple Intelligence", systemImage: "sparkles")
                    }
                    .help("Write with Apple Intelligence")
                    #if !os(iOS)
                    .modifier(ToolbarTipAnchor(tip: offersWriteTip ? writeScriptTip : nil, action: writeScriptTipAction))
                    #endif
                }
            }
            if let tag = selectedTag, !filtered.isEmpty {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        tagQueueOrdered = filtered
                        showTagQueueOrderSheet = true
                    } label: {
                        Label("Play \"\(tag)\"", systemImage: "play.fill")
                    }
                }
            }
            #if os(macOS)
            if macSelectedIDs.count > 1 {
                ToolbarItem(placement: .primaryAction) {
                    Button { playQueueMac() } label: {
                        Label("Play Queue (\(macSelectedIDs.count))", systemImage: "play.fill")
                    }
                }
            }
            #endif
            #if os(iOS) || os(visionOS)
            ToolbarItem(placement: .topBarLeading) {
                Button(editMode == .active ? "Done" : "Select") {
                    if editMode == .active {
                        editMode = .inactive
                        selectedIDs = []
                        selectionOrder = []
                    } else {
                        editMode = .active
                    }
                }
            }
            if editMode == .active && !selectedIDs.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { playQueue() } label: {
                        Label("Play Queue (\(selectedIDs.count))", systemImage: "play.fill")
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
            #endif
        }
        .sheet(isPresented: $showingPaywall) {
            PaywallView().environment(storeKit)
        }
        .task {
            try? await Task.sleep(for: .milliseconds(600))
            offersWriteTip = ScriptWriter.isAvailable && TipState.scriptsCreated >= 1 && TipState.finishedReads >= 1
        }

        #if DEBUG
        // For App Store screenshots: `-ypShotDraft` opens Write Script with a sample draft.
        .onAppear {
            guard ProcessInfo.processInfo.arguments.contains("-ypShotDraft") else { return }
            // After launch settles: a sheet asked for during launch is dropped.
            Task {
                try? await Task.sleep(for: .seconds(1))
                showingDraft = true
            }
        }
        #endif
        .onChange(of: AppRouter.shared.wantsWriteScript, initial: true) { _, wants in
            guard wants else { return }
            AppRouter.shared.wantsWriteScript = false
            Task {
                // A sheet asked for while the app is still launching is dropped.
                try? await Task.sleep(for: .seconds(1))
                if !ScriptWriter.isAvailable { return }
                if canCreateScript { showingDraft = true } else { showingPaywall = true }
            }
        }
        .sheet(isPresented: $showingDraft) {
            DraftScriptView { script in
                #if os(macOS)
                selectedScript = script
                #else
                scriptToOpen = script
                #endif
            }
        }
        .sheet(item: $scriptForTags) { script in
            TagPickerSheet(script: script)
        }
        .sheet(isPresented: $showTagQueueOrderSheet) {
            TagQueueOrderSheet(tag: selectedTag ?? "", scripts: $tagQueueOrdered) {
                #if os(macOS)
                let scripts = tagQueueOrdered
                DispatchQueue.main.async {
                    FloatingTeleprompterManager.shared.showQueue(scripts: scripts)
                }
                #else
                pendingPlay = true
                #endif
            }
        }
        #if os(iOS) || os(visionOS)
        .onChange(of: showTagQueueOrderSheet) { _, isShowing in
            if !isShowing && pendingPlay {
                pendingPlay = false
                playTagQueue(scripts: tagQueueOrdered)
            }
        }
        #endif
        #if os(iOS) || os(visionOS)
        .navigationDestination(isPresented: $showingQueuePlayer) {
            TeleprompterView(queue: queueToPlay)
                .environment(storeKit)
        }
        .navigationDestination(item: $scriptToOpen) { script in
            EditorView(script: script)
                .environment(storeKit)
        }
        #endif
        .onChange(of: hasSeenOnboarding) { _, seen in
            if seen { openWelcomeScript() }
        }
        #if os(iOS) || os(visionOS)
        .onChange(of: AppRouter.shared.pending, initial: true) { _, _ in openRoutedScript() }
        #endif
        #if DEBUG && !os(macOS)
        // For App Store screenshots: launch with `-ypOpenFirstScript` to go straight to the player,
        // or `-ypOpenEditor` for the editor.
        .task {
            let arguments = ProcessInfo.processInfo.arguments
            guard arguments.contains("-ypOpenFirstScript") || arguments.contains("-ypOpenEditor") else { return }
            try? await Task.sleep(for: .milliseconds(800))
            guard let first = scripts.first else { return }
            if arguments.contains("-ypOpenEditor") {
                scriptToOpen = first
                return
            }
            queueToPlay = [first]
            TabBarAnimator.setHidden(true, animated: false)
            showingQueuePlayer = true
        }
        #endif
        .confirmationDialog(
            "Delete Script?",
            isPresented: $showDeleteConfirm,
            presenting: scriptToDelete
        ) { script in
            Button("Delete \"\(script.title)\"", role: .destructive) {
                delete(script)
            }
        } message: { script in
            Text("This will permanently delete \"\(script.title)\".")
        }
        #if os(iOS) || os(visionOS)
        .confirmationDialog(
            selectedIDs.count == 1
                ? String(localized: "Delete Script?")
                : String(localized: "Delete \(selectedIDs.count) Scripts?"),
            isPresented: $showDeleteSelectedConfirm
        ) {
            Button(selectedIDs.count == 1
                   ? String(localized: "Delete")
                   : String(localized: "Delete \(selectedIDs.count) Scripts"), role: .destructive) {
                deleteSelected()
            }
        } message: {
            Text("This will permanently delete the selected scripts.")
        }
        #endif
        .alert("New Script", isPresented: $showingNewScriptAlert) {
            TextField("Title", text: $newScriptTitle)
            Button("Create") { createScript(title: newScriptTitle) }
            Button("Cancel", role: .cancel) { newScriptTitle = "" }
        } message: {
            Text("Enter a title for your script.")
        }
        .alert("Rename Script", isPresented: $showRenameAlert) {
            TextField("Title", text: $renameTitle)
            Button("Save") { commitRename() }
            Button("Cancel", role: .cancel) {}
        }
    }

    // MARK: - Tag Filter Row

    private var tagFilterRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                tagPill(title: String(localized: "All"), isSelected: selectedTag == nil) { selectedTag = nil }
                ForEach(allTags, id: \.self) { tag in
                    tagPill(title: tag, isSelected: selectedTag == tag) {
                        selectedTag = (selectedTag == tag) ? nil : tag
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
        .mask(
            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0),
                    .init(color: .black, location: 0.06),
                    .init(color: .black, location: 0.94),
                    .init(color: .clear, location: 1)
                ],
                startPoint: .leading,
                endPoint: .trailing
            )
        )
        .listRowInsets(EdgeInsets())
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
    }

    private func tagPill(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.bold())
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(isSelected ? Color.accentColor : Color.secondary.opacity(0.15))
                .foregroundStyle(isSelected ? .white : .primary)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Empty State

    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "doc.text")
                .font(.system(size: 56))
                .foregroundStyle(.tertiary)
            Text("No Scripts")
                .font(.title2.bold())
            Text("Tap + to create your first script.")
                .foregroundStyle(.secondary)
            Button("Create Script", action: requestCreateScript)
                .buttonStyle(.borderedProminent)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - List

    private var listContent: some View {
        #if os(iOS) || os(visionOS)
        List(selection: $selectedIDs) {
            // Before iOS 26 a tip can't point at a toolbar button, so it sits in the list.
            if !Self.tipsPointAtToolbar {
                TipView(newScriptTip, action: newScriptTipAction)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                    .listRowSeparator(.hidden)
            }
            listRows
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(.compact)
        #if os(iOS)
        .onAppear { removeEmptyUntitledScripts() }
        // From iOS 26 the toolbar tips point at their buttons: New Script at +, Write Script at
        // the sparkles. Not while onboarding covers the list, nor while selecting, when the
        // buttons aren't there.
        .background {
            if Self.tipsPointAtToolbar {
                ZStack {
                    BarItemTip(tip: newScriptTip, itemTitle: String(localized: "New Script"),
                               isEnabled: hasSeenOnboarding && editMode != .active, action: newScriptTipAction)
                    if ScriptWriter.isAvailable {
                        BarItemTip(tip: writeScriptTip, itemTitle: String(localized: "Write with Apple Intelligence"),
                                   isEnabled: offersWriteTip && hasSeenOnboarding && editMode != .active,
                                   action: writeScriptTipAction)
                    }
                }
                .frame(width: 0, height: 0)
            }
        }
        #endif
        .navigationDestination(for: Script.self) { script in
            EditorView(script: script)
                .environment(storeKit)
        }
        .environment(\.editMode, $editMode)
        .onChange(of: selectedIDs) { oldIDs, newIDs in
            let added = newIDs.subtracting(oldIDs)
            for id in added where !selectionOrder.contains(id) {
                selectionOrder.append(id)
            }
            selectionOrder.removeAll { !newIDs.contains($0) }
        }
        #else
        List(selection: $macSelectedIDs) {
            listRows
        }
        .onAppear { removeEmptyUntitledScripts() }
        // Moving on from a new script left empty.
        .onChange(of: selectedScript?.id) { oldID, _ in
            if oldID != nil { removeEmptyUntitledScripts() }
        }
        .onChange(of: macSelectedIDs) { oldIDs, newIDs in
            if newIDs.count == 1, let id = newIDs.first,
               let script = scripts.first(where: { $0.id == id }) {
                selectedScript = script
                macSelectionOrder = [id]
            } else if newIDs.isEmpty {
                selectedScript = nil
                macSelectionOrder = []
            } else {
                selectedScript = nil
                let added = newIDs.subtracting(oldIDs)
                for id in added where !macSelectionOrder.contains(id) {
                    macSelectionOrder.append(id)
                }
                macSelectionOrder.removeAll { !newIDs.contains($0) }
            }
        }
        #endif
    }

    /// The running free trial, when its checklist should head the list: not once hidden, and
    /// not while searching, filtering or selecting.
    private var checklistTrial: DateInterval? {
        guard let trial = storeKit.trialPeriod, trial.end > .now,
              hasSeenOnboarding, !trialChecklistHidden,
              searchText.isEmpty, selectedTag == nil else { return nil }
        #if os(iOS) || os(visionOS)
        if editMode == .active { return nil }
        #endif
        return trial
    }

    @ViewBuilder
    private var listRows: some View {
        if let trial = checklistTrial {
            Section {
                TrialChecklistCard(trial: trial) {
                    withAnimation { trialChecklistHidden = true }
                }
                #if os(macOS)
                .padding(10)
                .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 10))
                #endif
            }
        }
        if !allTags.isEmpty {
            Section {
                tagFilterRow
            }
        }
        ForEach(filtered) { script in
            rowView(for: script)
                .contextMenu {
                    Button {
                        renameTitle = script.title
                        scriptToRename = script
                        showRenameAlert = true
                    } label: {
                        Label("Rename", systemImage: "pencil")
                    }
                    Button {
                        duplicateScript(script)
                    } label: {
                        Label("Duplicate", systemImage: "doc.on.doc")
                    }
                    Button {
                        scriptForTags = script
                    } label: {
                        Label("Tags", systemImage: "tag")
                    }
                    Divider()
                    Button(role: .destructive) {
                        scriptToDelete = script
                        showDeleteConfirm = true
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                }
                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                    Button(role: .destructive) {
                        scriptToDelete = script
                        showDeleteConfirm = true
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                }
                .swipeActions(edge: .leading, allowsFullSwipe: false) {
                    Button {
                        renameTitle = script.title
                        scriptToRename = script
                        showRenameAlert = true
                    } label: {
                        Label("Rename", systemImage: "pencil")
                    }
                    .tint(.blue)
                    Button {
                        duplicateScript(script)
                    } label: {
                        Label("Duplicate", systemImage: "doc.on.doc")
                    }
                    .tint(.orange)
                }
        }
        if filtered.isEmpty && (!searchText.isEmpty || selectedTag != nil) {
            Section {
                HStack {
                    Spacer()
                    VStack(spacing: 10) {
                        Image(systemName: searchText.isEmpty ? "tag.slash" : "magnifyingglass")
                            .font(.title2)
                            .foregroundStyle(.tertiary)
                        Text(emptyFilterMessage)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.vertical, 24)
                    Spacer()
                }
                .listRowBackground(Color.clear)
            }
        }
    }

    @ViewBuilder
    private func rowView(for script: Script) -> some View {
        #if os(macOS)
        let isQueueing = macSelectedIDs.count > 1
        let queuePosition = isQueueing ? macSelectionOrder.firstIndex(of: script.id).map { $0 + 1 } : nil
        ScriptRowView(script: script, selectedScript: selectedScript, queuePosition: queuePosition, isSelectMode: isQueueing)
        #else
        let queuePosition = selectionOrder.firstIndex(of: script.id).map { $0 + 1 }
        NavigationLink(value: script) {
            ScriptRowView(script: script, queuePosition: queuePosition, isSelectMode: editMode == .active)
        }
        #endif
    }

    // MARK: - Actions

    /// After the tour, go straight to the sample script: the player on iPhone, ready to press play.
    private func openWelcomeScript() {
        guard let welcome = scripts.first(where: { $0.id == AppConstants.welcomeScriptID }) else { return }
        #if os(macOS)
        macSelectedIDs = [welcome.id]
        selectedScript = welcome
        #else
        Task { @MainActor in
            // The tour's cover has to finish closing first.
            try? await Task.sleep(for: .milliseconds(450))
            queueToPlay = [welcome]
            #if os(iOS)
            TabBarAnimator.setHidden(true, animated: true)
            #endif
            showingQueuePlayer = true
        }
        #endif
    }

    #if os(iOS) || os(visionOS)
    /// A Shortcut, Siri or Spotlight asked for a script: open it in the editor or start reading.
    private func openRoutedScript() {
        guard AppRouter.shared.pending != nil, let destination = AppRouter.shared.take() else { return }
        let id: UUID
        switch destination {
        case .editor(let scriptID), .teleprompter(let scriptID): id = scriptID
        }
        guard let script = scripts.first(where: { $0.id == id }) ?? AppDataStore.script(id: id) else { return }
        // Back to the list first, so the new screen isn't stacked on whatever was open.
        showingQueuePlayer = false
        scriptToOpen = nil
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(350))
            switch destination {
            case .editor:
                scriptToOpen = script
            case .teleprompter:
                queueToPlay = [script]
                showingQueuePlayer = true
            }
        }
    }
    #endif

    /// The New Script tip's Create Script button. The page opens once the popover has closed:
    /// pushed while it's still closing, the page's bar keeps showing the script's name.
    private func newScriptTipAction(_ action: Tips.Action) {
        newScriptTip.invalidate(reason: .actionPerformed)
        Task {
            try? await Task.sleep(for: .milliseconds(650))
            requestCreateScript()
        }
    }

    /// The Write Script tip's Write a Draft button, once the popover has closed.
    private func writeScriptTipAction(_ action: Tips.Action) {
        writeScriptTip.done()
        Task {
            try? await Task.sleep(for: .milliseconds(650))
            if canCreateScript { showingDraft = true } else { showingPaywall = true }
        }
    }

    #if os(iOS) || os(macOS)
    /// A new script left without a title or a word: + opens a page straight away, so leaving
    /// it shouldn't leave an empty "Untitled Script" behind. A moment later, once the editor's
    /// own save has run, and never the script that's open.
    private func removeEmptyUntitledScripts() {
        Task {
            try? await Task.sleep(for: .milliseconds(1500))
            let empty = scripts.filter {
                $0.id != openScriptID
                    && $0.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    && Self.isDefaultTitle($0.title)
            }
            guard !empty.isEmpty else { return }
            empty.forEach(modelContext.delete)
            try? modelContext.save()
        }
    }

    private var openScriptID: UUID? {
        #if os(macOS)
        selectedScript?.id
        #else
        nil
        #endif
    }

    private static func isDefaultTitle(_ title: String) -> Bool {
        title == "Untitled Script" || title == String(localized: "Untitled Script")
    }
    #endif

    private func requestCreateScript() {
        newScriptTip.invalidate(reason: .actionPerformed)
        guard canCreateScript else {
            showingPaywall = true
            return
        }
        #if os(iOS) || os(macOS)
        // The title is typed at the top of the new page, which opens with the cursor there.
        createScript(title: "")
        #else
        newScriptTitle = ""
        showingNewScriptAlert = true
        #endif
    }

    private func createScript(title: String) {
        let trimmed = title.trimmingCharacters(in: .whitespaces)
        let script = Script(title: trimmed.isEmpty ? "Untitled Script" : trimmed)
        var customization = ReadingPreferences.newScriptStyle ?? TextCustomization()
        if ReadingPreferences.newScriptStyle == nil, let settings = settingsArray.first {
            customization.fontSize = settings.defaultFontSize
            customization.scrollSpeed = settings.defaultScrollSpeed
        }
        script.customization = customization
        modelContext.insert(script)
        try? modelContext.save()
        newScriptTitle = ""
        #if os(macOS)
        selectedScript = script
        #else
        scriptToOpen = script
        #endif
    }

    private func commitRename() {
        guard let script = scriptToRename else { return }
        let trimmed = renameTitle.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        script.title = trimmed
        try? modelContext.save()
        scriptToRename = nil
    }

    private func duplicateScript(_ script: Script) {
        guard canCreateScript else {
            showingPaywall = true
            return
        }
        let copy = Script(title: script.title + " Copy", content: script.content)
        copy.customizationData = script.customizationData
        modelContext.insert(copy)
        try? modelContext.save()
    }

    private func delete(_ script: Script) {
        #if os(macOS)
        if selectedScript?.id == script.id { selectedScript = nil }
        macSelectedIDs.remove(script.id)
        #endif
        ScriptIndex.remove([script.id])
        modelContext.delete(script)
        try? modelContext.save()
    }

    private func playTagQueue(scripts: [Script]) {
        guard !scripts.isEmpty else { return }
        #if os(macOS)
        FloatingTeleprompterManager.shared.showQueue(scripts: scripts, storeKit: storeKit)
        #else
        queueToPlay = scripts
        editMode = .inactive
        selectedIDs = []
        selectionOrder = []
        #if os(iOS)
        TabBarAnimator.setHidden(true, animated: true)
        #endif
        showingQueuePlayer = true
        #endif
    }

    #if os(macOS)
    private func playQueueMac() {
        let ordered = macSelectionOrder.compactMap { id in filtered.first { $0.id == id } }
        guard !ordered.isEmpty else { return }
        FloatingTeleprompterManager.shared.showQueue(scripts: ordered, storeKit: storeKit)
        macSelectedIDs = []
        macSelectionOrder = []
    }
    #endif

    #if os(iOS) || os(visionOS)
    private func playQueue() {
        let ordered = selectionOrder.compactMap { id in filtered.first { $0.id == id } }
        guard !ordered.isEmpty else { return }
        queueToPlay = ordered
        editMode = .inactive
        selectedIDs = []
        selectionOrder = []
        #if os(iOS)
        TabBarAnimator.setHidden(true, animated: true)
        #endif
        showingQueuePlayer = true
    }

    private func deleteSelected() {
        let toDelete = scripts.filter { selectedIDs.contains($0.id) }
        for script in toDelete { delete(script) }
        editMode = .inactive
        selectedIDs = []
        selectionOrder = []
    }
    #endif
}

// MARK: - Tag Queue Order Sheet

struct TagQueueOrderSheet: View {
    let tag: String
    @Binding var scripts: [Script]
    let onPlay: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        #if os(macOS)
        VStack(spacing: 0) {
            HStack {
                Text("Play \"\(tag)\"")
                    .font(.headline)
                Spacer()
                Button("Cancel") { dismiss() }
                Button("Play") {
                    onPlay()
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
            }
            .padding()
            Divider()
            orderList
        }
        .frame(minWidth: 320, minHeight: 300)
        #else
        NavigationStack {
            orderList
                .navigationTitle("Play \"\(tag)\"")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { dismiss() }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Play") {
                            onPlay()
                            dismiss()
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
        }
        #endif
    }

    private var orderList: some View {
        List {
            ForEach(Array(scripts.enumerated()), id: \.element.id) { index, script in
                HStack(spacing: 12) {
                    Text("\(index + 1)")
                        .font(.caption.monospacedDigit().bold())
                        .foregroundStyle(.secondary)
                        .frame(width: 20, alignment: .trailing)
                    Text(script.title.isEmpty ? String(localized: "Untitled") : script.title)
                        .lineLimit(1)
                }
            }
            .onMove { source, destination in
                scripts.move(fromOffsets: source, toOffset: destination)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        #if os(iOS) || os(visionOS)
        .environment(\.editMode, .constant(.active))
        #endif
    }
}

// MARK: - Tag Picker Sheet

struct TagPickerSheet: View {
    @Bindable var script: Script
    @Query private var allScripts: [Script]
    @Query private var settingsArray: [AppSettings]
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var newTagText = ""

    private var allTags: [String] {
        let scriptTags = Set(allScripts.flatMap { $0.tags })
        let definedTags = Set(settingsArray.first?.definedTags ?? [])
        return Array(scriptTags.union(definedTags)).sorted()
    }

    var body: some View {
        #if os(macOS)
        VStack(spacing: 0) {
            HStack {
                Text("Manage Tags")
                    .font(.headline)
                Spacer()
                Button("Done") { dismiss() }
                    .buttonStyle(.borderedProminent)
            }
            .padding()
            Divider()
            tagList
        }
        .frame(minWidth: 300, minHeight: 300)
        #else
        NavigationStack {
            tagList
                .navigationTitle("Manage Tags")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { dismiss() }
                    }
                }
        }
        #endif
    }

    private var tagList: some View {
        List {
            Section {
                HStack {
                    TextField("New tag", text: $newTagText)
                    Button("Add") { addTag() }
                        .disabled(newTagText.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            if !allTags.isEmpty {
                Section("All Tags") {
                    ForEach(allTags, id: \.self) { tag in
                        Button { toggleTag(tag) } label: {
                            HStack {
                                Text(tag)
                                    .foregroundStyle(.primary)
                                Spacer()
                                if script.tags.contains(tag) {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(Color.accentColor)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private func toggleTag(_ tag: String) {
        var tags = script.tags
        if tags.contains(tag) {
            tags.removeAll { $0 == tag }
        } else {
            tags.append(tag)
        }
        script.tags = tags
        try? modelContext.save()
    }

    private func addTag() {
        let trimmed = newTagText.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        toggleTag(trimmed)
        newTagText = ""
    }
}

// MARK: - Global Tag Manager

struct GlobalTagManagerView: View {
    @Query private var scripts: [Script]
    @Query private var settingsArray: [AppSettings]
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var tagToRename: String? = nil
    @State private var renameText = ""
    @State private var showRenameAlert = false
    @State private var newTagText = ""

    private var allTags: [String] {
        let scriptTags = Set(scripts.flatMap { $0.tags })
        let definedTags = Set(settingsArray.first?.definedTags ?? [])
        return Array(scriptTags.union(definedTags)).sorted()
    }

    private func scriptCount(for tag: String) -> Int {
        scripts.filter { $0.tags.contains(tag) }.count
    }

    var body: some View {
        #if os(macOS)
        VStack(spacing: 0) {
            HStack {
                Text("Manage Tags").font(.headline)
                Spacer()
                Button("Done") { dismiss() }.buttonStyle(.borderedProminent)
            }
            .padding()
            Divider()
            tagList
        }
        .frame(minWidth: 300, minHeight: 300)
        .alert("Rename Tag", isPresented: $showRenameAlert) {
            TextField("Tag name", text: $renameText)
            Button("Save") { commitRename() }
            Button("Cancel", role: .cancel) {}
        }
        #else
        tagList
            .navigationTitle("Manage Tags")
            .alert("Rename Tag", isPresented: $showRenameAlert) {
                TextField("Tag name", text: $renameText)
                Button("Save") { commitRename() }
                Button("Cancel", role: .cancel) {}
            }
        #endif
    }

    private var tagList: some View {
        List {
            Section {
                HStack {
                    TextField("New tag", text: $newTagText)
                    Button("Add") { createTag(newTagText) }
                        .disabled(newTagText.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            if !allTags.isEmpty {
                Section("Tags") {
                    ForEach(allTags, id: \.self) { tag in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(tag)
                                let count = scriptCount(for: tag)
                                Text(count == 1 ? "1 script" : "\(count) scripts")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                        }
                        .contextMenu {
                            Button {
                                tagToRename = tag
                                renameText = tag
                                showRenameAlert = true
                            } label: {
                                Label("Rename", systemImage: "pencil")
                            }
                            Button(role: .destructive) { deleteTag(tag) } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) { deleteTag(tag) } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                        .swipeActions(edge: .leading, allowsFullSwipe: false) {
                            Button {
                                tagToRename = tag
                                renameText = tag
                                showRenameAlert = true
                            } label: {
                                Label("Rename", systemImage: "pencil")
                            }
                            .tint(.blue)
                        }
                    }
                }
            }
        }
    }

    private func createTag(_ name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, !allTags.contains(trimmed) else { return }
        guard let settings = settingsArray.first else { return }
        var tags = settings.definedTags
        tags.append(trimmed)
        settings.definedTags = tags
        try? modelContext.save()
        newTagText = ""
    }

    private func deleteTag(_ tag: String) {
        for script in scripts where script.tags.contains(tag) {
            script.tags = script.tags.filter { $0 != tag }
        }
        if let settings = settingsArray.first {
            settings.definedTags = settings.definedTags.filter { $0 != tag }
        }
        try? modelContext.save()
    }

    private func commitRename() {
        guard let old = tagToRename else { return }
        let new = renameText.trimmingCharacters(in: .whitespaces)
        guard !new.isEmpty, new != old else { return }
        for script in scripts where script.tags.contains(old) {
            var tags = script.tags
            if let idx = tags.firstIndex(of: old) {
                tags[idx] = new
            }
            script.tags = tags
        }
        if let settings = settingsArray.first {
            var tags = settings.definedTags
            if let idx = tags.firstIndex(of: old) {
                tags[idx] = new
            }
            settings.definedTags = tags
        }
        try? modelContext.save()
        tagToRename = nil
    }
}

// MARK: - Script Row

struct ScriptRowView: View {
    @Environment(\.modelContext) private var modelContext
    @Bindable var script: Script

    var selectedScript: Script? = nil
    var queuePosition: Int? = nil
    var isSelectMode: Bool = false

    private var wordCount: Int {
        script.content.components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }.count
    }

    private var readTimeMinutes: Int {
        max(1, Int((Double(wordCount) / 130.0).rounded(.up)))
    }

    var body: some View {
        HStack(spacing: 6) {
            VStack(alignment: .leading, spacing: 4) {
                Text(script.title.isEmpty ? String(localized: "Untitled") : script.title)
                    .font(.headline)
                    .lineLimit(1)

                if !script.content.isEmpty {
                    HStack(spacing: 4) {
                        Text("\(wordCount) words")
                        Text("·")
                        Text("~\(readTimeMinutes) min")
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }

                if !script.tags.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 4) {
                            ForEach(script.tags, id: \.self) { tag in
                                Text(tag)
                                    .font(.caption2)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Color.accentColor.opacity(0.15))
                                    .foregroundStyle(Color.accentColor)
                                    .clipShape(Capsule())
                            }
                        }
                    }
                    .allowsHitTesting(false)
                }

                Text(script.modifiedAt.shortFormatted)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }

            Spacer()

            Group {
                if isSelectMode, let pos = queuePosition {
                    ZStack {
                        Circle()
                            .fill(Color.accentColor)
                            .frame(width: 22, height: 22)
                        Text("\(pos)")
                            .font(.caption2.bold())
                            .foregroundStyle(.white)
                    }
                    .transition(.scale.combined(with: .opacity))
                }
            }
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: queuePosition)

            if !isSelectMode {
                Button {
                    script.isFavorite.toggle()
                    try? modelContext.save()
                } label: {
                    Image(systemName: script.isFavorite ? "heart.fill" : "heart")
                        .foregroundStyle(script.isFavorite ? Color.red : Color.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(script.isFavorite ? "Unfavorite" : "Favorite")
            }
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 12)
        .overlay(alignment: .bottom) {
            if script.lastProgress > 0 && script.lastProgress < 1 {
                GeometryReader { geo in
                    Capsule()
                        .fill(Color.accentColor.opacity(0.45))
                        .frame(width: geo.size.width * CGFloat(script.lastProgress), height: 2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(height: 2)
                .padding(.horizontal, 12)
            }
        }
    }
}

#if !os(iOS)
/// A tip on a toolbar button on the Mac. (On iPhone and iPad, `BarItemTip`.)
private struct ToolbarTipAnchor: ViewModifier {
    let tip: (any Tip)?
    let action: @MainActor @Sendable (Tips.Action) -> Void

    func body(content: Content) -> some View {
        content.ypPopoverTip(tip, arrowEdge: .top, action: action)
    }
}
#endif
