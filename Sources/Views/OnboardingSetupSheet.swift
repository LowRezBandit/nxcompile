import AppKit
import SwiftUI

struct OnboardingSetupSheet: View {
    @Bindable var manager: BuildManager
    @Environment(\.dismiss) private var dismiss
    @State private var showAdvancedOptions = false

    private var hasRequiredFailures: Bool {
        manager.preflightChecks.contains { $0.isRequired && $0.status == .failed }
    }

    private var advancedSummary: String {
        let outputLabel = manager.outputMode == .applications
            ? "/Applications"
            : (manager.useFlatOutputLayout ? "Custom (Flat)" : "Custom (Subfolder)")
        let buildRootLabel = manager.buildRootMode == .insideSource ? "Inside Source" : "Custom SSD"
        return "\(outputLabel) · \(buildRootLabel) · \(manager.workFolderRetentionPolicy.label)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DesignSpacing.md) {
            HStack(spacing: DesignSpacing.sm) {
                Image(systemName: "wrench.and.screwdriver")
                    .font(.title2)
                    .foregroundStyle(Color.accentColor)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Welcome to nxCompile")
                        .font(.title3.weight(.semibold))
                    Text("Configure your folders below to scan and build games.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: DesignSpacing.md) {
                    setupCard
                    advancedOptionsCard
                    healthCheckCard
                }
                .padding(.leading, DesignSpacing.xs)
                .padding(.trailing, DesignSpacing.md)
                .padding(.vertical, DesignSpacing.xs)
            }

            Divider()

            HStack {
                Button("Skip for Now") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)

                Spacer()

                Button("Finish & Load Games") {
                    manager.loadGames()
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .disabled(manager.isRunningPreflight || hasRequiredFailures)
                .help(
                    hasRequiredFailures
                        ? "Resolve required checks above to continue" : "Save paths and scan for games"
                )
            }
        }
        .padding(DesignSpacing.lg)
        .frame(
            minWidth: 640, idealWidth: 700, maxWidth: .infinity,
            minHeight: 560, idealHeight: 820, maxHeight: .infinity
        )
        .background(OnboardingSheetWindowAccessor())
        .task {
            manager.runPreflightChecks()
        }
        .onChange(of: manager.sourcesPath) { _, _ in
            manager.runPreflightChecks()
        }
        .onChange(of: manager.nxnativeRepoPath) { _, _ in
            manager.runPreflightChecks()
        }
        .onChange(of: manager.prodKeysPath) { _, _ in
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

    private var setupCard: some View {
        VStack(alignment: .leading, spacing: DesignSpacing.md) {
            Text("Required Setup")
                .font(.headline)

            pathPickerRow(
                title: "Game Sources Folder",
                subtitle: "Folder containing per-game .nsp / .xci / .nsz / .nup folders.",
                path: $manager.sourcesPath,
                chooseTitle: "Choose Game Sources Folder",
                chooseDirectories: true
            )

            if PreflightChecker.isNetworkVolume(manager.sourcesURL) {
                Label(
                    "Network drive detected. Open Advanced Output & Build Options below to set a local Intermediate Build Folder for faster builds.",
                    systemImage: "externaldrive.connected.to.line.below"
                )
                .font(.subheadline)
                .foregroundStyle(.orange)
                .fixedSize(horizontal: false, vertical: true)
            }

            pathPickerRow(
                title: "Nxnative Folder",
                subtitle: "Local nxnative folder containing build scripts and templates.",
                path: $manager.nxnativeRepoPath,
                chooseTitle: "Choose Nxnative Folder",
                chooseDirectories: true
            )

            pathPickerRow(
                title: "Switch 1 Keys (prod.keys — Optional)",
                subtitle: "Required for Switch 1 games; Switch 2 games build without it.",
                path: $manager.prodKeysPath,
                chooseTitle: "Choose prod.keys file location",
                chooseDirectories: false
            )
        }
        .padding(DesignSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardBackground)
    }

    private var advancedOptionsCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(.easeInOut(duration: 0.18)) {
                    showAdvancedOptions.toggle()
                }
            } label: {
                HStack(spacing: DesignSpacing.sm) {
                    Image(systemName: "slider.horizontal.3")
                        .font(.title3)
                        .foregroundStyle(Color.accentColor)
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Advanced Output & Build Options")
                            .font(.headline)
                            .foregroundStyle(.primary)
                        Text(advancedSummary)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Image(systemName: showAdvancedOptions ? "chevron.down" : "chevron.right")
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Advanced Output and Build Options")
            .accessibilityHint("Expand to configure output location, intermediate build folder, and retention policy")

            if showAdvancedOptions {
                Divider()
                    .padding(.vertical, DesignSpacing.sm)

                VStack(alignment: .leading, spacing: DesignSpacing.md) {
                    VStack(alignment: .leading, spacing: DesignSpacing.xs) {
                        Text("Save Built Games To")
                            .font(.callout.weight(.medium))

                        Picker("Save Built Games To", selection: $manager.outputMode) {
                            ForEach(BuildOutputMode.allCases, id: \.self) { mode in
                                Text(mode.label).tag(mode)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)

                        if manager.outputMode == .applications {
                            Text("Built games are saved directly in /Applications.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        } else {
                            pathPickerRow(
                                title: "Custom Output Folder",
                                subtitle: manager.useFlatOutputLayout
                                    ? "New builds are saved directly in this folder (<Folder>/<GameName>.app)."
                                    : "New builds are saved in a named subfolder (<Folder>/<GameName>/<GameName>.app).",
                                path: $manager.customGamesRootPath,
                                chooseTitle: "Choose Custom Output Folder",
                                chooseDirectories: true
                            )
                            .padding(.top, DesignSpacing.xs)

                            Toggle(
                                "Save games directly in folder without a named subdirectory",
                                isOn: $manager.customOutputFlatLayout
                            )
                        }
                    }

                    VStack(alignment: .leading, spacing: DesignSpacing.xs) {
                        Text("Intermediate Build Folder")
                            .font(.callout.weight(.medium))

                        Picker("Intermediate Build Folder", selection: $manager.buildRootMode) {
                            ForEach(BuildRootMode.allCases, id: \.self) { mode in
                                Text(mode.label).tag(mode)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)

                        if manager.buildRootMode == .insideSource {
                            Text("Temporary *_build and *_survey folders are created inside each game's source folder.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        } else {
                            pathPickerRow(
                                title: "Custom Build Folder",
                                subtitle: "Use a fast local SSD when your game files live on a slower or network drive.",
                                path: $manager.customBuildRootPath,
                                chooseTitle: "Choose Intermediate Build Folder",
                                chooseDirectories: true
                            )
                            .padding(.top, DesignSpacing.xs)
                        }
                    }

                    VStack(alignment: .leading, spacing: DesignSpacing.xs) {
                        Text("After Successful Build")
                            .font(.callout.weight(.medium))

                        Picker("After Successful Build", selection: $manager.workFolderRetentionPolicy) {
                            ForEach(WorkFolderRetentionPolicy.allCases, id: \.self) { policy in
                                Text(policy.label).tag(policy)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                        .accessibilityLabel("Build folders after build")
                        .accessibilityHint("Choose whether to keep all intermediate folders, keep only shader caches, or delete them after a successful build")

                        Text(
                            "Keep All preserves everything for fastest rebuilds. Keep Shader Cache Only requests --no-keep-extracted (Mac APFS builds still keep cloned extract/ files). Delete All removes temporary folders after a build."
                        )
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .padding(DesignSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardBackground)
    }

    private var healthCheckCard: some View {
        PreflightDiagnosticsView(manager: manager)
            .padding(DesignSpacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(cardBackground)
    }

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: 10)
            .fill(DesignSurface.panelChrome)
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(Color.primary.opacity(0.08), lineWidth: 1)
            )
    }

    private func pathPickerRow(
        title: String,
        subtitle: String,
        path: Binding<String>,
        chooseTitle: String,
        chooseDirectories: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: DesignSpacing.xs) {
            Text(title)
                .font(.callout.weight(.medium))
            HStack(spacing: DesignSpacing.sm) {
                TextField("", text: path)
                    .labelsHidden()
                    .textFieldStyle(.roundedBorder)
                Button("Choose…") {
                    choosePath(
                        title: chooseTitle, initialPath: path.wrappedValue, chooseDirectories: chooseDirectories
                    ) { selected in
                        path.wrappedValue = selected
                    }
                }
                .buttonStyle(.bordered)
            }
            Text(subtitle)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func choosePath(
        title: String, initialPath: String, chooseDirectories: Bool, onSelect: (String) -> Void
    ) {
        let panel = NSOpenPanel()
        panel.title = title
        panel.canChooseFiles = !chooseDirectories
        panel.canChooseDirectories = chooseDirectories
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = chooseDirectories
        let trimmed = initialPath.trimmingCharacters(in: .whitespacesAndNewlines)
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
            onSelect(url.path)
        }
    }
}

private struct OnboardingSheetWindowAccessor: NSViewRepresentable {
    final class ObserverView: NSView {
        private var didConfigureInitialSize = false

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window else { return }
            let applyInitial = !didConfigureInitialSize
            didConfigureInitialSize = true
            Task { @MainActor in
                configure(window, applyInitialSize: applyInitial)
            }
        }

        @MainActor
        func configure(_ window: NSWindow, applyInitialSize: Bool) {
            if !window.styleMask.contains(.resizable) {
                window.styleMask.insert(.resizable)
            }
            let minSheetSize = NSSize(width: 640, height: 560)
            let maxSheetSize = NSSize(
                width: CGFloat.greatestFiniteMagnitude,
                height: CGFloat.greatestFiniteMagnitude
            )
            window.minSize = minSheetSize
            window.contentMinSize = minSheetSize
            window.maxSize = maxSheetSize
            window.contentMaxSize = maxSheetSize

            if applyInitialSize {
                let maxVisibleHeight = window.screen?.visibleFrame.height ?? 900
                let targetHeight = min(820, maxVisibleHeight - 60)
                if targetHeight > window.frame.height || window.frame.width < 700 {
                    window.setContentSize(NSSize(width: max(window.frame.width, 700), height: max(window.frame.height, targetHeight)))
                }
            }
        }
    }

    func makeNSView(context: Context) -> ObserverView {
        ObserverView()
    }

    func updateNSView(_ nsView: ObserverView, context: Context) {
        guard let window = nsView.window else { return }
        Task { @MainActor in
            nsView.configure(window, applyInitialSize: false)
        }
    }
}

#if DEBUG
    #Preview("Onboarding Sheet") {
        let manager = BuildManager(previewGames: [])
        manager.preflightChecks = [
            PreflightCheckItem(
                id: "repo", title: "NXNative Repository", status: .failed, detail: "Folder not found",
                isRequired: true
            ),
            PreflightCheckItem(
                id: "sources", title: "Game Sources Folder", status: .passed, detail: "/Games/_sources",
                isRequired: true
            ),
        ]
        return OnboardingSetupSheet(manager: manager)
    }
#endif
