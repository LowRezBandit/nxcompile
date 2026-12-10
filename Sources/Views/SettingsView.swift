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
            case .general: "General"
            case .buildTools: "Build Tools"
            case .healthCheck: "Health Check"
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
            minWidth: 620, idealWidth: 660, maxWidth: .infinity, minHeight: 560, idealHeight: 880,
            maxHeight: .infinity
        )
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
        .onChange(of: manager.outputMode) { _, _ in
            manager.runPreflightChecks()
        }
        .onChange(of: manager.customGamesRootPath) { _, _ in
            manager.runPreflightChecks()
        }
        .onChange(of: manager.buildRootMode) { _, _ in
            manager.runPreflightChecks()
        }
        .onChange(of: manager.customBuildRootPath) { _, _ in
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

private struct GeneralSettingsTab: View {
    @Bindable var manager: BuildManager
    @State private var showResetConfirm = false
    @State private var showCleanExistingConfirm = false
    @State private var isCalculatingWorkFoldersSize = false
    @State private var existingWorkFoldersBytes: Int64?

    private var totalWorkFolderCount: Int {
        manager.games.reduce(0) { $0 + $1.workFolders.count }
    }

    var body: some View {
        Form {
            Section("Game Sources") {
                SettingsPathRow(
                    title: "Game Sources Folder",
                    path: $manager.sourcesPath,
                    chooseTitle: "Choose Game Sources Folder",
                    chooseDirectories: true,
                    isDisabled: manager.isBuilding,
                    helperText: "Folder containing your Switch game dumps (.nsp, .xci, .nsz, .nup).",
                    onReveal: { manager.revealInFinder($0) }
                )

                if let unmounted = PreflightChecker.unmountedVolumeName(for: manager.sourcesURL) {
                    SettingsInlineNotice(
                        message: "Volume '\(unmounted)' is not mounted.",
                        systemImage: "exclamationmark.triangle.fill",
                        tint: .orange
                    )
                }

                VStack(alignment: .leading, spacing: DesignSpacing.xs) {
                    Toggle("Reconnect network drives on launch", isOn: $manager.autoReconnectNetworkDrives)
                        .disabled(manager.isBuilding)
                        .help("Automatically try to remount saved SMB/network drives when nxCompile opens")

                    Text(
                        "Uses saved drive bookmarks to wake sleeping SMB shares on startup. Leave off if you open nxCompile away from your network."
                    )
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                }
            }

            Section("Built Games Output") {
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
                        Text("New builds are saved directly into /Applications.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        SettingsPathRow(
                            title: "Custom Output Folder",
                            path: $manager.customGamesRootPath,
                            chooseTitle: "Choose Custom Output Folder",
                            chooseDirectories: true,
                            isDisabled: manager.isBuilding,
                            onReveal: { manager.revealInFinder($0) }
                        )

                        VStack(alignment: .leading, spacing: DesignSpacing.xs) {
                            Toggle(
                                "Save games directly in folder without a named subdirectory",
                                isOn: $manager.customOutputFlatLayout
                            )
                            .disabled(manager.isBuilding)
                            .help(
                                "Save new builds directly inside the custom output folder instead of <GameName>/<GameName>.app"
                            )

                            Text(
                                manager.useFlatOutputLayout
                                    ? "New builds are saved directly in this folder (<Folder>/<GameName>.app). Existing games stay where they were built until rebuilt or moved."
                                    : "New builds are saved in a named subfolder (<Folder>/<GameName>/<GameName>.app). Existing games stay where they were built until rebuilt or moved."
                            )
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        }

                        if let unmounted = PreflightChecker.unmountedVolumeName(for: manager.gamesRootURL) {
                            SettingsInlineNotice(
                                message: "Volume '\(unmounted)' is not mounted.",
                                systemImage: "exclamationmark.triangle.fill",
                                tint: .orange
                            )
                        }
                    }
                }
            }

            Section("Intermediate Build Files") {
                VStack(alignment: .leading, spacing: DesignSpacing.sm) {
                    Picker("Intermediate Build Folder", selection: $manager.buildRootMode) {
                        ForEach(BuildRootMode.allCases, id: \.self) { mode in
                            Text(mode.label).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .disabled(manager.isBuilding)

                    if manager.buildRootMode == .insideSource {
                        Text(
                            "Intermediate *_build and *_survey folders are created inside each game's source folder."
                        )
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                        if PreflightChecker.isNetworkVolume(manager.sourcesURL) {
                            SettingsInlineNotice(
                                message:
                                "Game Sources Folder is on a network volume. Choose Custom Folder on a local SSD for faster builds.",
                                systemImage: "externaldrive.connected.to.line.below",
                                tint: .orange
                            )
                        }
                    } else {
                        SettingsPathRow(
                            title: "Custom Build Folder",
                            path: $manager.customBuildRootPath,
                            chooseTitle: "Choose Intermediate Build Folder",
                            chooseDirectories: true,
                            isDisabled: manager.isBuilding,
                            helperText:
                            "Use a fast local SSD when your Switch game files live on a slower or network drive.",
                            onReveal: { manager.revealInFinder($0) }
                        )

                        if let buildRootURL = manager.customBuildRootURL,
                           let unmounted = PreflightChecker.unmountedVolumeName(for: buildRootURL)
                        {
                            SettingsInlineNotice(
                                message: "Volume '\(unmounted)' is not mounted.",
                                systemImage: "exclamationmark.triangle.fill",
                                tint: .orange
                            )
                        }
                    }
                }

                VStack(alignment: .leading, spacing: DesignSpacing.sm) {
                    Picker("After Successful Build", selection: $manager.workFolderRetentionPolicy) {
                        ForEach(WorkFolderRetentionPolicy.allCases, id: \.self) { policy in
                            Text(policy.label).tag(policy)
                        }
                    }
                    .pickerStyle(.segmented)
                    .disabled(manager.isBuilding)
                    .help(
                        "Controls whether *_build and *_survey folders are kept, trimmed to shader cache only, or deleted after a successful build"
                    )

                    RetentionPolicyGuide(selectedPolicy: manager.workFolderRetentionPolicy)

                    if totalWorkFolderCount > 0 {
                        Button(role: .destructive) {
                            isCalculatingWorkFoldersSize = true
                            existingWorkFoldersBytes = nil
                            let folders = manager.games.flatMap(\.workFolders)
                            Task {
                                let total = await Task.detached(priority: .userInitiated) {
                                    BuildManager.workFoldersSizeBytes(for: folders)
                                }.value
                                existingWorkFoldersBytes = total
                                isCalculatingWorkFoldersSize = false
                                showCleanExistingConfirm = true
                            }
                        } label: {
                            Label(
                                isCalculatingWorkFoldersSize
                                    ? "Calculating Size…"
                                    : "Delete Existing Build Folders (\(totalWorkFolderCount))…",
                                systemImage: "folder.badge.minus"
                            )
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .disabled(manager.isBuilding || isCalculatingWorkFoldersSize)
                        .padding(.top, DesignSpacing.xs)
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
                            let sizeText =
                                existingWorkFoldersBytes.map { " (\($0 > 0 ? manager.formatBytes($0) : "0 bytes"))" }
                                    ?? " (calculating size…)"
                            Text(
                                "This will permanently delete \(totalWorkFolderCount) *_build / *_survey folder(s)\(sizeText) across all games to free disk space. They will be recreated on the next build."
                            )
                        }
                    }
                }
            }

            Section {
                HStack {
                    Button("Reset Settings…", role: .destructive) {
                        showResetConfirm = true
                    }
                    .disabled(manager.isBuilding)
                    .help("Restore all folder paths and build tool settings to defaults")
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
                            "This resets Save Built Games To back to Applications and clears your custom Game Sources, nxnative, Keys, Signing, and Tool Folder settings."
                        )
                    }

                    Spacer()

                    Button("Rescan Library") {
                        manager.loadGames()
                    }
                    .disabled(manager.isBuilding)
                    .help("Rescan your game sources and built games")
                }
            }
        }
        .formStyle(.grouped)
    }
}

private struct BuildToolsSettingsTab: View {
    @Bindable var manager: BuildManager

    var body: some View {
        Form {
            Section("Nxnative") {
                SettingsPathRow(
                    title: "Nxnative Folder",
                    path: $manager.nxnativeRepoPath,
                    chooseTitle: "Choose Nxnative Folder",
                    chooseDirectories: true,
                    isDisabled: manager.isBuilding,
                    helperText: "Local Nxnative folder used to convert and package games.",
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
                    Text("Optional: signs built games with a local macOS certificate.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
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
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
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
                    Label("Update Nxnative", systemImage: "arrow.down.circle")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(manager.isBuilding || manager.isPullingRepoUpdates || manager.repoStatus == nil)
                .help("Download the latest updates for your Nxnative folder")
                .accessibilityLabel("Update Nxnative folder")
            }

            if let message = manager.repoUpdateMessage, !message.isEmpty {
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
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
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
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

private struct SettingsInlineNotice: View {
    let message: String
    let systemImage: String
    let tint: Color

    var body: some View {
        Label(message, systemImage: systemImage)
            .font(.subheadline)
            .foregroundStyle(tint)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(DesignSpacing.sm)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(tint.opacity(0.10))
            )
    }
}

private struct RetentionPolicyGuide: View {
    let selectedPolicy: WorkFolderRetentionPolicy

    private var options: [(policy: WorkFolderRetentionPolicy, description: String)] {
        [
            (.keepAll, "Keeps all intermediate files for the fastest rebuilds."),
            (
                .keepShaderCacheOnly,
                "Requests --no-keep-extracted (Mac APFS builds still keep cloned extract/ files)."
            ),
            (
                .deleteAll, "Deletes *_build and *_survey after a build (shared APFS game space stays used)."
            ),
        ]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DesignSpacing.xs) {
            ForEach(options, id: \.policy) { option in
                let isSelected = option.policy == selectedPolicy
                HStack(alignment: .firstTextBaseline, spacing: DesignSpacing.xs) {
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(.caption)
                        .foregroundStyle(isSelected ? Color.accentColor : Color.secondary.opacity(0.5))
                        .accessibilityHidden(true)

                    let titleText = Text("\(option.policy.label):")
                        .font(.subheadline.weight(isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected ? .primary : .secondary)
                    let descText = Text(option.description)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text("\(titleText) \(descText)")
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Text(
                "Failed or cancelled builds always keep their folders. Override per game in Technical Details."
            )
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.top, 2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DesignSpacing.sm)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(DesignSurface.panelChrome)
        )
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
                id: "nxnative-repo", title: "Nxnative Repository", status: .passed,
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
