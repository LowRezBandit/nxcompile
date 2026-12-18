import AppKit
import Foundation
@testable import nxCompile
import Testing

@Suite("BuildManager Log & Progress Parsing")
struct BuildManagerLogTests {
    @Test("stripANSI removes CSI and OSC escape sequences")
    @MainActor
    func stripANSISequences() {
        let manager = BuildManager()
        let raw = "\u{1B}[31mError:\u{1B}[0m failed \u{1B}]0;title\u{07}done"
        #expect(manager.stripANSI(raw) == "Error: failed done")
    }

    @Test("parseProgress updates step progress and label")
    @MainActor
    func parseStepProgress() {
        let manager = BuildManager()
        manager.parseProgress(from: "[12:34:56] [2/4] Extracting assets: 50%\n")
        #expect(manager.currentStepLabel == "[2/4] Extracting assets")
        #expect(abs(manager.currentStepProgress - 0.375) < 0.0001)

        manager.parseProgress(from: "✓ [2/4] Extracting assets\n")
        #expect(abs(manager.currentStepProgress - 0.5) < 0.0001)
    }

    @Test("BuildProgressEvent.parse handles all NDJSON event types and rejects non-JSON lines")
    func parseBuildProgressEvents() throws {
        #expect(BuildProgressEvent.parse(line: "") == nil)
        #expect(BuildProgressEvent.parse(line: "plain log line") == nil)
        #expect(BuildProgressEvent.parse(line: "{not json}") == nil)

        let stage = try #require(BuildProgressEvent.parse(
            line: #"{"ev":"stage","t":1.0,"k":2,"n":5,"name":"Extract","step":"Unpack NSP"}"#
        ))
        #expect(stage == .stage(k: 2, n: 5, name: "Extract", step: "Unpack NSP"))

        let progress = try #require(BuildProgressEvent.parse(
            line: #"{"ev":"progress","k":2,"name":"Extract","step":"Copying","done":50,"total":100,"unit":"MB","est":true,"note":"fast","frac":0.5,"eta":12.5}"#
        ))
        #expect(progress == .progress(
            k: 2,
            name: "Extract",
            step: "Copying",
            done: 50,
            total: 100,
            unit: "MB",
            estimated: true,
            note: "fast",
            fraction: 0.5,
            etaSeconds: 12.5
        ))

        let stageEnd = try #require(BuildProgressEvent.parse(
            line: #"{"ev":"stage_end","k":2,"name":"Extract","ok":true,"warn":false,"summary":"Done","elapsed":4.2}"#
        ))
        #expect(stageEnd == .stageEnd(k: 2, name: "Extract", ok: true, warn: false, summary: "Done", elapsedSeconds: 4.2))

        let stale = try #require(BuildProgressEvent.parse(
            line: #"{"ev":"shaders_stale","reason":"compiler","old":"1","new":"2","count":14}"#
        ))
        #expect(stale == .shadersStale(reason: "compiler", oldValue: "1", newValue: "2", count: 14))

        let say = try #require(BuildProgressEvent.parse(
            line: #"{"ev":"say","msg":"[RED] Missing prod.keys"}"#
        ))
        #expect(say == .say(message: "[RED] Missing prod.keys", isError: true))
    }

    @Test("appendLog processes NDJSON progress events without leaking raw JSON into globalLog")
    @MainActor
    func appendLogProcessesNDJSONAndPlainLines() {
        let folder = URL(fileURLWithPath: "/tmp/TestGame")
        let game = GameEntry(
            id: "g1",
            name: "Test Game",
            folderURL: folder,
            sourcePackages: [],
            hasSwitch2Source: true
        )
        let manager = BuildManager(
            previewGames: [game],
            previewQueue: [BuildQueueItem(id: "g1", gameName: "Test Game", status: .building)],
            isBuilding: true
        )

        manager.appendLog(#"{"ev":"stage","k":1,"n":4,"name":"Prepare","step":"Init"}"# + "\n", for: "g1")
        #expect(manager.currentStageTotal == 4)
        #expect(manager.currentStepLabel == "[1/4] Init")

        manager.appendLog(#"{"ev":"progress","k":1,"name":"Prepare","step":"Copy","done":1,"total":2,"frac":0.5,"eta":15.0}"# + "\n", for: "g1")
        #expect(abs(manager.currentStepProgress - 0.125) < 0.0001)
        #expect(manager.currentBuildETASeconds == 15.0)
        #expect(manager.queueItems[0].etaSeconds == 15.0)

        manager.appendLog(#"{"ev":"shaders_stale","reason":"sdk","old":"15","new":"16","count":3}"# + "\n", for: "g1")
        manager.appendLog("Plain stderr output\n", for: "g1")

        #expect(!manager.globalLog.contains(#""ev":"#))
        #expect(manager.globalLog.contains("Rebuilding 3 shader libraries (sdk: 15 → 16)"))
        #expect(manager.globalLog.contains("Plain stderr output"))
    }
}

@Suite("BuildManager Queue")
struct BuildManagerQueueTests {
    @MainActor
    private func makeTestManager() -> BuildManager {
        let manager = BuildManager()
        let folder = URL(fileURLWithPath: "/tmp")
        manager.games = [
            GameEntry(id: "g1", name: "Game One", folderURL: folder, iconImage: nil, iconURL: nil, sourcePackages: [], detectedTitleID: nil, hasSwitch2Source: false, isSelected: true),
            GameEntry(id: "g2", name: "Game Two", folderURL: folder, iconImage: nil, iconURL: nil, sourcePackages: [], detectedTitleID: nil, hasSwitch2Source: false, isSelected: true),
            GameEntry(id: "g3", name: "Game Three", folderURL: folder, iconImage: nil, iconURL: nil, sourcePackages: [], detectedTitleID: nil, hasSwitch2Source: false, isSelected: false),
        ]
        return manager
    }

    @Test("enqueueGames skips active duplicates and clears checkboxes")
    @MainActor
    func enqueueDeduplicatesAndClearsCheckboxes() {
        let manager = makeTestManager()
        let added1 = manager.enqueueGames(ids: ["g1", "g2"], clearCheckboxes: true, startIfIdle: false)
        #expect(added1 == ["g1", "g2"])
        #expect(manager.queueItems.map(\.id) == ["g1", "g2"])
        #expect(manager.games[0].isSelected == false)
        #expect(manager.games[1].isSelected == false)

        let added2 = manager.enqueueGames(ids: ["g1", "g3"], clearCheckboxes: true, startIfIdle: false)
        #expect(added2 == ["g3"])
        #expect(manager.queueItems.map(\.id) == ["g1", "g2", "g3"])
    }

    @Test("enqueueGames sets queueToast for single and multi-game additions")
    @MainActor
    func enqueueSetsQueueToast() {
        let manager = makeTestManager()
        #expect(manager.queueToast == nil)

        let addedTwo = manager.enqueueGames(ids: ["g1", "g2"], clearCheckboxes: false, startIfIdle: false)
        #expect(addedTwo == ["g1", "g2"])
        #expect(manager.queueToast?.message == "Added 2 games to build queue")

        let addedOne = manager.enqueueGames(ids: ["g3"], clearCheckboxes: false, startIfIdle: false)
        #expect(addedOne == ["g3"])
        #expect(manager.queueToast?.message == #"Added "Game Three" to build queue"#)

        manager.dismissQueueToast()
        #expect(manager.queueToast == nil)

        // Duplicate enqueue does not show a toast
        let addedDuplicate = manager.enqueueGames(ids: ["g3"], clearCheckboxes: false, startIfIdle: false)
        #expect(addedDuplicate.isEmpty)
        #expect(manager.queueToast == nil)
    }

    @Test("setChecked and enqueueHighlighted operate on highlighted IDs without mutating other checkboxes")
    @MainActor
    func multiSelectionHelpers() {
        let manager = makeTestManager()
        manager.games[0].isSelected = true
        manager.games[1].isSelected = false
        manager.games[2].isSelected = false

        manager.setChecked(true, for: ["g2", "g3"])
        #expect(manager.games.map(\.isSelected) == [true, true, true])

        manager.setChecked(false, for: ["g1", "g3"])
        #expect(manager.games.map(\.isSelected) == [false, true, false])

        // enqueueHighlighted queues in games order and leaves checkboxes untouched
        let enqueued = manager.enqueueHighlighted(["g3", "g1"], startIfIdle: false)
        #expect(enqueued == ["g1", "g3"])
        #expect(manager.queueItems.map(\.id) == ["g1", "g3"])
        #expect(manager.games.map(\.isSelected) == [false, true, false])
    }

    @Test("cancelQueueItem removes queued item and updates overall progress")
    @MainActor
    func cancelQueuedItem() {
        let manager = makeTestManager()
        manager.enqueueGames(ids: ["g1", "g2"], clearCheckboxes: false, startIfIdle: false)
        manager.queueItems[0].status = .building
        manager.queueItems[0].progress = 0.5
        #expect(abs(manager.overallQueueProgress - 0.25) < 0.0001)

        manager.cancelQueueItem(id: "g2")
        #expect(manager.queueItems.map(\.id) == ["g1"])
        #expect(manager.games[1].status == .idle)
        #expect(abs(manager.overallQueueProgress - 0.5) < 0.0001)
    }

    @Test("retryQueueItem places failed item next in line after building item")
    @MainActor
    func retryNextInLine() {
        let manager = makeTestManager()
        manager.enqueueGames(ids: ["g1", "g2", "g3"], clearCheckboxes: false, startIfIdle: false)
        manager.isBuilding = true
        manager.queueItems[0].status = .failed(1)
        manager.queueItems[1].status = .building

        manager.retryQueueItem(id: "g1", startIfIdle: false)
        #expect(manager.queueItems.map(\.id) == ["g2", "g1", "g3"])
        #expect(manager.queueItems[1].status == .queued)
    }

    @Test("interrupted queue restores building item as stopped, supports restart and cancel all")
    @MainActor
    func resumableQueueLifecycle() {
        defer {
            UserDefaults.standard.removeObject(forKey: "pendingQueueGameIDs")
            UserDefaults.standard.removeObject(forKey: "pendingBuildingGameID")
        }

        let manager = makeTestManager()
        manager.enqueueGames(ids: ["g1", "g2"], clearCheckboxes: false, startIfIdle: false)
        #expect(UserDefaults.standard.stringArray(forKey: "pendingQueueGameIDs") == ["g1", "g2"])

        manager.cancelQueueItem(id: "g1")
        #expect(UserDefaults.standard.stringArray(forKey: "pendingQueueGameIDs") == ["g2"])

        manager.cancelQueueItem(id: "g2")
        #expect(UserDefaults.standard.stringArray(forKey: "pendingQueueGameIDs") == nil)

        manager.queueItems.removeAll()
        manager.restoreResumableQueue(from: ["g3", "missing-id", "g1"], buildingID: "g3")
        #expect(manager.hasInterruptedQueue)
        #expect(manager.queueItems.map(\.id) == ["g3", "g1"])
        #expect(manager.queueItems[0].status == .stopped)
        #expect(manager.queueItems[1].status == .queued)
        #expect(manager.hasCancellableQueueItems)

        let restarted = manager.restartInterruptedQueue(startIfIdle: false)
        #expect(restarted == ["g3"])
        #expect(!manager.hasInterruptedQueue)
        #expect(manager.queueItems.map(\.status) == [.queued, .queued])

        manager.queueItems.removeAll()
        manager.restoreResumableQueue(from: ["g2", "g1"], buildingID: "g2")
        #expect(manager.hasInterruptedQueue)
        manager.cancelAllBuilds()
        #expect(!manager.hasInterruptedQueue)
        #expect(manager.queueItems.map(\.status) == [.cancelled, .cancelled])
    }

    @Test("sidebar drag payload round-trips and inserts games before target row")
    @MainActor
    func sidebarDragDropInsertion() {
        let encoded = SidebarDragPayload.encode(gameIDs: ["g2", "g3"])
        #expect(SidebarDragPayload.decode(encoded) == ["g2", "g3"])
        #expect(SidebarDragPayload.decode("g1") == nil)

        let manager = makeTestManager()
        manager.enqueueGames(ids: ["g1"], clearCheckboxes: false, startIfIdle: false)
        let added = manager.enqueueGames(
            ids: ["g2", "g3"],
            clearCheckboxes: false,
            startIfIdle: false,
            insertBeforeTargetID: "g1"
        )
        #expect(added == ["g2", "g3"])
        #expect(manager.queueItems.map(\.id) == ["g2", "g3", "g1"])
    }

    @Test("mergingCachedSizes preserves cached bundle size when version and buildDate match")
    func mergingCachedSizesMatchesArtifacts() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let scanned = [
            BuildArtifactInfo(
                appName: "Game",
                version: "1.0.0",
                buildDate: now,
                commit: "abc",
                chain: nil,
                sizeBytes: nil,
                bundleIdentifier: nil,
                minimumSystemVersion: nil
            ),
        ]
        let cached = [
            BuildArtifactInfo(
                appName: "Game",
                version: "1.0.0",
                buildDate: now,
                commit: "abc",
                chain: nil,
                sizeBytes: 1_234_567,
                bundleIdentifier: nil,
                minimumSystemVersion: nil
            ),
        ]
        let merged = GameScanner.mergingCachedSizes(into: scanned, from: cached)
        #expect(merged.first?.sizeBytes == 1_234_567)
    }

    @Test("clearFinishedQueueItems preserves active and queued items")
    @MainActor
    func clearFinishedItems() {
        let manager = makeTestManager()
        manager.enqueueGames(ids: ["g1", "g2", "g3"], clearCheckboxes: false, startIfIdle: false)
        manager.queueItems[0].status = .succeeded
        manager.queueItems[1].status = .building
        manager.isBuilding = true

        manager.clearFinishedQueueItems()
        #expect(manager.queueItems.map(\.id) == ["g2", "g3"])
    }

    @Test("bulk queue actions support move to top, remove selected, retry selected, and clear queue")
    @MainActor
    func bulkQueueActions() {
        let manager = makeTestManager()
        manager.enqueueGames(ids: ["g1", "g2", "g3"], clearCheckboxes: false, startIfIdle: false)
        manager.queueItems[0].status = .building
        manager.isBuilding = true

        manager.moveQueuedItemToTop(id: "g3")
        #expect(manager.queueItems.map(\.id) == ["g1", "g3", "g2"])

        manager.removeQueueItems(ids: ["g1", "g2"])
        #expect(manager.queueItems.map(\.id) == ["g1", "g3"])
        #expect(manager.games.first(where: { $0.id == "g2" })?.status == .idle)

        manager.isBuilding = false
        manager.queueItems[0].status = .failed(1)
        manager.games[0].status = .failed(1)
        manager.queueItems[1].status = .stopped
        manager.retryQueueItems(ids: ["g3"], startIfIdle: false)
        #expect(manager.queueItems[0].status == .failed(1))
        #expect(manager.queueItems[1].status == .queued)

        manager.clearAllQueueItems()
        #expect(manager.queueItems.isEmpty)
        #expect(manager.games.first(where: { $0.id == "g3" })?.status == .idle)
    }

    @Test("buildSingle places target game at the top of staged queue")
    @MainActor
    func buildSinglePrioritizesOverStaged() {
        let manager = makeTestManager()
        manager.enqueueGames(ids: ["g1", "g2"], clearCheckboxes: false, startIfIdle: false)
        manager.buildSingle("g3", startIfIdle: false)
        #expect(manager.queueItems.map(\.id) == ["g3", "g1", "g2"])

        manager.buildSingle("g2", startIfIdle: false)
        #expect(manager.queueItems.map(\.id) == ["g2", "g3", "g1"])

        manager.enqueueAndPrioritize(ids: ["g1", "g3"], clearCheckboxes: false, startIfIdle: false)
        #expect(manager.queueItems.map(\.id) == ["g1", "g3", "g2"])
    }

    @Test("inspectQueueItemLog updates log target without changing selectedGameID")
    @MainActor
    func inspectQueueLogOnly() {
        let manager = makeTestManager()
        manager.selectedGameID = "g1"
        manager.followActiveBuild = true

        manager.inspectQueueItemLog("g2")
        #expect(manager.selectedGameID == "g1")
        #expect(manager.inspectedLogGameID == "g2")
        #expect(manager.followActiveBuild == false)
    }

    @Test("selectAll and buildSelected respect matching ID filter")
    @MainActor
    func filteredSelectionAndBuild() {
        let manager = makeTestManager()
        manager.games[0].isSelected = true

        manager.selectAll(true, matching: Set(["g2", "g3"]))
        #expect(manager.games.map(\.isSelected) == [true, true, true])

        manager.selectAll(false, matching: Set(["g2"]))
        #expect(manager.games.map(\.isSelected) == [true, false, true])

        manager.buildSelected(matching: Set(["g2", "g3"]), startIfIdle: false)
        #expect(manager.queueItems.map(\.id) == ["g3"])
        #expect(manager.games[0].isSelected == true)
        #expect(manager.games[2].isSelected == false)
        #expect(manager.activeQueueGameIDs == Set(["g3"]))
    }

    @Test("clearSucceededQueueItems removes only succeeded items and cancelQueueItem dismisses finished items")
    @MainActor
    func clearSucceededAndDismissFinished() {
        let manager = makeTestManager()
        manager.enqueueGames(ids: ["g1", "g2", "g3"], clearCheckboxes: false, startIfIdle: false)
        manager.queueItems[0].status = .succeeded
        manager.queueItems[1].status = .failed(1)
        manager.queueItems[2].status = .cancelled

        #expect(manager.hasSucceededQueueItems == true)
        manager.clearSucceededQueueItems()
        #expect(manager.hasSucceededQueueItems == false)
        #expect(manager.queueItems.map(\.id) == ["g2", "g3"])

        manager.cancelQueueItem(id: "g2")
        #expect(manager.queueItems.map(\.id) == ["g3"])
    }
}

@Suite("Output Layout")
struct OutputLayoutTests {
    @Test("builtAppURL uses flat path for Applications and subfolder for custom folder")
    func outputPaths() {
        let appsRoot = URL(fileURLWithPath: "/Applications")
        let customRoot = URL(fileURLWithPath: "/Volumes/Development/Games")

        let flatURL = GameScanner.builtAppURL(for: "UFO 50", gamesRootURL: appsRoot, flatOutputLayout: true)
        #expect(flatURL.path == "/Applications/UFO 50.app")

        let nestedURL = GameScanner.builtAppURL(for: "UFO 50", gamesRootURL: customRoot, flatOutputLayout: false)
        #expect(nestedURL.path == "/Volumes/Development/Games/UFO 50/UFO 50.app")
    }
}

@Suite("env.txt Management")
struct EnvFileTests {
    @Test("envFileURL resolves title ID subdirectory and read/save round-trips")
    @MainActor
    func envFileReadWrite() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("nxnative-env-test-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let manager = BuildManager()
        let url = try #require(manager.envFileURL(for: "0100300012f2a000", baseDirectory: tempRoot))
        #expect(url.path == tempRoot.appendingPathComponent("0100300012F2A000/env.txt").path)
        #expect(try manager.readEnvFile(for: "0100300012F2A000", baseDirectory: tempRoot) == "")

        let sample = "MVK_CONFIG_LOG_LEVEL=0\nNX_SOME_FLAG=1\n"
        try manager.saveEnvFile(sample, for: "0100300012F2A000", baseDirectory: tempRoot)
        #expect(try manager.readEnvFile(for: "0100300012F2A000", baseDirectory: tempRoot) == sample)
        #expect(manager.hasEnvFile(for: "0100300012F2A000", baseDirectory: tempRoot))

        // Saving whitespace-only removes env.txt
        try manager.saveEnvFile("  \n\t ", for: "0100300012F2A000", baseDirectory: tempRoot)
        #expect(!FileManager.default.fileExists(atPath: url.path))
        #expect(!manager.hasEnvFile(for: "0100300012F2A000", baseDirectory: tempRoot))

        // An empty env.txt created externally is treated as absent
        try " \n ".write(to: url, atomically: true, encoding: .utf8)
        #expect(!manager.hasEnvFile(for: "0100300012F2A000", baseDirectory: tempRoot))
    }
}

@Suite("Multi-Game Package Expansion")
struct MultiGamePackageTests {
    @Test("expandFolderEntries splits multi-Application folders and groups packages by 13-char Title ID prefix")
    func expandMultiGameFolder() throws {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("Super Mario Galaxy 1 + 2-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }

        let comboNSP = folder.appendingPathComponent("GalaxyCombo.nsp")
        let upd1NSP = folder.appendingPathComponent("Galaxy1_Update.nsp")
        let upd2NSP = folder.appendingPathComponent("Galaxy2_Update.nsp")

        let tid1 = "0100111111110000"
        let tid2 = "0100222222220000"
        let cache: [String: CachedPackageMetadata] = [
            comboNSP.path: CachedPackageMetadata(
                fileSize: 100,
                modTime: 1,
                contents: [
                    PackageContentRecord(kind: "Application", titleID: tid1, version: 0),
                    PackageContentRecord(kind: "Application", titleID: tid2, version: 0),
                ]
            ),
            upd1NSP.path: CachedPackageMetadata(
                fileSize: 50,
                modTime: 1,
                contents: [PackageContentRecord(kind: "Patch", titleID: "0100111111110800", version: 65536)]
            ),
            upd2NSP.path: CachedPackageMetadata(
                fileSize: 50,
                modTime: 1,
                contents: [PackageContentRecord(kind: "Patch", titleID: "0100222222220800", version: 65536)]
            ),
        ]

        let packages = [
            SourcePackageInfo(id: "GalaxyCombo.nsp", kinds: [.base], displayName: "GalaxyCombo", version: nil, rawFilename: "GalaxyCombo.nsp", titleID: tid1),
            SourcePackageInfo(id: "Galaxy1_Update.nsp", kinds: [.update], displayName: "Galaxy1_Update", version: "v1.0.1", rawFilename: "Galaxy1_Update.nsp", titleID: "0100111111110800"),
            SourcePackageInfo(id: "Galaxy2_Update.nsp", kinds: [.update], displayName: "Galaxy2_Update", version: "v1.0.1", rawFilename: "Galaxy2_Update.nsp", titleID: "0100222222220800"),
        ]

        let folderName = folder.lastPathComponent
        let entries = GameScanner.expandFolderEntries(
            folderURL: folder,
            sourcePackages: packages,
            metadataCache: cache,
            gamesRootURL: folder,
            appNameOverrides: [
                "\(folderName)::\(tid1)": "Super Mario Galaxy",
                "\(folderName)::\(tid2)": "Super Mario Galaxy 2",
            ]
        )

        #expect(entries.count == 2)
        #expect(entries[0].id == "\(folderName)::\(tid1)")
        #expect(entries[0].detectedTitleID == tid1)
        #expect(entries[0].sourcePackages.map(\.rawFilename) == ["GalaxyCombo.nsp", "Galaxy1_Update.nsp"])

        #expect(entries[1].id == "\(folderName)::\(tid2)")
        #expect(entries[1].detectedTitleID == tid2)
        #expect(entries[1].sourcePackages.map(\.rawFilename) == ["GalaxyCombo.nsp", "Galaxy2_Update.nsp"])
    }
}

@Suite("Custom build.sh Override")
struct CustomBuildScriptTests {
    @Test("scanGames includes folders with only build.sh and ignores build.sh directories")
    func scanGamesDetectsCustomBuildScript() async throws {
        let fm = FileManager.default
        let tempRoot = fm.temporaryDirectory.appendingPathComponent("nxnb-custom-scan-\(UUID().uuidString)")
        let sourcesDir = tempRoot.appendingPathComponent("sources")
        let gamesDir = tempRoot.appendingPathComponent("games")
        let scriptOnlyGame = sourcesDir.appendingPathComponent("CustomOnlyGame")
        let bothGame = sourcesDir.appendingPathComponent("HybridGame")
        let dirNamedBuildSh = sourcesDir.appendingPathComponent("FolderWithBuildDir")

        try fm.createDirectory(at: scriptOnlyGame, withIntermediateDirectories: true)
        try fm.createDirectory(at: bothGame, withIntermediateDirectories: true)
        try fm.createDirectory(at: dirNamedBuildSh.appendingPathComponent("build.sh"), withIntermediateDirectories: true)
        try fm.createDirectory(at: gamesDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tempRoot) }

        try "#!/bin/bash\necho custom\n".write(
            to: scriptOnlyGame.appendingPathComponent("build.sh"),
            atomically: true,
            encoding: .utf8
        )
        try "#!/bin/bash\necho hybrid\n".write(
            to: bothGame.appendingPathComponent("build.sh"),
            atomically: true,
            encoding: .utf8
        )
        try Data().write(to: bothGame.appendingPathComponent("Hybrid [0100ABCD12340000][v0].nsp"))

        let entries = await GameScanner.scanGames(
            sourcesURL: sourcesDir,
            gamesRootURL: gamesDir,
            metadataCache: [:],
            previousByID: [:],
            savedChecked: [],
            useSavedChecked: false
        )

        #expect(entries.count == 2)
        let customEntry = try #require(entries.first(where: { $0.name == "CustomOnlyGame" }))
        #expect(customEntry.sourcePackages.isEmpty)
        #expect(customEntry.customBuildScriptURL?.standardizedFileURL == scriptOnlyGame.appendingPathComponent("build.sh").standardizedFileURL)

        let hybridEntry = try #require(entries.first(where: { $0.name == "HybridGame" }))
        #expect(hybridEntry.sourcePackages.count == 1)
        #expect(hybridEntry.customBuildScriptURL?.standardizedFileURL == bothGame.appendingPathComponent("build.sh").standardizedFileURL)
    }

    @Test("runBuild executes build.sh in game folder and captures output and exit code")
    @MainActor
    func runBuildExecutesCustomScript() async throws {
        let fm = FileManager.default
        let tempRoot = fm.temporaryDirectory.appendingPathComponent("nxnb-custom-run-\(UUID().uuidString)")
        let gameFolder = tempRoot.appendingPathComponent("MyCustomGame")
        try fm.createDirectory(at: gameFolder, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tempRoot) }

        let scriptURL = gameFolder.appendingPathComponent("build.sh")
        try """
        #!/bin/bash
        pwd
        echo "custom-build-ran"
        """.write(to: scriptURL, atomically: true, encoding: .utf8)

        let game = GameEntry(
            id: "MyCustomGame",
            name: "MyCustomGame",
            folderURL: gameFolder,
            sourcePackages: [],
            hasSwitch2Source: false,
            customBuildScriptURL: scriptURL
        )
        let manager = BuildManager(previewGames: [game])
        let exitCode = await manager.runBuild(for: game)

        #expect(exitCode == 0)
        let log = manager.games.first(where: { $0.id == "MyCustomGame" })?.log ?? ""
        #expect(log.contains("Running: bash build.sh"))
        #expect(log.contains("custom-build-ran"))
        #expect(log.contains(gameFolder.standardizedFileURL.path))

        try "#!/bin/bash\nexit 42\n".write(to: scriptURL, atomically: true, encoding: .utf8)
        let failCode = await manager.runBuild(for: game)
        #expect(failCode == 42)
    }

    @Test("readCustomBuildScript and saveCustomBuildScript read template, write file with +x, and update game state")
    @MainActor
    func readAndSaveCustomBuildScript() throws {
        let fm = FileManager.default
        let tempRoot = fm.temporaryDirectory.appendingPathComponent("nxnb-custom-edit-\(UUID().uuidString)")
        let gameFolder = tempRoot.appendingPathComponent("EditableGame")
        try fm.createDirectory(at: gameFolder, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tempRoot) }

        let game = GameEntry(
            id: "EditableGame",
            name: "EditableGame",
            folderURL: gameFolder,
            sourcePackages: [],
            hasSwitch2Source: false
        )
        let manager = BuildManager(previewGames: [game])

        let initialContent = try manager.readCustomBuildScript(for: game)
        #expect(initialContent == BuildManager.defaultCustomBuildScriptTemplate)

        let updatedContent = "#!/bin/bash\necho edited\n"
        try manager.saveCustomBuildScript(updatedContent, for: game)

        let scriptURL = gameFolder.appendingPathComponent("build.sh")
        #expect(fm.fileExists(atPath: scriptURL.path))
        #expect(try manager.readCustomBuildScript(for: game) == updatedContent)
        #expect(manager.games.first?.customBuildScriptURL?.standardizedFileURL == scriptURL.standardizedFileURL)

        let attrs = try fm.attributesOfItem(atPath: scriptURL.path)
        let perms = (attrs[.posixPermissions] as? NSNumber)?.intValue ?? 0
        #expect((perms & 0o100) == 0o100)
    }

    @Test("deployBuiltApps moves .app produced by custom build.sh to configured output folder")
    @MainActor
    func deployBuiltAppsAfterCustomBuild() async throws {
        let fm = FileManager.default
        let tempRoot = fm.temporaryDirectory.appendingPathComponent("nxnb-custom-deploy-\(UUID().uuidString)")
        let gameFolder = tempRoot.appendingPathComponent("CustomAppGame")
        let outputFolder = tempRoot.appendingPathComponent("Output")
        try fm.createDirectory(at: gameFolder, withIntermediateDirectories: true)
        try fm.createDirectory(at: outputFolder, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tempRoot) }

        let scriptURL = gameFolder.appendingPathComponent("build.sh")
        try """
        #!/bin/bash
        mkdir -p "CustomAppGame.app/Contents"
        touch "CustomAppGame.app/Contents/Info.plist"
        """.write(to: scriptURL, atomically: true, encoding: .utf8)

        let game = GameEntry(
            id: "CustomAppGame",
            name: "CustomAppGame",
            folderURL: gameFolder,
            sourcePackages: [],
            hasSwitch2Source: false,
            customBuildScriptURL: scriptURL
        )
        let manager = BuildManager(previewGames: [game])
        manager.outputMode = .custom
        manager.customGamesRootPath = outputFolder.path

        let exitCode = await manager.runBuild(for: game)
        #expect(exitCode == 0)
        await manager.deployBuiltApps(for: game)

        let expectedDest = GameScanner.builtAppURL(
            for: "CustomAppGame",
            gamesRootURL: outputFolder,
            flatOutputLayout: false
        )
        #expect(fm.fileExists(atPath: expectedDest.path))
        #expect(!fm.fileExists(atPath: gameFolder.appendingPathComponent("CustomAppGame.app").path))
    }

    @Test("buildScriptArguments appends --mac-sign when macSignIdentity is set and omits it when blank")
    @MainActor
    func buildScriptArgumentsMacSign() {
        let gameFolder = URL(fileURLWithPath: "/tmp/TestGame")
        let game = GameEntry(
            id: "TestGame",
            name: "TestGame",
            folderURL: gameFolder,
            sourcePackages: [],
            hasSwitch2Source: true
        )
        let manager = BuildManager(previewGames: [game])

        manager.macSignIdentity = ""
        #expect(!manager.buildScriptArguments(for: game).contains("--mac-sign"))

        manager.macSignIdentity = "   "
        #expect(!manager.buildScriptArguments(for: game).contains("--mac-sign"))

        manager.macSignIdentity = "  nxnative-local  "
        let args = manager.buildScriptArguments(for: game)
        #expect(args.contains("--progress"))
        #expect(args.contains("json"))
        #expect(args.suffix(2) == ["--mac-sign", "nxnative-local"])
    }

    @Test("buildScriptArguments passes -o for .applications and .custom output modes")
    @MainActor
    func buildScriptArgumentsOutputDirectory() {
        let gameFolder = URL(fileURLWithPath: "/tmp/TestGame")
        let game = GameEntry(
            id: "TestGame",
            name: "TestGame",
            folderURL: gameFolder,
            sourcePackages: [],
            hasSwitch2Source: true
        )
        let manager = BuildManager(previewGames: [game])

        // .applications mode uses flat layout (/Applications)
        manager.outputMode = .applications
        let appArgs = manager.buildScriptArguments(for: game)
        if let flagIdx = appArgs.firstIndex(of: "-o"), flagIdx + 1 < appArgs.count {
            #expect(appArgs[flagIdx + 1] == BuildManager.defaultGamesRootPath)
        } else {
            Issue.record("Expected -o flag in .applications buildScriptArguments")
        }

        // .custom mode with custom folder uses nested layout (<root>/<appName>) by default
        manager.outputMode = .custom
        manager.customGamesRootPath = "/tmp/CustomOutput"
        #expect(manager.customOutputFlatLayout == false)
        #expect(manager.useFlatOutputLayout == false)
        let customArgs = manager.buildScriptArguments(for: game)
        if let flagIdx = customArgs.firstIndex(of: "-o"), flagIdx + 1 < customArgs.count {
            #expect(customArgs[flagIdx + 1] == "/tmp/CustomOutput/TestGame")
        } else {
            Issue.record("Expected -o flag in .custom buildScriptArguments")
        }

        // .custom mode with customOutputFlatLayout enabled uses flat layout (<root>)
        manager.customOutputFlatLayout = true
        #expect(manager.useFlatOutputLayout == true)
        let customFlatEnabledArgs = manager.buildScriptArguments(for: game)
        if let flagIdx = customFlatEnabledArgs.firstIndex(of: "-o"), flagIdx + 1 < customFlatEnabledArgs.count {
            #expect(customFlatEnabledArgs[flagIdx + 1] == "/tmp/CustomOutput")
        } else {
            Issue.record("Expected -o flag in .custom flat layout buildScriptArguments")
        }

        // resetPathsToDefaults resets customOutputFlatLayout to false
        manager.resetPathsToDefaults()
        #expect(manager.customOutputFlatLayout == false)
        #expect(manager.outputMode == .applications)

        // .custom mode pointing to /Applications falls back to flat layout even when customOutputFlatLayout is false
        manager.outputMode = .custom
        manager.customGamesRootPath = BuildManager.defaultGamesRootPath
        #expect(manager.useFlatOutputLayout == true)
        let customFlatArgs = manager.buildScriptArguments(for: game)
        if let flagIdx = customFlatArgs.firstIndex(of: "-o"), flagIdx + 1 < customFlatArgs.count {
            #expect(customFlatArgs[flagIdx + 1] == BuildManager.defaultGamesRootPath)
        } else {
            Issue.record("Expected -o flag in .custom (/Applications) buildScriptArguments")
        }
    }

    @Test("buildScriptArguments includes --build-root only when buildRootMode is .custom with non-empty path")
    @MainActor
    func buildScriptArgumentsBuildRoot() {
        let gameFolder = URL(fileURLWithPath: "/tmp/BuildRootTestGame")
        let game = GameEntry(
            id: "BuildRootTestGame",
            name: "BuildRootTestGame",
            folderURL: gameFolder,
            sourcePackages: [],
            hasSwitch2Source: true
        )
        let manager = BuildManager(previewGames: [game])

        #expect(manager.buildRootMode == .insideSource)
        #expect(manager.customBuildRootURL == nil)
        #expect(!manager.buildScriptArguments(for: game).contains("--build-root"))

        manager.buildRootMode = .custom
        manager.customBuildRootPath = "   "
        #expect(manager.customBuildRootURL == nil)
        #expect(!manager.buildScriptArguments(for: game).contains("--build-root"))

        manager.customBuildRootPath = "  /tmp/FastSSDBuildRoot  "
        #expect(manager.customBuildRootURL?.path == "/tmp/FastSSDBuildRoot")
        let args = manager.buildScriptArguments(for: game)
        if let flagIdx = args.firstIndex(of: "--build-root"), flagIdx + 1 < args.count {
            #expect(args[flagIdx + 1] == "/tmp/FastSSDBuildRoot")
        } else {
            Issue.record("Expected --build-root flag in .custom buildScriptArguments")
        }

        manager.resetPathsToDefaults()
        #expect(manager.buildRootMode == .insideSource)
        #expect(manager.customBuildRootPath == BuildManager.defaultCustomBuildRootPath)
        #expect(manager.customBuildRootURL == nil)
    }

    @Test("Work folder retention policy defaults to Keep All, supports shader cache only, and respects overrides")
    @MainActor
    func postBuildCleanupPolicyAndOverrides() {
        let game = GameEntry(
            id: "CleanupTestGame",
            name: "CleanupTestGame",
            folderURL: URL(fileURLWithPath: "/tmp/CleanupTestGame"),
            sourcePackages: [],
            hasSwitch2Source: true
        )
        let manager = BuildManager(previewGames: [game])

        #expect(manager.workFolderRetentionPolicy == .keepAll)
        #expect(manager.workFolderCleanupOverride(for: game.id) == .useDefault)
        #expect(manager.effectiveWorkFolderRetentionPolicy(for: game) == .keepAll)
        #expect(!manager.buildScriptArguments(for: game).contains("--no-keep-extracted"))

        manager.setWorkFolderCleanupOverride(.keepShaderCacheOnly, for: game.id)
        #expect(manager.workFolderCleanupOverride(for: game.id) == .keepShaderCacheOnly)
        #expect(manager.effectiveWorkFolderRetentionPolicy(for: game) == .keepShaderCacheOnly)
        #expect(manager.buildScriptArguments(for: game).contains("--no-keep-extracted"))

        manager.setWorkFolderCleanupOverride(.deleteAll, for: game.id)
        #expect(manager.effectiveWorkFolderRetentionPolicy(for: game) == .deleteAll)
        #expect(!manager.buildScriptArguments(for: game).contains("--no-keep-extracted"))

        manager.workFolderRetentionPolicy = .keepShaderCacheOnly
        manager.setWorkFolderCleanupOverride(.useDefault, for: game.id)
        #expect(manager.effectiveWorkFolderRetentionPolicy(for: game) == .keepShaderCacheOnly)
        #expect(manager.buildScriptArguments(for: game).contains("--no-keep-extracted"))

        manager.setWorkFolderCleanupOverride(.keepAll, for: game.id)
        #expect(manager.effectiveWorkFolderRetentionPolicy(for: game) == .keepAll)
        #expect(!manager.buildScriptArguments(for: game).contains("--no-keep-extracted"))

        // Legacy override values ("keep", "delete") migrate cleanly
        manager.workFolderCleanupOverrides[game.id] = "keep"
        #expect(manager.workFolderCleanupOverride(for: game.id) == .keepAll)
        manager.workFolderCleanupOverrides[game.id] = "delete"
        #expect(manager.workFolderCleanupOverride(for: game.id) == .deleteAll)

        manager.resetPathsToDefaults()
        #expect(manager.workFolderRetentionPolicy == .keepAll)
        #expect(manager.workFolderCleanupOverride(for: game.id) == .useDefault)
        #expect(manager.effectiveWorkFolderRetentionPolicy(for: game) == .keepAll)
    }

    @Test("WorkFolderRetentionPolicy migrates legacy deleteWorkFoldersAfterBuild boolean")
    func workFolderRetentionPolicyMigration() {
        #expect(WorkFolderRetentionPolicy.migrated(from: nil, legacyDeleteAll: false) == .keepAll)
        #expect(WorkFolderRetentionPolicy.migrated(from: nil, legacyDeleteAll: true) == .deleteAll)
        #expect(WorkFolderRetentionPolicy.migrated(from: "keepShaderCacheOnly", legacyDeleteAll: true) == .keepShaderCacheOnly)
        #expect(WorkFolderRetentionPolicy.migrated(from: "unknown", legacyDeleteAll: true) == .deleteAll)
    }

    @Test("removeWorkFolders deletes folders and reports freed bytes")
    func removeWorkFoldersReportsFreedBytes() throws {
        let fm = FileManager.default
        let tempRoot = fm.temporaryDirectory.appendingPathComponent("nxcompile-workfolder-test-\(UUID().uuidString)")
        let buildFolder = tempRoot.appendingPathComponent("Test_build")
        try fm.createDirectory(at: buildFolder, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tempRoot) }

        let payload = Data(repeating: 0x41, count: 4096)
        try payload.write(to: buildFolder.appendingPathComponent("artifact.bin"))

        let result = BuildManager.removeWorkFolders([buildFolder])
        #expect(result.removed == ["Test_build"])
        #expect(result.errors.isEmpty)
        #expect(result.freedBytes >= 4096)
        #expect(!fm.fileExists(atPath: buildFolder.path))
    }

    @Test("computeLibraryDiskUsage caches per-game usage and aggregates totals")
    @MainActor
    func libraryDiskUsageCalculationAndCaching() async throws {
        let fm = FileManager.default
        let tempRoot = fm.temporaryDirectory.appendingPathComponent("nxcompile-diskusage-test-\(UUID().uuidString)")
        let gameFolder = tempRoot.appendingPathComponent("TestGame")
        let workFolder = gameFolder.appendingPathComponent("TestGame_build")
        try fm.createDirectory(at: workFolder, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tempRoot) }

        let sourceURL = gameFolder.appendingPathComponent("game.nsp")
        try Data(repeating: 0x01, count: 2048).write(to: sourceURL)
        try Data(repeating: 0x02, count: 4096).write(to: workFolder.appendingPathComponent("temp.bin"))

        let game = GameEntry(
            id: "DiskUsageGame",
            name: "DiskUsageGame",
            folderURL: gameFolder,
            sourcePackages: [
                SourcePackageInfo(
                    id: "game.nsp",
                    kinds: [.base],
                    displayName: "game.nsp",
                    version: nil,
                    rawFilename: "game.nsp",
                    titleID: nil
                ),
            ],
            hasSwitch2Source: false,
            buildInfo: [
                BuildArtifactInfo(
                    appName: "DiskUsageGame.app",
                    version: "1.0.0",
                    buildDate: Date(),
                    commit: "abc",
                    chain: nil,
                    sizeBytes: 8192
                ),
            ],
            workFolders: [workFolder]
        )

        let manager = BuildManager(previewGames: [game])
        let fast = manager.cachedLibraryDiskUsage()
        #expect(fast.builtBytes == 8192)
        #expect(fast.sourceBytes == 0)

        let total = await manager.computeLibraryDiskUsage { _ in }
        #expect(total.builtBytes == 8192)
        #expect(total.sourceBytes == 2048)
        #expect(total.workBytes >= 4096)
        #expect(total.reclaimableBytes == total.workBytes)
        let expectedTotal = total.builtBytes + total.sourceBytes + total.workBytes
        #expect(total.totalBytes == expectedTotal)
        #expect(manager.diskUsageCache[game.id] != nil)
    }

    @Test("enqueueGames uses effectiveAppName from appNameOverrides for queue items and toast")
    @MainActor
    func enqueueGamesUsesAppNameOverride() {
        let game = GameEntry(
            id: "0100123000000000",
            name: "Super Mario Galaxy 1 + 2",
            folderURL: URL(fileURLWithPath: "/tmp/SMG"),
            sourcePackages: [],
            hasSwitch2Source: false
        )
        let manager = BuildManager(previewGames: [game])
        manager.setAppNameOverride("Super Mario Galaxy 1", for: game.id)

        _ = manager.enqueueGames(ids: [game.id], clearCheckboxes: false, startIfIdle: false)
        #expect(manager.queueItems.first?.gameName == "Super Mario Galaxy 1")
        #expect(manager.queueToast?.message.contains("Super Mario Galaxy 1") == true)
    }

    @Test("refreshBuildInfo preserves built app matched by DMTitleID after renaming")
    @MainActor
    func refreshBuildInfoMatchesByDMTitleIDAfterRename() async throws {
        let fm = FileManager.default
        let tempRoot = fm.temporaryDirectory.appendingPathComponent("nxcompile-refresh-tid-\(UUID().uuidString)")
        let outputRoot = tempRoot.appendingPathComponent("Output")
        let gameFolder = tempRoot.appendingPathComponent("SMG")
        let oldAppURL = outputRoot.appendingPathComponent("Super Mario Galaxy 1 + 2/Super Mario Galaxy 1 + 2.app")
        let contentsURL = oldAppURL.appendingPathComponent("Contents")
        try fm.createDirectory(at: gameFolder, withIntermediateDirectories: true)
        try fm.createDirectory(at: contentsURL, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tempRoot) }

        let plist: [String: Any] = [
            "CFBundleDisplayName": "Super Mario Galaxy 1 + 2",
            "CFBundleShortVersionString": "1.0.0",
            "DMTitleID": "0100123000000000",
        ]
        let plistData = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try plistData.write(to: contentsURL.appendingPathComponent("Info.plist"))

        let game = GameEntry(
            id: "0100123000000000",
            name: "Super Mario Galaxy 1 + 2",
            folderURL: gameFolder,
            sourcePackages: [],
            detectedTitleID: "0100123000000000",
            hasSwitch2Source: false
        )
        let manager = BuildManager(previewGames: [game])
        manager.outputMode = .custom
        manager.customGamesRootPath = outputRoot.path
        manager.games = [game]
        manager.setAppNameOverride("Super Mario Galaxy 1", for: game.id)

        await manager.refreshBuildInfo(for: game.id)

        let updated = try #require(manager.games.first(where: { $0.id == game.id }))
        #expect(updated.builtAppURLs.map(\.standardizedFileURL) == [oldAppURL.standardizedFileURL])
        #expect(updated.buildInfo.count == 1)
    }

    @Test("buildSelected falls back to highlightedGameIDs when no checkboxes are ticked")
    @MainActor
    func buildSelectedFallsBackToHighlightedIDs() {
        let game1 = GameEntry(
            id: "0100000000000001",
            name: "Game 1",
            folderURL: URL(fileURLWithPath: "/tmp/Game1"),
            sourcePackages: [],
            hasSwitch2Source: false
        )
        let game2 = GameEntry(
            id: "0100000000000002",
            name: "Game 2",
            folderURL: URL(fileURLWithPath: "/tmp/Game2"),
            sourcePackages: [],
            hasSwitch2Source: false
        )
        let manager = BuildManager(previewGames: [game1, game2])
        manager.highlightedGameIDs = [game1.id, game2.id]

        manager.buildSelected(startIfIdle: false)
        #expect(manager.queueItems.map(\.id) == [game1.id, game2.id])
    }

    @Test("saveCustomBuildScript deletes empty script and runBuild rejects empty build.sh")
    @MainActor
    func emptyBuildScriptHandling() async throws {
        let fm = FileManager.default
        let tempRoot = fm.temporaryDirectory.appendingPathComponent("nxcompile-empty-script-\(UUID().uuidString)")
        let gameFolder = tempRoot.appendingPathComponent("EmptyScriptGame")
        try fm.createDirectory(at: gameFolder, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tempRoot) }

        let scriptURL = gameFolder.appendingPathComponent("build.sh")
        let game = GameEntry(
            id: "EmptyScriptGame",
            name: "EmptyScriptGame",
            folderURL: gameFolder,
            sourcePackages: [],
            hasSwitch2Source: false
        )
        let manager = BuildManager(previewGames: [game])

        try manager.saveCustomBuildScript("#!/bin/zsh\necho ok\n", for: game)
        #expect(fm.fileExists(atPath: scriptURL.path))
        #expect(manager.games.first?.customBuildScriptURL == scriptURL)

        // Saving whitespace-only removes build.sh and clears customBuildScriptURL
        try manager.saveCustomBuildScript("   \n  ", for: game)
        #expect(!fm.fileExists(atPath: scriptURL.path))
        #expect(manager.games.first?.customBuildScriptURL == nil)

        // An empty build.sh created externally fails runBuild instead of exiting 0
        try "".write(to: scriptURL, atomically: true, encoding: .utf8)
        let exitCode = await manager.runBuild(for: game)
        #expect(exitCode != 0)
        #expect(manager.games.first?.log.contains("empty") == true)
    }

    @Test("volumeSpaceInfo deduplicates paths on the same volume and handles nil sources")
    func volumeSpaceInfoDeduplicatesSameVolume() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("nxcompile-volume-test-\(UUID().uuidString)")
        let sourcesDir = tempRoot.appendingPathComponent("sources")
        let outputDir = tempRoot.appendingPathComponent("output")
        try FileManager.default.createDirectory(at: sourcesDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let combined = BuildManager.volumeSpaceInfo(sourcesURL: sourcesDir, outputURL: outputDir)
        #expect(combined.count == 1)
        let volume = try #require(combined.first)
        #expect(volume.roleLabel == "Sources & Output")
        #expect(volume.folderPaths.count == 2)
        #expect(volume.totalBytes > 0)
        #expect(volume.availableBytes >= 0)

        let outputOnly = BuildManager.volumeSpaceInfo(sourcesURL: nil, outputURL: outputDir)
        #expect(outputOnly.count == 1)
        #expect(outputOnly.first?.roleLabel == "Output")
    }

    @Test("resolveAvailableVolumeBytes falls back past zero importantUsage on SMB and local volumes")
    func resolveAvailableVolumeBytesFallback() {
        // Local APFS prefers importantUsage when > 0
        #expect(BuildManager.resolveAvailableVolumeBytes(
            isLocal: true,
            importantUsageBytes: 500,
            availableCapacityBytes: 300,
            fileSystemFreeBytes: 200
        ) == 500)

        // Local volume with 0 importantUsage falls back to standard capacity
        #expect(BuildManager.resolveAvailableVolumeBytes(
            isLocal: true,
            importantUsageBytes: 0,
            availableCapacityBytes: 300,
            fileSystemFreeBytes: 200
        ) == 300)

        // Non-local (SMB) volume skips importantUsage even if non-zero, and falls back to fileSystemFreeBytes if standard is 0/nil
        #expect(BuildManager.resolveAvailableVolumeBytes(
            isLocal: false,
            importantUsageBytes: 500,
            availableCapacityBytes: 0,
            fileSystemFreeBytes: 1_000_000
        ) == 1_000_000)

        #expect(BuildManager.resolveAvailableVolumeBytes(
            isLocal: false,
            importantUsageBytes: nil,
            availableCapacityBytes: 750_000,
            fileSystemFreeBytes: 600_000
        ) == 750_000)
    }

    @Test("retryAllIncompleteQueueItems re-queues failed, cancelled, and stopped items in place")
    @MainActor
    func retryAllIncompleteQueueItems() {
        let games = [
            GameEntry(id: "g1", name: "Game 1", folderURL: URL(fileURLWithPath: "/tmp/g1"), sourcePackages: [], hasSwitch2Source: false, status: .succeeded, lastBuildDuration: 12, log: "ok"),
            GameEntry(id: "g2", name: "Game 2", folderURL: URL(fileURLWithPath: "/tmp/g2"), sourcePackages: [], hasSwitch2Source: false, status: .failed(1), lastBuildDuration: 5, log: "err"),
            GameEntry(id: "g3", name: "Game 3", folderURL: URL(fileURLWithPath: "/tmp/g3"), sourcePackages: [], hasSwitch2Source: false, status: .cancelled, lastBuildDuration: 3, log: "cancel"),
            GameEntry(id: "g4", name: "Game 4", folderURL: URL(fileURLWithPath: "/tmp/g4"), sourcePackages: [], hasSwitch2Source: false, status: .stopped, lastBuildDuration: 2, log: "stop"),
        ]
        let manager = BuildManager(previewGames: games)
        manager.queueItems = [
            BuildQueueItem(id: "g1", gameName: "Game 1", status: .succeeded, progress: 1.0, stepLabel: "Done", duration: 12),
            BuildQueueItem(id: "g2", gameName: "Game 2", status: .failed(1), progress: 0.5, stepLabel: "Shaders", duration: 5),
            BuildQueueItem(id: "g3", gameName: "Game 3", status: .cancelled, progress: 0.2, stepLabel: "Unpack", duration: 3),
            BuildQueueItem(id: "g4", gameName: "Game 4", status: .stopped, progress: 0.1, stepLabel: "Stopped", duration: 2),
        ]

        #expect(manager.hasRetryableQueueItems)

        manager.retryAllIncompleteQueueItems(startIfIdle: false)

        #expect(manager.queueItems.map(\.id) == ["g1", "g2", "g3", "g4"])
        #expect(manager.queueItems[0].status == .succeeded)
        #expect(manager.queueItems[1].status == .queued)
        #expect(manager.queueItems[1].progress == 0)
        #expect(manager.queueItems[1].stepLabel.isEmpty)
        #expect(manager.queueItems[1].duration == nil)
        #expect(manager.queueItems[2].status == .queued)
        #expect(manager.queueItems[3].status == .queued)
        #expect(manager.games[0].log == "ok")
        #expect(manager.games[1].status == .queued)
        #expect(manager.games[1].log.isEmpty)
        #expect(manager.games[2].status == .queued)
        #expect(manager.games[3].status == .queued)
        #expect(!manager.hasRetryableQueueItems)
    }

    @Test("autoReconnectNetworkDrives defaults to false, resets cleanly, and bookmarks only mounted /Volumes paths")
    @MainActor
    func volumeBookmarkAndReconnectDefaults() {
        let manager = BuildManager(previewGames: [])
        #expect(manager.autoReconnectNetworkDrives == false)
        #expect(manager.volumeBookmarks.isEmpty)

        // Non-/Volumes and unmounted /Volumes paths are not bookmarked
        manager.captureVolumeBookmarkIfNeeded(for: "/tmp")
        manager.captureVolumeBookmarkIfNeeded(for: "/Volumes/UnmountedTestVolume_\(UUID().uuidString)")
        #expect(manager.volumeBookmarks.isEmpty)

        manager.autoReconnectNetworkDrives = true
        manager.resetPathsToDefaults()
        #expect(manager.autoReconnectNetworkDrives == false)
    }

    @Test("mergingLiveGameState preserves live build status, logs, selection, and includes newly scanned games")
    @MainActor
    func mergingLiveGameStatePreservesBuildProgress() {
        let current = [
            GameEntry(
                id: "g1",
                name: "Game 1",
                folderURL: URL(fileURLWithPath: "/tmp/g1"),
                sourcePackages: [],
                hasSwitch2Source: false,
                isSelected: true,
                status: .building,
                lastBuildDuration: 42,
                log: "=== Building ===\nstep 1\n"
            ),
            GameEntry(
                id: "g2",
                name: "Game 2",
                folderURL: URL(fileURLWithPath: "/tmp/g2"),
                sourcePackages: [],
                hasSwitch2Source: false,
                isSelected: false,
                status: .queued,
                lastBuildDuration: nil,
                log: ""
            ),
        ]
        let scanned = [
            GameEntry(
                id: "g0",
                name: "AAA New Game",
                folderURL: URL(fileURLWithPath: "/tmp/g0"),
                sourcePackages: [],
                hasSwitch2Source: false,
                isSelected: false,
                status: .idle,
                lastBuildDuration: nil,
                log: ""
            ),
            GameEntry(
                id: "g1",
                name: "Game 1",
                folderURL: URL(fileURLWithPath: "/tmp/g1"),
                sourcePackages: [],
                hasSwitch2Source: false,
                isSelected: false,
                status: .idle,
                lastBuildDuration: nil,
                log: ""
            ),
            GameEntry(
                id: "g2",
                name: "Game 2",
                folderURL: URL(fileURLWithPath: "/tmp/g2"),
                sourcePackages: [],
                hasSwitch2Source: false,
                isSelected: false,
                status: .idle,
                lastBuildDuration: nil,
                log: ""
            ),
        ]

        let merged = BuildManager.mergingLiveGameState(into: scanned, from: current)
        #expect(merged.map(\.id) == ["g0", "g1", "g2"])
        #expect(merged[0].status == .idle)
        #expect(merged[1].status == .building)
        #expect(merged[1].isSelected == true)
        #expect(merged[1].lastBuildDuration == 42)
        #expect(merged[1].log == "=== Building ===\nstep 1\n")
        #expect(merged[2].status == .queued)

        let emptyCurrentMerged = BuildManager.mergingLiveGameState(into: scanned, from: [])
        #expect(emptyCurrentMerged.map(\.id) == ["g0", "g1", "g2"])
        #expect(emptyCurrentMerged[1].status == .idle)
    }

    @Test("queue loop safely updates the active game and builds newly added games when games list is refreshed mid-build")
    @MainActor
    func queueLoopHandlesGameListRefreshMidBuild() async throws {
        let fm = FileManager.default
        let tempRoot = fm.temporaryDirectory.appendingPathComponent("nxnb-refresh-queue-\(UUID().uuidString)")
        let game1Folder = tempRoot.appendingPathComponent("GameOne")
        let game2Folder = tempRoot.appendingPathComponent("AAA_GameTwo")
        try fm.createDirectory(at: game1Folder, withIntermediateDirectories: true)
        try fm.createDirectory(at: game2Folder, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tempRoot) }

        let script1 = game1Folder.appendingPathComponent("build.sh")
        let script2 = game2Folder.appendingPathComponent("build.sh")
        try "#!/bin/bash\nsleep 0.25\necho \"done-one\"\n".write(to: script1, atomically: true, encoding: .utf8)
        try "#!/bin/bash\necho \"done-two\"\n".write(to: script2, atomically: true, encoding: .utf8)

        let game1 = GameEntry(
            id: "GameOne",
            name: "GameOne",
            folderURL: game1Folder,
            sourcePackages: [],
            hasSwitch2Source: false,
            customBuildScriptURL: script1
        )
        let game2 = GameEntry(
            id: "AAA_GameTwo",
            name: "AAA_GameTwo",
            folderURL: game2Folder,
            sourcePackages: [],
            hasSwitch2Source: false,
            customBuildScriptURL: script2
        )

        let manager = BuildManager(previewGames: [game1])
        _ = manager.enqueueGames(ids: ["GameOne"], clearCheckboxes: false, startIfIdle: true)

        // Wait until GameOne is actively building, then simulate a refresh that inserts AAA_GameTwo at index 0
        for _ in 0 ..< 200 where manager.games.first?.status != .building {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(manager.isBuilding)
        manager.games = BuildManager.mergingLiveGameState(into: [game2, game1], from: manager.games)
        _ = manager.enqueueGames(ids: ["AAA_GameTwo"], clearCheckboxes: false, startIfIdle: true)

        // Wait for the queue to finish both games
        for _ in 0 ..< 150 where manager.isBuilding {
            try await Task.sleep(for: .milliseconds(50))
        }

        #expect(!manager.isBuilding)
        let g1 = try #require(manager.games.first(where: { $0.id == "GameOne" }))
        let g2 = try #require(manager.games.first(where: { $0.id == "AAA_GameTwo" }))
        #expect(g1.status == .succeeded)
        #expect(g1.lastBuildDuration != nil)
        #expect(g1.log.contains("done-one"))
        #expect(g2.status == .succeeded)
        #expect(g2.log.contains("done-two"))
    }

    @Test("LibrarySnapshot round-trips entries and invalidates on key mismatch")
    func librarySnapshotRoundTripAndKeyInvalidation() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("nxcompile-snapshot-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let snapshotURL = tempRoot.appendingPathComponent("library_snapshot.json")
        let key = LibrarySnapshotKey(
            sourcesPath: "/Volumes/NAS/Games",
            gamesRootPath: "/Applications",
            flatOutputLayout: true,
            buildRootPath: ""
        )
        let entry = GameEntry(
            id: "Zelda",
            name: "Zelda",
            folderURL: URL(fileURLWithPath: "/Volumes/NAS/Games/Zelda"),
            iconURL: URL(fileURLWithPath: "/Volumes/NAS/Games/Zelda/icon.png"),
            sourcePackages: [
                SourcePackageInfo(
                    id: "base.nsp",
                    kinds: [.base],
                    displayName: "Zelda",
                    version: "1.0.0",
                    rawFilename: "base.nsp",
                    titleID: "0100000000010000"
                ),
            ],
            detectedTitleID: "0100000000010000",
            hasSwitch2Source: false,
            isSelected: true,
            status: .failed(1),
            buildInfo: [
                BuildArtifactInfo(
                    appName: "Zelda.app",
                    version: "1.0.0",
                    buildDate: Date(timeIntervalSince1970: 1_700_000_000),
                    commit: "abc1234",
                    chain: "v1",
                    sizeBytes: 1024
                ),
            ],
            builtAppURLs: [URL(fileURLWithPath: "/Applications/Zelda.app")],
            workFolders: [URL(fileURLWithPath: "/Volumes/NAS/Games/Zelda/build")],
            availableUpdateVersion: "1.2.0",
            lastBuildDuration: 42.5,
            customBuildScriptURL: nil,
            log: "transient log"
        )

        let snapshot = LibrarySnapshot(
            key: key,
            selectedGameID: "Zelda",
            entries: [CachedGameEntry(from: entry)]
        )
        BuildManager.saveLibrarySnapshot(snapshot, to: snapshotURL)

        let loaded = try #require(BuildManager.loadLibrarySnapshot(for: key, from: snapshotURL))
        #expect(loaded.selectedGameID == "Zelda")
        let restored = BuildManager.restoreCachedGames(from: loaded, checkedGameIDs: ["Zelda"])
        #expect(restored.count == 1)
        let first = try #require(restored.first)
        #expect(first.id == "Zelda")
        #expect(first.isSelected)
        #expect(first.status == .idle)
        #expect(first.log.isEmpty)
        #expect(first.iconImage == nil)
        #expect(first.buildInfo.count == 1)
        #expect(first.availableUpdateVersion == "1.2.0")

        // Mismatched keys must invalidate the snapshot
        #expect(BuildManager.loadLibrarySnapshot(
            for: LibrarySnapshotKey(
                sourcesPath: "/Volumes/NAS/Other",
                gamesRootPath: key.gamesRootPath,
                flatOutputLayout: key.flatOutputLayout,
                buildRootPath: key.buildRootPath
            ),
            from: snapshotURL
        ) == nil)
        #expect(BuildManager.loadLibrarySnapshot(
            for: LibrarySnapshotKey(
                sourcesPath: key.sourcesPath,
                gamesRootPath: "/Users/test/Games",
                flatOutputLayout: key.flatOutputLayout,
                buildRootPath: key.buildRootPath
            ),
            from: snapshotURL
        ) == nil)
        #expect(BuildManager.loadLibrarySnapshot(
            for: LibrarySnapshotKey(
                sourcesPath: key.sourcesPath,
                gamesRootPath: key.gamesRootPath,
                flatOutputLayout: false,
                buildRootPath: key.buildRootPath
            ),
            from: snapshotURL
        ) == nil)
        #expect(BuildManager.loadLibrarySnapshot(
            for: LibrarySnapshotKey(
                sourcesPath: key.sourcesPath,
                gamesRootPath: key.gamesRootPath,
                flatOutputLayout: key.flatOutputLayout,
                buildRootPath: "/tmp/build"
            ),
            from: snapshotURL
        ) == nil)
    }

    @Test("shouldPreserveCachedGamesOnUnmountedSource preserves non-empty cache only when unmounted")
    func unmountedSourcePreservesCachedGames() {
        let sourcesURL = URL(fileURLWithPath: "/Volumes/GameNAS/Switch", isDirectory: true)
        let cachedGame = GameEntry(
            id: "Metroid",
            name: "Metroid",
            folderURL: sourcesURL.appendingPathComponent("Metroid"),
            sourcePackages: [],
            hasSwitch2Source: false
        )

        #expect(BuildManager.shouldPreserveCachedGamesOnUnmountedSource(
            sourcesURL: sourcesURL,
            cachedGames: [cachedGame],
            mountedVolumeURLs: [URL(fileURLWithPath: "/Volumes/Macintosh HD")]
        ))
        #expect(!BuildManager.shouldPreserveCachedGamesOnUnmountedSource(
            sourcesURL: sourcesURL,
            cachedGames: [cachedGame],
            mountedVolumeURLs: [URL(fileURLWithPath: "/Volumes/GameNAS")]
        ))
        #expect(!BuildManager.shouldPreserveCachedGamesOnUnmountedSource(
            sourcesURL: sourcesURL,
            cachedGames: [],
            mountedVolumeURLs: [URL(fileURLWithPath: "/Volumes/Macintosh HD")]
        ))
    }

    @Test("Queue staging enqueues without starting and moveQueuedItem reorders only queued items")
    @MainActor
    func queueStagingAndReordering() {
        let games = ["GameA", "GameB", "GameC"].map { name in
            GameEntry(
                id: name,
                name: name,
                folderURL: URL(fileURLWithPath: "/tmp/\(name)"),
                sourcePackages: [],
                hasSwitch2Source: false
            )
        }
        let manager = BuildManager(previewGames: games)

        // Stage all 3 without starting
        let added = manager.enqueueGames(ids: ["GameA", "GameB", "GameC"], clearCheckboxes: false, startIfIdle: false)
        #expect(added == ["GameA", "GameB", "GameC"])
        #expect(!manager.isBuilding)
        #expect(manager.queueItems.map(\.id) == ["GameA", "GameB", "GameC"])

        // Move GameB up -> ["GameB", "GameA", "GameC"]
        #expect(manager.canMoveQueuedItem(id: "GameB", direction: -1))
        #expect(!manager.canMoveQueuedItem(id: "GameA", direction: -1))
        manager.moveQueuedItem(id: "GameB", direction: -1)
        #expect(manager.queueItems.map(\.id) == ["GameB", "GameA", "GameC"])

        // Drag GameC to GameB -> ["GameC", "GameB", "GameA"]
        manager.moveQueuedItem(draggedID: "GameC", toTargetID: "GameB")
        #expect(manager.queueItems.map(\.id) == ["GameC", "GameB", "GameA"])

        // Drag GameC past the last item -> ["GameB", "GameA", "GameC"]
        manager.moveQueuedItemToEnd(draggedID: "GameC")
        #expect(manager.queueItems.map(\.id) == ["GameB", "GameA", "GameC"])

        // Finished/building items cannot be crossed or moved
        manager.queueItems[0].status = .building
        #expect(!manager.canMoveQueuedItem(id: "GameB", direction: 1))
        #expect(!manager.canMoveQueuedItem(id: "GameA", direction: -1))
        manager.moveQueuedItem(draggedID: "GameC", toTargetID: "GameB")
        #expect(manager.queueItems.map(\.id) == ["GameB", "GameA", "GameC"])
    }
}
