import SwiftUI

struct BuildQueueView: View {
    @Bindable var manager: BuildManager
    @Binding var showCombinedLog: Bool
    @State private var showCancelAllConfirm = false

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
                    if !manager.isBuilding, manager.hasRetryableQueueItems {
                        Button("Retry All") {
                            manager.retryAllIncompleteQueueItems()
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .fixedSize()
                        .help("Retry all failed, cancelled, and stopped items in the queue")
                    }

                    if manager.hasFinishedQueueItems {
                        Menu("Clear") {
                            Button("Clear Succeeded") {
                                manager.clearSucceededQueueItems()
                            }
                            .disabled(!manager.hasSucceededQueueItems)

                            Button("Clear All Finished") {
                                manager.clearFinishedQueueItems()
                            }
                        }
                        .menuStyle(.borderedButton)
                        .controlSize(.small)
                        .fixedSize()
                        .help("Clear finished items from the build queue")
                    }

                    Button("Cancel All") {
                        if manager.isBuilding {
                            showCancelAllConfirm = true
                        } else {
                            manager.cancelAllBuilds()
                        }
                    }
                    .tint(.red)
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .fixedSize()
                    .disabled(!manager.hasQueuedOrBuildingItems)
                }
            )

            Divider()

            if !manager.resumableQueueGameIDs.isEmpty, !manager.isBuilding {
                resumableQueueBanner
                Divider()
            }

            if manager.queueItems.isEmpty {
                ContentUnavailableView {
                    Label("No Builds Queued", systemImage: "tray")
                } description: {
                    Text("Select games in the list and click Build Selected or Add Selected to Queue.")
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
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
                                manager: manager,
                                onSelect: {
                                    showCombinedLog = false
                                    manager.inspectQueueItemLog(item.id)
                                }
                            )
                        }
                    }
                    .padding(DesignSpacing.sm)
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
    }

    private var resumableQueueBanner: some View {
        let count = manager.resumableQueueGameIDs.count
        return HStack(spacing: DesignSpacing.sm) {
            Image(systemName: "arrow.clockwise.circle.fill")
                .font(.title3)
                .foregroundStyle(.orange)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text("Interrupted build queue (\(count) \(count == 1 ? "game" : "games"))")
                    .font(.callout.weight(.semibold))
                    .lineLimit(1)
                    .truncationMode(.tail)
                Text("Resume remaining builds from the start or discard.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }

            Spacer(minLength: DesignSpacing.xs)

            Button("Discard") {
                manager.discardInterruptedQueue()
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .fixedSize()
            .help("Discard the saved interrupted build queue")

            Button("Resume Queue") {
                manager.resumeInterruptedQueue()
            }
            .buttonStyle(.borderedProminent)
            .tint(.orange)
            .controlSize(.small)
            .fixedSize()
            .help("Re-queue the interrupted games and start building")
        }
        .padding(.horizontal, DesignSpacing.md)
        .padding(.vertical, DesignSpacing.sm)
        .background(Color.orange.opacity(0.08))
    }
}

private struct BuildQueueRow: View {
    let index: Int
    let item: BuildQueueItem
    let iconURL: URL?
    let iconImage: NSImage?
    let builtApps: [URL]
    let isInspected: Bool
    let manager: BuildManager
    let onSelect: () -> Void
    @State private var showCancelActiveConfirm = false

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
                Button(action: onSelect) {
                    HStack(spacing: DesignSpacing.sm) {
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
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(item.status.color)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(item.status.color.opacity(0.14), in: Capsule())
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
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Inspect log for \(item.gameName), \(item.status.label)")
                .accessibilityValue(item.status == .building ? "\(Int((effectiveProgress * 100).rounded())) percent" : "")
                .accessibilityAddTraits(isInspected ? .isSelected : [])

                actionButton
                    .fixedSize()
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
                .fill(isInspected ? Color.accentColor.opacity(0.12) : DesignSurface.panelChrome)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 7)
                .strokeBorder(isInspected ? Color.accentColor.opacity(0.45) : Color.secondary.opacity(0.15), lineWidth: 1)
        )
        .contextMenu {
            rowContextMenu
        }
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
            Button {
                manager.cancelQueueItem(id: item.id)
            } label: {
                Image(systemName: "minus")
                    .font(.caption.weight(.semibold))
            }
            .buttonStyle(.bordered)
            .controlSize(.mini)
            .help("Remove from queue")
            .accessibilityLabel("Remove \(item.gameName) from queue")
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
        .help("Dismiss from queue")
        .accessibilityLabel("Dismiss \(item.gameName) from queue")
    }

    @ViewBuilder
    private var rowContextMenu: some View {
        Button {
            onSelect()
        } label: {
            Label("Inspect Log", systemImage: "doc.text.magnifyingglass")
        }

        Divider()

        switch item.status {
        case .queued:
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
                Label("Dismiss from Queue", systemImage: "xmark.circle")
            }
        case .succeeded:
            BuiltAppMenuItems(builtApps: builtApps, revealSystemImage: "folder", manager: manager)

            if !builtApps.isEmpty {
                Divider()
            }

            Button {
                manager.cancelQueueItem(id: item.id)
            } label: {
                Label("Dismiss from Queue", systemImage: "xmark.circle")
            }
        case .idle:
            EmptyView()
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

    #Preview("Resumable Banner — Dark") {
        let manager = BuildManager(previewGames: [])
        manager.resumableQueueGameIDs = ["g1", "g2"]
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
