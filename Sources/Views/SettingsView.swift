import AppKit
import SwiftUI

struct SettingsView: View {
    @Bindable var manager: BuildManager

    private enum SettingsTab: String, CaseIterable, Identifiable {
        case general
        case buildTools
        case healthCheck

        var id: String {
            rawValue
        }

        var title: String {
            switch self {
            case .general: "General Settings"
            case .buildTools: "Nxnative Build Tools"
            case .healthCheck: "Environment Health Check"
            }
        }

        var systemImage: String {
            switch self {
            case .general: "gearshape"
            case .buildTools: "wrench.and.screwdriver"
            case .healthCheck: "stethoscope"
            }
        }
    }

    @SceneStorage("settingsSelectedTab") private var selectedTab: SettingsTab = .general

    var body: some View {
        VStack(spacing: 0) {
            settingsTabBar
            Divider()

            Group {
                switch selectedTab {
                case .general:
                    GeneralSettingsTab(manager: manager)
                case .buildTools:
                    BuildToolsSettingsTab(manager: manager)
                case .healthCheck:
                    HealthCheckSettingsTab(manager: manager)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .navigationTitle("nxCompile Settings")
        .frame(
            minWidth: 620, idealWidth: 640, maxWidth: .infinity, minHeight: 520, idealHeight: 700,
            maxHeight: .infinity
        )
        .background(SettingsWindowAccessor())
        .task {
            if let requested = manager.requestedSettingsTab,
               let tab = SettingsTab(rawValue: requested)
            {
                selectedTab = tab
                manager.requestedSettingsTab = nil
            }
            manager.runPreflightChecks()
            manager.refreshNXNativeRepoStatus()
        }
        .onChange(of: manager.requestedSettingsTab) { _, requested in
            if let requested, let tab = SettingsTab(rawValue: requested) {
                selectedTab = tab
                manager.requestedSettingsTab = nil
            }
        }
        .onChange(of: manager.nxnativeRepoPath) { _, _ in
            manager.refreshNXNativeRepoStatus()
            manager.runPreflightChecks()
        }
        .onChange(of: manager.sourcesPath) { _, _ in
            manager.runPreflightChecks()
        }
        .onChange(of: manager.prodKeysPath) { _, _ in
            manager.runPreflightChecks()
        }
        .onChange(of: manager.extraPath) { _, _ in
            manager.runPreflightChecks()
        }
    }

    private var settingsTabBar: some View {
        HStack(spacing: DesignSpacing.xs) {
            ForEach(SettingsTab.allCases) { tab in
                let isSelected = selectedTab == tab
                Button {
                    selectedTab = tab
                } label: {
                    HStack(spacing: DesignSpacing.xs) {
                        Image(systemName: tab.systemImage)
                            .font(.callout)
                            .symbolVariant(isSelected ? .fill : .none)
                        Text(tab.title)
                            .font(.callout.weight(isSelected ? .semibold : .medium))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .padding(.horizontal, DesignSpacing.sm)
                    .background(
                        RoundedRectangle(cornerRadius: 7)
                            .fill(isSelected ? Color.accentColor.opacity(0.14) : Color.clear)
                    )
                    .contentShape(.rect(cornerRadius: 7))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .accessibilityLabel(tab.title)
            }
        }
        .frame(maxWidth: 420)
        .frame(maxWidth: .infinity)
        .padding(.vertical, DesignSpacing.sm)
        .background(DesignSurface.panelChrome)
    }
}

private struct SettingsWindowAccessor: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        Task { @MainActor in
            configureWindow(view.window)
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        Task { @MainActor in
            configureWindow(nsView.window)
        }
    }

    @MainActor
    private func configureWindow(_ window: NSWindow?) {
        guard let window else { return }
        if !window.styleMask.contains(.resizable) {
            window.styleMask.insert(.resizable)
        }
        window.minSize = NSSize(width: 620, height: 520)
    }
}

private struct GeneralSettingsTab: View {
    @Bindable var manager: BuildManager
    @State private var showResetConfirm = false
    @State private var showCleanExistingConfirm = false
    @State private var existingWorkFoldersBytes: Int64?

    private var totalWorkFolderCount: Int {
        manager.games.reduce(0) { $0 + $1.workFolders.count }
    }

    var body: some View {
        Form {
            Section("Game Folders") {
                SettingsPathRow(
                    title: "Game Sources Folder",
                    path: $manager.sourcesPath,
                    chooseTitle: "Choose Game Sources Folder",
                    chooseDirectories: true,
                    isDisabled: manager.isBuilding,
                    helperText: "Folder containing your Switch game files (.nsp, .xci, .nsz, .nup).",
                    onReveal: { manager.revealInFinder($0) }
                )

                VStack(alignment: .leading, spacing: DesignSpacing.sm) {
                    Picker("Save Built Games To", selection: $manager.outputMode) {
                        ForEach(BuildOutputMode.allCases, id: \.self) { mode in
                            Text(mode.label).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .disabled(manager.isBuilding)

                    if manager.outputMode == .applications {
                        HStack(spacing: DesignSpacing.sm) {
                            SettingsPathStatusLabel(
                                path: BuildManager.defaultGamesRootPath,
                                isDirectory: true
                            )
                            Spacer()
                            Button {
                                manager.revealInFinder(URL(fileURLWithPath: BuildManager.defaultGamesRootPath))
                            } label: {
                                Label("Open", systemImage: "folder")
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .help("Reveal /Applications in Finder")
                            .accessibilityLabel("Open Applications folder in Finder")
                        }
                        Text("Built .app games are saved directly in /Applications.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        SettingsPathRow(
                            title: "Custom Output Folder",
                            path: $manager.customGamesRootPath,
                            chooseTitle: "Choose Custom Output Folder",
                            chooseDirectories: true,
                            isDisabled: manager.isBuilding,
                            helperText: "Built .app games are saved in a named subfolder here.",
                            onReveal: { manager.revealInFinder($0) }
                        )
                    }
                }

                VStack(alignment: .leading, spacing: DesignSpacing.xs) {
                    Toggle("Delete build folders after successful build", isOn: $manager.deleteWorkFoldersAfterBuild)
                        .disabled(manager.isBuilding)
                        .help("Automatically remove *_build and *_survey work folders when a build succeeds")

                    Text("Intermediate work folders are kept by default for faster rebuilds. Failed or cancelled builds always keep their folders for debugging. You can override this per game in Technical Details.")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    if totalWorkFolderCount > 0 {
                        Button(role: .destructive) {
                            existingWorkFoldersBytes = nil
                            showCleanExistingConfirm = true
                            let folders = manager.games.flatMap(\.workFolders)
                            Task.detached(priority: .utility) {
                                let total = BuildManager.workFoldersSizeBytes(for: folders)
                                await MainActor.run {
                                    existingWorkFoldersBytes = total
                                }
                            }
                        } label: {
                            Label(
                                "Delete Existing Build Folders (\(totalWorkFolderCount))…",
                                systemImage: "folder.badge.minus"
                            )
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .disabled(manager.isBuilding)
                        .padding(.top, DesignSpacing.xs)
                    }
                }
            }

            Section {
                HStack {
                    Button("Reset Settings…") {
                        showResetConfirm = true
                    }
                    .disabled(manager.isBuilding)
                    .help("Restore all folder paths and build tool settings to defaults")

                    Spacer()

                    Button("Rescan Library") {
                        manager.loadGames()
                    }
                    .disabled(manager.isBuilding)
                    .help("Rescan your game sources and built apps")
                }
            }
        }
        .formStyle(.grouped)
        .confirmationDialog(
            "Reset all settings to defaults?",
            isPresented: $showResetConfirm,
            titleVisibility: .visible
        ) {
            Button("Reset Settings", role: .destructive) {
                manager.resetPathsToDefaults()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(
                "This resets Save Built Apps To back to Applications and clears your custom Game Sources, NXNative, Keys, Signing, and Tool Folder settings."
            )
        }
        .confirmationDialog(
            "Delete all existing build folders?",
            isPresented: $showCleanExistingConfirm,
            titleVisibility: .visible
        ) {
            Button("Delete Permanently", role: .destructive) {
                manager.cleanAllBuildFolders()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            let sizeText = existingWorkFoldersBytes.map { " (\($0 > 0 ? manager.formatBytes($0) : "0 bytes"))" } ?? " (calculating size…)"
            Text("This will permanently delete \(totalWorkFolderCount) *_build / *_survey folder(s)\(sizeText) across all games to free disk space. They will be recreated on the next build.")
        }
    }
}

private struct BuildToolsSettingsTab: View {
    @Bindable var manager: BuildManager

    var body: some View {
        Form {
            Section("NXNative") {
                SettingsPathRow(
                    title: "NXNative Folder",
                    path: $manager.nxnativeRepoPath,
                    chooseTitle: "Choose NXNative Folder",
                    chooseDirectories: true,
                    isDisabled: manager.isBuilding,
                    helperText: "Local nxnative folder used to convert and package games.",
                    isValidOverride: PreflightChecker.isValidRepoRoot(
                        URL(
                            fileURLWithPath: manager.nxnativeRepoPath.trimmingCharacters(
                                in: .whitespacesAndNewlines
                            )
                        )
                    ),
                    foundText: "Ready to build",
                    missingText: "Missing required build scripts (build_ipa_from_nsp.py or settings.tsv)",
                    onReveal: { manager.revealInFinder($0) }
                )

                repoStatusRow
            }

            Section("Keys & Signing") {
                SettingsPathRow(
                    title: "Switch 1 Keys (prod.keys)",
                    path: $manager.prodKeysPath,
                    chooseTitle: "Choose prod.keys",
                    chooseDirectories: false,
                    isDisabled: manager.isBuilding,
                    helperText: "Only needed for Switch 1 games. Switch 2 games build without it.",
                    isOptional: true,
                    foundText: "Keys file found",
                    missingText: "Optional — not selected",
                    onReveal: { manager.revealInFinder($0) }
                )

                VStack(alignment: .leading, spacing: DesignSpacing.xs) {
                    Text("App Signing Identity (Optional)")
                        .font(.callout.weight(.medium))
                    TextField(
                        "App Signing Identity",
                        text: $manager.macSignIdentity,
                        prompt: Text("Leave blank unless you have a local signing certificate")
                    )
                    .labelsHidden()
                    .multilineTextAlignment(.leading)
                    .textFieldStyle(.roundedBorder)
                    .disabled(manager.isBuilding)
                    .accessibilityLabel("App Signing Identity")
                    .accessibilityHint("Optional local macOS signing certificate name")
                    Text("Optional: signs built apps with a local macOS certificate.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Section("Advanced") {
                VStack(alignment: .leading, spacing: DesignSpacing.xs) {
                    Text("Additional Tool Folders (PATH)")
                        .font(.callout.weight(.medium))
                    TextField("", text: $manager.extraPath)
                        .labelsHidden()
                        .multilineTextAlignment(.leading)
                        .textFieldStyle(.roundedBorder)
                        .disabled(manager.isBuilding)
                        .accessibilityLabel("Additional Tool Folders")
                        .accessibilityHint(
                            "Colon-separated folders searched for build tools like Homebrew or Python"
                        )
                    Text("Extra folders searched for tools like Homebrew or Python (separated by :).")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
    }

    private var repoStatusRow: some View {
        VStack(alignment: .leading, spacing: DesignSpacing.xs) {
            HStack(spacing: DesignSpacing.sm) {
                if let status = manager.repoStatus {
                    MetadataPill(
                        icon: "arrow.triangle.branch", text: "\(status.branch) · \(status.commitHash)"
                    )
                } else {
                    Text("Version info unavailable")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                if manager.isPullingRepoUpdates {
                    ProgressView()
                        .controlSize(.small)
                }

                Button {
                    manager.pullNXNativeRepoUpdates()
                } label: {
                    Label("Update NXNative", systemImage: "arrow.down.circle")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(manager.isBuilding || manager.isPullingRepoUpdates || manager.repoStatus == nil)
                .help("Download the latest updates for your NXNative folder")
                .accessibilityLabel("Update NXNative folder")
            }

            if let message = manager.repoUpdateMessage, !message.isEmpty {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
    }
}

private struct HealthCheckSettingsTab: View {
    @Bindable var manager: BuildManager

    var body: some View {
        Form {
            Section {
                PreflightDiagnosticsView(manager: manager)
            }
        }
        .formStyle(.grouped)
    }
}

private struct SettingsPathRow: View {
    let title: String
    @Binding var path: String
    let chooseTitle: String
    let chooseDirectories: Bool
    let isDisabled: Bool
    var helperText: String?
    var isValidOverride: Bool?
    var isOptional: Bool = false
    var foundText: String = "Folder found"
    var missingText: String = "Folder not found"
    let onReveal: (URL) -> Void

    private var existsOnDisk: Bool {
        var isDir: ObjCBool = false
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        return FileManager.default.fileExists(atPath: trimmed, isDirectory: &isDir)
            && isDir.boolValue == chooseDirectories
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DesignSpacing.sm) {
            Text(title)
                .font(.callout.weight(.medium))

            HStack(spacing: DesignSpacing.sm) {
                TextField("", text: $path)
                    .labelsHidden()
                    .multilineTextAlignment(.leading)
                    .textFieldStyle(.roundedBorder)
                    .disabled(isDisabled)
                    .accessibilityLabel(title)

                Button("Choose…") {
                    choosePath()
                }
                .disabled(isDisabled)
                .accessibilityLabel("Choose \(title)")

                Button {
                    let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !trimmed.isEmpty else { return }
                    onReveal(URL(fileURLWithPath: trimmed))
                } label: {
                    Image(systemName: "folder")
                }
                .disabled(!existsOnDisk)
                .help("Reveal in Finder")
                .accessibilityLabel("Reveal \(title) in Finder")
            }

            if let helperText {
                Text(helperText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            SettingsPathStatusLabel(
                path: path,
                isDirectory: chooseDirectories,
                isValidOverride: isValidOverride,
                isOptional: isOptional,
                foundText: foundText,
                missingText: missingText
            )
        }
    }

    private func choosePath() {
        let panel = NSOpenPanel()
        panel.title = chooseTitle
        panel.canChooseFiles = !chooseDirectories
        panel.canChooseDirectories = chooseDirectories
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = chooseDirectories
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            let initialURL =
                chooseDirectories
                    ? URL(fileURLWithPath: trimmed)
                    : URL(fileURLWithPath: trimmed).deletingLastPathComponent()
            if FileManager.default.fileExists(atPath: initialURL.path) {
                panel.directoryURL = initialURL
            }
        }
        if panel.runModal() == .OK, let url = panel.url {
            path = url.path
        }
    }
}

private struct SettingsPathStatusLabel: View {
    let path: String
    let isDirectory: Bool
    var isValidOverride: Bool?
    var isOptional: Bool = false
    var foundText: String = "Folder found"
    var missingText: String = "Folder not found"

    private var isValid: Bool {
        if let isValidOverride {
            return isValidOverride
        }
        var isDir: ObjCBool = false
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        return FileManager.default.fileExists(atPath: trimmed, isDirectory: &isDir)
            && isDir.boolValue == isDirectory
    }

    var body: some View {
        let iconName =
            isValid
                ? "checkmark.circle.fill" : (isOptional ? "info.circle" : "exclamationmark.triangle.fill")
        let tint: Color = isValid ? .green : (isOptional ? .secondary : .orange)
        Label(isValid ? foundText : missingText, systemImage: iconName)
            .font(.caption)
            .foregroundStyle(tint)
    }
}

#if DEBUG
    #Preview("Settings — Tabbed") {
        let manager = BuildManager(previewGames: [])
        manager.repoStatus = NXNativeRepoStatus(branch: "main", commitHash: "a1b2c3d")
        return SettingsView(manager: manager)
    }

    #Preview("Settings — General (Light)") {
        let manager = BuildManager(previewGames: [])
        return GeneralSettingsTab(manager: manager)
            .frame(width: 600, height: 420)
    }

    #Preview("Settings — Build Tools (Dark)") {
        let manager = BuildManager(previewGames: [])
        manager.repoStatus = NXNativeRepoStatus(branch: "main", commitHash: "a1b2c3d")
        return BuildToolsSettingsTab(manager: manager)
            .frame(width: 600, height: 480)
            .preferredColorScheme(.dark)
    }

    #Preview("Settings — Health Check") {
        let manager = BuildManager(previewGames: [])
        manager.preflightChecks = [
            PreflightCheckItem(
                id: "nxnative-repo", title: "NXNative Repository", status: .passed,
                detail: "Found scripts/build_ipa_from_nsp.py & dm/games/settings.tsv", isRequired: true
            ),
            PreflightCheckItem(
                id: "prod-keys", title: "Switch 1 Keys (prod.keys)", status: .warning,
                detail: "Not found (Switch 2 builds work without it)", isRequired: false
            ),
        ]
        return HealthCheckSettingsTab(manager: manager)
            .frame(width: 600, height: 420)
    }
#endif
