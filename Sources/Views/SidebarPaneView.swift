import AppKit
import SwiftUI

struct SidebarPaneView: View {
    @Bindable var manager: BuildManager
    @Binding var showCleanAllFoldersConfirm: Bool
    @Environment(\.openWindow) private var openWindow

    @State private var searchText = ""
    @State private var sidebarFilter: SidebarFilter = .all
    @State private var showStoragePopover = false
    @State private var didManualRefresh = false
    @State private var showRefreshedBadge = false
    @State private var refreshSpinCount = 0
    @State private var refreshBadgeTask: Task<Void, Never>?
    @FocusState private var isGameListFocused: Bool

    private var visibleGames: [GameEntry] {
        manager.games.filter(matchesSidebarFilter)
    }

    private var visibleGameIDs: Set<String> {
        Set(visibleGames.map(\.id))
    }

    private var allVisibleSelected: Bool {
        !visibleGames.isEmpty && visibleGames.allSatisfy(\.isSelected)
    }

    private var checkedVisibleCount: Int {
        visibleGames.filter(\.isSelected).count
    }

    private var actionableSelectedCount: Int {
        let activeIDs = manager.activeQueueGameIDs
        let checkedCount = visibleGames.filter { $0.isSelected && !activeIDs.contains($0.id) }.count
        if checkedCount > 0 {
            return checkedCount
        }
        guard manager.highlightedGameIDs.count > 1 else { return 0 }
        return visibleGames.filter { manager.highlightedGameIDs.contains($0.id) && !activeIDs.contains($0.id) }.count
    }

    private var failedCount: Int {
        manager.games.filter {
            if case .failed = $0.status {
                return true
            }
            return false
        }.count
    }

    private var outdatedCount: Int {
        manager.outdatedGameIDs().count
    }

    private var totalWorkFolderCount: Int {
        manager.games.reduce(0) { $0 + $1.workFolders.count }
    }

    private var selectedGame: GameEntry? {
        guard let id = manager.selectedGameID else { return nil }
        return manager.games.first(where: { $0.id == id })
    }

    private func matchesSidebarFilter(_ game: GameEntry) -> Bool {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !query.isEmpty, !game.name.localizedCaseInsensitiveContains(query) {
            return false
        }
        switch sidebarFilter {
        case .all:
            return true
        case .unbuilt:
            return game.buildInfo.isEmpty
        case .outdated:
            return game.availableUpdateVersion != nil
        case .failed:
            if case .failed = game.status {
                return true
            }
            return false
        }
    }

    var body: some View {
        PersistentSplitView(
            isVertical: false,
            autosaveName: "SidebarPaneVSplitView",
            defaultPosition: { _ in DesignLayout.gameCardHeight },
            minFirstThickness: DesignLayout.gameCardHeight,
            minSecondThickness: 240
        ) {
            Group {
                if let game = selectedGame {
                    GameHeaderCard(game: game, manager: manager)
                } else {
                    GameHeaderEmptyState()
                }
            }
        } second: {
            VStack(spacing: 0) {
                gamesHeader

                Divider()

                if !unmountedTargetVolumes.isEmpty {
                    unmountedDriveBanner
                    Divider()
                }

                if !manager.games.isEmpty {
                    filterBar
                    Divider()
                }

                gamesContent
                    .background(DesignSurface.panelContent)

                Divider()

                bottomActionBar
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var unmountedTargetVolumes: [(role: String, volumeName: String, url: URL)] {
        var result: [(String, String, URL)] = []
        if !manager.games.isEmpty,
           let vol = PreflightChecker.unmountedVolumeName(for: manager.sourcesURL)
        {
            result.append(("Sources", vol, manager.sourcesURL))
        }
        if let vol = PreflightChecker.unmountedVolumeName(for: manager.gamesRootURL) {
            result.append(("Output", vol, manager.gamesRootURL))
        }
        if let buildRootURL = manager.customBuildRootURL,
           let vol = PreflightChecker.unmountedVolumeName(for: buildRootURL)
        {
            result.append(("Build", vol, buildRootURL))
        }
        return result
    }

    private var unmountedDriveBanner: some View {
        let targets = unmountedTargetVolumes
        let summary = targets.map { "\($0.role): '\($0.volumeName)'" }.joined(separator: ", ")
        let hasBookmark = targets.contains { manager.hasVolumeBookmark(for: $0.url) }

        return HStack(spacing: DesignSpacing.sm) {
            Image(systemName: "externaldrive.badge.xmark")
                .foregroundStyle(.orange)
                .accessibilityHidden(true)

            Text("Drive not mounted (\(summary))")
                .font(.caption.weight(.medium))
                .lineLimit(2)

            Spacer(minLength: DesignSpacing.sm)

            if manager.isReconnectingVolumes {
                ProgressView()
                    .controlSize(.small)
            } else {
                if hasBookmark {
                    Button("Reconnect Drive") {
                        Task {
                            await manager.reconnectVolumes(interactive: true)
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }

                if targets.contains(where: { $0.role == "Sources" }) {
                    Button("Retry Scan") {
                        manager.loadGames()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .help("Retry scanning the library")
                }

                Button("Open Finder") {
                    manager.openNetworkInFinder()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Button("Settings…") {
                    openWindow(id: "settings")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
        .padding(.horizontal, DesignSpacing.md)
        .padding(.vertical, DesignSpacing.sm)
        .background(Color.orange.opacity(0.10))
    }

    private var filterBar: some View {
        HStack(spacing: DesignSpacing.sm) {
            Toggle(isOn: Binding(
                get: { allVisibleSelected },
                set: { manager.selectAll($0, matching: visibleGameIDs) }
            )) {
                Text(allVisibleSelected ? "Deselect All" : "Select All")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
            }
            .toggleStyle(.checkbox)
            .controlSize(.small)
            .disabled(visibleGames.isEmpty)
            .fixedSize()

            if checkedVisibleCount > 0, !allVisibleSelected {
                Button("Clear (\(checkedVisibleCount))") {
                    manager.selectAll(false, matching: visibleGameIDs)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .fixedSize()
                .help("Uncheck all selected games")
                .accessibilityLabel("Clear \(checkedVisibleCount) checked games")
            }

            Divider()
                .frame(height: 14)

            Image(systemName: "magnifyingglass")
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)

            TextField("Filter games…", text: $searchText)
                .textFieldStyle(.plain)
                .font(.callout)

            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.borderless)
                .help("Clear game filter")
                .accessibilityLabel("Clear game filter")
            }

            Picker("", selection: $sidebarFilter) {
                ForEach(SidebarFilter.allCases, id: \.self) { filter in
                    Text(filter.rawValue).tag(filter)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .controlSize(.small)
            .fixedSize()
        }
        .frame(minHeight: 24)
        .panelToolbarStyle(hasBackground: true)
    }

    private var gamesHeader: some View {
        PanelHeader(
            title: "Games",
            systemImage: "gamecontroller",
            badgeCount: manager.games.isEmpty ? nil : manager.games.count
        ) {
            if !manager.games.isEmpty, manager.isLoadingGames {
                HStack(spacing: DesignSpacing.xs) {
                    ProgressView()
                        .controlSize(.small)
                    Text("Syncing library…")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Syncing library")
            } else if showRefreshedBadge {
                HStack(spacing: 4) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.green)
                    Text("Refreshed")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .transition(.opacity)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Game list refreshed")
            }

            Button {
                didManualRefresh = true
                showRefreshedBadge = false
                refreshBadgeTask?.cancel()
                withAnimation(.easeInOut(duration: 0.45)) {
                    refreshSpinCount += 1
                }
                manager.loadGames()
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.caption)
                    .rotationEffect(.degrees(Double(refreshSpinCount) * 360))
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .keyboardShortcut("r", modifiers: .command)
            .help("Refresh game list & build info (⌘R)")
            .accessibilityLabel("Refresh games")
            .onChange(of: manager.isLoadingGames) { wasLoading, isLoading in
                guard wasLoading, !isLoading, didManualRefresh else { return }
                didManualRefresh = false
                withAnimation(.easeInOut(duration: 0.18)) {
                    showRefreshedBadge = true
                }
                refreshBadgeTask?.cancel()
                refreshBadgeTask = Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 1_500_000_000)
                    guard !Task.isCancelled else { return }
                    withAnimation(.easeInOut(duration: 0.25)) {
                        showRefreshedBadge = false
                    }
                }
            }

            Menu {
                Button("Select Outdated (\(outdatedCount))") {
                    manager.selectOutdated()
                }
                .disabled(outdatedCount == 0)

                Button("Stage Checked in Queue (\(checkedVisibleCount))") {
                    manager.buildSelected(matching: visibleGameIDs, startIfIdle: false)
                }
                .disabled(checkedVisibleCount == 0 || manager.isBuilding)

                Divider()

                Button(role: .destructive) {
                    showCleanAllFoldersConfirm = true
                } label: {
                    Label("Delete All Build Folders (\(totalWorkFolderCount))…", systemImage: "folder.badge.minus")
                }
                .disabled(totalWorkFolderCount == 0 || manager.isBuilding)
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.caption)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help("Batch actions")
            .accessibilityLabel("Batch actions")
        }
    }

    @ViewBuilder
    private var gamesContent: some View {
        if manager.games.isEmpty {
            if manager.isLoadingGames {
                VStack(spacing: 10) {
                    ProgressView()
                        .controlSize(.regular)
                    Text("Scanning games")
                        .font(.headline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if manager.isReconnectingVolumes {
                VStack(spacing: DesignSpacing.sm) {
                    ProgressView()
                    Text("Reconnecting network drive…")
                        .font(.headline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let unmountedVolume = PreflightChecker.unmountedVolumeName(for: manager.sourcesURL) {
                ContentUnavailableView {
                    Label("Volume '\(unmountedVolume)' Not Mounted", systemImage: "externaldrive.badge.xmark")
                } description: {
                    Text("Connect or mount '\(unmountedVolume)' to load games from \(manager.sourcesPath).")
                } actions: {
                    if manager.hasVolumeBookmark(for: manager.sourcesURL) {
                        Button("Reconnect Drive") {
                            Task {
                                await manager.reconnectVolumes(interactive: true)
                            }
                        }
                        .buttonStyle(.borderedProminent)
                    } else {
                        Button("Retry Scan") {
                            manager.loadGames()
                        }
                        .buttonStyle(.borderedProminent)
                    }

                    Button("Open Network in Finder") {
                        manager.openNetworkInFinder()
                    }
                    .buttonStyle(.bordered)

                    Button("Configure Paths…") {
                        openWindow(id: "settings")
                    }
                    .buttonStyle(.bordered)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ContentUnavailableView {
                    Label("No Games Found", systemImage: "folder.badge.questionmark")
                } description: {
                    let trimmedPath = manager.sourcesPath.trimmingCharacters(in: .whitespacesAndNewlines)
                    Text(
                        trimmedPath.isEmpty
                            ? "Choose your Game Sources Folder in Settings to load your Switch library."
                            : trimmedPath
                    )
                } actions: {
                    Button("Configure Paths…") {
                        openWindow(id: "settings")
                    }
                    .buttonStyle(.borderedProminent)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        } else if !manager.games.contains(where: matchesSidebarFilter) {
            ContentUnavailableView {
                Label("No Matching Games", systemImage: "magnifyingglass")
            } description: {
                let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
                if query.isEmpty {
                    Text("No games match the \"\(sidebarFilter.rawValue)\" filter.")
                } else {
                    Text("No games match \"\(query)\" in \(sidebarFilter.rawValue).")
                }
            } actions: {
                Button("Clear Filter") {
                    searchText = ""
                    sidebarFilter = .all
                }
                .buttonStyle(.bordered)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            let visibleIDs = visibleGames.map(\.id)
            let visibleSet = Set(visibleIDs)
            ScrollViewReader { scrollProxy in
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach($manager.games) { $game in
                            if visibleSet.contains(game.id) {
                                SidebarGameRow(
                                    game: $game,
                                    manager: manager,
                                    isListFocused: isGameListFocused,
                                    onTap: {
                                        handleRowTap(for: game.id, visibleIDs: visibleIDs)
                                    }
                                )
                                .id(game.id)
                                .contextMenu {
                                    GameContextMenu(game: game, manager: manager)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, DesignSpacing.sm)
                    .padding(.vertical, DesignSpacing.xs)
                }
                .focusable()
                .focusEffectDisabled()
                .focused($isGameListFocused)
                .onKeyPress(.upArrow) {
                    moveSelection(direction: -1, visibleIDs: visibleIDs, scrollProxy: scrollProxy)
                    return .handled
                }
                .onKeyPress(.downArrow) {
                    moveSelection(direction: 1, visibleIDs: visibleIDs, scrollProxy: scrollProxy)
                    return .handled
                }
                .onKeyPress(characters: CharacterSet(charactersIn: "aA")) { press in
                    guard press.modifiers.contains(.command) || press.modifiers.contains(.control) else {
                        return .ignored
                    }
                    manager.highlightedGameIDs = Set(visibleIDs)
                    if manager.selectedGameID == nil || !visibleSet.contains(manager.selectedGameID ?? ""),
                       let first = visibleIDs.first
                    {
                        manager.selectedGameID = first
                    }
                    return .handled
                }
                .onKeyPress(keys: [.space]) { press in
                    guard press.modifiers.isDisjoint(with: [.command, .control, .option]) else {
                        return .ignored
                    }
                    return toggleCheckboxesForSelection(visibleIDs: visibleIDs)
                }
            }
        }
    }

    private func handleRowTap(for gameID: String, visibleIDs: [String]) {
        isGameListFocused = true
        let modifiers = NSApp.currentEvent?.modifierFlags ?? []
        if modifiers.contains(.shift),
           let anchorID = manager.selectedGameID ?? manager.highlightedGameIDs.first,
           let anchorIdx = visibleIDs.firstIndex(of: anchorID),
           let targetIdx = visibleIDs.firstIndex(of: gameID)
        {
            let range = min(anchorIdx, targetIdx) ... max(anchorIdx, targetIdx)
            manager.highlightedGameIDs = Set(visibleIDs[range])
            manager.selectedGameID = gameID
            return
        }
        if modifiers.contains(.command) {
            var next = manager.highlightedGameIDs
            if next.contains(gameID) {
                next.remove(gameID)
                manager.highlightedGameIDs = next
                if manager.selectedGameID == gameID {
                    manager.selectedGameID = next.first
                }
            } else {
                next.insert(gameID)
                manager.highlightedGameIDs = next
                manager.selectedGameID = gameID
            }
            return
        }

        manager.highlightedGameIDs = [gameID]
        manager.selectedGameID = gameID
        if NSApp.currentEvent?.clickCount == 2 {
            let activeStatus = manager.queueItem(for: gameID)?.status
            if activeStatus != .queued, activeStatus != .building {
                manager.enqueueGames(ids: [gameID], clearCheckboxes: false)
            }
        }
    }

    private func moveSelection(direction: Int, visibleIDs: [String], scrollProxy: ScrollViewProxy) {
        guard !visibleIDs.isEmpty else { return }
        let targetID: String
        if let current = manager.selectedGameID, let idx = visibleIDs.firstIndex(of: current) {
            let nextIdx = min(max(idx + direction, 0), visibleIDs.count - 1)
            targetID = visibleIDs[nextIdx]
        } else {
            targetID = direction > 0 ? visibleIDs[0] : visibleIDs[visibleIDs.count - 1]
        }
        manager.highlightedGameIDs = [targetID]
        manager.selectedGameID = targetID
        withAnimation(.easeInOut(duration: 0.12)) {
            scrollProxy.scrollTo(targetID, anchor: .center)
        }
    }

    private func toggleCheckboxesForSelection(visibleIDs: [String]) -> KeyPress.Result {
        let visibleSet = Set(visibleIDs)
        var targetIDs = manager.highlightedGameIDs.intersection(visibleSet)
        if targetIDs.isEmpty, let selected = manager.selectedGameID, visibleSet.contains(selected) {
            targetIDs = [selected]
        }
        guard !targetIDs.isEmpty else { return .ignored }

        let targetIndices = manager.games.indices.filter { targetIDs.contains(manager.games[$0].id) }
        guard !targetIndices.isEmpty else { return .ignored }

        let shouldSelect = targetIndices.contains { !manager.games[$0].isSelected }
        for index in targetIndices {
            manager.games[index].isSelected = shouldSelect
        }
        manager.saveCheckedGames()
        return .handled
    }

    private var bottomActionBar: some View {
        let hasActionableSelection = actionableSelectedCount > 0 && !visibleGames.isEmpty

        return HStack(spacing: DesignSpacing.sm) {
            if hasActionableSelection {
                primaryBatchButton
                    .buttonStyle(.borderedProminent)
            } else {
                primaryBatchButton
                    .buttonStyle(.bordered)
            }

            if outdatedCount > 0 {
                Button {
                    manager.buildOutdated()
                } label: {
                    Label("Build Outdated (\(outdatedCount))", systemImage: "arrow.up.circle")
                }
                .buttonStyle(.bordered)
                .help("Queue all games with available updates")
            }

            if failedCount > 0 {
                Button {
                    manager.retryFailed()
                } label: {
                    Label("Retry Failed (\(failedCount))", systemImage: "arrow.clockwise")
                }
                .tint(.orange)
                .buttonStyle(.bordered)
                .help("Re-queue all failed builds")
            }

            Spacer()

            Button {
                showStoragePopover = true
            } label: {
                Label("Storage", systemImage: "internaldrive")
            }
            .buttonStyle(.bordered)
            .disabled(manager.games.isEmpty)
            .help("View library disk usage")
            .accessibilityLabel("Library disk usage")
            .popover(isPresented: $showStoragePopover, arrowEdge: .top) {
                LibraryStoragePopover(
                    manager: manager,
                    totalWorkFolderCount: totalWorkFolderCount,
                    onRequestCleanAll: {
                        showStoragePopover = false
                        showCleanAllFoldersConfirm = true
                    }
                )
            }
        }
        .frame(minHeight: 28)
        .padding(DesignSpacing.md)
        .background(DesignSurface.panelChrome)
    }

    private var primaryBatchButton: some View {
        Button {
            manager.buildSelected(matching: visibleGameIDs)
        } label: {
            Label("Build Selected (\(actionableSelectedCount))", systemImage: "hammer")
        }
        .keyboardShortcut("b", modifiers: .command)
        .disabled(actionableSelectedCount == 0 || visibleGames.isEmpty)
        .help(manager.isBuilding ? "Add selected games to the build queue (⌘B)" : "Build selected games (⌘B)")
    }
}

private struct SidebarGameRow: View {
    @Binding var game: GameEntry
    let manager: BuildManager
    let isListFocused: Bool
    let onTap: () -> Void
    @Environment(\.controlActiveState) private var controlActiveState

    private var isInSelection: Bool {
        manager.highlightedGameIDs.contains(game.id)
    }

    private var isHighlightedSelection: Bool {
        isInSelection && controlActiveState != .inactive && isListFocused
    }

    var body: some View {
        HStack(spacing: DesignSpacing.sm) {
            let effectiveName = manager.effectiveAppName(for: game)

            Toggle("", isOn: Binding(
                get: { game.isSelected },
                set: { newValue in
                    game.isSelected = newValue
                    manager.saveCheckedGames()
                }
            ))
            .toggleStyle(.checkbox)
            .labelsHidden()
            .help("Include in batch build")
            .accessibilityLabel("Select \(effectiveName) for batch build")

            HStack(spacing: DesignSpacing.sm) {
                AsyncGameIconView(
                    iconURL: game.iconURL,
                    fallbackImage: game.iconImage,
                    size: 34,
                    cornerRadius: 7,
                    pixelSize: 96
                ) {
                    Image(systemName: "gamecontroller")
                        .frame(width: 34, height: 34)
                        .foregroundStyle(.secondary)
                }

                VStack(alignment: .leading, spacing: DesignSpacing.xs) {
                    let isSelected = isHighlightedSelection

                    HStack(spacing: DesignSpacing.xs) {
                        HStack(alignment: .firstTextBaseline, spacing: DesignSpacing.xs) {
                            Text(effectiveName)
                                .font(.body.weight(.medium))
                                .lineLimit(1)

                            if let versionText = builtVersionText {
                                Text(versionText)
                                    .font(.caption)
                                    .foregroundStyle(isSelected ? AnyShapeStyle(.white.opacity(0.85)) : AnyShapeStyle(.secondary))
                                    .lineLimit(1)
                                    .fixedSize()
                            }
                        }

                        Spacer(minLength: DesignSpacing.xs)

                        trailingBadges
                            .fixedSize()
                    }

                    HStack(spacing: DesignSpacing.xs) {
                        let sourceKinds = Set(game.sourcePackages.flatMap(\.kinds)).sorted()

                        if !metadataSummaryText(sourceKinds: sourceKinds).isEmpty {
                            Text(metadataSummaryText(sourceKinds: sourceKinds))
                                .font(.caption)
                                .foregroundStyle(isSelected ? AnyShapeStyle(.white.opacity(0.85)) : AnyShapeStyle(.secondary))
                                .lineLimit(1)
                                .truncationMode(.tail)
                                .padding(.vertical, 1.5)
                        }

                        if sourceKinds.isEmpty {
                            warningPill("No sources", isSelected: isSelected)
                                .fixedSize()
                                .help("No .nsp / .xci / .nsz / .nup source files detected")
                                .accessibilityLabel("No source files detected")
                        }

                        if game.buildInfo.isEmpty {
                            Text("Not built")
                                .sidebarCapsulePill(tint: .orange, isSelected: isSelected)
                                .fixedSize()
                                .help("Game has not been built yet")
                        }

                        if let updateVer = game.availableUpdateVersion {
                            Text("↑ \(updateVer)")
                                .sidebarCapsulePill(tint: .orange, isSelected: isSelected)
                                .fixedSize()
                                .help("Update \(updateVer) available in source folder")
                        }
                    }
                }
                .accessibilityElement(children: .combine)
            }
            .padding(.vertical, DesignSpacing.xs)
            .padding(.trailing, DesignSpacing.sm)
            .overlay {
                SidebarRowDragOverlay(
                    onTap: onTap,
                    makePayload: { SidebarDragPayload.encode(gameIDs: draggedGameIDs) },
                    makePreview: { SidebarDragPreview(games: draggedGames, manager: manager) }
                )
            }
            .accessibilityAction(named: "Add to Build Queue") {
                enqueueOnDoubleClick()
            }
        }
        .padding(.leading, DesignSpacing.sm)
        .foregroundStyle(isHighlightedSelection ? Color.white : Color.primary)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(
                    isHighlightedSelection
                        ? Color.accentColor
                        : (isInSelection ? Color.secondary.opacity(0.18) : Color.clear)
                )
        )
    }

    private var draggedGameIDs: [String] {
        if manager.highlightedGameIDs.contains(game.id), manager.highlightedGameIDs.count > 1 {
            let highlighted = manager.highlightedGameIDs
            let ordered = manager.games.filter { highlighted.contains($0.id) }.map(\.id)
            return ordered.isEmpty ? [game.id] : ordered
        }
        return [game.id]
    }

    private var draggedGames: [GameEntry] {
        let idSet = Set(draggedGameIDs)
        let matched = manager.games.filter { idSet.contains($0.id) }
        return matched.isEmpty ? [game] : matched
    }

    private func enqueueOnDoubleClick() {
        let activeStatus = manager.queueItem(for: game.id)?.status
        guard activeStatus != .queued, activeStatus != .building else { return }
        manager.enqueueGames(ids: [game.id], clearCheckboxes: false)
    }

    private func metadataSummaryText(sourceKinds: [SourcePackageKind]) -> String {
        var parts: [String] = [manager.effectiveIsSwitch2(for: game) ? "Switch 2" : "Switch 1"]
        if !sourceKinds.isEmpty {
            parts.append(sourceKinds.map(\.label).joined(separator: " + "))
        }
        if !game.buildInfo.isEmpty, let sizeText = builtSizeText {
            parts.append(sizeText)
        }
        return parts.joined(separator: " · ")
    }

    private func warningPill(_ text: String, isSelected: Bool) -> some View {
        HStack(spacing: DesignSpacing.xs) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.caption2)
            Text(text)
        }
        .sidebarCapsulePill(tint: .orange, isSelected: isSelected)
    }

    private var builtVersionText: String? {
        guard !game.buildInfo.isEmpty else { return nil }
        if game.buildInfo.count == 1, let info = game.buildInfo.first {
            return "v\(info.version)"
        }
        return game.buildInfo.map { "v\($0.version)" }.joined(separator: " · ")
    }

    private var builtSizeText: String? {
        let sizes = game.buildInfo.compactMap(\.sizeBytes)
        guard !sizes.isEmpty else { return nil }
        let total = sizes.reduce(0, +)
        return manager.formatBytes(total)
    }

    @ViewBuilder
    private var trailingBadges: some View {
        let missingTitleID = manager.effectiveTitleID(for: game) == nil
        let isSelected = isHighlightedSelection

        HStack(spacing: DesignSpacing.xs) {
            if game.status == .building {
                ProgressView()
                    .controlSize(.small)
            }

            if game.status != .idle {
                let statusText: String = {
                    if game.status == .queued, let pos = manager.queuePosition(for: game.id) {
                        return "Queued #\(pos)"
                    }
                    return game.status.label
                }()
                HStack(spacing: 3) {
                    if case .failed = game.status {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.caption2)
                    }
                    Text(statusText)
                }
                .sidebarCapsulePill(tint: game.status.color, isSelected: isSelected)
                .lineLimit(1)
                .help(game.status.helpText ?? statusText)
            }

            if missingTitleID {
                warningPill("No Title ID", isSelected: isSelected)
                    .help("Title ID not detected or set")
                    .accessibilityLabel("Missing Title ID")
            }

            if !game.workFolders.isEmpty {
                let count = game.workFolders.count
                Label("\(count)", systemImage: "folder")
                    .labelStyle(.titleAndIcon)
                    .sidebarCapsulePill(tint: .secondary, isSelected: isSelected)
                    .help("\(count) leftover build \(count == 1 ? "folder" : "folders") on disk")
                    .accessibilityLabel("\(count) build \(count == 1 ? "folder" : "folders")")
            }
        }
    }
}

private struct SidebarRowDragOverlay<Preview: View>: NSViewRepresentable {
    let onTap: () -> Void
    let makePayload: () -> String
    let makePreview: () -> Preview

    func makeNSView(context _: Context) -> DragSourceNSView<Preview> {
        DragSourceNSView(onTap: onTap, makePayload: makePayload, makePreview: makePreview)
    }

    func updateNSView(_ nsView: DragSourceNSView<Preview>, context _: Context) {
        nsView.onTap = onTap
        nsView.makePayload = makePayload
        nsView.makePreview = makePreview
    }
}

private final class DragSourceNSView<Preview: View>: NSView, NSDraggingSource {
    var onTap: () -> Void
    var makePayload: () -> String
    var makePreview: () -> Preview

    private var mouseDownEvent: NSEvent?
    private var mouseDownPoint: NSPoint = .zero
    private var didStartDrag = false

    init(
        onTap: @escaping () -> Void,
        makePayload: @escaping () -> String,
        makePreview: @escaping () -> Preview
    ) {
        self.onTap = onTap
        self.makePayload = makePayload
        self.makePreview = makePreview
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        nil
    }

    override func mouseDown(with event: NSEvent) {
        mouseDownEvent = event
        mouseDownPoint = convert(event.locationInWindow, from: nil)
        didStartDrag = false
    }

    override func mouseDragged(with event: NSEvent) {
        guard !didStartDrag, let downEvent = mouseDownEvent else { return }
        let current = convert(event.locationInWindow, from: nil)
        guard hypot(current.x - mouseDownPoint.x, current.y - mouseDownPoint.y) >= 4 else {
            return
        }
        didStartDrag = true

        let pbItem = NSPasteboardItem()
        pbItem.setString(makePayload(), forType: .string)
        let draggingItem = NSDraggingItem(pasteboardWriter: pbItem)

        let hosting = NSHostingView(rootView: makePreview())
        let targetSize = hosting.fittingSize
        hosting.frame = NSRect(origin: .zero, size: targetSize)
        hosting.layoutSubtreeIfNeeded()

        let image = NSImage(size: targetSize)
        if let rep = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) {
            hosting.cacheDisplay(in: hosting.bounds, to: rep)
            image.addRepresentation(rep)
        }

        let draggingFrame = NSRect(
            x: mouseDownPoint.x - targetSize.width / 2,
            y: mouseDownPoint.y - targetSize.height / 2,
            width: targetSize.width,
            height: targetSize.height
        )
        draggingItem.setDraggingFrame(draggingFrame, contents: image)
        beginDraggingSession(with: [draggingItem], event: downEvent, source: self)
    }

    override func mouseUp(with event: NSEvent) {
        if !didStartDrag {
            let point = convert(event.locationInWindow, from: nil)
            if bounds.contains(point) {
                onTap()
            }
        }
        mouseDownEvent = nil
        didStartDrag = false
    }

    func draggingSession(_: NSDraggingSession, sourceOperationMaskFor _: NSDraggingContext) -> NSDragOperation {
        .copy
    }
}

private struct SidebarDragPreview: View {
    let games: [GameEntry]
    let manager: BuildManager

    private var primaryGame: GameEntry? {
        games.first
    }

    var body: some View {
        let count = games.count
        let title = primaryGame.map { manager.effectiveAppName(for: $0) } ?? "Game"

        HStack(spacing: DesignSpacing.md) {
            if let primaryGame {
                AsyncGameIconView(
                    iconURL: primaryGame.iconURL,
                    fallbackImage: primaryGame.iconImage,
                    size: 40,
                    cornerRadius: 8,
                    pixelSize: 96
                ) {
                    Image(systemName: "gamecontroller")
                        .font(.title2)
                        .frame(width: 40, height: 40)
                        .foregroundStyle(.secondary)
                }
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.headline)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: 280, alignment: .leading)

                if count > 1 {
                    Text("+ \(count - 1) more \(count - 1 == 1 ? "game" : "games")")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .fixedSize()

            if count > 1 {
                Text("\(count) games")
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Color.accentColor, in: Capsule())
                    .fixedSize()
            }
        }
        .padding(.horizontal, DesignSpacing.lg)
        .padding(.vertical, DesignSpacing.md)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(Color.accentColor.opacity(0.5), lineWidth: 1.25)
        )
        .background(alignment: .topLeading) {
            if count > 1 {
                RoundedRectangle(cornerRadius: 10)
                    .fill(Color(nsColor: .controlBackgroundColor))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10)
                            .strokeBorder(Color.secondary.opacity(0.3), lineWidth: 1)
                    )
                    .offset(x: 6, y: 6)
            }
        }
        .shadow(color: .black.opacity(0.22), radius: 8, x: 0, y: 4)
        .padding(.trailing, count > 1 ? 6 : 0)
        .padding(.bottom, count > 1 ? 6 : 0)
        .fixedSize()
    }
}

private extension View {
    func sidebarCapsulePill(tint: Color, isSelected: Bool, backgroundOpacity: Double = 0.14) -> some View {
        capsuleBadge(
            tint: tint,
            size: .compact,
            backgroundOpacity: backgroundOpacity,
            isSelected: isSelected
        )
    }
}

private struct LibraryStoragePopover: View {
    let manager: BuildManager
    let totalWorkFolderCount: Int
    let onRequestCleanAll: () -> Void

    @State private var usage = GameDiskUsage()
    @State private var volumes: [VolumeSpaceInfo] = []
    @State private var isScanning = true

    var body: some View {
        VStack(alignment: .leading, spacing: DesignSpacing.md) {
            HStack(alignment: .firstTextBaseline) {
                Text("Library Storage")
                    .font(.headline)

                Spacer()

                if isScanning {
                    HStack(spacing: DesignSpacing.xs) {
                        ProgressView()
                            .controlSize(.small)
                        Text("Scanning…")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Text(manager.formatBytes(usage.totalBytes))
                        .font(.headline.monospacedDigit())
                }
            }

            if manager.games.isEmpty {
                ContentUnavailableView(
                    "No Games",
                    systemImage: "internaldrive",
                    description: Text("Load a game library to inspect disk usage.")
                )
            } else {
                DiskUsageBarView(
                    usage: usage,
                    formatBytes: { manager.formatBytes($0) },
                    showLegend: true,
                    barHeight: 12
                )

                if totalWorkFolderCount > 0 {
                    Divider()

                    VStack(alignment: .leading, spacing: DesignSpacing.xs) {
                        HStack(spacing: DesignSpacing.sm) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Build Folders")
                                    .font(.caption.weight(.medium))
                                Text("\(totalWorkFolderCount) *_build / *_survey \(totalWorkFolderCount == 1 ? "folder" : "folders")")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }

                            Spacer()

                            Button(role: .destructive) {
                                onRequestCleanAll()
                            } label: {
                                Label("Delete All…", systemImage: "folder.badge.minus")
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .disabled(manager.isBuilding)
                            .help("Delete all *_build / *_survey folders across all games")
                        }

                        Text("On APFS, *_build shares cloned files with the built game—deleting it won't free game space.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

            if !volumes.isEmpty {
                Divider()

                VStack(alignment: .leading, spacing: DesignSpacing.sm) {
                    Text("Drive Space")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)

                    ForEach(volumes) { volume in
                        volumeSpaceRow(volume)
                    }
                }
            }
        }
        .padding(DesignSpacing.md)
        .frame(width: 360)
        .task {
            let trimmedSources = manager.sourcesPath.trimmingCharacters(in: .whitespacesAndNewlines)
            let sourcesURL = trimmedSources.isEmpty ? nil : URL(fileURLWithPath: trimmedSources)
            let outputURL = manager.gamesRootURL

            async let volumeTask: [VolumeSpaceInfo] = Task.detached(priority: .utility) {
                BuildManager.volumeSpaceInfo(sourcesURL: sourcesURL, outputURL: outputURL)
            }.value

            usage = manager.cachedLibraryDiskUsage()
            isScanning = true
            let finalUsage = await manager.computeLibraryDiskUsage { updated in
                usage = updated
            }
            let loadedVolumes = await volumeTask
            if !Task.isCancelled {
                usage = finalUsage
                volumes = loadedVolumes
                isScanning = false
            }
        }
    }

    private func volumeSpaceRow(_ volume: VolumeSpaceInfo) -> some View {
        let freeText = manager.formatBytes(volume.availableBytes)
        let totalText = manager.formatBytes(volume.totalBytes)
        let usedFraction = volume.totalBytes > 0
            ? min(1.0, max(0.0, Double(volume.usedBytes) / Double(volume.totalBytes)))
            : 0.0

        return VStack(alignment: .leading, spacing: DesignSpacing.xs) {
            HStack(spacing: DesignSpacing.xs) {
                Image(systemName: volume.isExternal ? "externaldrive" : "internaldrive")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)

                Text(volume.volumeName)
                    .font(.caption.weight(.medium))
                    .lineLimit(1)

                Text("(\(volume.roleLabel))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                Spacer(minLength: DesignSpacing.sm)

                if volume.isLowSpace {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.caption2)
                        .foregroundStyle(.orange)
                        .accessibilityHidden(true)
                }

                HStack(spacing: 0) {
                    Text("\(freeText) free")
                        .foregroundStyle(volume.isLowSpace ? .orange : .primary)
                    Text(" / \(totalText)")
                        .foregroundStyle(.secondary)
                }
                .font(.caption.monospacedDigit())
            }

            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Color.secondary.opacity(0.16))
                    RoundedRectangle(cornerRadius: 2)
                        .fill(volume.isLowSpace ? Color.orange : Color.accentColor.opacity(0.75))
                        .frame(width: proxy.size.width * usedFraction)
                }
            }
            .frame(height: 4)
        }
        .help(volume.folderPaths.joined(separator: "\n"))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(volume.volumeName), \(volume.roleLabel), \(freeText) free of \(totalText)\(volume.isLowSpace ? ", low disk space" : "")")
    }
}
