import AppKit
import SwiftUI

struct ContentView: View {
    @Bindable var manager: BuildManager
    @State private var showCombinedLog = false
    @State private var showCleanAllFoldersConfirm = false
    @State private var presentCleanAllDialog = false
    @State private var cleanAllFoldersBytes: Int64?
    @State private var presentCleanGameDialog = false
    @State private var cleanGameFoldersBytes: Int64?

    private var totalWorkFolderCount: Int {
        manager.games.reduce(0) { $0 + $1.workFolders.count }
    }

    var body: some View {
        PersistentSplitView(
            isVertical: true,
            autosaveName: "MainWindowHSplitView",
            defaultPosition: { $0.width / 2 },
            minFirstThickness: 550,
            minSecondThickness: 420
        ) {
            SidebarPaneView(
                manager: manager,
                showCleanAllFoldersConfirm: $showCleanAllFoldersConfirm
            )
        } second: {
            PersistentSplitView(
                isVertical: false,
                autosaveName: "RightPaneVSplitView",
                defaultPosition: { _ in DesignLayout.gameCardHeight },
                minFirstThickness: 140,
                minSecondThickness: 220
            ) {
                BuildQueueView(manager: manager, showCombinedLog: $showCombinedLog)
            } second: {
                LogPaneView(manager: manager, showCombinedLog: $showCombinedLog)
            }
        }
        .frame(minWidth: 1100, idealWidth: 1320, minHeight: 680)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            if !manager.isBuilding {
                manager.loadGames()
            }
        }
        .confirmationDialog(
            "Delete all build folders?",
            isPresented: $presentCleanAllDialog,
            titleVisibility: .visible
        ) {
            Button("Delete Permanently", role: .destructive) {
                showCleanAllFoldersConfirm = false
                manager.cleanAllBuildFolders()
            }
            Button("Cancel", role: .cancel) {
                showCleanAllFoldersConfirm = false
            }
        } message: {
            let sizeText = cleanAllFoldersBytes.map { " (\($0 > 0 ? manager.formatBytes($0) : "0 bytes"))" } ?? ""
            Text("This will permanently delete \(totalWorkFolderCount) *_build / *_survey folder(s)\(sizeText) across all games to free disk space. They will be recreated on the next build.")
        }
        .onChange(of: showCleanAllFoldersConfirm) { _, isPresented in
            guard isPresented else {
                presentCleanAllDialog = false
                cleanAllFoldersBytes = nil
                return
            }
            cleanAllFoldersBytes = nil
            let folders = manager.games.flatMap(\.workFolders)
            Task {
                let total = await Task.detached(priority: .userInitiated) {
                    BuildManager.workFoldersSizeBytes(for: folders)
                }.value
                guard showCleanAllFoldersConfirm else { return }
                cleanAllFoldersBytes = total
                presentCleanAllDialog = true
            }
        }
        .onChange(of: manager.pendingCleanFoldersGame?.id) { _, gameID in
            guard let gameID,
                  let game = manager.games.first(where: { $0.id == gameID })
            else {
                presentCleanGameDialog = false
                cleanGameFoldersBytes = nil
                return
            }
            cleanGameFoldersBytes = nil
            let folders = game.workFolders
            Task {
                let total = await Task.detached(priority: .userInitiated) {
                    BuildManager.workFoldersSizeBytes(for: folders)
                }.value
                guard manager.pendingCleanFoldersGame?.id == gameID else { return }
                cleanGameFoldersBytes = total
                presentCleanGameDialog = true
            }
        }
        .confirmationDialog(
            "Delete build folders?",
            isPresented: Binding(
                get: { presentCleanGameDialog && manager.pendingCleanFoldersGame != nil },
                set: {
                    if !$0 {
                        presentCleanGameDialog = false
                        manager.pendingCleanFoldersGame = nil
                    }
                }
            ),
            titleVisibility: .visible
        ) {
            Button("Delete Permanently", role: .destructive) {
                if let game = manager.pendingCleanFoldersGame {
                    manager.cleanBuildFolders(for: game)
                }
                presentCleanGameDialog = false
                manager.pendingCleanFoldersGame = nil
            }
            Button("Cancel", role: .cancel) {
                presentCleanGameDialog = false
                manager.pendingCleanFoldersGame = nil
            }
        } message: {
            if let game = manager.pendingCleanFoldersGame {
                let names = game.workFolders.map(\.lastPathComponent).joined(separator: ", ")
                let sizeText = cleanGameFoldersBytes.map { " (\($0 > 0 ? manager.formatBytes($0) : "0 bytes"))" } ?? ""
                Text("This will permanently delete \(names)\(sizeText) in \(game.name) to free disk space. They will be recreated on the next build.")
            }
        }
        .confirmationDialog(
            "Move built .app to Trash?",
            isPresented: Binding(
                get: { manager.pendingCleanBuiltAppGame != nil },
                set: {
                    if !$0 {
                        manager.pendingCleanBuiltAppGame = nil
                    }
                }
            ),
            titleVisibility: .visible
        ) {
            Button("Move to Trash", role: .destructive) {
                if let game = manager.pendingCleanBuiltAppGame {
                    manager.cleanBuiltApps(for: game)
                }
                manager.pendingCleanBuiltAppGame = nil
            }
            Button("Cancel", role: .cancel) {
                manager.pendingCleanBuiltAppGame = nil
            }
        } message: {
            if let game = manager.pendingCleanBuiltAppGame {
                let names = game.builtAppURLs.map(\.lastPathComponent).joined(separator: ", ")
                Text("This will move \(names) to the Trash. Source files in _sources will not be affected.")
            }
        }
        .sheet(item: $manager.pendingEnvEditorGame) { game in
            EnvEditorSheet(game: game, manager: manager)
        }
        .sheet(item: $manager.pendingCustomBuildEditorGame) { game in
            CustomBuildScriptEditorSheet(game: game, manager: manager)
        }
        .sheet(isPresented: $manager.showOnboardingSheet) {
            OnboardingSetupSheet(manager: manager)
        }
        .overlay(alignment: .bottom) {
            if let toast = manager.queueToast {
                HStack(spacing: DesignSpacing.sm) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                        .accessibilityHidden(true)

                    Text(toast.message)
                        .font(.callout.weight(.medium))
                        .lineLimit(1)

                    Button {
                        manager.dismissQueueToast()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.borderless)
                    .help("Dismiss notification")
                    .accessibilityLabel("Dismiss queue notification")
                }
                .padding(.horizontal, DesignSpacing.md)
                .padding(.vertical, DesignSpacing.sm)
                .background(DesignSurface.panelChrome, in: Capsule())
                .overlay(
                    Capsule()
                        .strokeBorder(Color.secondary.opacity(0.2), lineWidth: 1)
                )
                .padding(.bottom, DesignSpacing.lg)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .accessibilityElement(children: .combine)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: manager.queueToast?.id)
    }
}

#if DEBUG
    #Preview("Populated — Active Build") {
        ContentView(manager: .previewSample(isBuilding: true))
    }

    #Preview("Empty State — Dark Mode") {
        ContentView(manager: BuildManager(previewGames: []))
            .preferredColorScheme(.dark)
    }
#endif
