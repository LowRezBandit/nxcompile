import SwiftUI

struct BuildQueueView: View {
    @Bindable var manager: BuildManager
    @Binding var showCombinedLog: Bool
    @State private var showCancelAllConfirm = false
    @State private var showClearQueueConfirm = false
    @State private var draggingItemID: String?
    @State private var isBottomDropTargeted = false
    @State private var isEmptyQueueDropTargeted = false
    @State private var selectedQueueIDs: Set<String> = []
    @FocusState private var isQueueFocused: Bool

    private var activeCount: Int {
        manager.queueItems.filter { $0.status == .queued || $0.status == .building }.count
    }

    var body: some View {
        VStack(spacing: 0) {
            PanelHeader(
                title: "Build Queue",
                systemImage: "list.bullet.rectangle",
                badgeCount: manager.queueItems.isEmpty ? nil : manager.queueItems.count,
                leadingAccessory: {
                    if manager.isBuilding, !manager.queueItems.isEmpty {
                        TimelineView(.periodic(from: .now, by: 1)) { context in
                            let totalElapsed = manager.queueStartDate.map { context.date.timeIntervalSince($0) } ?? 0
                            Text("· \(activeCount) remaining · Elapsed \(manager.formatDuration(totalElapsed))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                                .lineLimit(1)
                                .truncationMode(.tail)
                                .layoutPriority(-1)
                                .help("Total elapsed time for this build queue")
                        }
                    }
                },
                trailing: {
                    if manager.isBuilding {
                        Button("Cancel All") {
                            showCancelAllConfirm = true
                        }
                        .tint(.red)
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .fixedSize()
                        .help("Stop the active build and cancel all remaining items")
                    } else {
                        if manager.hasInterruptedQueue, manager.hasCancellableQueueItems {
                            Button("Restart Queue") {
                                showCombinedLog = true
                                manager.restartInterruptedQueue()
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                            .fixedSize()
                            .contentShape(Rectangle())
                            .help("Restart the interrupted build queue")
                        } else if manager.queueItems.contains(where: { $0.status == .queued }) {
                            Button("Start Queue") {
                                showCombinedLog = true
                                manager.startStagedQueue()
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                            .fixedSize()
                            .contentShape(Rectangle())
                            .help("Start building staged queue items")
                        } else if manager.hasRetryableQueueItems {
                            Button("Retry All") {
                                manager.retryAllIncompleteQueueItems()
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                            .fixedSize()
                            .help("Retry all failed, cancelled, and stopped items in the queue")
                        }

                        let hasNonSucceededFinished = manager.queueItems.contains { $0.status.isFinished && $0.status != .succeeded }
                        let hasMixedClearScopes = (manager.hasFinishedQueueItems && manager.hasCancellableQueueItems)
                            || (manager.hasSucceededQueueItems && hasNonSucceededFinished)

                        if hasMixedClearScopes {
                            Menu("Clear") {
                                if manager.hasSucceededQueueItems {
                                    Button("Clear Succeeded") {
                                        manager.clearSucceededQueueItems()
                                    }
                                }
                                if manager.hasFinishedQueueItems {
                                    Button("Clear Finished") {
                                        manager.clearFinishedQueueItems()
                                    }
                                }
                                Divider()
                                Button("Clear All", role: .destructive) {
                                    if manager.hasInterruptedQueue {
                                        showClearQueueConfirm = true
                                    } else {
                                        selectedQueueIDs.removeAll()
                                        manager.clearAllQueueItems()
                                    }
                                }
                            }
                            .menuStyle(.borderedButton)
                            .controlSize(.small)
                            .fixedSize()
                            .help("Clear items from the build queue")
                        } else if manager.hasFinishedQueueItems {
                            Button("Clear") {
                                manager.clearFinishedQueueItems()
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .fixedSize()
                            .help("Clear finished items from the build queue")
                        } else if manager.hasCancellableQueueItems {
                            Button("Clear") {
                                if manager.hasInterruptedQueue {
                                    showClearQueueConfirm = true
                                } else {
                                    selectedQueueIDs.removeAll()
                                    manager.clearAllQueueItems()
                                }
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .fixedSize()
                            .help("Remove all staged items from the build queue")
                        }
                    }
                }
            )
            .zIndex(1)

            Divider()

            if manager.queueItems.isEmpty {
                ContentUnavailableView {
                    Label(
                        isEmptyQueueDropTargeted ? "Drop to Add to Queue" : "No Builds Queued",
                        systemImage: isEmptyQueueDropTargeted ? "plus.circle.fill" : "tray"
                    )
                    .foregroundStyle(isEmptyQueueDropTargeted ? Color.accentColor : Color.secondary)
                } description: {
                    Text(
                        isEmptyQueueDropTargeted
                            ? "Release to stage selected games in the build queue."
                            : "Drag games here or select games and click Build Selected or Add Selected to Queue."
                    )
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background {
                    if isEmptyQueueDropTargeted {
                        RoundedRectangle(cornerRadius: 10)
                            .fill(Color.accentColor.opacity(0.08))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10)
                                    .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
                            )
                            .padding(DesignSpacing.sm)
                    }
                }
                .contentShape(Rectangle())
                .dropDestination(for: String.self) { droppedPayloads, _ in
                    isEmptyQueueDropTargeted = false
                    return handleDroppedPayloads(droppedPayloads, insertBeforeTargetID: nil)
                } isTargeted: { targeted in
                    withAnimation(.easeInOut(duration: 0.12)) {
                        isEmptyQueueDropTargeted = targeted
                    }
                }
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        LazyVStack(spacing: DesignSpacing.xs) {
                            ForEach(Array(manager.queueItems.enumerated()), id: \.element.id) { index, item in
                                let game = manager.games.first(where: { $0.id == item.id })
                                BuildQueueRow(
                                    index: index + 1,
                                    item: item,
                                    iconURL: game?.iconURL,
                                    iconImage: game?.iconImage,
                                    builtApps: game?.builtAppURLs ?? [],
                                    isInspected: !showCombinedLog && manager.inspectedLogGameID == item.id,
                                    isSelected: selectedQueueIDs.contains(item.id),
                                    selectedQueueIDs: selectedQueueIDs,
                                    manager: manager,
                                    draggingItemID: $draggingItemID,
                                    onSelect: {
                                        handleRowClick(item: item)
                                    },
                                    onClearSelection: {
                                        selectedQueueIDs.removeAll()
                                    }
                                )
                            }
                        }
                        .animation(.snappy(duration: 0.22), value: manager.queueItems.map(\.id))

                        ZStack(alignment: .top) {
                            Color.clear
                                .frame(maxWidth: .infinity, minHeight: 48)
                                .contentShape(Rectangle())

                            if isBottomDropTargeted {
                                QueueInsertionLine()
                                    .padding(.top, DesignSpacing.xs)
                                    .transition(.opacity)
                            }
                        }
                        .dropDestination(for: String.self) { droppedPayloads, _ in
                            withAnimation(.snappy(duration: 0.22)) {
                                draggingItemID = nil
                                isBottomDropTargeted = false
                                return handleDroppedPayloads(droppedPayloads, insertBeforeTargetID: nil)
                            }
                        } isTargeted: { targeted in
                            withAnimation(.easeInOut(duration: 0.12)) {
                                isBottomDropTargeted = targeted
                            }
                        }
                    }
                    .padding(DesignSpacing.sm)
                }
                .clipped()
                .focusable()
                .focusEffectDisabled()
                .focused($isQueueFocused)
                .onKeyPress(.upArrow) {
                    moveQueueSelection(direction: -1)
                    return .handled
                }
                .onKeyPress(.downArrow) {
                    moveQueueSelection(direction: 1)
                    return .handled
                }
                .onKeyPress(.delete) {
                    removeSelectedQueueItems()
                    return .handled
                }
                .onKeyPress(.deleteForward) {
                    removeSelectedQueueItems()
                    return .handled
                }
                .onChange(of: manager.queueItems.map(\.id)) { _, validIDs in
                    let validSet = Set(validIDs)
                    selectedQueueIDs = selectedQueueIDs.intersection(validSet)
                }
                .dropDestination(for: String.self) { droppedPayloads, _ in
                    withAnimation(.snappy(duration: 0.22)) {
                        draggingItemID = nil
                        isBottomDropTargeted = false
                        return handleDroppedPayloads(droppedPayloads, insertBeforeTargetID: nil)
                    }
                } isTargeted: { targeted in
                    withAnimation(.easeInOut(duration: 0.12)) {
                        isBottomDropTargeted = targeted
                    }
                }
            }
        }
        .background(DesignSurface.panelContent)
        .frame(minHeight: 140, idealHeight: DesignLayout.gameCardHeight)
        .confirmationDialog(
            "Cancel all queued builds?",
            isPresented: $showCancelAllConfirm,
            titleVisibility: .visible
        ) {
            Button("Cancel All Builds", role: .destructive) {
                manager.cancelAllBuilds()
            }
            Button("Keep Building", role: .cancel) {}
        } message: {
            Text("This will stop the active build and cancel all remaining items in the queue.")
        }
        .confirmationDialog(
            "Clear interrupted build queue?",
            isPresented: $showClearQueueConfirm,
            titleVisibility: .visible
        ) {
            Button("Clear Queue", role: .destructive) {
                selectedQueueIDs.removeAll()
                manager.clearAllQueueItems()
            }
            Button("Keep Queue", role: .cancel) {}
        } message: {
            Text("This will remove all staged and stopped items from the build queue.")
        }
    }

    private func handleRowClick(item: BuildQueueItem) {
        isQueueFocused = true
        showCombinedLog = false
        let modifiers = NSApp.currentEvent?.modifierFlags ?? []
        let orderedIDs = manager.queueItems.map(\.id)

        if modifiers.contains(.shift),
           let anchorID = manager.inspectedLogGameID ?? selectedQueueIDs.first,
           let anchorIdx = orderedIDs.firstIndex(of: anchorID),
           let targetIdx = orderedIDs.firstIndex(of: item.id)
        {
            let range = min(anchorIdx, targetIdx) ... max(anchorIdx, targetIdx)
            selectedQueueIDs = Set(orderedIDs[range])
            manager.inspectQueueItemLog(item.id)
            return
        }

        if modifiers.contains(.command) {
            if selectedQueueIDs.contains(item.id) {
                selectedQueueIDs.remove(item.id)
            } else {
                selectedQueueIDs.insert(item.id)
                manager.inspectQueueItemLog(item.id)
            }
            return
        }

        selectedQueueIDs = [item.id]
        manager.inspectQueueItemLog(item.id)
    }

    private func moveQueueSelection(direction: Int) {
        let orderedIDs = manager.queueItems.map(\.id)
        guard !orderedIDs.isEmpty else { return }
        let targetID: String
        if let current = manager.inspectedLogGameID, let idx = orderedIDs.firstIndex(of: current) {
            let nextIdx = min(max(idx + direction, 0), orderedIDs.count - 1)
            targetID = orderedIDs[nextIdx]
        } else {
            targetID = direction > 0 ? orderedIDs[0] : orderedIDs[orderedIDs.count - 1]
        }
        selectedQueueIDs = [targetID]
        showCombinedLog = false
        manager.inspectQueueItemLog(targetID)
    }

    private func removeSelectedQueueItems() {
        let targets = selectedQueueIDs.isEmpty
            ? (manager.inspectedLogGameID.map { Set([$0]) } ?? [])
            : selectedQueueIDs
        guard !targets.isEmpty else { return }
        manager.removeQueueItems(ids: targets)
        selectedQueueIDs.subtract(targets)
    }

    private func handleDroppedPayloads(_ payloads: [String], insertBeforeTargetID targetID: String?) -> Bool {
        guard let first = payloads.first else { return false }
        if let sidebarIDs = SidebarDragPayload.decode(first) {
            let added = manager.enqueueGames(
                ids: sidebarIDs,
                clearCheckboxes: false,
                startIfIdle: false,
                insertBeforeTargetID: targetID
            )
            return !added.isEmpty
        }
        if targetID == nil {
            manager.moveQueuedItemToEnd(draggedID: first)
            return true
        }
        return false
    }
}

private struct BuildQueueRow: View {
    let index: Int
    let item: BuildQueueItem
    let iconURL: URL?
    let iconImage: NSImage?
    let builtApps: [URL]
    let isInspected: Bool
    let isSelected: Bool
    let selectedQueueIDs: Set<String>
    let manager: BuildManager
    @Binding var draggingItemID: String?
    let onSelect: () -> Void
    let onClearSelection: () -> Void
    @State private var showCancelActiveConfirm = false
    @State private var isHoveringActions = false

    private var effectiveProgress: Double {
        switch item.status {
        case .succeeded: 1.0
        case .building: min(max(item.progress, 0.0), 1.0)
        case .queued, .idle, .failed, .stopped, .cancelled: item.progress
        }
    }

    private var progressTint: Color {
        switch item.status {
        case .succeeded: .green
        case .failed: .red
        case .cancelled, .stopped: .secondary
        case .building, .queued, .idle: .accentColor
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DesignSpacing.xs) {
            HStack(spacing: DesignSpacing.sm) {
                HStack(spacing: DesignSpacing.sm) {
                    if item.status == .queued {
                        Image(systemName: "line.3.horizontal")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                            .accessibilityHidden(true)
                    }

                    Text("#\(index)")
                        .font(.caption.weight(.semibold).monospaced())
                        .foregroundStyle(.secondary)
                        .frame(width: 24, alignment: .leading)
                        .fixedSize()

                    AsyncGameIconView(
                        iconURL: iconURL,
                        fallbackImage: iconImage,
                        size: 22,
                        cornerRadius: 4,
                        pixelSize: 64
                    ) {
                        Image(systemName: "gamecontroller")
                            .frame(width: 22, height: 22)
                            .foregroundStyle(.secondary)
                    }

                    Text(item.gameName)
                        .font(.callout.weight(.medium))
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .layoutPriority(1)

                    HStack(spacing: 3) {
                        if case .failed = item.status {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.caption2)
                        }
                        Text(item.status.label)
                    }
                    .capsuleBadge(tint: item.status.color, size: .small)
                    .fixedSize()
                    .help(item.status.helpText ?? item.status.label)

                    if item.status == .building, !item.stepLabel.isEmpty {
                        Text(item.stepLabel)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }

                    Spacer(minLength: DesignSpacing.xs)

                    if item.status == .building, let start = item.startDate {
                        TimelineView(.periodic(from: .now, by: 1)) { context in
                            let elapsed = manager.formatDuration(context.date.timeIntervalSince(start))
                            let etaText = item.etaSeconds.map { " · ~\(manager.formatDuration($0)) left" } ?? ""
                            Text("Elapsed \(elapsed)\(etaText)")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                                .fixedSize()
                                .help("Current build elapsed time and estimated time remaining")
                        }
                    } else if let duration = item.duration {
                        Text(manager.formatDuration(duration))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .fixedSize()
                            .help("Build duration")
                    }

                    if item.status == .building {
                        Text("\(Int((effectiveProgress * 100).rounded()))%")
                            .font(.caption.weight(.medium).monospacedDigit())
                            .foregroundStyle(.secondary)
                            .frame(width: 34, alignment: .trailing)
                            .fixedSize()
                    }
                }
                .contentShape(Rectangle())
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Inspect log for \(item.gameName), \(item.status.label)")
                .accessibilityValue(item.status == .building ? "\(Int((effectiveProgress * 100).rounded())) percent" : "")
                .accessibilityAddTraits(isInspected ? .isSelected : [])

                actionButton
                    .fixedSize()
                    .onHover { isHoveringActions = $0 }
            }

            ProgressView(value: effectiveProgress, total: 1.0)
                .progressViewStyle(.linear)
                .tint(progressTint)
                .controlSize(.small)
                .accessibilityValue("\(Int((effectiveProgress * 100).rounded())) percent")
        }
        .padding(.horizontal, DesignSpacing.sm)
        .padding(.vertical, 6)
        .contentShape(.rect(cornerRadius: 7))
        .onTapGesture(perform: onSelect)
        .background(
            RoundedRectangle(cornerRadius: 7)
                .fill(
                    isInspected
                        ? Color.accentColor.opacity(0.12)
                        : (isSelected ? Color.accentColor.opacity(0.08) : DesignSurface.panelChrome)
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 7)
                .strokeBorder(
                    isInspected
                        ? Color.accentColor.opacity(0.45)
                        : (isSelected ? Color.accentColor.opacity(0.32) : Color.secondary.opacity(0.15)),
                    lineWidth: 1
                )
        )
        .contextMenu {
            rowContextMenu
        }
        .modifier(
            QueuedRowReorderModifier(
                item: item,
                manager: manager,
                isHoveringActions: isHoveringActions,
                draggingItemID: $draggingItemID
            )
        )
        .confirmationDialog(
            "Cancel build for \(item.gameName)?",
            isPresented: $showCancelActiveConfirm,
            titleVisibility: .visible
        ) {
            Button("Cancel Build", role: .destructive) {
                manager.cancelQueueItem(id: item.id)
            }
            Button("Keep Building", role: .cancel) {}
        } message: {
            Text("This will stop the active build and continue with the remaining queue.")
        }
    }

    @ViewBuilder
    private var actionButton: some View {
        switch item.status {
        case .queued:
            HStack(spacing: DesignSpacing.xs) {
                Button {
                    withAnimation(.snappy(duration: 0.22)) {
                        manager.moveQueuedItem(id: item.id, direction: -1)
                    }
                } label: {
                    Image(systemName: "chevron.up")
                        .font(.caption2.weight(.semibold))
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
                .disabled(!manager.canMoveQueuedItem(id: item.id, direction: -1))
                .help("Move up in queue")
                .accessibilityLabel("Move \(item.gameName) up in queue")

                Button {
                    withAnimation(.snappy(duration: 0.22)) {
                        manager.moveQueuedItem(id: item.id, direction: 1)
                    }
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.caption2.weight(.semibold))
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
                .disabled(!manager.canMoveQueuedItem(id: item.id, direction: 1))
                .help("Move down in queue")
                .accessibilityLabel("Move \(item.gameName) down in queue")

                Button {
                    manager.cancelQueueItem(id: item.id)
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption2.weight(.semibold))
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
                .help("Remove from queue")
                .accessibilityLabel("Remove \(item.gameName) from queue")
            }
        case .building:
            Button {
                showCancelActiveConfirm = true
            } label: {
                Image(systemName: "stop.fill")
                    .font(.caption2.weight(.semibold))
            }
            .tint(.red)
            .buttonStyle(.bordered)
            .controlSize(.mini)
            .help("Cancel this build and continue queue")
            .accessibilityLabel("Cancel build for \(item.gameName)")
        case .failed, .cancelled, .stopped:
            HStack(spacing: DesignSpacing.xs) {
                Button {
                    manager.retryQueueItem(id: item.id)
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
                .help("Retry (place next in line)")
                .accessibilityLabel("Retry build for \(item.gameName)")

                dismissButton
            }
        case .succeeded:
            HStack(spacing: DesignSpacing.xs) {
                if builtApps.count == 1, let appURL = builtApps.first {
                    Button {
                        manager.launchApp(at: appURL)
                    } label: {
                        Image(systemName: "play.fill")
                            .font(.caption2.weight(.semibold))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                    .help("Launch \(appURL.deletingPathExtension().lastPathComponent)")
                    .accessibilityLabel("Launch \(item.gameName)")

                    Button {
                        manager.revealInFinder(appURL)
                    } label: {
                        Image(systemName: "folder")
                            .font(.caption2.weight(.semibold))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                    .help("Reveal .app in Finder")
                    .accessibilityLabel("Reveal \(item.gameName) in Finder")
                } else if builtApps.count > 1 {
                    Menu {
                        BuiltAppMenuItems(builtApps: builtApps, revealSystemImage: "folder", manager: manager)
                    } label: {
                        Image(systemName: "play.fill")
                            .font(.caption2.weight(.semibold))
                    }
                    .menuStyle(.borderedButton)
                    .controlSize(.mini)
                    .help("Launch or reveal built .app")
                    .accessibilityLabel("Launch or reveal \(item.gameName)")
                }

                dismissButton
            }
        case .idle:
            EmptyView()
        }
    }

    private var dismissButton: some View {
        Button {
            manager.cancelQueueItem(id: item.id)
        } label: {
            Image(systemName: "xmark")
                .font(.caption2.weight(.semibold))
        }
        .buttonStyle(.bordered)
        .controlSize(.mini)
        .help("Remove from queue")
        .accessibilityLabel("Remove \(item.gameName) from queue")
    }

    @ViewBuilder
    private var rowContextMenu: some View {
        if selectedQueueIDs.count > 1, selectedQueueIDs.contains(item.id) {
            let selectedItems = manager.queueItems.filter { selectedQueueIDs.contains($0.id) }
            let removableIDs = Set(selectedItems.filter { $0.status != .building }.map(\.id))
            let retryableIDs = Set(selectedItems.compactMap { queueItem -> String? in
                switch queueItem.status {
                case .failed, .cancelled, .stopped:
                    queueItem.id
                case .idle, .queued, .building, .succeeded:
                    nil
                }
            })

            if !retryableIDs.isEmpty {
                Button {
                    manager.retryQueueItems(ids: retryableIDs)
                } label: {
                    Label("Retry Selected (\(retryableIDs.count))", systemImage: "arrow.clockwise")
                }
            }

            if !removableIDs.isEmpty {
                Button(role: .destructive) {
                    manager.removeQueueItems(ids: removableIDs)
                    onClearSelection()
                } label: {
                    Label("Remove Selected (\(removableIDs.count))", systemImage: "minus.circle")
                }
            }
        } else {
            Button {
                onSelect()
            } label: {
                Label("Inspect Log", systemImage: "doc.text.magnifyingglass")
            }

            Divider()

            switch item.status {
            case .queued:
                Button {
                    withAnimation(.snappy(duration: 0.22)) {
                        manager.moveQueuedItemToTop(id: item.id)
                    }
                } label: {
                    Label("Move to Top", systemImage: "arrow.up.to.line")
                }
                .disabled(!manager.canMoveQueuedItem(id: item.id, direction: -1))

                Button {
                    manager.moveQueuedItem(id: item.id, direction: -1)
                } label: {
                    Label("Move Up", systemImage: "chevron.up")
                }
                .disabled(!manager.canMoveQueuedItem(id: item.id, direction: -1))

                Button {
                    manager.moveQueuedItem(id: item.id, direction: 1)
                } label: {
                    Label("Move Down", systemImage: "chevron.down")
                }
                .disabled(!manager.canMoveQueuedItem(id: item.id, direction: 1))

                Divider()

                Button(role: .destructive) {
                    manager.cancelQueueItem(id: item.id)
                } label: {
                    Label("Remove from Queue", systemImage: "minus.circle")
                }
            case .building:
                Button(role: .destructive) {
                    showCancelActiveConfirm = true
                } label: {
                    Label("Cancel Build", systemImage: "stop.circle")
                }
            case .failed, .cancelled, .stopped:
                Button {
                    manager.retryQueueItem(id: item.id)
                } label: {
                    Label("Retry (Place Next in Line)", systemImage: "arrow.clockwise")
                }

                Button {
                    manager.cancelQueueItem(id: item.id)
                } label: {
                    Label("Remove from Queue", systemImage: "xmark.circle")
                }
            case .succeeded:
                BuiltAppMenuItems(builtApps: builtApps, revealSystemImage: "folder", manager: manager)

                if !builtApps.isEmpty {
                    Divider()
                }

                Button {
                    manager.cancelQueueItem(id: item.id)
                } label: {
                    Label("Remove from Queue", systemImage: "xmark.circle")
                }
            case .idle:
                EmptyView()
            }
        }
    }
}

private struct QueueInsertionLine: View {
    var body: some View {
        HStack(spacing: 0) {
            Circle()
                .fill(Color.accentColor)
                .frame(width: 6, height: 6)
            Rectangle()
                .fill(Color.accentColor)
                .frame(height: 2)
        }
        .accessibilityHidden(true)
    }
}

private struct QueuedRowReorderModifier: ViewModifier {
    let item: BuildQueueItem
    let manager: BuildManager
    let isHoveringActions: Bool
    @Binding var draggingItemID: String?
    @State private var isDropTargeted = false
    @State private var isHovering = false

    private func updateCursor() {
        if draggingItemID == item.id {
            NSCursor.closedHand.set()
        } else if isHovering, !isHoveringActions {
            NSCursor.openHand.set()
        } else {
            NSCursor.arrow.set()
        }
    }

    private var showBottomLine: Bool {
        guard let draggingItemID,
              let fromIdx = manager.queueItems.firstIndex(where: { $0.id == draggingItemID }),
              let toIdx = manager.queueItems.firstIndex(where: { $0.id == item.id })
        else {
            return false
        }
        return fromIdx < toIdx
    }

    func body(content: Content) -> some View {
        if item.status == .queued {
            content
                .opacity(draggingItemID == item.id ? 0.45 : 1.0)
                .overlay(alignment: showBottomLine ? .bottom : .top) {
                    if isDropTargeted, draggingItemID != item.id {
                        QueueInsertionLine()
                            .offset(y: showBottomLine ? 3 : -3)
                            .transition(.opacity)
                    }
                }
                .onHover { hovering in
                    isHovering = hovering
                    updateCursor()
                }
                .onChange(of: draggingItemID) { _, _ in
                    updateCursor()
                }
                .onChange(of: isHoveringActions) { _, _ in
                    updateCursor()
                }
                .onDisappear {
                    if isHovering || draggingItemID == item.id {
                        NSCursor.arrow.set()
                    }
                }
                .onDrag {
                    withAnimation(.easeInOut(duration: 0.12)) {
                        draggingItemID = item.id
                    }
                    return NSItemProvider(object: item.id as NSString)
                }
                .dropDestination(for: String.self) { droppedIDs, _ in
                    withAnimation(.snappy(duration: 0.22)) {
                        draggingItemID = nil
                        isDropTargeted = false
                        guard let payload = droppedIDs.first else { return false }
                        if let sidebarIDs = SidebarDragPayload.decode(payload) {
                            let added = manager.enqueueGames(
                                ids: sidebarIDs,
                                clearCheckboxes: false,
                                startIfIdle: false,
                                insertBeforeTargetID: item.id
                            )
                            return !added.isEmpty
                        }
                        manager.moveQueuedItem(draggedID: payload, toTargetID: item.id)
                        return true
                    }
                } isTargeted: { targeted in
                    withAnimation(.easeInOut(duration: 0.12)) {
                        isDropTargeted = targeted
                    }
                }
        } else if item.status == .building {
            content
                .overlay(alignment: .bottom) {
                    if isDropTargeted {
                        QueueInsertionLine()
                            .offset(y: 3)
                            .transition(.opacity)
                    }
                }
                .dropDestination(for: String.self) { droppedIDs, _ in
                    withAnimation(.snappy(duration: 0.22)) {
                        draggingItemID = nil
                        isDropTargeted = false
                        guard let payload = droppedIDs.first else { return false }
                        if let sidebarIDs = SidebarDragPayload.decode(payload) {
                            let added = manager.enqueueGames(
                                ids: sidebarIDs,
                                clearCheckboxes: false,
                                startIfIdle: false,
                                insertAfterBuilding: true
                            )
                            return !added.isEmpty
                        }
                        manager.moveQueuedItemToTop(id: payload)
                        return true
                    }
                } isTargeted: { targeted in
                    withAnimation(.easeInOut(duration: 0.12)) {
                        isDropTargeted = targeted
                    }
                }
        } else {
            content
        }
    }
}

#if DEBUG
    #Preview("Active Queue") {
        BuildQueueView(
            manager: .previewSample(isBuilding: true),
            showCombinedLog: .constant(false)
        )
        .frame(width: 520, height: 280)
    }

    #Preview("Interrupted Queue — Dark") {
        let manager = BuildManager.previewSample(isBuilding: false)
        manager.queueItems.removeAll()
        manager.restoreResumableQueue(
            from: manager.games.map(\.id),
            buildingID: manager.games.first?.id
        )
        return BuildQueueView(
            manager: manager,
            showCombinedLog: .constant(false)
        )
        .frame(width: 520, height: 260)
        .preferredColorScheme(.dark)
    }

    #Preview("Empty Queue — Large Text") {
        BuildQueueView(
            manager: BuildManager(previewGames: []),
            showCombinedLog: .constant(false)
        )
        .frame(width: 460, height: 220)
        .environment(\.sizeCategory, .accessibilityLarge)
    }
#endif
