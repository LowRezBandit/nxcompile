import AppKit
import SwiftUI

struct LogPaneView: View {
    @Bindable var manager: BuildManager
    @Binding var showCombinedLog: Bool

    @AppStorage("logFontSize") private var logFontSize: Double = 11.5
    @AppStorage("logWrapLines") private var logWrapLines = true
    @Environment(\.openWindow) private var openWindow

    @State private var logController = LogViewerController()
    @State private var showIssuesOnly = false
    @State private var copiedLog = false
    @State private var copyResetTask: Task<Void, Never>?
    @State private var showClearLogsConfirm = false
    @State private var dismissedFailureKeys: Set<String> = []
    @State private var expandedFailureKeys: Set<String> = []
    @FocusState private var isSearchFocused: Bool

    private static let minFontSize: Double = 9.0
    private static let maxFontSize: Double = 20.0

    private var inspectedLogGame: GameEntry? {
        let targetID = manager.inspectedLogGameID ?? manager.selectedGameID
        guard let targetID else { return nil }
        return manager.games.first(where: { $0.id == targetID })
    }

    private var displayedLog: String {
        if showCombinedLog {
            return manager.globalLog
        }
        if let game = inspectedLogGame {
            if game.log.isEmpty,
               let queueItem = manager.queueItem(for: game.id),
               queueItem.status == .queued
            {
                return "\(manager.effectiveAppName(for: game)) in queue waiting to be built\n"
            }
            return game.log
        }
        return ""
    }

    private var issueCount: Int {
        LogFormatter.countIssues(in: displayedLog)
    }

    private var failedBannerTargets: [(game: GameEntry, exitCode: Int32)] {
        if !showCombinedLog {
            if let game = inspectedLogGame,
               let exitCode = failedExitCode(for: game),
               !game.log.isEmpty
            {
                return [(game, exitCode)]
            }
            return []
        }

        var targets: [(game: GameEntry, exitCode: Int32)] = []
        var seenIDs: Set<String> = []
        for item in manager.queueItems {
            guard seenIDs.insert(item.id).inserted,
                  let game = manager.games.first(where: { $0.id == item.id }),
                  let exitCode = failedExitCode(for: game),
                  !game.log.isEmpty
            else {
                continue
            }
            targets.append((game, exitCode))
        }
        return targets
    }

    private func failedExitCode(for game: GameEntry) -> Int32? {
        if case let .failed(exitCode) = game.status {
            return exitCode
        }
        if let item = manager.queueItem(for: game.id),
           case let .failed(exitCode) = item.status
        {
            return exitCode
        }
        return nil
    }

    var body: some View {
        VStack(spacing: 0) {
            PanelHeader(title: "Build Log", systemImage: "terminal") {
                if manager.isBuilding {
                    activeBuildBadge
                } else if !showCombinedLog, let game = inspectedLogGame {
                    Text(manager.effectiveAppName(for: game))
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .capsuleBadge(tint: .secondary, size: .regular)
                        .help("Showing log for \(manager.effectiveAppName(for: game))")
                }
            }

            Divider()

            logToolbar
                .panelToolbarStyle(hasBackground: true)

            if logController.isSearchVisible {
                Divider()
                logSearchBar
            }

            Divider()

            ForEach(failedBannerTargets, id: \.game.id) { target in
                let failureKey = "\(target.game.id):\(target.game.log.count)"
                if !dismissedFailureKeys.contains(failureKey) {
                    let diagnosis = BuildFailureDiagnoser.diagnose(log: target.game.log, exitCode: target.exitCode)
                    failureSummaryBanner(diagnosis: diagnosis, game: target.game, failureKey: failureKey)
                    Divider()
                }
            }

            ZStack {
                LogTextView(
                    text: displayedLog,
                    sourceKey: showCombinedLog ? "__combined__" : (inspectedLogGame?.id ?? "__combined__"),
                    revision: manager.logRevision,
                    autoScroll: manager.autoScroll,
                    fontSize: CGFloat(logFontSize),
                    wrapLines: logWrapLines,
                    filterIssuesOnly: showIssuesOnly,
                    controller: logController
                )

                if displayedLog.isEmpty {
                    ContentUnavailableView {
                        Label("No Build Output", systemImage: "terminal")
                    } description: {
                        if showCombinedLog {
                            Text("Start a build to stream session output here.")
                        } else if let game = inspectedLogGame {
                            Text("No build output for \(manager.effectiveAppName(for: game)) yet.")
                        } else {
                            Text("Select a game or start a build to view its log.")
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(DesignSurface.panelContent)
                } else if showIssuesOnly, issueCount == 0 {
                    ContentUnavailableView {
                        Label("No Errors or Warnings", systemImage: "checkmark.circle")
                    } description: {
                        Text("No errors or warnings were found in the current log.")
                    } actions: {
                        Button("Show All Output") {
                            showIssuesOnly = false
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(DesignSurface.panelContent)
                }
            }
        }
        .frame(minHeight: 220)
        .onChange(of: manager.selectedGameID) { _, newValue in
            if newValue != nil {
                showCombinedLog = false
            }
        }
        .confirmationDialog(
            "Clear all build logs?",
            isPresented: $showClearLogsConfirm,
            titleVisibility: .visible
        ) {
            Button("Clear Logs", role: .destructive) {
                manager.clearLogs()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes captured build output for the current session.")
        }
    }

    private var logToolbar: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: DesignSpacing.sm) {
                logScopePicker
                Spacer(minLength: DesignSpacing.xs)
                logActionButtons
            }

            VStack(alignment: .leading, spacing: 6) {
                logScopePicker
                HStack(spacing: DesignSpacing.sm) {
                    logActionButtons
                    Spacer(minLength: 0)
                }
            }
        }
    }

    private var logScopePicker: some View {
        Picker("", selection: $showCombinedLog) {
            Text("Game Log").tag(false)
            Text("Session Log").tag(true)
        }
        .labelsHidden()
        .pickerStyle(.segmented)
        .controlSize(.small)
        .fixedSize()
        .accessibilityLabel("Log output scope")
    }

    private var logActionButtons: some View {
        HStack(spacing: DesignSpacing.sm) {
            HStack(spacing: DesignSpacing.xs) {
                Toggle(isOn: Binding(
                    get: { manager.followActiveBuild },
                    set: { manager.setFollowActiveBuild($0) }
                )) {
                    Image(systemName: manager.followActiveBuild ? "dot.radiowaves.left.and.right" : "pause.circle")
                        .frame(width: 14, height: 14)
                }
                .toggleStyle(.button)
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(showCombinedLog)
                .help(
                    showCombinedLog
                        ? "Unavailable in Session Log (all builds stream here)"
                        : (manager.followActiveBuild ? "Following active build log" : "Log pinned to selection (click to follow active build)")
                )
                .accessibilityLabel("Follow active build")
                .accessibilityValue(manager.followActiveBuild ? "On" : "Off")

                Toggle(isOn: $manager.autoScroll) {
                    Image(systemName: manager.autoScroll ? "arrow.down.circle.fill" : "arrow.down.circle")
                        .frame(width: 14, height: 14)
                }
                .toggleStyle(.button)
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help(manager.autoScroll ? "Auto-scroll on" : "Auto-scroll off")
                .accessibilityLabel("Auto-scroll log")
                .accessibilityValue(manager.autoScroll ? "On" : "Off")

                Button {
                    logController.isSearchVisible = true
                    isSearchFocused = true
                } label: {
                    Image(systemName: "magnifyingglass")
                        .frame(width: 14, height: 14)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .keyboardShortcut("f", modifiers: .command)
                .help("Search log (⌘F)")
                .accessibilityLabel("Search log")

                Button {
                    logController.jumpToNextError()
                } label: {
                    Image(systemName: "exclamationmark.triangle")
                        .frame(width: 14, height: 14)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(displayedLog.isEmpty)
                .keyboardShortcut("e", modifiers: .command)
                .help("Jump to next error (⌘E)")
                .accessibilityLabel("Jump to next error")

                Toggle(isOn: $showIssuesOnly) {
                    HStack(spacing: DesignSpacing.xs) {
                        Image(systemName: "line.3.horizontal.decrease.circle")
                            .frame(width: 14, height: 14)
                        if issueCount > 0 {
                            Text("\(issueCount)")
                                .font(.caption2.weight(.semibold).monospacedDigit())
                        }
                    }
                }
                .toggleStyle(.button)
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(displayedLog.isEmpty)
                .keyboardShortcut("e", modifiers: [.command, .shift])
                .help(showIssuesOnly ? "Showing errors & warnings only (⇧⌘E)" : "Filter to errors & warnings (⇧⌘E)")
                .accessibilityLabel("Filter errors and warnings")
                .accessibilityValue(showIssuesOnly ? "On, \(issueCount) issues" : "Off, \(issueCount) issues")
            }
            .fixedSize()

            Divider()
                .frame(height: 14)

            HStack(spacing: DesignSpacing.xs) {
                Menu {
                    Toggle("Wrap Lines", isOn: $logWrapLines)

                    Divider()

                    Button {
                        logFontSize = min(Self.maxFontSize, logFontSize + 1.0)
                    } label: {
                        Label("Increase Font Size", systemImage: "textformat.size.larger")
                    }
                    .disabled(logFontSize >= Self.maxFontSize)
                    .keyboardShortcut("=", modifiers: .command)

                    Button {
                        logFontSize = max(Self.minFontSize, logFontSize - 1.0)
                    } label: {
                        Label("Decrease Font Size", systemImage: "textformat.size.smaller")
                    }
                    .disabled(logFontSize <= Self.minFontSize)
                    .keyboardShortcut("-", modifiers: .command)

                    Button("Reset Font Size") {
                        logFontSize = 11.5
                    }
                    .disabled(logFontSize == 11.5)
                    .keyboardShortcut("0", modifiers: .command)
                } label: {
                    Image(systemName: "textformat.size")
                        .frame(width: 14, height: 14)
                }
                .menuStyle(.borderedButton)
                .controlSize(.small)
                .help("Log display options (Wrap Lines, Font Size)")
                .accessibilityLabel("Log display options")
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(LogFormatter.stripANSI(displayedLog), forType: .string)
                    copiedLog = true
                    copyResetTask?.cancel()
                    copyResetTask = Task { @MainActor in
                        try? await Task.sleep(nanoseconds: 1_200_000_000)
                        guard !Task.isCancelled else { return }
                        copiedLog = false
                    }
                } label: {
                    Image(systemName: copiedLog ? "checkmark" : "doc.on.doc")
                        .frame(width: 14, height: 14)
                        .foregroundStyle(copiedLog ? .green : .primary)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(displayedLog.isEmpty)
                .help("Copy full log")
                .accessibilityLabel(copiedLog ? "Log copied" : "Copy full log")

                Button {
                    let baseName = showCombinedLog ? "NXNative-Combined" : (inspectedLogGame?.name ?? "NXNative")
                    logController.saveLog(LogFormatter.stripANSI(displayedLog), defaultName: baseName)
                } label: {
                    Image(systemName: "square.and.arrow.down")
                        .frame(width: 14, height: 14)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(displayedLog.isEmpty)
                .help("Save log to file…")
                .accessibilityLabel("Save log to file")

                Button(role: .destructive) {
                    showClearLogsConfirm = true
                } label: {
                    Text("Clear")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(displayedLog.isEmpty)
                .keyboardShortcut("k", modifiers: .command)
                .help("Clear logs (⌘K)")
                .accessibilityLabel("Clear build logs")
            }
            .fixedSize()
        }
    }

    private var activeBuildBadge: some View {
        HStack(spacing: DesignSpacing.xs) {
            ProgressView()
                .controlSize(.small)
            Text("\(min(manager.completedCount + 1, manager.totalCount))/\(manager.totalCount) \(manager.currentBuildName)")
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.tail)
        }
    }

    private var logSearchBar: some View {
        HStack(spacing: DesignSpacing.sm) {
            Image(systemName: "magnifyingglass")
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)

            TextField("Search log…", text: $logController.searchQuery)
                .textFieldStyle(.plain)
                .font(.callout)
                .focused($isSearchFocused)
                .onSubmit {
                    logController.nextMatch()
                }

            if !logController.searchQuery.isEmpty {
                Text(logController.matchRanges.isEmpty ? "No matches" : "\(logController.currentMatchIndex + 1) of \(logController.matchRanges.count)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .fixedSize()
            }

            Button {
                logController.previousMatch()
            } label: {
                Image(systemName: "chevron.up")
                    .font(.caption)
            }
            .buttonStyle(.borderless)
            .disabled(logController.matchRanges.isEmpty)
            .help("Previous match")
            .accessibilityLabel("Previous match")

            Button {
                logController.nextMatch()
            } label: {
                Image(systemName: "chevron.down")
                    .font(.caption)
            }
            .buttonStyle(.borderless)
            .disabled(logController.matchRanges.isEmpty)
            .help("Next match")
            .accessibilityLabel("Next match")

            Button {
                logController.isSearchVisible = false
                logController.searchQuery = ""
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.borderless)
            .keyboardShortcut(.escape, modifiers: [])
            .help("Close search")
            .accessibilityLabel("Close log search")
        }
        .panelToolbarStyle(hasBackground: true)
    }

    private func failureSummaryBanner(diagnosis: FailureDiagnosis, game: GameEntry, failureKey: String) -> some View {
        HStack(alignment: .top, spacing: DesignSpacing.sm) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.callout)
                .foregroundStyle(.red)
                .padding(.top, 2)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(showCombinedLog ? "\(manager.effectiveAppName(for: game)) — \(diagnosis.title)" : diagnosis.title)
                    .font(.callout.weight(.semibold))
                Text(diagnosis.summary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if let detailLine = diagnosis.detailLine {
                    Text(detailLine)
                        .font(.caption2.monospaced())
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .textSelection(.enabled)
                        .padding(.top, 2)
                }

                if !diagnosis.steps.isEmpty {
                    let isExpanded = expandedFailureKeys.contains(failureKey)
                    Button {
                        withAnimation(.easeInOut(duration: 0.15)) {
                            if isExpanded {
                                expandedFailureKeys.remove(failureKey)
                            } else {
                                expandedFailureKeys.insert(failureKey)
                            }
                        }
                    } label: {
                        HStack(spacing: DesignSpacing.xs) {
                            Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                                .font(.caption2.weight(.semibold))
                            Text("Troubleshooting steps (\(diagnosis.steps.count))")
                                .font(.caption.weight(.medium))
                        }
                        .foregroundStyle(.primary)
                    }
                    .buttonStyle(.plain)
                    .padding(.top, DesignSpacing.xs)
                    .accessibilityLabel(isExpanded ? "Hide troubleshooting steps" : "Show troubleshooting steps")

                    if isExpanded {
                        VStack(alignment: .leading, spacing: 3) {
                            ForEach(Array(diagnosis.steps.enumerated()), id: \.offset) { idx, step in
                                Text("\(idx + 1). \(step)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .padding(.top, 2)
                    }
                }
            }

            Spacer(minLength: DesignSpacing.sm)

            HStack(spacing: DesignSpacing.xs) {
                if diagnosis.title == "Source File Access Failed" {
                    Button {
                        manager.revealInFinder(game.folderURL)
                    } label: {
                        Image(systemName: "folder")
                            .font(.caption)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .help("Reveal source folder in Finder")
                    .accessibilityLabel("Reveal source folder in Finder")
                }

                Button {
                    performRecoveryAction(diagnosis.action, for: game)
                } label: {
                    Label(diagnosis.action.buttonTitle, systemImage: diagnosis.action.systemImage)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                if diagnosis.action != .jumpToError {
                    Button {
                        logController.jumpToNextError()
                    } label: {
                        Image(systemName: "exclamationmark.magnifyingglass")
                            .font(.caption)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .help("Jump to error in log (⌘E)")
                    .accessibilityLabel("Jump to error in log")
                }

                Button {
                    dismissedFailureKeys.insert(failureKey)
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.borderless)
                .help("Dismiss failure summary")
                .accessibilityLabel("Dismiss failure summary")
            }
            .fixedSize()
        }
        .padding(.horizontal, DesignSpacing.md)
        .padding(.vertical, DesignSpacing.sm)
        .background(Color.red.opacity(0.08))
    }

    private func performRecoveryAction(_ action: FailureRecoveryAction, for game: GameEntry) {
        switch action {
        case .openBuildToolsSettings:
            manager.requestedSettingsTab = "buildTools"
            openWindow(id: "settings")
        case .openHealthCheck:
            manager.requestedSettingsTab = "healthCheck"
            openWindow(id: "settings")
        case .cleanBuildFolders:
            manager.pendingCleanFoldersGame = game
        case .jumpToError:
            logController.jumpToNextError()
        }
    }
}

#if DEBUG
    #Preview("Empty Log") {
        LogPaneView(
            manager: BuildManager(previewGames: []),
            showCombinedLog: .constant(false)
        )
        .frame(width: 640, height: 320)
    }

    #Preview("Active Build — Dark") {
        LogPaneView(
            manager: .previewSample(isBuilding: true),
            showCombinedLog: .constant(true)
        )
        .frame(width: 640, height: 320)
        .preferredColorScheme(.dark)
    }
#endif
