import SwiftUI

struct CustomBuildScriptEditorSheet: View {
    let game: GameEntry
    let manager: BuildManager

    @Environment(\.dismiss) private var dismiss
    @State private var content: String = ""
    @State private var errorMessage: String?
    @State private var showDeleteConfirm = false

    private var scriptURL: URL {
        manager.customBuildScriptFileURL(for: game)
    }

    private var scriptExists: Bool {
        GameScanner.customBuildScriptURL(in: game.folderURL) != nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DesignSpacing.md) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: DesignSpacing.xs) {
                    Text("\(scriptExists ? "Edit" : "Create") build.sh — \(game.name)")
                        .font(.headline)
                    Text(scriptURL.path)
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Spacer()
                MetadataPill(
                    icon: "terminal.fill",
                    text: scriptExists ? "Custom Override" : "New Script",
                    tint: .purple
                )
                .help("When present, build.sh overrides the standard build process")
            }

            TextEditor(text: $content)
                .font(.callout.monospaced())
                .scrollContentBackground(.hidden)
                .padding(DesignSpacing.sm)
                .background(Color(nsColor: .textBackgroundColor))
                .clipShape(.rect(cornerRadius: 8))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(Color.secondary.opacity(0.25), lineWidth: 1)
                )
                .frame(minHeight: 260)
                .accessibilityLabel("Custom build.sh script editor")

            if let errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            HStack {
                let revealTarget: URL? = {
                    if FileManager.default.fileExists(atPath: scriptURL.path) {
                        return scriptURL
                    }
                    return FileManager.default.fileExists(atPath: game.folderURL.path) ? game.folderURL : nil
                }()

                Button {
                    if let revealTarget {
                        manager.revealInFinder(revealTarget)
                    }
                } label: {
                    Label("Reveal in Finder", systemImage: "folder")
                }
                .disabled(revealTarget == nil)

                if scriptExists {
                    Button(role: .destructive) {
                        showDeleteConfirm = true
                    } label: {
                        Label("Delete build.sh…", systemImage: "trash")
                    }
                }

                Spacer()

                Button("Cancel", role: .cancel) {
                    dismiss()
                }

                Button("Save") {
                    save()
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(DesignSpacing.lg)
        .frame(minWidth: 500, idealWidth: 600, minHeight: 340, idealHeight: 420)
        .task(id: game.id) {
            load()
        }
        .confirmationDialog(
            "Delete custom build.sh?",
            isPresented: $showDeleteConfirm,
            titleVisibility: .visible
        ) {
            Button("Delete build.sh", role: .destructive) {
                deleteScript()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes build.sh from \(game.name) and reverts to the standard NXNative build process.")
        }
    }

    private func load() {
        errorMessage = nil
        do {
            content = try manager.readCustomBuildScript(for: game)
        } catch {
            errorMessage = "Failed to read build.sh: \(error.localizedDescription)"
        }
    }

    private func save() {
        if content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            if scriptExists {
                showDeleteConfirm = true
            } else {
                dismiss()
            }
            return
        }
        do {
            try manager.saveCustomBuildScript(content, for: game)
            dismiss()
        } catch {
            errorMessage = "Failed to save build.sh: \(error.localizedDescription)"
        }
    }

    private func deleteScript() {
        do {
            try manager.deleteCustomBuildScript(for: game)
            dismiss()
        } catch {
            errorMessage = "Failed to delete build.sh: \(error.localizedDescription)"
        }
    }
}

#if DEBUG
    #Preview("Existing build.sh") {
        let manager = BuildManager.previewSample(isBuilding: false)
        let game = GameEntry(
            id: "custom-preview",
            name: "Custom Game",
            folderURL: URL(fileURLWithPath: "/tmp/CustomGame"),
            sourcePackages: [],
            hasSwitch2Source: false,
            customBuildScriptURL: URL(fileURLWithPath: "/tmp/CustomGame/build.sh")
        )
        CustomBuildScriptEditorSheet(game: game, manager: manager)
    }

    #Preview("New build.sh") {
        let manager = BuildManager(previewGames: [])
        let game = GameEntry(
            id: "new-script-preview",
            name: "Standard Game",
            folderURL: URL(fileURLWithPath: "/tmp/StandardGame"),
            sourcePackages: [],
            hasSwitch2Source: false
        )
        CustomBuildScriptEditorSheet(game: game, manager: manager)
    }
#endif
