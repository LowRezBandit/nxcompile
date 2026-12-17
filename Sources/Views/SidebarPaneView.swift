import AppKit
import SwiftUI

struct SidebarPaneView: View {
    @Bindable var manager: BuildManager
    @Binding var showCleanAllFoldersConfirm: Bool
    @Environment(\.openWindow) private var openWindow

    @State private var searchText = ""
    @State private var sidebarFilter: SidebarFilter = .all
    @State private var showStoragePopover = false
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
            }

            Button {
                manager.loadGames()
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.caption)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .keyboardShortcut("r", modifiers: .command)
            .help("Refresh game list & build info (⌘R)")
            .accessibilityLabel("Refresh games")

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
            List(selection: listSelectionBinding) {
                ForEach($manager.games) { $game in
                    if matchesSidebarFilter(game) {
                        SidebarGameRow(game: $game, manager: manager, isListFocused: isGameListFocused)
                            .tag(game.id)
                            .contextMenu {
                                GameContextMenu(game: game, manager: manager)
                            }
                    }
                }
            }
            .listStyle(.inset)
            .scrollContentBackground(.hidden)
            .focused($isGameListFocused)
        }
    }

    private var listSelectionBinding: Binding<Set<String>> {
        Binding(
            get: { manager.highlightedGameIDs },
            set: { newSelection in
                let previous = manager.highlightedGameIDs
                manager.highlightedGameIDs = newSelection
                if newSelection.count == 1 {
                    manager.selectedGameID = newSelection.first
                } else if newSelection.isEmpty {
                    manager.selectedGameID = nil
                } else {
                    let newlyAdded = newSelection.subtracting(previous)
                    if let addedID = newlyAdded.first {
                        manager.selectedGameID = addedID
                    } else if let current = manager.selectedGameID, !newSelection.contains(current) {
                        manager.selectedGameID = newSelection.first
                    }
                }
            }
        )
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
    @Environment(\.controlActiveState) private var controlActiveState

    private var isHighlightedSelection: Bool {
        manager.highlightedGameIDs.contains(game.id) && controlActiveState != .inactive && isListFocused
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
            .contentShape(Rectangle())
            .simultaneousGesture(
                TapGesture(count: 1).onEnded {
                    let modifiers = NSApp.currentEvent?.modifierFlags ?? []
                    guard !modifiers.contains(.command), !modifiers.contains(.shift) else {
                        return
                    }
                    manager.highlightedGameIDs = [game.id]
                    manager.selectedGameID = game.id
                    if NSApp.currentEvent?.clickCount == 2 {
                        enqueueOnDoubleClick()
                    }
                }
            )
            .accessibilityAction(named: "Add to Build Queue") {
                enqueueOnDoubleClick()
            }
        }
        .padding(.vertical, DesignSpacing.xs)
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

private extension View {
    func sidebarCapsulePill(tint: Color, isSelected: Bool, backgroundOpacity: Double = 0.14) -> some View {
        font(.caption.weight(.medium))
            .foregroundStyle(isSelected ? Color.white : tint)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(
                isSelected ? Color.white.opacity(0.22) : tint.opacity(backgroundOpacity),
                in: Capsule()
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
