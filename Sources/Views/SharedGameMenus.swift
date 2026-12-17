import SwiftUI

struct BuiltAppMenuItems: View {
    let builtApps: [URL]
    let revealSystemImage: String
    var showDisabledPlaceholders: Bool = false
    let manager: BuildManager

    var body: some View {
        if builtApps.isEmpty {
            if showDisabledPlaceholders {
                Button {} label: {
                    Label("Launch .app (Not Built)", systemImage: "play.fill")
                }
                .disabled(true)

                Button {} label: {
                    Label("Reveal .app in Finder", systemImage: revealSystemImage)
                }
                .disabled(true)
            }
        } else if builtApps.count == 1, let appURL = builtApps.first {
            Button {
                manager.launchApp(at: appURL)
            } label: {
                Label("Launch \(appURL.deletingPathExtension().lastPathComponent)", systemImage: "play.fill")
            }

            Button {
                manager.revealInFinder(appURL)
            } label: {
                Label("Reveal .app in Finder", systemImage: revealSystemImage)
            }
        } else {
            Menu {
                ForEach(builtApps, id: \.self) { appURL in
                    Button(appURL.deletingPathExtension().lastPathComponent) {
                        manager.launchApp(at: appURL)
                    }
                }
            } label: {
                Label("Launch .app", systemImage: "play.fill")
            }

            Menu {
                ForEach(builtApps, id: \.self) { appURL in
                    Button(appURL.deletingPathExtension().lastPathComponent) {
                        manager.revealInFinder(appURL)
                    }
                }
            } label: {
                Label("Reveal .app in Finder", systemImage: revealSystemImage)
            }
        }
    }
}

struct EditEnvMenuItem: View {
    let game: GameEntry
    let manager: BuildManager

    var body: some View {
        let hasTitleID = manager.effectiveTitleID(for: game) != nil
        Button {
            manager.pendingEnvEditorGame = game
        } label: {
            Label(hasTitleID ? "Edit env.txt…" : "Edit env.txt… (Title ID Required)", systemImage: "slider.horizontal.3")
        }
        .disabled(!hasTitleID)
    }
}

struct EditCustomBuildScriptMenuItem: View {
    let game: GameEntry
    let manager: BuildManager

    var body: some View {
        let hasCustomBuild = game.customBuildScriptURL != nil
        Button {
            manager.pendingCustomBuildEditorGame = game
        } label: {
            Label(hasCustomBuild ? "Edit build.sh…" : "Create build.sh…", systemImage: "terminal")
        }
    }
}

struct GameMenuActions: View {
    let game: GameEntry
    let manager: BuildManager
    var includeBuildAction: Bool = false

    var body: some View {
        let builtApps = game.builtAppURLs
        let workFolders = game.workFolders

        if includeBuildAction {
            if game.status == .building {
                Button(role: .destructive) {
                    manager.cancelQueueItem(id: game.id)
                } label: {
                    Label("Cancel Build", systemImage: "stop.fill")
                }
            } else {
                Button {
                    manager.buildSingle(game.id)
                } label: {
                    let displayName = manager.effectiveAppName(for: game)
                    if manager.isBuilding {
                        Label(
                            game.status == .queued ? "Remove \(displayName) from Queue" : "Add \(displayName) to Queue",
                            systemImage: game.status == .queued ? "minus.circle" : "plus.circle"
                        )
                    } else {
                        Label("Build \(displayName)", systemImage: "hammer")
                    }
                }

                if !manager.isBuilding, game.status != .queued {
                    Button {
                        _ = manager.enqueueGames(ids: [game.id], clearCheckboxes: false, startIfIdle: false)
                    } label: {
                        let displayName = manager.effectiveAppName(for: game)
                        Label("Stage \(displayName) in Queue", systemImage: "tray.and.arrow.down")
                    }
                }
            }

            Divider()
        }

        BuiltAppMenuItems(
            builtApps: builtApps,
            revealSystemImage: "arrow.up.forward.app",
            showDisabledPlaceholders: true,
            manager: manager
        )

        Button {
            manager.revealInFinder(game.folderURL)
        } label: {
            Label("Reveal Source Folder in Finder", systemImage: "folder")
        }

        Divider()

        EditEnvMenuItem(game: game, manager: manager)
        EditCustomBuildScriptMenuItem(game: game, manager: manager)

        Menu {
            let current = manager.workFolderCleanupOverride(for: game.id)
            let defaultLabel = "Default (\(manager.workFolderRetentionPolicy.label))"
            ForEach(PostBuildCleanupPolicy.allCases, id: \.self) { policy in
                Button {
                    manager.setWorkFolderCleanupOverride(policy, for: game.id)
                } label: {
                    if current == policy {
                        Label(policy == .useDefault ? defaultLabel : policy.label, systemImage: "checkmark")
                    } else {
                        Text(policy == .useDefault ? defaultLabel : policy.label)
                    }
                }
            }
        } label: {
            Label("Build Folders After Build", systemImage: "folder.badge.gearshape")
        }

        if !builtApps.isEmpty || !workFolders.isEmpty {
            Divider()

            if !builtApps.isEmpty {
                Button(role: .destructive) {
                    manager.pendingCleanBuiltAppGame = game
                } label: {
                    Label("Move Built .app to Trash…", systemImage: "trash")
                }
                .disabled(manager.isBuilding)
            }

            if !workFolders.isEmpty {
                Button(role: .destructive) {
                    manager.pendingCleanFoldersGame = game
                } label: {
                    Label(
                        "Delete Build Folders (\(workFolders.count))…",
                        systemImage: "folder.badge.minus"
                    )
                }
                .disabled(manager.isBuilding)
            }
        }
    }
}
