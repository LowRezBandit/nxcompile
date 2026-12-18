import AppKit
import Observation
import OSLog
import SwiftUI
import UniformTypeIdentifiers
import UserNotifications

@MainActor
@Observable
final class BuildManager {
    private nonisolated static let logger = Logger(subsystem: "com.nxcompile.app", category: "BuildManager")
    var games: [GameEntry] = []
    var isLoadingGames: Bool = false
    var selectedGameID: String? {
        didSet {
            if let selectedGameID {
                UserDefaults.standard.set(selectedGameID, forKey: DefaultsKey.lastSelectedGameID)
                inspectedLogGameID = selectedGameID
                if !highlightedGameIDs.contains(selectedGameID) {
                    highlightedGameIDs = [selectedGameID]
                }
                if let game = games.first(where: { $0.id == selectedGameID }),
                   game.buildInfo.contains(where: { $0.sizeBytes == nil }),
                   FileManager.default.fileExists(atPath: game.folderURL.path)
                {
                    let targetID = selectedGameID
                    Task { [weak self] in
                        await self?.refreshBuildInfo(for: targetID)
                    }
                }
            } else if !highlightedGameIDs.isEmpty {
                highlightedGameIDs = []
            }
        }
    }

    var highlightedGameIDs: Set<String> = []

    var isBuilding: Bool = false
    var queueItems: [BuildQueueItem] = [] {
        didSet {
            syncPendingQueueDefaults()
        }
    }

    var hasInterruptedQueue: Bool = false
    private var pendingRestoreQueueIDs: [String] = []
    private var pendingRestoreBuildingID: String?
    private var lastSavedPendingQueueIDs: [String] = []
    private var lastSavedPendingBuildingID: String?
    var inspectedLogGameID: String?
    var followActiveBuild: Bool = true
    var currentBuildName: String = ""
    var currentBuildStartDate: Date?
    var queueStartDate: Date?
    var currentStepProgress: Double = 0
    var currentStepLabel: String = ""
    var currentBuildETASeconds: Double?
    var currentStageTotal: Int = 0
    var completedCount: Int = 0
    var totalCount: Int = 0
    var autoScroll: Bool = true
    var globalLog: String = ""
    var logRevision: Int = 0
    struct QueueToastMessage: Equatable, Identifiable {
        let id = UUID()
        let message: String
    }

    var queueToast: QueueToastMessage?
    private var toastDismissTask: Task<Void, Never>?
    var preflightChecks: [PreflightCheckItem] = []
    var isRunningPreflight: Bool = false
    var isReconnectingVolumes: Bool = false
    var lastPreflightCheckDate: Date?
    var isRepairingEnvironment: Bool = false
    var repairLogs: [String] = []
    var repairSummary: String?
    var repairSucceeded: Bool?
    private let repairRunner = PreflightRepairRunner()
    var repoStatus: NXNativeRepoStatus?
    var toolchainInfo: NXNativeToolchainInfo?
    var appFreshnessByGameID: [String: AppFreshness] = [:]
    private var freshnessTask: Task<Void, Never>?
    var isPullingRepoUpdates: Bool = false
    var repoUpdateMessage: String?
    var showOnboardingSheet: Bool = false
    var pendingCleanFoldersGame: GameEntry?
    var pendingCleanBuiltAppGame: GameEntry?
    var pendingEnvEditorGame: GameEntry?
    var pendingCustomBuildEditorGame: GameEntry?
    var requestedSettingsTab: String?
    private(set) var diskUsageCache: [String: GameDiskUsage] = [:]

    private static let maxLogCharacters = 500_000

    static let defaultGamesRootPath = "/Applications"
    static let defaultCustomGamesRootPath = ""
    static let defaultCustomBuildRootPath = ""
    static let defaultSourcesPath = ""
    static let defaultExtraPath = "/opt/homebrew/bin:/opt/homebrew/sbin:/usr/local/bin"
    static let defaultNXNativeRepoPath = ""
    static let defaultProdKeysPath = ""
    static let defaultMacSignIdentity = ""

    private enum DefaultsKey {
        static let outputMode = "outputMode"
        static let gamesRootPath = "gamesRootPath"
        static let customOutputFlatLayout = "customOutputFlatLayout"
        static let buildRootMode = "buildRootMode"
        static let customBuildRootPath = "customBuildRootPath"
        static let sourcesPath = "sourcesPath"
        static let extraPath = "extraPath"
        static let nxnativeRepoPath = "nxnativeRepoPath"
        static let prodKeysPath = "prodKeysPath"
        static let macSignIdentity = "macSignIdentity"
        static let titleIDOverrides = "titleIDOverrides"
        static let appNameOverrides = "appNameOverrides"
        static let deleteWorkFoldersAfterBuild = "deleteWorkFoldersAfterBuild"
        static let workFolderRetentionPolicy = "workFolderRetentionPolicy"
        static let workFolderCleanupOverrides = "workFolderCleanupOverrides"
        static let checkedGameIDs = "checkedGameIDs"
        static let lastSelectedGameID = "lastSelectedGameID"
        static let pendingQueueGameIDs = "pendingQueueGameIDs"
        static let pendingBuildingGameID = "pendingBuildingGameID"
        static let volumeBookmarks = "volumeBookmarks"
        static let autoReconnectNetworkDrives = "autoReconnectNetworkDrives"
    }

    var outputMode: BuildOutputMode {
        didSet {
            UserDefaults.standard.set(outputMode.rawValue, forKey: DefaultsKey.outputMode)
            if !isBuilding {
                loadGames()
            }
        }
    }

    var customGamesRootPath: String {
        didSet {
            UserDefaults.standard.set(customGamesRootPath, forKey: DefaultsKey.gamesRootPath)
            captureVolumeBookmarkIfNeeded(for: customGamesRootPath)
            if !isBuilding, outputMode == .custom {
                loadGames()
            }
        }
    }

    var customOutputFlatLayout: Bool {
        didSet {
            UserDefaults.standard.set(customOutputFlatLayout, forKey: DefaultsKey.customOutputFlatLayout)
            if !isBuilding, outputMode == .custom {
                loadGames()
            }
        }
    }

    var buildRootMode: BuildRootMode {
        didSet {
            UserDefaults.standard.set(buildRootMode.rawValue, forKey: DefaultsKey.buildRootMode)
            if !isBuilding {
                loadGames()
            }
        }
    }

    var customBuildRootPath: String {
        didSet {
            UserDefaults.standard.set(customBuildRootPath, forKey: DefaultsKey.customBuildRootPath)
            captureVolumeBookmarkIfNeeded(for: customBuildRootPath)
            if !isBuilding, buildRootMode == .custom {
                loadGames()
            }
        }
    }

    var sourcesPath: String {
        didSet {
            UserDefaults.standard.set(sourcesPath, forKey: DefaultsKey.sourcesPath)
            captureVolumeBookmarkIfNeeded(for: sourcesPath)
            if !isBuilding {
                loadGames()
            }
        }
    }

    var volumeBookmarks: [String: Data] {
        didSet {
            UserDefaults.standard.set(volumeBookmarks, forKey: DefaultsKey.volumeBookmarks)
        }
    }

    var autoReconnectNetworkDrives: Bool {
        didSet {
            UserDefaults.standard.set(autoReconnectNetworkDrives, forKey: DefaultsKey.autoReconnectNetworkDrives)
        }
    }

    var extraPath: String {
        didSet {
            UserDefaults.standard.set(extraPath, forKey: DefaultsKey.extraPath)
        }
    }

    var nxnativeRepoPath: String {
        didSet {
            UserDefaults.standard.set(nxnativeRepoPath, forKey: DefaultsKey.nxnativeRepoPath)
        }
    }

    var prodKeysPath: String {
        didSet {
            UserDefaults.standard.set(prodKeysPath, forKey: DefaultsKey.prodKeysPath)
        }
    }

    var macSignIdentity: String {
        didSet {
            UserDefaults.standard.set(macSignIdentity, forKey: DefaultsKey.macSignIdentity)
        }
    }

    var titleIDOverrides: [String: String] {
        didSet {
            UserDefaults.standard.set(titleIDOverrides, forKey: DefaultsKey.titleIDOverrides)
        }
    }

    var appNameOverrides: [String: String] {
        didSet {
            UserDefaults.standard.set(appNameOverrides, forKey: DefaultsKey.appNameOverrides)
        }
    }

    var workFolderRetentionPolicy: WorkFolderRetentionPolicy {
        didSet {
            UserDefaults.standard.set(workFolderRetentionPolicy.rawValue, forKey: DefaultsKey.workFolderRetentionPolicy)
        }
    }

    var workFolderCleanupOverrides: [String: String] {
        didSet {
            UserDefaults.standard.set(workFolderCleanupOverrides, forKey: DefaultsKey.workFolderCleanupOverrides)
        }
    }

    var gamesRootURL: URL {
        switch outputMode {
        case .applications:
            return URL(fileURLWithPath: Self.defaultGamesRootPath)
        case .custom:
            let trimmed = customGamesRootPath.trimmingCharacters(in: .whitespacesAndNewlines)
            return URL(fileURLWithPath: trimmed.isEmpty ? Self.defaultGamesRootPath : trimmed)
        }
    }

    var useFlatOutputLayout: Bool {
        outputMode == .applications
            || customOutputFlatLayout
            || gamesRootURL.standardizedFileURL.path == Self.defaultGamesRootPath
    }

    var customBuildRootURL: URL? {
        guard buildRootMode == .custom else { return nil }
        let trimmed = customBuildRootPath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return URL(fileURLWithPath: trimmed)
    }

    var sourcesURL: URL {
        URL(fileURLWithPath: sourcesPath.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    var nxnativeRepoURL: URL {
        URL(fileURLWithPath: nxnativeRepoPath.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    private var activeProcess: Process?
    private var stopRequested = false
    private var cancelCurrentRequested = false
    private var lineBuffer = ""
    private var logLineBuffer = ""
    private var metadataCache: [String: CachedPackageMetadata] = [:]
    private var loadGamesTask: Task<Void, Never>?
    private var activeSnapshotKey: LibrarySnapshotKey?
    private var metadataScanTask: Task<Void, Never>?
    private var bundleSizeScanTask: Task<Void, Never>?
    private var buildActivity: NSObjectProtocol?

    private static let stepRegex = try? NSRegularExpression(
        pattern: #"^(?:\[\d{2}:\d{2}:\d{2}\]\s+)?([✓✗]\s+)?\[(\d+)/(\d+)\]\s+(.+)$"#
    )
    private static let percentRegex = try? NSRegularExpression(pattern: #":\s*(\d+)%"#)
    private static let ansiRegex = try? NSRegularExpression(
        pattern: #"\x1B(?:\[[0-9;?]*[ -/]*[@-~]|\][^\x07\x1B]*(?:\x07|\x1B\\))"#
    )
    private static let nonSGRANSIRegex = try? NSRegularExpression(
        pattern: #"\x1B(?:\[(?![0-9;]*m)[0-9;?]*[ -/]*[@-~]|\][^\x07\x1B]*(?:\x07|\x1B\\))"#
    )

    private static let dateFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "MMM d, HH:mm"
        return df
    }()

    private static let byteFormatter: ByteCountFormatter = {
        let bf = ByteCountFormatter()
        bf.countStyle = .file
        return bf
    }()

    func formatDate(_ date: Date) -> String {
        Self.dateFormatter.string(from: date)
    }

    func formatBytes(_ bytes: Int64) -> String {
        Self.byteFormatter.string(fromByteCount: bytes)
    }

    init() {
        let defaults = UserDefaults.standard
        let savedCustomPath = defaults.string(forKey: DefaultsKey.gamesRootPath)
        if let rawMode = defaults.string(forKey: DefaultsKey.outputMode),
           let mode = BuildOutputMode(rawValue: rawMode)
        {
            outputMode = mode
            customGamesRootPath = savedCustomPath ?? Self.defaultCustomGamesRootPath
        } else if let savedCustomPath,
                  !savedCustomPath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  URL(fileURLWithPath: savedCustomPath).standardizedFileURL.path != Self.defaultGamesRootPath
        {
            outputMode = .custom
            customGamesRootPath = savedCustomPath
        } else {
            outputMode = .applications
            customGamesRootPath = savedCustomPath ?? Self.defaultCustomGamesRootPath
        }
        customOutputFlatLayout = defaults.bool(forKey: DefaultsKey.customOutputFlatLayout)
        if let rawBuildRootMode = defaults.string(forKey: DefaultsKey.buildRootMode),
           let mode = BuildRootMode(rawValue: rawBuildRootMode)
        {
            buildRootMode = mode
        } else {
            buildRootMode = .insideSource
        }
        customBuildRootPath = defaults.string(forKey: DefaultsKey.customBuildRootPath) ?? Self.defaultCustomBuildRootPath
        sourcesPath = defaults.string(forKey: DefaultsKey.sourcesPath) ?? Self.defaultSourcesPath
        extraPath = defaults.string(forKey: DefaultsKey.extraPath) ?? Self.defaultExtraPath
        let savedRepo = defaults.string(forKey: DefaultsKey.nxnativeRepoPath)
        let resolvedRepo = PreflightChecker.autoDetectRepoRoot(savedPath: savedRepo)?.path
            ?? savedRepo
            ?? Self.defaultNXNativeRepoPath
        nxnativeRepoPath = resolvedRepo
        if savedRepo?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true, !resolvedRepo.isEmpty {
            defaults.set(resolvedRepo, forKey: DefaultsKey.nxnativeRepoPath)
        }

        let savedKeys = defaults.string(forKey: DefaultsKey.prodKeysPath)
        let resolvedKeys = PreflightChecker.autoDetectProdKeys(savedPath: savedKeys)
            ?? savedKeys
            ?? Self.defaultProdKeysPath
        prodKeysPath = resolvedKeys
        if savedKeys?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true, !resolvedKeys.isEmpty {
            defaults.set(resolvedKeys, forKey: DefaultsKey.prodKeysPath)
        }
        macSignIdentity = defaults.string(forKey: DefaultsKey.macSignIdentity) ?? Self.defaultMacSignIdentity
        titleIDOverrides = (defaults.dictionary(forKey: DefaultsKey.titleIDOverrides) as? [String: String]) ?? [:]
        appNameOverrides = (defaults.dictionary(forKey: DefaultsKey.appNameOverrides) as? [String: String]) ?? [:]
        workFolderRetentionPolicy = WorkFolderRetentionPolicy.migrated(
            from: defaults.string(forKey: DefaultsKey.workFolderRetentionPolicy),
            legacyDeleteAll: defaults.bool(forKey: DefaultsKey.deleteWorkFoldersAfterBuild)
        )
        workFolderCleanupOverrides = (defaults.dictionary(forKey: DefaultsKey.workFolderCleanupOverrides) as? [String: String]) ?? [:]
        volumeBookmarks = (defaults.dictionary(forKey: DefaultsKey.volumeBookmarks) as? [String: Data]) ?? [:]
        autoReconnectNetworkDrives = defaults.bool(forKey: DefaultsKey.autoReconnectNetworkDrives)
        selectedGameID = defaults.string(forKey: DefaultsKey.lastSelectedGameID)
        let savedPending = defaults.stringArray(forKey: DefaultsKey.pendingQueueGameIDs) ?? []
        let savedBuildingID = defaults.string(forKey: DefaultsKey.pendingBuildingGameID)
        pendingRestoreQueueIDs = savedPending
        pendingRestoreBuildingID = savedBuildingID
        lastSavedPendingQueueIDs = savedPending
        lastSavedPendingBuildingID = savedBuildingID
        showOnboardingSheet = PreflightChecker.needsOnboarding(
            sourcesPath: sourcesPath,
            nxnativeRepoPath: nxnativeRepoPath
        )
        loadMetadataCache()
        captureVolumeBookmarkIfNeeded(for: sourcesPath)
        captureVolumeBookmarkIfNeeded(for: customGamesRootPath)
        captureVolumeBookmarkIfNeeded(for: customBuildRootPath)
        if autoReconnectNetworkDrives, hasUnmountedBookmarkedVolume {
            Task { [weak self] in
                await self?.reconnectVolumes(interactive: false)
            }
        } else {
            loadGames()
        }
        requestNotificationPermission()
        NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.terminateActiveProcessSynchronouslyOnQuit()
            }
        }
    }

    #if DEBUG
        init(
            previewGames: [GameEntry] = [],
            previewQueue: [BuildQueueItem] = [],
            isBuilding: Bool = false,
            selectedGameID: String? = nil
        ) {
            outputMode = .applications
            customGamesRootPath = Self.defaultCustomGamesRootPath
            customOutputFlatLayout = false
            buildRootMode = .insideSource
            customBuildRootPath = Self.defaultCustomBuildRootPath
            sourcesPath = Self.defaultSourcesPath
            extraPath = Self.defaultExtraPath
            nxnativeRepoPath = Self.defaultNXNativeRepoPath
            prodKeysPath = Self.defaultProdKeysPath
            macSignIdentity = Self.defaultMacSignIdentity
            titleIDOverrides = [:]
            appNameOverrides = [:]
            workFolderRetentionPolicy = .keepAll
            workFolderCleanupOverrides = [:]
            volumeBookmarks = [:]
            autoReconnectNetworkDrives = false
            games = previewGames
            queueItems = previewQueue
            self.isBuilding = isBuilding
            self.selectedGameID = selectedGameID
            inspectedLogGameID = selectedGameID
            if isBuilding {
                currentBuildName = previewQueue.first(where: { $0.status == .building })?.gameName ?? previewGames.first?.name ?? ""
                currentBuildStartDate = Date().addingTimeInterval(-42)
                queueStartDate = Date().addingTimeInterval(-95)
                currentStepLabel = "Translating Shader Cache"
                totalCount = max(previewQueue.count, 1)
                completedCount = previewQueue.filter { $0.status == .succeeded }.count
            }
        }

        static func previewSample(isBuilding: Bool = true) -> BuildManager {
            let game1 = GameEntry(
                id: "0100726014352000",
                name: "Diablo II Resurrected",
                folderURL: URL(fileURLWithPath: "/tmp/Diablo II Resurrected"),
                sourcePackages: [
                    SourcePackageInfo(
                        id: "1",
                        kinds: [.base],
                        displayName: "Diablo II Resurrected",
                        version: "v1.0.0",
                        rawFilename: "Diablo II Resurrected [0100726014352000][v0].nsp",
                        titleID: "0100726014352000"
                    ),
                    SourcePackageInfo(
                        id: "2",
                        kinds: [.update],
                        displayName: "Diablo II Resurrected Update",
                        version: "v1.0.35",
                        rawFilename: "Diablo II Resurrected [0100726014352800][v2293760](1.0.35).nsp",
                        titleID: "0100726014352800"
                    ),
                ],
                detectedTitleID: "0100726014352000",
                hasSwitch2Source: false,
                isSelected: true,
                status: isBuilding ? .building : .succeeded,
                buildInfo: [
                    BuildArtifactInfo(
                        appName: "Diablo II Resurrected.app",
                        version: "1.0.34",
                        buildDate: Date().addingTimeInterval(-86400),
                        commit: "abc1234",
                        chain: "metal-4",
                        sizeBytes: 12_450_000_000
                    ),
                ],
                availableUpdateVersion: "1.0.35",
                lastBuildDuration: 84,
                log: "[1/4] Extracting NSP...\n[2/4] Translating shaders...\n"
            )
            let game2 = GameEntry(
                id: "0400123456780000",
                name: "Ultra Long Switch 2 Adventure Title With Subtitle Edition",
                folderURL: URL(fileURLWithPath: "/tmp/Switch2Game"),
                sourcePackages: [
                    SourcePackageInfo(
                        id: "3",
                        kinds: [.base, .update],
                        displayName: "Ultra Long Switch 2 Adventure",
                        version: "v2.1.0",
                        rawFilename: "Adventure [0400123456780000].nup",
                        titleID: "0400123456780000"
                    ),
                ],
                detectedTitleID: "0400123456780000",
                hasSwitch2Source: true,
                status: .failed(1),
                log: "error: missing required asset\n"
            )
            let queue = [
                BuildQueueItem(id: game1.id, gameName: game1.name, status: .building, progress: 0.62, stepLabel: "Translating shaders", startDate: Date().addingTimeInterval(-42)),
                BuildQueueItem(id: game2.id, gameName: game2.name, status: .failed(1), progress: 0.35, duration: 19),
                BuildQueueItem(id: "queued-3", gameName: "Super Mario Galaxy", status: .queued),
            ]
            return BuildManager(
                previewGames: [game1, game2],
                previewQueue: isBuilding ? queue : [],
                isBuilding: isBuilding,
                selectedGameID: game1.id
            )
        }
    #endif

    func saveCheckedGames() {
        let checked = games.filter(\.isSelected).map(\.id)
        UserDefaults.standard.set(checked, forKey: DefaultsKey.checkedGameIDs)
    }

    private nonisolated static var appSupportDirectoryURL: URL? {
        guard let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        let dir = appSupport.appendingPathComponent("nxCompile", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        } catch {
            logger.error("Failed to create cache directory: \(error.localizedDescription)")
            return nil
        }
        return dir
    }

    private static var metadataCacheURL: URL? {
        appSupportDirectoryURL?.appendingPathComponent("package_metadata.json")
    }

    nonisolated static var librarySnapshotURL: URL? {
        appSupportDirectoryURL?.appendingPathComponent("library_snapshot.json")
    }

    var currentSnapshotKey: LibrarySnapshotKey {
        LibrarySnapshotKey(
            sourcesPath: sourcesURL.standardizedFileURL.path,
            gamesRootPath: gamesRootURL.standardizedFileURL.path,
            flatOutputLayout: useFlatOutputLayout,
            buildRootPath: customBuildRootURL?.standardizedFileURL.path ?? ""
        )
    }

    nonisolated static func loadLibrarySnapshot(
        for key: LibrarySnapshotKey,
        from url: URL? = nil
    ) -> LibrarySnapshot? {
        guard let url = url ?? librarySnapshotURL,
              let data = try? Data(contentsOf: url),
              let snapshot = try? JSONDecoder().decode(LibrarySnapshot.self, from: data),
              snapshot.version == LibrarySnapshot.currentVersion,
              snapshot.key == key
        else {
            return nil
        }
        return snapshot
    }

    nonisolated static func saveLibrarySnapshot(
        _ snapshot: LibrarySnapshot,
        to url: URL? = nil
    ) {
        guard let url = url ?? librarySnapshotURL else { return }
        do {
            let data = try JSONEncoder().encode(snapshot)
            try data.write(to: url, options: [.atomic])
        } catch {
            logger.error("Failed to save library snapshot: \(error.localizedDescription)")
        }
    }

    nonisolated static func restoreCachedGames(
        from snapshot: LibrarySnapshot,
        checkedGameIDs: Set<String>
    ) -> [GameEntry] {
        snapshot.entries.map { $0.toGameEntry(isSelected: checkedGameIDs.contains($0.id)) }
    }

    nonisolated static func shouldPreserveCachedGamesOnUnmountedSource(
        sourcesURL: URL,
        cachedGames: [GameEntry],
        mountedVolumeURLs: [URL]? = nil
    ) -> Bool {
        !cachedGames.isEmpty
            && PreflightChecker.unmountedVolumeName(for: sourcesURL, mountedVolumeURLs: mountedVolumeURLs) != nil
    }

    private func loadMetadataCache() {
        guard let url = Self.metadataCacheURL,
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([String: CachedPackageMetadata].self, from: data)
        else {
            return
        }
        metadataCache = decoded
    }

    private func saveMetadataCache() {
        guard let url = Self.metadataCacheURL else { return }
        do {
            let data = try JSONEncoder().encode(metadataCache)
            try data.write(to: url, options: [.atomic])
        } catch {
            Self.logger.error("Failed to save metadata cache: \(error.localizedDescription)")
        }
    }

    func resetPathsToDefaults() {
        outputMode = .applications
        customGamesRootPath = Self.defaultCustomGamesRootPath
        customOutputFlatLayout = false
        buildRootMode = .insideSource
        customBuildRootPath = Self.defaultCustomBuildRootPath
        sourcesPath = Self.defaultSourcesPath
        extraPath = Self.defaultExtraPath
        nxnativeRepoPath = Self.defaultNXNativeRepoPath
        prodKeysPath = Self.defaultProdKeysPath
        macSignIdentity = Self.defaultMacSignIdentity
        workFolderRetentionPolicy = .keepAll
        workFolderCleanupOverrides = [:]
        autoReconnectNetworkDrives = false
        runPreflightChecks()
        refreshNXNativeRepoStatus()
    }

    func runPreflightChecks() {
        let initialKeysPath = prodKeysPath
        let config = PreflightChecker.Configuration(
            sourcesPath: sourcesPath,
            nxnativeRepoPath: nxnativeRepoPath,
            prodKeysPath: initialKeysPath,
            extraPath: extraPath,
            gamesRootPath: gamesRootURL.path,
            buildRootMode: buildRootMode,
            customBuildRootPath: customBuildRootPath
        )
        isRunningPreflight = true
        Task { [weak self] in
            let (checks, detectedKeys) = await Task.detached(priority: .utility) {
                var effectiveConfig = config
                let detected = PreflightChecker.autoDetectProdKeys(savedPath: config.prodKeysPath)
                if let detected {
                    effectiveConfig = PreflightChecker.Configuration(
                        sourcesPath: config.sourcesPath,
                        nxnativeRepoPath: config.nxnativeRepoPath,
                        prodKeysPath: detected,
                        extraPath: config.extraPath,
                        gamesRootPath: config.gamesRootPath,
                        buildRootMode: config.buildRootMode,
                        customBuildRootPath: config.customBuildRootPath
                    )
                }
                return (PreflightChecker.runChecks(config: effectiveConfig), detected)
            }.value
            guard let self else { return }
            if let detectedKeys, prodKeysPath == initialKeysPath, prodKeysPath != detectedKeys {
                prodKeysPath = detectedKeys
            }
            preflightChecks = checks
            lastPreflightCheckDate = Date()
            isRunningPreflight = false
        }
    }

    var automatedRepairActions: [PreflightRepairAction] {
        preflightChecks.compactMap { item in
            guard item.status != .passed, let action = item.repairAction, action.isAutomated else {
                return nil
            }
            return action
        }
    }

    func performPreflightRepair(_ actions: [PreflightRepairAction]) {
        guard !isRepairingEnvironment else { return }
        let automated = actions.filter(\.isAutomated)
        if automated.isEmpty {
            if case let .openURL(url, _)? = actions.first {
                NSWorkspace.shared.open(url)
            }
            return
        }

        isRepairingEnvironment = true
        repairLogs = []
        repairSummary = nil
        repairSucceeded = nil
        let extra = extraPath

        Task { [weak self] in
            guard let self else { return }
            let result = await repairRunner.run(actions: automated, extraPath: extra) { [weak self] line in
                Task { @MainActor in
                    self?.appendRepairLog(line)
                }
            }
            isRepairingEnvironment = false
            repairSucceeded = result.succeeded
            repairSummary = result.summary
            runPreflightChecks()
        }
    }

    func repairAllPreflightIssues() {
        performPreflightRepair(automatedRepairActions)
    }

    func cancelPreflightRepair() {
        guard isRepairingEnvironment else { return }
        appendRepairLog("Cancelling repair…")
        repairRunner.cancel()
    }

    func clearPreflightRepairLog() {
        guard !isRepairingEnvironment else { return }
        repairLogs = []
        repairSummary = nil
        repairSucceeded = nil
    }

    private func appendRepairLog(_ line: String) {
        repairLogs.append(line)
        if repairLogs.count > 1000 {
            repairLogs.removeFirst(repairLogs.count - 1000)
        }
    }

    func refreshNXNativeRepoStatus() {
        let repoURL = nxnativeRepoURL
        let extra = extraPath
        Task { [weak self] in
            let status = await Task.detached(priority: .utility) {
                PreflightChecker.readRepoStatus(at: repoURL, extraPath: extra)
            }.value
            guard let self else { return }
            repoStatus = status
        }
    }

    func pullNXNativeRepoUpdates() {
        guard !isBuilding, !isPullingRepoUpdates else { return }
        let repoURL = nxnativeRepoURL
        let extra = extraPath
        isPullingRepoUpdates = true
        repoUpdateMessage = nil
        Task { [weak self] in
            let (result, status) = await Task.detached(priority: .userInitiated) {
                let pull = PreflightChecker.pullUpdates(at: repoURL, extraPath: extra)
                let newStatus = PreflightChecker.readRepoStatus(at: repoURL, extraPath: extra)
                return (pull, newStatus)
            }.value
            guard let self else { return }
            repoUpdateMessage = result.message
            repoStatus = status
            isPullingRepoUpdates = false
            runPreflightChecks()
            refreshAppFreshness()
        }
    }

    func refreshAppFreshness() {
        freshnessTask?.cancel()
        let currentGames = games
        guard !currentGames.isEmpty else {
            appFreshnessByGameID = [:]
            return
        }
        let repoURL = nxnativeRepoURL
        let extra = extraPath
        freshnessTask = Task { [weak self] in
            let result = await Task.detached(priority: .utility) {
                PreflightChecker.evaluateLibraryFreshness(
                    games: currentGames,
                    repoURL: repoURL,
                    extraPath: extra
                )
            }.value
            if Task.isCancelled {
                return
            }
            guard let self else { return }
            toolchainInfo = result.toolchain
            appFreshnessByGameID = result.freshnessByGameID
        }
    }

    func appFreshness(for game: GameEntry) -> AppFreshness {
        appFreshnessByGameID[game.id] ?? .unknown
    }

    func effectiveIsSwitch2(for game: GameEntry) -> Bool {
        if let tid = effectiveTitleID(for: game), tid.hasPrefix("0400") {
            return true
        }
        return game.hasSwitch2Source
    }

    func effectiveTitleID(for game: GameEntry) -> String? {
        if let custom = titleIDOverrides[game.id]?.trimmingCharacters(in: .whitespacesAndNewlines), !custom.isEmpty {
            return custom.uppercased()
        }
        return game.detectedTitleID
    }

    func setTitleIDOverride(_ value: String, for gameID: String) {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if trimmed.isEmpty {
            titleIDOverrides.removeValue(forKey: gameID)
        } else {
            titleIDOverrides[gameID] = trimmed
        }
    }

    func effectiveAppName(for game: GameEntry) -> String {
        if let custom = appNameOverrides[game.id]?.trimmingCharacters(in: .whitespacesAndNewlines), !custom.isEmpty {
            return custom
        }
        return game.name
    }

    func setAppNameOverride(_ value: String, for gameID: String) {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            appNameOverrides.removeValue(forKey: gameID)
        } else {
            appNameOverrides[gameID] = trimmed
        }
        Task {
            await refreshBuildInfo(for: gameID)
        }
    }

    func workFolderCleanupOverride(for gameID: String) -> PostBuildCleanupPolicy {
        guard let raw = workFolderCleanupOverrides[gameID],
              let policy = PostBuildCleanupPolicy(legacyOrRawValue: raw)
        else {
            return .useDefault
        }
        return policy
    }

    func setWorkFolderCleanupOverride(_ policy: PostBuildCleanupPolicy, for gameID: String) {
        if policy == .useDefault {
            workFolderCleanupOverrides.removeValue(forKey: gameID)
        } else {
            workFolderCleanupOverrides[gameID] = policy.rawValue
        }
    }

    func effectiveWorkFolderRetentionPolicy(for game: GameEntry) -> WorkFolderRetentionPolicy {
        switch workFolderCleanupOverride(for: game.id) {
        case .useDefault:
            workFolderRetentionPolicy
        case .keepAll:
            .keepAll
        case .keepShaderCacheOnly:
            .keepShaderCacheOnly
        case .deleteAll:
            .deleteAll
        }
    }

    enum GameIconError: LocalizedError {
        case gameNotFound
        case normalizationFailed(String)

        var errorDescription: String? {
            switch self {
            case .gameNotFound:
                "The selected game could not be found."
            case let .normalizationFailed(filename):
                "Could not process \"\(filename)\" as a 1024×1024 macOS icon."
            }
        }
    }

    func setGameIcon(from sourceURL: URL, for gameID: String, trashPreviousIcon: Bool) throws {
        guard let index = games.firstIndex(where: { $0.id == gameID }) else {
            throw GameIconError.gameNotFound
        }

        let previousURL = games[index].iconURL
        let titleID = effectiveTitleID(for: games[index])
        guard let savedURL = GameScanner.saveNormalizedIcon(
                  from: sourceURL,
                  in: games[index].folderURL,
                  titleID: titleID
              ),
              let newImage = NSImage(contentsOf: savedURL)
        else {
            throw GameIconError.normalizationFailed(sourceURL.lastPathComponent)
        }

        if trashPreviousIcon,
           let previousURL,
           previousURL.standardizedFileURL != savedURL.standardizedFileURL
        {
            let isSharedWithOtherGame = games.enumerated().contains { offset, entry in
                offset != index && entry.iconURL?.standardizedFileURL == previousURL.standardizedFileURL
            }
            if !isSharedWithOtherGame {
                do {
                    try FileManager.default.trashItem(at: previousURL, resultingItemURL: nil)
                } catch {
                    Self.logger.error("Failed to trash previous icon \(previousURL.path): \(error.localizedDescription)")
                }
            }
        }

        games[index].iconURL = savedURL
        games[index].iconImage = newImage
    }

    private func requestNotificationPermission() {
        guard Bundle.main.bundleIdentifier != nil else { return }
        Task {
            do {
                try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
            } catch {
                Self.logger.error("Failed to request notification authorization: \(error.localizedDescription)")
            }
        }
    }

    func formatDuration(_ interval: TimeInterval) -> String {
        let totalSeconds = max(0, Int(interval.rounded()))
        let hours = totalSeconds / 3600
        let minutes = (totalSeconds % 3600) / 60
        let seconds = totalSeconds % 60
        if hours > 0 {
            return String(format: "%dh %02dm", hours, minutes)
        } else if minutes > 0 {
            return String(format: "%dm %02ds", minutes, seconds)
        } else {
            return "\(seconds)s"
        }
    }

    private func formatArtifact(_ info: BuildArtifactInfo, includeName: Bool) -> String {
        var parts = [
            "v\(info.version)",
            Self.dateFormatter.string(from: info.buildDate),
            info.commit,
        ]
        if let chain = info.chain, !chain.isEmpty {
            parts.append(chain)
        }
        let summary = parts.joined(separator: " · ")
        return includeName ? "\(info.appName): \(summary)" : summary
    }

    func formattedBuildSummary(for game: GameEntry) -> String {
        if game.buildInfo.isEmpty {
            return "Not built yet"
        }
        if game.buildInfo.count == 1, let info = game.buildInfo.first {
            return formatArtifact(info, includeName: false)
        }
        return game.buildInfo.map { formatArtifact($0, includeName: true) }.joined(separator: " | ")
    }

    func formattedCompactSummary(for game: GameEntry) -> String {
        if game.buildInfo.isEmpty {
            return "Not built"
        }
        if game.buildInfo.count == 1, let info = game.buildInfo.first {
            if let size = info.sizeBytes {
                return "v\(info.version) · \(formatBytes(size))"
            }
            return "v\(info.version)"
        }
        return game.buildInfo.map { "\($0.appName) v\($0.version)" }.joined(separator: " · ")
    }

    /// Returns a summary of unique source package kinds (e.g. "Base + Update + DLC"), or nil when none exist.
    func formattedSourceSummary(for game: GameEntry) -> String? {
        let kinds = Set(game.sourcePackages.flatMap(\.kinds)).sorted()
        guard !kinds.isEmpty else { return nil }
        return kinds.map(\.label).joined(separator: " + ")
    }

    func availableUpdateVersion(for game: GameEntry) -> String? {
        game.availableUpdateVersion
    }

    func loadGames() {
        loadGamesTask?.cancel()
        diskUsageCache.removeAll()
        let sourcesURL = sourcesURL
        let gamesRootURL = gamesRootURL
        let flatOutputLayout = useFlatOutputLayout
        let buildRootURL = customBuildRootURL
        let snapshotKey = currentSnapshotKey
        let metadataCache = metadataCache
        let appNameOverrides = appNameOverrides
        let titleIDOverrides = titleIDOverrides
        let savedChecked = Set(UserDefaults.standard.stringArray(forKey: DefaultsKey.checkedGameIDs) ?? [])

        if activeSnapshotKey != snapshotKey {
            games = []
            activeSnapshotKey = snapshotKey
        }

        if games.isEmpty, let snapshot = Self.loadLibrarySnapshot(for: snapshotKey) {
            let restored = Self.restoreCachedGames(from: snapshot, checkedGameIDs: savedChecked)
            if !restored.isEmpty {
                games = restored
                refreshAppFreshness()
                if selectedGameID == nil || !restored.contains(where: { $0.id == self.selectedGameID }) {
                    if let cachedSelected = snapshot.selectedGameID,
                       restored.contains(where: { $0.id == cachedSelected })
                    {
                        selectedGameID = cachedSelected
                    } else {
                        selectedGameID = restored.first?.id
                    }
                }
            }
        }

        let hasCachedGames = !games.isEmpty
        let previousByID = Dictionary(uniqueKeysWithValues: games.map {
            ($0.id, GameScanner.ExistingGameState(
                isSelected: $0.isSelected,
                status: $0.status,
                lastBuildDuration: $0.lastBuildDuration,
                log: $0.log,
                buildInfo: $0.buildInfo
            ))
        })
        let useSavedChecked = games.isEmpty
        isLoadingGames = true

        loadGamesTask = Task { [weak self] in
            let scanResult: (games: [GameEntry], discoveredNupMetadata: [String: CachedPackageMetadata])? =
                await Task.detached(priority: .userInitiated) {
                    if hasCachedGames,
                       PreflightChecker.unmountedVolumeName(for: sourcesURL) != nil
                    {
                        return nil
                    }
                    return await GameScanner.scanGamesWithMetadata(
                        sourcesURL: sourcesURL,
                        gamesRootURL: gamesRootURL,
                        flatOutputLayout: flatOutputLayout,
                        buildRootURL: buildRootURL,
                        metadataCache: metadataCache,
                        appNameOverrides: appNameOverrides,
                        titleIDOverrides: titleIDOverrides,
                        previousByID: previousByID,
                        savedChecked: savedChecked,
                        useSavedChecked: useSavedChecked
                    )
                }.value

            if Task.isCancelled {
                return
            }
            guard let self else { return }

            guard let scanResult else {
                isLoadingGames = false
                return
            }

            if !scanResult.discoveredNupMetadata.isEmpty {
                for (path, meta) in scanResult.discoveredNupMetadata {
                    self.metadataCache[path] = meta
                }
                saveMetadataCache()
            }

            let loaded = scanResult.games

            let merged = Self.mergingLiveGameState(into: loaded, from: games)
            games = merged
            isLoadingGames = false
            resolveResumableQueue(against: merged)
            if selectedGameID == nil || !merged.contains(where: { $0.id == self.selectedGameID }) {
                selectedGameID = merged.first?.id
            }

            let snapshot = LibrarySnapshot(
                key: snapshotKey,
                selectedGameID: selectedGameID,
                entries: merged.map(CachedGameEntry.init)
            )
            Task.detached(priority: .utility) {
                Self.saveLibrarySnapshot(snapshot)
            }

            refreshAppFreshness()
            scheduleBackgroundMetadataScan(for: merged)
            scheduleBackgroundBundleSizeScan(for: merged, snapshotKey: snapshotKey)
        }
    }

    /// Merges live per-game UI and build state from `current` into freshly scanned entries so
    /// background scans never overwrite logs, selections, or statuses updated while scanning.
    static func mergingLiveGameState(into scanned: [GameEntry], from current: [GameEntry]) -> [GameEntry] {
        guard !current.isEmpty else { return scanned }
        let liveByID = Dictionary(uniqueKeysWithValues: current.map { ($0.id, $0) })
        return scanned.map { entry in
            guard let live = liveByID[entry.id] else { return entry }
            var merged = entry
            merged.isSelected = live.isSelected
            merged.status = live.status
            merged.lastBuildDuration = live.lastBuildDuration
            merged.log = live.log
            return merged
        }
    }

    private func scheduleBackgroundMetadataScan(for entries: [GameEntry]) {
        metadataScanTask?.cancel()

        let nxExtractURL = nxnativeRepoURL.appendingPathComponent("dm/tools/nx_extract_bin/nx_extract")
        let keysPath = prodKeysPath.trimmingCharacters(in: .whitespacesAndNewlines)
        let keysURL = URL(fileURLWithPath: keysPath)
        let cacheSnapshot = metadataCache

        struct ScanJob {
            let folderURL: URL
            let files: [(url: URL, size: Int64, modTime: TimeInterval)]
        }

        metadataScanTask = Task { [weak self] in
            let jobs: [ScanJob] = await Task.detached(priority: .utility) {
                let fm = FileManager.default
                guard fm.fileExists(atPath: nxExtractURL.path), fm.fileExists(atPath: keysURL.path) else {
                    return []
                }
                let scanExts: Set = ["nsp", "xci", "nsz"]
                var collected: [ScanJob] = []
                var seenFolders = Set<URL>()
                for entry in entries where seenFolders.insert(entry.folderURL).inserted {
                    var uncached: [(URL, Int64, TimeInterval)] = []
                    for pkg in entry.sourcePackages {
                        let fileURL = entry.folderURL.appendingPathComponent(pkg.rawFilename)
                        guard scanExts.contains(fileURL.pathExtension.lowercased()),
                              fm.fileExists(atPath: fileURL.path),
                              GameScanner.cachedContents(for: fileURL, metadataCache: cacheSnapshot) == nil,
                              let sig = GameScanner.fileSignature(for: fileURL)
                        else {
                            continue
                        }
                        uncached.append((fileURL, sig.size, sig.modTime))
                    }
                    if !uncached.isEmpty {
                        collected.append(ScanJob(folderURL: entry.folderURL, files: uncached))
                    }
                }
                return collected
            }.value

            if Task.isCancelled || jobs.isEmpty {
                return
            }

            for job in jobs {
                if Task.isCancelled {
                    return
                }
                let urls = job.files.map(\.url)
                let results = await Task.detached(priority: .utility) {
                    GameScanner.runNXExtractContents(files: urls, nxExtractURL: nxExtractURL, prodKeysURL: keysURL)
                }.value

                if Task.isCancelled {
                    return
                }
                guard let self, !results.isEmpty else { continue }

                var updated = false
                for (fileURL, size, modTime) in job.files {
                    if let records = results[fileURL.lastPathComponent], !records.isEmpty {
                        metadataCache[fileURL.path] = CachedPackageMetadata(
                            fileSize: size,
                            modTime: modTime,
                            contents: records
                        )
                        updated = true
                    }
                }

                if updated {
                    saveMetadataCache()
                    let updatedCache = metadataCache
                    let gamesRoot = gamesRootURL
                    let flatOutputLayout = useFlatOutputLayout
                    let buildRootURL = customBuildRootURL
                    let appNameOverrides = appNameOverrides
                    let titleIDOverrides = titleIDOverrides
                    let previousByID = Dictionary(uniqueKeysWithValues: games.map {
                        ($0.id, GameScanner.ExistingGameState(
                            isSelected: $0.isSelected,
                            status: $0.status,
                            lastBuildDuration: $0.lastBuildDuration,
                            log: $0.log,
                            buildInfo: $0.buildInfo
                        ))
                    })

                    let expanded = await Task.detached(priority: .utility) {
                        let newPackages = GameScanner.parseSourcePackages(in: job.folderURL, metadataCache: updatedCache)
                        return GameScanner.expandFolderEntries(
                            folderURL: job.folderURL,
                            sourcePackages: newPackages,
                            metadataCache: updatedCache,
                            gamesRootURL: gamesRoot,
                            flatOutputLayout: flatOutputLayout,
                            buildRootURL: buildRootURL,
                            appNameOverrides: appNameOverrides,
                            titleIDOverrides: titleIDOverrides,
                            previousByID: previousByID
                        )
                    }.value

                    if Task.isCancelled {
                        return
                    }
                    if let firstIdx = games.firstIndex(where: { $0.folderURL == job.folderURL }) {
                        let mergedExpanded = Self.mergingLiveGameState(into: expanded, from: games)
                        games.removeAll { $0.folderURL == job.folderURL }
                        games.insert(contentsOf: mergedExpanded, at: min(firstIdx, games.count))
                        if let sel = selectedGameID, !self.games.contains(where: { $0.id == sel }) {
                            selectedGameID = mergedExpanded.first?.id ?? games.first?.id
                        }
                    }
                }
            }
        }
    }

    private func scheduleBackgroundBundleSizeScan(for entries: [GameEntry], snapshotKey: LibrarySnapshotKey) {
        bundleSizeScanTask?.cancel()

        let targets: [(id: String, appName: String, appURLs: [URL])] = entries.compactMap { entry in
            guard !entry.builtAppURLs.isEmpty,
                  entry.buildInfo.contains(where: { $0.sizeBytes == nil })
            else {
                return nil
            }
            return (entry.id, effectiveAppName(for: entry), entry.builtAppURLs)
        }
        guard !targets.isEmpty else { return }

        bundleSizeScanTask = Task { [weak self] in
            var anyUpdated = false
            for target in targets {
                if Task.isCancelled {
                    return
                }
                let info = await Task.detached(priority: .utility) {
                    target.appURLs.compactMap {
                        GameScanner.readBuildArtifactInfo(at: $0, fallbackAppName: target.appName, skipBundleSize: false)?.info
                    }
                }.value

                if Task.isCancelled {
                    return
                }
                guard let self, !info.isEmpty,
                      let idx = games.firstIndex(where: { $0.id == target.id })
                else {
                    continue
                }
                games[idx].buildInfo = info
                anyUpdated = true
            }

            if anyUpdated, !Task.isCancelled, let self, activeSnapshotKey == snapshotKey {
                let snapshot = LibrarySnapshot(
                    key: snapshotKey,
                    selectedGameID: selectedGameID,
                    entries: games.map(CachedGameEntry.init)
                )
                Task.detached(priority: .utility) {
                    Self.saveLibrarySnapshot(snapshot)
                }
            }
        }
    }

    func refreshBuildInfo(for gameID: String) async {
        guard let game = games.first(where: { $0.id == gameID }) else { return }
        let appName = effectiveAppName(for: game)
        let titleID = effectiveTitleID(for: game)?.uppercased()
        let gamesRoot = gamesRootURL
        let flatOutputLayout = useFlatOutputLayout
        let buildRootURL = customBuildRootURL
        let folderURL = game.folderURL
        let sourcePackages = game.sourcePackages

        let refreshed = await Task.detached(priority: .userInitiated) {
            let appsByTitleID = titleID != nil ? GameScanner.builtAppsByTitleID(in: gamesRoot) : [:]
            let matchedApps = GameScanner.resolveBuiltAppURLs(
                appName: appName,
                titleID: titleID,
                gamesRootURL: gamesRoot,
                flatOutputLayout: flatOutputLayout,
                builtAppsByTitleID: appsByTitleID
            )
            let info = matchedApps.compactMap {
                GameScanner.readBuildArtifactInfo(at: $0, fallbackAppName: appName)?.info
            }
            let folders = GameScanner.buildWorkFolders(in: folderURL, buildRootURL: buildRootURL, titleID: titleID)
            let updateVer = GameScanner.availableUpdateVersion(for: info, sourcePackages: sourcePackages, folderURL: folderURL)
            return (info, matchedApps, folders, updateVer)
        }.value

        guard let idx = games.firstIndex(where: { $0.id == gameID }) else { return }
        games[idx].buildInfo = refreshed.0
        games[idx].builtAppURLs = refreshed.1
        games[idx].workFolders = refreshed.2
        games[idx].availableUpdateVersion = refreshed.3
        diskUsageCache.removeValue(forKey: gameID)
        refreshAppFreshness()
    }

    func selectAll(_ selected: Bool, matching ids: Set<String>? = nil) {
        for i in games.indices {
            if let ids, !ids.contains(games[i].id) {
                continue
            }
            games[i].isSelected = selected
        }
        saveCheckedGames()
    }

    func outdatedGameIDs() -> [String] {
        games.filter { availableUpdateVersion(for: $0) != nil }.map(\.id)
    }

    func selectOutdated() {
        let outdated = Set(outdatedGameIDs())
        for i in games.indices {
            games[i].isSelected = outdated.contains(games[i].id)
        }
        saveCheckedGames()
    }

    func buildOutdated() {
        let ids = outdatedGameIDs()
        enqueueGames(ids: ids, clearCheckboxes: false)
    }

    func cleanAllBuildFolders() {
        let buildRootURL = customBuildRootURL
        let targets: [(id: String, folderURL: URL, titleID: String?, folders: [URL])] = games.compactMap { game in
            game.workFolders.isEmpty ? nil : (game.id, game.folderURL, effectiveTitleID(for: game), game.workFolders)
        }
        guard !targets.isEmpty else { return }

        Task.detached(priority: .userInitiated) { [weak self] in
            var deletedCount = 0
            var failedCount = 0
            var totalFreedBytes: Int64 = 0
            var remainingByID: [String: [URL]] = [:]

            for target in targets {
                let result = Self.removeWorkFolders(target.folders)
                deletedCount += result.removed.count
                failedCount += result.errors.count
                totalFreedBytes += result.freedBytes
                remainingByID[target.id] = GameScanner.buildWorkFolders(
                    in: target.folderURL,
                    buildRootURL: buildRootURL,
                    titleID: target.titleID
                )
            }

            await MainActor.run { [weak self, deletedCount, failedCount, totalFreedBytes, remainingByID] in
                guard let self else { return }
                for i in games.indices {
                    if let remaining = remainingByID[games[i].id] {
                        games[i].workFolders = remaining
                        diskUsageCache.removeValue(forKey: games[i].id)
                    }
                }
                let freedText = totalFreedBytes > 0 ? " (freed \(formatBytes(totalFreedBytes)))" : ""
                let msg = failedCount == 0
                    ? "Deleted \(deletedCount) build folder(s) across all games\(freedText).\n"
                    : "Deleted \(deletedCount) build folder(s)\(freedText) (\(failedCount) failed).\n"
                globalLog.append(msg)
            }
        }
    }

    func setChecked(_ checked: Bool, for ids: Set<String>) {
        guard !ids.isEmpty else { return }
        for index in games.indices where ids.contains(games[index].id) {
            games[index].isSelected = checked
        }
        saveCheckedGames()
    }

    @discardableResult
    func enqueueAndPrioritize(
        ids: [String],
        clearCheckboxes: Bool = false,
        startIfIdle: Bool = true
    ) -> [String] {
        let added = enqueueGames(ids: ids, clearCheckboxes: clearCheckboxes, startIfIdle: false)
        if !isBuilding {
            for id in ids.reversed() {
                moveQueuedItemToTop(id: id)
            }
            if startIfIdle, queueItems.contains(where: { $0.status == .queued }) {
                startQueueLoop()
            }
        }
        return added
    }

    @discardableResult
    func enqueueHighlighted(_ ids: Set<String>, startIfIdle: Bool = true) -> [String] {
        let orderedIDs = games.map(\.id).filter { ids.contains($0) }
        if startIfIdle {
            return enqueueAndPrioritize(ids: orderedIDs, clearCheckboxes: false, startIfIdle: true)
        }
        return enqueueGames(ids: orderedIDs, clearCheckboxes: false, startIfIdle: false)
    }

    func buildSelected(matching ids: Set<String>? = nil, startIfIdle: Bool = true) {
        let checkedIDs = games.filter { game in
            guard game.isSelected else { return false }
            if let ids {
                return ids.contains(game.id)
            }
            return true
        }.map(\.id)

        if !checkedIDs.isEmpty {
            if startIfIdle {
                enqueueAndPrioritize(ids: checkedIDs, clearCheckboxes: true, startIfIdle: true)
            } else {
                enqueueGames(ids: checkedIDs, clearCheckboxes: true, startIfIdle: false)
            }
            return
        }

        guard highlightedGameIDs.count > 1 else { return }
        let highlightedIDs = games.filter { game in
            guard highlightedGameIDs.contains(game.id) else { return false }
            if let ids {
                return ids.contains(game.id)
            }
            return true
        }.map(\.id)
        if startIfIdle {
            enqueueAndPrioritize(ids: highlightedIDs, clearCheckboxes: false, startIfIdle: true)
        } else {
            enqueueGames(ids: highlightedIDs, clearCheckboxes: false, startIfIdle: false)
        }
    }

    func buildAll() {
        let ids = games.map(\.id)
        enqueueGames(ids: ids, clearCheckboxes: false)
    }

    func buildSingle(_ id: String, startIfIdle: Bool = true) {
        if isBuilding {
            toggleQueue(id)
        } else {
            enqueueAndPrioritize(ids: [id], clearCheckboxes: false, startIfIdle: startIfIdle)
        }
    }

    func retryFailed() {
        let ids = games.compactMap { game -> String? in
            if case .failed = game.status {
                return game.id
            }
            return nil
        }
        enqueueGames(ids: ids, clearCheckboxes: false)
    }

    var activeQueueItem: BuildQueueItem? {
        queueItems.first { $0.status == .building }
    }

    var activeQueueGameIDs: Set<String> {
        Set(queueItems.compactMap { ($0.status == .queued || $0.status == .building) ? $0.id : nil })
    }

    var hasQueuedOrBuildingItems: Bool {
        queueItems.contains { $0.status == .queued || $0.status == .building }
    }

    var hasCancellableQueueItems: Bool {
        queueItems.contains { $0.status == .queued || $0.status == .building || $0.status == .stopped }
    }

    var hasFinishedQueueItems: Bool {
        queueItems.contains { $0.status.isFinished }
    }

    var hasSucceededQueueItems: Bool {
        queueItems.contains { $0.status == .succeeded }
    }

    var hasRetryableQueueItems: Bool {
        queueItems.contains { item in
            switch item.status {
            case .failed, .cancelled, .stopped:
                true
            case .idle, .queued, .building, .succeeded:
                false
            }
        }
    }

    var overallQueueProgress: Double {
        guard !queueItems.isEmpty else { return 0 }
        let sum = queueItems.reduce(0.0) { partial, item in
            switch item.status {
            case .succeeded, .failed, .stopped, .cancelled:
                partial + 1.0
            case .building:
                partial + min(max(item.progress, 0.0), 1.0)
            case .idle, .queued:
                partial
            }
        }
        return min(max(sum / Double(queueItems.count), 0.0), 1.0)
    }

    func queueItem(for gameID: String) -> BuildQueueItem? {
        queueItems.first { $0.id == gameID }
    }

    func queuePosition(for gameID: String) -> Int? {
        guard let idx = queueItems.firstIndex(where: { $0.id == gameID }) else { return nil }
        return idx + 1
    }

    func inspectQueueItemLog(_ id: String) {
        inspectedLogGameID = id
        followActiveBuild = false
    }

    func setFollowActiveBuild(_ follow: Bool) {
        followActiveBuild = follow
        if follow, let activeID = activeQueueItem?.id {
            inspectedLogGameID = activeID
        }
    }

    @discardableResult
    func enqueueGames(
        ids: [String],
        clearCheckboxes: Bool = true,
        startIfIdle: Bool = true,
        insertBeforeTargetID: String? = nil,
        insertAfterBuilding: Bool = false
    ) -> [String] {
        guard !ids.isEmpty else { return [] }

        if !isBuilding, startIfIdle {
            queueItems.removeAll { $0.status.isFinished }
        }

        var insertionIndex: Int? = if insertAfterBuilding,
                                      let buildingIdx = queueItems.firstIndex(where: { $0.status == .building })
        {
            buildingIdx + 1
        } else {
            insertBeforeTargetID.flatMap { targetID in
                queueItems.firstIndex(where: { $0.id == targetID && $0.status == .queued })
            }
        }

        var addedIDs: [String] = []
        for id in ids {
            guard let gameIdx = games.firstIndex(where: { $0.id == id }) else { continue }
            if let existing = queueItems.first(where: { $0.id == id }),
               existing.status == .queued || existing.status == .building
            {
                continue
            }

            if let existingIdx = queueItems.firstIndex(where: { $0.id == id }) {
                queueItems.remove(at: existingIdx)
                if let currentInsert = insertionIndex, existingIdx < currentInsert {
                    insertionIndex = max(0, currentInsert - 1)
                }
            }

            let newItem = BuildQueueItem(id: id, gameName: effectiveAppName(for: games[gameIdx]), status: .queued)
            if let idx = insertionIndex, idx <= queueItems.count {
                queueItems.insert(newItem, at: idx)
                insertionIndex = idx + 1
            } else {
                queueItems.append(newItem)
            }

            games[gameIdx].status = .queued
            games[gameIdx].lastBuildDuration = nil
            games[gameIdx].log = ""
            if clearCheckboxes {
                games[gameIdx].isSelected = false
            }
            addedIDs.append(id)
        }

        if clearCheckboxes, !addedIDs.isEmpty {
            saveCheckedGames()
        }

        totalCount = queueItems.count

        if !addedIDs.isEmpty {
            if !isBuilding, let firstAdded = addedIDs.first {
                inspectedLogGameID = firstAdded
            }
            showQueueToast(addedIDs: addedIDs)
        }

        if startIfIdle, !isBuilding, queueItems.contains(where: { $0.status == .queued }) {
            startQueueLoop()
        }
        return addedIDs
    }

    func dismissQueueToast() {
        toastDismissTask?.cancel()
        toastDismissTask = nil
        queueToast = nil
    }

    private func showQueueToast(addedIDs: [String]) {
        let message = if addedIDs.count == 1,
                         let id = addedIDs.first,
                         let game = games.first(where: { $0.id == id })
        {
            "Added \"\(effectiveAppName(for: game))\" to build queue"
        } else {
            "Added \(addedIDs.count) games to build queue"
        }

        queueToast = QueueToastMessage(message: message)
        toastDismissTask?.cancel()
        toastDismissTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            guard !Task.isCancelled else { return }
            self?.queueToast = nil
        }
    }

    func toggleQueue(_ id: String) {
        guard isBuilding, let idx = games.firstIndex(where: { $0.id == id }) else { return }
        if games[idx].status == .building {
            return
        }

        if games[idx].status == .queued {
            cancelQueueItem(id: id)
        } else {
            enqueueGames(ids: [id], clearCheckboxes: false)
        }
    }

    func cancelQueueItem(id: String) {
        guard let qIdx = queueItems.firstIndex(where: { $0.id == id }) else { return }
        switch queueItems[qIdx].status {
        case .queued:
            queueItems.remove(at: qIdx)
            if let gIdx = games.firstIndex(where: { $0.id == id }) {
                games[gIdx].status = .idle
            }
            totalCount = queueItems.count
        case .building:
            cancelCurrentRequested = true
            terminateActiveProcess()
        case .idle, .succeeded, .failed, .stopped, .cancelled:
            queueItems.remove(at: qIdx)
            totalCount = queueItems.count
        }
    }

    func startStagedQueue() {
        guard !isBuilding, queueItems.contains(where: { $0.status == .queued }) else { return }
        startQueueLoop()
    }

    func canMoveQueuedItem(id: String, direction: Int) -> Bool {
        guard direction == -1 || direction == 1,
              let idx = queueItems.firstIndex(where: { $0.id == id }),
              queueItems[idx].status == .queued
        else {
            return false
        }
        let targetIdx = idx + direction
        guard queueItems.indices.contains(targetIdx) else { return false }
        return queueItems[targetIdx].status == .queued
    }

    func moveQueuedItem(id: String, direction: Int) {
        guard canMoveQueuedItem(id: id, direction: direction),
              let idx = queueItems.firstIndex(where: { $0.id == id })
        else {
            return
        }
        let targetIdx = idx + direction
        queueItems.swapAt(idx, targetIdx)
    }

    func moveQueuedItemToTop(id: String) {
        guard let idx = queueItems.firstIndex(where: { $0.id == id && $0.status == .queued }),
              let firstQueuedIdx = queueItems.firstIndex(where: { $0.status == .queued }),
              firstQueuedIdx < idx
        else {
            return
        }
        let item = queueItems.remove(at: idx)
        queueItems.insert(item, at: firstQueuedIdx)
    }

    func removeQueueItems(ids: Set<String>) {
        let removableIDs = queueItems
            .filter { ids.contains($0.id) && $0.status != .building }
            .map(\.id)
        for id in removableIDs {
            cancelQueueItem(id: id)
        }
    }

    private func resetQueueItemForRetry(at qIdx: Int) -> Bool {
        let id = queueItems[qIdx].id
        guard let gIdx = games.firstIndex(where: { $0.id == id }) else { return false }

        queueItems[qIdx].status = .queued
        queueItems[qIdx].progress = 0
        queueItems[qIdx].stepLabel = ""
        queueItems[qIdx].duration = nil
        queueItems[qIdx].startDate = nil
        queueItems[qIdx].etaSeconds = nil

        games[gIdx].status = .queued
        games[gIdx].lastBuildDuration = nil
        games[gIdx].log = ""
        return true
    }

    func retryQueueItems(ids: Set<String>, startIfIdle: Bool = true) {
        var retriedCount = 0
        for qIdx in queueItems.indices where ids.contains(queueItems[qIdx].id) {
            switch queueItems[qIdx].status {
            case .failed, .cancelled, .stopped:
                break
            case .idle, .queued, .building, .succeeded:
                continue
            }

            if resetQueueItemForRetry(at: qIdx) {
                retriedCount += 1
            }
        }

        guard retriedCount > 0 else { return }
        totalCount = queueItems.count
        if startIfIdle, !isBuilding {
            startQueueLoop()
        }
    }

    func moveQueuedItem(draggedID: String, toTargetID targetID: String) {
        guard draggedID != targetID,
              let fromIdx = queueItems.firstIndex(where: { $0.id == draggedID }),
              let toIdx = queueItems.firstIndex(where: { $0.id == targetID }),
              queueItems[fromIdx].status == .queued,
              queueItems[toIdx].status == .queued
        else {
            return
        }
        let item = queueItems.remove(at: fromIdx)
        queueItems.insert(item, at: toIdx)
    }

    func moveQueuedItemToEnd(draggedID: String) {
        guard let fromIdx = queueItems.firstIndex(where: { $0.id == draggedID }),
              queueItems[fromIdx].status == .queued,
              let lastQueuedIdx = queueItems.lastIndex(where: { $0.status == .queued }),
              fromIdx < lastQueuedIdx
        else {
            return
        }
        let item = queueItems.remove(at: fromIdx)
        queueItems.insert(item, at: lastQueuedIdx)
    }

    func retryQueueItem(id: String, startIfIdle: Bool = true) {
        guard let gIdx = games.firstIndex(where: { $0.id == id }) else { return }
        if let existing = queueItems.first(where: { $0.id == id }),
           existing.status == .queued || existing.status == .building
        {
            return
        }

        queueItems.removeAll { $0.id == id }
        games[gIdx].status = .queued
        games[gIdx].lastBuildDuration = nil
        games[gIdx].log = ""

        let newItem = BuildQueueItem(id: id, gameName: effectiveAppName(for: games[gIdx]), status: .queued)
        if let buildingIdx = queueItems.firstIndex(where: { $0.status == .building }) {
            queueItems.insert(newItem, at: buildingIdx + 1)
        } else if isBuilding {
            queueItems.insert(newItem, at: 0)
        } else {
            queueItems.append(newItem)
        }
        totalCount = queueItems.count

        if startIfIdle, !isBuilding {
            startQueueLoop()
        }
    }

    func retryAllIncompleteQueueItems(startIfIdle: Bool = true) {
        retryQueueItems(ids: Set(queueItems.map(\.id)), startIfIdle: startIfIdle)
    }

    func clearFinishedQueueItems() {
        queueItems.removeAll { $0.status.isFinished }
        if !isBuilding {
            totalCount = queueItems.count
            completedCount = 0
        }
    }

    func clearSucceededQueueItems() {
        queueItems.removeAll { $0.status == .succeeded }
        if !isBuilding {
            totalCount = queueItems.count
            completedCount = 0
        }
    }

    func clearAllQueueItems() {
        guard !isBuilding else { return }
        let resetIDs = Set(queueItems.filter { $0.status == .queued || $0.status == .stopped }.map(\.id))
        queueItems.removeAll { $0.status != .building }
        for i in games.indices where resetIDs.contains(games[i].id) {
            games[i].status = .idle
        }
        hasInterruptedQueue = false
        totalCount = queueItems.count
        completedCount = 0
    }

    @discardableResult
    func restartInterruptedQueue(startIfIdle: Bool = true) -> [String] {
        var restartedIDs: [String] = []
        for i in queueItems.indices where queueItems[i].status == .stopped {
            if resetQueueItemForRetry(at: i) {
                restartedIDs.append(queueItems[i].id)
            }
        }
        hasInterruptedQueue = false
        let queuedIDs = queueItems.filter { $0.status == .queued }.map(\.id)
        if startIfIdle, !isBuilding, !queuedIDs.isEmpty {
            startQueueLoop()
        }
        return restartedIDs.isEmpty ? queuedIDs : restartedIDs
    }

    func discardInterruptedQueue() {
        hasInterruptedQueue = false
        pendingRestoreQueueIDs = []
        pendingRestoreBuildingID = nil
        lastSavedPendingQueueIDs = []
        lastSavedPendingBuildingID = nil
        UserDefaults.standard.removeObject(forKey: DefaultsKey.pendingQueueGameIDs)
        UserDefaults.standard.removeObject(forKey: DefaultsKey.pendingBuildingGameID)
    }

    func restoreResumableQueue(from savedIDs: [String], buildingID: String? = nil) {
        pendingRestoreQueueIDs = savedIDs
        pendingRestoreBuildingID = buildingID
        resolveResumableQueue(against: games)
    }

    private func resolveResumableQueue(against loadedGames: [GameEntry]) {
        guard !pendingRestoreQueueIDs.isEmpty else { return }
        let gamesByID = Dictionary(uniqueKeysWithValues: loadedGames.map { ($0.id, $0) })
        let filtered = pendingRestoreQueueIDs.filter { gamesByID[$0] != nil }
        let buildingID = pendingRestoreBuildingID
        pendingRestoreQueueIDs = []
        pendingRestoreBuildingID = nil

        guard !isBuilding, !filtered.isEmpty else {
            if filtered.isEmpty {
                lastSavedPendingQueueIDs = []
                lastSavedPendingBuildingID = nil
                UserDefaults.standard.removeObject(forKey: DefaultsKey.pendingQueueGameIDs)
                UserDefaults.standard.removeObject(forKey: DefaultsKey.pendingBuildingGameID)
            }
            return
        }

        var restoredItems: [BuildQueueItem] = []
        for id in filtered {
            guard let game = gamesByID[id] else { continue }
            if queueItems.contains(where: { $0.id == id }) {
                continue
            }
            let status: BuildStatus = (id == buildingID) ? .stopped : .queued
            restoredItems.append(BuildQueueItem(id: id, gameName: effectiveAppName(for: game), status: status))
            if let gameIdx = games.firstIndex(where: { $0.id == id }) {
                games[gameIdx].status = status
            }
        }

        if !restoredItems.isEmpty {
            queueItems.append(contentsOf: restoredItems)
            totalCount = queueItems.count
            hasInterruptedQueue = true
        }
    }

    private func syncPendingQueueDefaults() {
        let pendingItems = queueItems.filter {
            $0.status == .building || $0.status == .queued || (hasInterruptedQueue && $0.status == .stopped)
        }
        let pendingIDs = pendingItems.map(\.id)
        let buildingID = queueItems.first(where: { $0.status == .building })?.id
            ?? (hasInterruptedQueue ? queueItems.first(where: { $0.status == .stopped })?.id : nil)

        if pendingIDs != lastSavedPendingQueueIDs {
            lastSavedPendingQueueIDs = pendingIDs
            if pendingIDs.isEmpty {
                UserDefaults.standard.removeObject(forKey: DefaultsKey.pendingQueueGameIDs)
            } else {
                UserDefaults.standard.set(pendingIDs, forKey: DefaultsKey.pendingQueueGameIDs)
            }
        }
        if buildingID != lastSavedPendingBuildingID {
            lastSavedPendingBuildingID = buildingID
            if let buildingID {
                UserDefaults.standard.set(buildingID, forKey: DefaultsKey.pendingBuildingGameID)
            } else {
                UserDefaults.standard.removeObject(forKey: DefaultsKey.pendingBuildingGameID)
            }
        }
    }

    func cancelAllBuilds() {
        stopRequested = true
        hasInterruptedQueue = false
        for i in queueItems.indices where queueItems[i].status == .queued || queueItems[i].status == .stopped {
            queueItems[i].status = .cancelled
        }
        for i in games.indices where games[i].status == .queued || games[i].status == .stopped {
            games[i].status = .cancelled
        }
        terminateActiveProcess()
    }

    func stopBuild() {
        cancelAllBuilds()
    }

    func terminateActiveProcessSynchronouslyOnQuit() {
        guard let proc = activeProcess, proc.isRunning else { return }
        let pid = proc.processIdentifier
        Self.killProcessTree(rootPID: pid, signal: SIGTERM)
        let deadline = Date().addingTimeInterval(0.4)
        while proc.isRunning, Date() < deadline {
            Thread.sleep(forTimeInterval: 0.02)
        }
        if proc.isRunning {
            Self.killProcessTree(rootPID: pid, signal: SIGKILL)
        }
    }

    private func terminateActiveProcess() {
        if let proc = activeProcess, proc.isRunning {
            let pid = proc.processIdentifier
            Task.detached(priority: .userInitiated) {
                Self.killProcessTree(rootPID: pid, signal: SIGTERM)
            }
            Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 1_500_000_000)
                guard let self, let current = activeProcess,
                      current.processIdentifier == pid, current.isRunning else { return }
                Task.detached(priority: .userInitiated) {
                    Self.killProcessTree(rootPID: pid, signal: SIGKILL)
                }
            }
        }
    }

    private nonisolated static func killProcessTree(rootPID: Int32, signal sig: Int32) {
        let ps = Process()
        ps.executableURL = URL(fileURLWithPath: "/bin/ps")
        ps.arguments = ["-eo", "pid=,ppid="]
        let pipe = Pipe()
        ps.standardOutput = pipe
        ps.standardError = FileHandle.nullDevice

        var childrenByParent: [Int32: [Int32]] = [:]
        if (try? ps.run()) != nil {
            ps.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            if let output = String(data: data, encoding: .utf8) {
                for line in output.split(whereSeparator: \.isNewline) {
                    let cols = line.split(whereSeparator: \.isWhitespace)
                    if cols.count >= 2, let pid = Int32(cols[0]), let ppid = Int32(cols[1]) {
                        childrenByParent[ppid, default: []].append(pid)
                    }
                }
            }
        }

        var descendants: [Int32] = []
        var stack = [rootPID]
        while let current = stack.popLast() {
            for child in childrenByParent[current, default: []] {
                descendants.append(child)
                stack.append(child)
            }
        }

        for pid in descendants.reversed() {
            Darwin.kill(pid, sig)
        }
        Darwin.kill(rootPID, sig)
    }

    func clearLogs() {
        globalLog = ""
        for i in games.indices {
            games[i].log = ""
        }
        logRevision &+= 1
    }

    func builtAppURLs(for game: GameEntry) -> [URL] {
        game.builtAppURLs
    }

    func launchApp(at appURL: URL) {
        NSWorkspace.shared.openApplication(at: appURL, configuration: NSWorkspace.OpenConfiguration())
    }

    func revealInFinder(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    func openNetworkInFinder() {
        let networkURL = URL(fileURLWithPath: "/Network")
        if !NSWorkspace.shared.open(networkURL) {
            NSWorkspace.shared.open(URL(fileURLWithPath: "/Volumes"))
        }
    }

    func hasVolumeBookmark(for url: URL) -> Bool {
        volumeBookmarks[url.standardizedFileURL.path] != nil
    }

    private var hasUnmountedBookmarkedVolume: Bool {
        let candidateURLs = [sourcesURL, gamesRootURL, customBuildRootURL].compactMap(\.self)
        return candidateURLs.contains { url in
            PreflightChecker.unmountedVolumeName(for: url) != nil && hasVolumeBookmark(for: url)
        }
    }

    func captureVolumeBookmarkIfNeeded(for rawPath: String) {
        let trimmed = rawPath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let url = URL(fileURLWithPath: trimmed).standardizedFileURL
        guard url.path.hasPrefix("/Volumes/"),
              PreflightChecker.unmountedVolumeName(for: url) == nil,
              FileManager.default.fileExists(atPath: url.path),
              let data = try? url.bookmarkData(options: [.minimalBookmark], includingResourceValuesForKeys: nil, relativeTo: nil)
        else {
            return
        }
        volumeBookmarks[url.path] = data
    }

    func reconnectVolumes(interactive: Bool = true) async {
        guard !isReconnectingVolumes else { return }
        let candidateURLs = [sourcesURL, gamesRootURL, customBuildRootURL].compactMap(\.self)
        let targets: [(String, Data)] = candidateURLs.compactMap { url in
            let path = url.standardizedFileURL.path
            guard PreflightChecker.unmountedVolumeName(for: url) != nil,
                  let data = volumeBookmarks[path]
            else {
                return nil
            }
            return (path, data)
        }
        guard !targets.isEmpty else {
            loadGames()
            runPreflightChecks()
            return
        }

        isReconnectingVolumes = true
        let refreshedBookmarks = await Task.detached(priority: .userInitiated) {
            var updated: [String: Data] = [:]
            let options: URL.BookmarkResolutionOptions = interactive ? [] : [.withoutUI]
            for (path, data) in targets {
                var isStale = false
                if let resolved = try? URL(
                       resolvingBookmarkData: data,
                       options: options,
                       relativeTo: nil,
                       bookmarkDataIsStale: &isStale
                   ),
                   isStale,
                   let fresh = try? resolved.bookmarkData(
                       options: [.minimalBookmark],
                       includingResourceValuesForKeys: nil,
                       relativeTo: nil
                   )
                {
                    updated[path] = fresh
                }
            }
            return updated
        }.value

        for (path, freshData) in refreshedBookmarks {
            volumeBookmarks[path] = freshData
        }
        isReconnectingVolumes = false
        loadGames()
        runPreflightChecks()
    }

    func envFileURL(for titleID: String, baseDirectory: URL? = nil) -> URL? {
        let trimmed = titleID.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !trimmed.isEmpty, let root = baseDirectory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?.appendingPathComponent("nxnative", isDirectory: true) else {
            return nil
        }
        return root
            .appendingPathComponent(trimmed, isDirectory: true)
            .appendingPathComponent("env.txt", isDirectory: false)
    }

    func hasEnvFile(for titleID: String, baseDirectory: URL? = nil) -> Bool {
        guard let url = envFileURL(for: titleID, baseDirectory: baseDirectory),
              FileManager.default.fileExists(atPath: url.path),
              let content = try? String(contentsOf: url, encoding: .utf8)
        else {
            return false
        }
        return !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func readEnvFile(for titleID: String, baseDirectory: URL? = nil) throws -> String {
        guard let url = envFileURL(for: titleID, baseDirectory: baseDirectory), FileManager.default.fileExists(atPath: url.path) else {
            return ""
        }
        return try String(contentsOf: url, encoding: .utf8)
    }

    func saveEnvFile(_ content: String, for titleID: String, baseDirectory: URL? = nil) throws {
        if content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            try deleteEnvFile(for: titleID, baseDirectory: baseDirectory)
            return
        }
        guard let url = envFileURL(for: titleID, baseDirectory: baseDirectory) else {
            return
        }
        let dirURL = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: dirURL, withIntermediateDirectories: true)
        try content.write(to: url, atomically: true, encoding: .utf8)
    }

    func deleteEnvFile(for titleID: String, baseDirectory: URL? = nil) throws {
        guard let url = envFileURL(for: titleID, baseDirectory: baseDirectory),
              FileManager.default.fileExists(atPath: url.path)
        else {
            return
        }
        try FileManager.default.removeItem(at: url)
    }

    static let defaultCustomBuildScriptTemplate = """
    #!/bin/bash
    set -euo pipefail

    """

    func customBuildScriptFileURL(for game: GameEntry) -> URL {
        game.folderURL.appendingPathComponent("build.sh", isDirectory: false)
    }

    func readCustomBuildScript(for game: GameEntry) throws -> String {
        if let existingURL = GameScanner.customBuildScriptURL(in: game.folderURL) {
            return try String(contentsOf: existingURL, encoding: .utf8)
        }
        return Self.defaultCustomBuildScriptTemplate
    }

    func saveCustomBuildScript(_ content: String, for game: GameEntry) throws {
        if content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            try deleteCustomBuildScript(for: game)
            return
        }
        let url = customBuildScriptFileURL(for: game)
        try FileManager.default.createDirectory(at: game.folderURL, withIntermediateDirectories: true)
        try content.write(to: url, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)

        let targetFolder = game.folderURL.standardizedFileURL
        for idx in games.indices where games[idx].folderURL.standardizedFileURL == targetFolder {
            games[idx].customBuildScriptURL = url
        }
    }

    func deleteCustomBuildScript(for game: GameEntry) throws {
        let url = customBuildScriptFileURL(for: game)
        if FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.removeItem(at: url)
        }
        let targetFolder = game.folderURL.standardizedFileURL
        for idx in games.indices where games[idx].folderURL.standardizedFileURL == targetFolder {
            games[idx].customBuildScriptURL = nil
        }
    }

    func readmeFileURL(for titleID: String, repoURL: URL? = nil) -> URL? {
        let trimmed = titleID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let gamesDir = (repoURL ?? nxnativeRepoURL)
            .appendingPathComponent("dm", isDirectory: true)
            .appendingPathComponent("games", isDirectory: true)
        let fm = FileManager.default
        let candidates = [
            gamesDir.appendingPathComponent(trimmed.uppercased(), isDirectory: true).appendingPathComponent("readme.md", isDirectory: false),
            gamesDir.appendingPathComponent(trimmed.uppercased(), isDirectory: true).appendingPathComponent("README.md", isDirectory: false),
            gamesDir.appendingPathComponent(trimmed.lowercased(), isDirectory: true).appendingPathComponent("readme.md", isDirectory: false),
            gamesDir.appendingPathComponent(trimmed.lowercased(), isDirectory: true).appendingPathComponent("README.md", isDirectory: false),
        ]
        return candidates.first { fm.fileExists(atPath: $0.path) }
    }

    func readGameReadme(for titleID: String, repoURL: URL? = nil) throws -> String? {
        guard let url = readmeFileURL(for: titleID, repoURL: repoURL) else {
            return nil
        }
        return try String(contentsOf: url, encoding: .utf8)
    }

    func cleanBuiltApps(for game: GameEntry) {
        let appURLs = game.builtAppURLs
        guard !appURLs.isEmpty else { return }
        let gameID = game.id

        Task { [weak self] in
            let errors = await Task.detached(priority: .userInitiated) {
                let fm = FileManager.default
                var errs: [String] = []
                for appURL in appURLs {
                    do {
                        try fm.trashItem(at: appURL, resultingItemURL: nil)
                    } catch {
                        Self.logger.warning("Failed to trash \(appURL.lastPathComponent), removing directly: \(error.localizedDescription)")
                        do {
                            try fm.removeItem(at: appURL)
                        } catch {
                            Self.logger.error("Failed to remove \(appURL.lastPathComponent): \(error.localizedDescription)")
                            errs.append("Failed to remove \(appURL.lastPathComponent): \(error.localizedDescription)\n")
                        }
                    }
                }
                return errs
            }.value

            guard let self else { return }
            for err in errors {
                appendLog(err, for: gameID)
            }
            await refreshBuildInfo(for: gameID)
        }
    }

    func buildWorkFolders(for game: GameEntry) -> [URL] {
        game.workFolders
    }

    func cleanBuildFolders(for game: GameEntry) {
        let folders = game.workFolders
        guard !folders.isEmpty else { return }
        let gameID = game.id
        let buildRootURL = customBuildRootURL
        let titleID = effectiveTitleID(for: game)

        Task.detached(priority: .userInitiated) { [weak self] in
            let result = Self.removeWorkFolders(folders)
            let remainingFolders = GameScanner.buildWorkFolders(
                in: game.folderURL,
                buildRootURL: buildRootURL,
                titleID: titleID
            )

            await MainActor.run { [weak self, result, remainingFolders] in
                guard let self else { return }
                if let idx = games.firstIndex(where: { $0.id == gameID }) {
                    games[idx].workFolders = remainingFolders
                }
                diskUsageCache.removeValue(forKey: gameID)
                if !result.removed.isEmpty {
                    let freedText = result.freedBytes > 0 ? " (freed \(formatBytes(result.freedBytes)))" : ""
                    appendLog("Deleted build folders for \(game.name)\(freedText): \(result.removed.joined(separator: ", "))\n", for: gameID)
                }
                if !result.errors.isEmpty {
                    appendLog("Failed to delete build folders for \(game.name): \(result.errors.joined(separator: "; "))\n", for: gameID)
                }
            }
        }
    }

    nonisolated static func workFoldersSizeBytes(for folders: [URL]) -> Int64 {
        var total: Int64 = 0
        for folder in folders {
            total += GameScanner.directorySize(at: folder) ?? 0
        }
        return total
    }

    nonisolated static func computeDiskUsage(
        folderURL: URL,
        sourceFilenames: [String],
        workFolders: [URL],
        builtBytes: Int64
    ) -> GameDiskUsage {
        let fm = FileManager.default
        var srcSum: Int64 = 0
        for name in sourceFilenames {
            let fileURL = folderURL.appendingPathComponent(name)
            if let attrs = try? fm.attributesOfItem(atPath: fileURL.path),
               let fileSize = attrs[.size] as? Int64
            {
                srcSum += fileSize
            }
        }
        let workSum = workFoldersSizeBytes(for: workFolders)
        return GameDiskUsage(builtBytes: builtBytes, sourceBytes: srcSum, workBytes: workSum)
    }

    func workFoldersSizeBytesAsync(for folders: [URL]) async -> Int64 {
        await Task.detached(priority: .userInitiated) {
            Self.workFoldersSizeBytes(for: folders)
        }.value
    }

    nonisolated static func pathExists(_ path: String, isDirectory: Bool) -> Bool {
        var isDir: ObjCBool = false
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        return FileManager.default.fileExists(atPath: trimmed, isDirectory: &isDir)
            && isDir.boolValue == isDirectory
    }

    func revealTarget(for fileURL: URL, fallbackDirectory: URL? = nil) -> URL? {
        let fm = FileManager.default
        if fm.fileExists(atPath: fileURL.path) {
            return fileURL
        }
        let fallback = fallbackDirectory ?? fileURL.deletingLastPathComponent()
        return fm.fileExists(atPath: fallback.path) ? fallback : nil
    }

    func cachedLibraryDiskUsage() -> GameDiskUsage {
        games.reduce(GameDiskUsage()) { partial, game in
            if let cached = diskUsageCache[game.id] {
                return partial + cached
            }
            let built = game.buildInfo.compactMap(\.sizeBytes).reduce(0, +)
            return partial + GameDiskUsage(builtBytes: built, sourceBytes: 0, workBytes: 0)
        }
    }

    func computeLibraryDiskUsage(onUpdate: @MainActor (GameDiskUsage) -> Void) async -> GameDiskUsage {
        let snapshot = games.map { game in
            (
                id: game.id,
                folderURL: game.folderURL,
                sourceFilenames: game.sourcePackages.map(\.rawFilename),
                workFolders: game.workFolders,
                builtBytes: game.buildInfo.compactMap(\.sizeBytes).reduce(0, +)
            )
        }

        for entry in snapshot {
            if Task.isCancelled {
                break
            }
            if diskUsageCache[entry.id] == nil {
                let computed = await Task.detached(priority: .utility) {
                    Self.computeDiskUsage(
                        folderURL: entry.folderURL,
                        sourceFilenames: entry.sourceFilenames,
                        workFolders: entry.workFolders,
                        builtBytes: entry.builtBytes
                    )
                }.value
                if Task.isCancelled {
                    break
                }
                diskUsageCache[entry.id] = computed
                onUpdate(cachedLibraryDiskUsage())
            }
        }
        return cachedLibraryDiskUsage()
    }

    func libraryVolumeSpaceInfo() -> [VolumeSpaceInfo] {
        let trimmedSources = sourcesPath.trimmingCharacters(in: .whitespacesAndNewlines)
        let sourcesURL = trimmedSources.isEmpty ? nil : URL(fileURLWithPath: trimmedSources)
        return Self.volumeSpaceInfo(sourcesURL: sourcesURL, outputURL: gamesRootURL)
    }

    nonisolated static func resolveAvailableVolumeBytes(
        isLocal: Bool,
        importantUsageBytes: Int64?,
        availableCapacityBytes: Int64?,
        fileSystemFreeBytes: @autoclosure () -> Int64?
    ) -> Int64 {
        if isLocal, let important = importantUsageBytes, important > 0 {
            return important
        }
        if let standard = availableCapacityBytes, standard > 0 {
            return standard
        }
        if let fsFree = fileSystemFreeBytes(), fsFree > 0 {
            return fsFree
        }
        return 0
    }

    nonisolated static func volumeSpaceInfo(sourcesURL: URL?, outputURL: URL) -> [VolumeSpaceInfo] {
        let keys: Set<URLResourceKey> = [
            .volumeURLKey,
            .volumeNameKey,
            .volumeTotalCapacityKey,
            .volumeAvailableCapacityForImportantUsageKey,
            .volumeAvailableCapacityKey,
            .volumeIsInternalKey,
            .volumeIsRemovableKey,
            .volumeIsLocalKey,
        ]

        struct Probe {
            let role: String
            let path: String
            let volumeID: String
            let volumeName: String
            let availableBytes: Int64
            let totalBytes: Int64
            let isExternal: Bool
        }

        func fileSystemFreeBytes(at path: String) -> Int64? {
            if let attrs = try? FileManager.default.attributesOfFileSystem(forPath: path),
               let freeSize = (attrs[.systemFreeSize] as? NSNumber)?.int64Value,
               freeSize > 0
            {
                return freeSize
            }
            var fsStats = statfs()
            if statfs(path, &fsStats) == 0 {
                let freeBlocks = Int64(fsStats.f_bavail)
                let blockSize = Int64(fsStats.f_bsize)
                return freeBlocks > 0 && blockSize > 0 ? freeBlocks * blockSize : nil
            }
            return nil
        }

        func probeVolume(for url: URL, role: String) -> Probe? {
            let fm = FileManager.default
            var targetURL = url.standardizedFileURL
            while !fm.fileExists(atPath: targetURL.path) {
                let parent = targetURL.deletingLastPathComponent()
                if parent == targetURL {
                    break
                }
                targetURL = parent
            }
            guard let values = try? targetURL.resourceValues(forKeys: keys),
                  let total = values.volumeTotalCapacity.map(Int64.init),
                  total > 0
            else {
                return nil
            }
            let isLocal = values.volumeIsLocal ?? true
            let available = resolveAvailableVolumeBytes(
                isLocal: isLocal,
                importantUsageBytes: values.volumeAvailableCapacityForImportantUsage,
                availableCapacityBytes: values.volumeAvailableCapacity.map(Int64.init),
                fileSystemFreeBytes: fileSystemFreeBytes(at: targetURL.path)
            )
            let volumeName = values.volumeName ?? targetURL.lastPathComponent
            let volumeID = values.volume?.standardizedFileURL.path ?? volumeName
            let isExternal = (values.volumeIsInternal == false)
                || (values.volumeIsRemovable == true)
                || (values.volumeIsLocal == false)
            return Probe(
                role: role,
                path: url.standardizedFileURL.path,
                volumeID: volumeID,
                volumeName: volumeName,
                availableBytes: max(0, available),
                totalBytes: total,
                isExternal: isExternal
            )
        }

        var probes: [Probe] = []
        if let sourcesURL, let probe = probeVolume(for: sourcesURL, role: "Sources") {
            probes.append(probe)
        }
        if let outputProbe = probeVolume(for: outputURL, role: "Output") {
            probes.append(outputProbe)
        }

        var grouped: [VolumeSpaceInfo] = []
        for probe in probes {
            if let index = grouped.firstIndex(where: { $0.id == probe.volumeID }) {
                let existing = grouped[index]
                let combinedRole = existing.roleLabel == probe.role
                    ? existing.roleLabel
                    : "\(existing.roleLabel) & \(probe.role)"
                let paths = existing.folderPaths.contains(probe.path)
                    ? existing.folderPaths
                    : existing.folderPaths + [probe.path]
                grouped[index] = VolumeSpaceInfo(
                    id: existing.id,
                    volumeName: existing.volumeName,
                    roleLabel: combinedRole,
                    folderPaths: paths,
                    availableBytes: existing.availableBytes,
                    totalBytes: existing.totalBytes,
                    isExternal: existing.isExternal
                )
            } else {
                grouped.append(
                    VolumeSpaceInfo(
                        id: probe.volumeID,
                        volumeName: probe.volumeName,
                        roleLabel: probe.role,
                        folderPaths: [probe.path],
                        availableBytes: probe.availableBytes,
                        totalBytes: probe.totalBytes,
                        isExternal: probe.isExternal
                    )
                )
            }
        }
        return grouped
    }

    nonisolated static func removeWorkFolders(_ folders: [URL]) -> (removed: [String], errors: [String], freedBytes: Int64) {
        var removed: [String] = []
        var errors: [String] = []
        var freedBytes: Int64 = 0

        for folder in folders {
            let folderBytes = GameScanner.directorySize(at: folder) ?? 0
            do {
                try removeWorkFolder(folder)
                removed.append(folder.lastPathComponent)
                freedBytes += folderBytes
            } catch {
                logger.error("Failed to remove work folder \(folder.path): \(error.localizedDescription)")
                errors.append("\(folder.lastPathComponent): \(error.localizedDescription)")
            }
        }
        return (removed, errors, freedBytes)
    }

    nonisolated static func removeWorkFolder(_ folder: URL) throws {
        let fm = FileManager.default
        do {
            try fm.removeItem(at: folder)
            return
        } catch {
            Self.logger.warning("Initial removeItem failed for \(folder.lastPathComponent), restoring write permissions: \(error.localizedDescription)")
        }

        let rootIsDir = (try? folder.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
        ensureOwnerWritable(at: folder, isDirectory: rootIsDir, fm: fm)
        if rootIsDir,
           let enumerator = fm.enumerator(
               at: folder,
               includingPropertiesForKeys: [.isDirectoryKey],
               options: []
           )
        {
            for case let itemURL as URL in enumerator {
                let isDir = (try? itemURL.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
                ensureOwnerWritable(at: itemURL, isDirectory: isDir, fm: fm)
            }
        }

        do {
            try fm.removeItem(at: folder)
        } catch {
            Self.logger.warning("Retry removeItem failed for \(folder.lastPathComponent), falling back to Trash: \(error.localizedDescription)")
            try fm.trashItem(at: folder, resultingItemURL: nil)
        }
    }

    private nonisolated static func ensureOwnerWritable(at url: URL, isDirectory: Bool, fm: FileManager) {
        guard let attrs = try? fm.attributesOfItem(atPath: url.path),
              let current = attrs[.posixPermissions] as? Int
        else {
            try? fm.setAttributes([.posixPermissions: isDirectory ? 0o700 : 0o600], ofItemAtPath: url.path)
            return
        }
        let requiredBits = isDirectory ? 0o700 : 0o200
        if (current & requiredBits) != requiredBits {
            try? fm.setAttributes([.posixPermissions: current | requiredBits], ofItemAtPath: url.path)
        }
    }

    func deployBuiltApps(for game: GameEntry) async {
        let gamesRoot = gamesRootURL
        let flatLayout = useFlatOutputLayout
        let appName = effectiveAppName(for: game)
        let sourceAppURL = game.folderURL.appendingPathComponent("\(appName).app")
        let destAppURL = GameScanner.builtAppURL(for: appName, gamesRootURL: gamesRoot, flatOutputLayout: flatLayout)
        let pairs: [(String, URL, URL)] = (sourceAppURL.standardizedFileURL != destAppURL.standardizedFileURL && FileManager.default.fileExists(atPath: sourceAppURL.path))
            ? [(appName, sourceAppURL, destAppURL)]
            : []

        guard !pairs.isEmpty else { return }

        let messages: [String] = await Task.detached(priority: .userInitiated) {
            let fm = FileManager.default
            var logs: [String] = []
            for (appName, sourceURL, destURL) in pairs {
                do {
                    let destDir = destURL.deletingLastPathComponent()
                    try fm.createDirectory(at: destDir, withIntermediateDirectories: true)
                    if fm.fileExists(atPath: destURL.path) {
                        try fm.removeItem(at: destURL)
                    }
                    try fm.copyItem(at: sourceURL, to: destURL)
                    try fm.removeItem(at: sourceURL)
                    logs.append("Deployed \(appName).app → 📁 \(destURL.path)\n")
                } catch {
                    logs.append("Failed to deploy \(appName).app: \(error.localizedDescription)\n")
                }
            }
            return logs
        }.value

        for msg in messages {
            appendLog(msg, for: game.id)
        }
    }

    private func startQueueLoop() {
        guard !isBuilding, queueItems.contains(where: { $0.status == .queued }) else { return }

        stopRequested = false
        cancelCurrentRequested = false
        hasInterruptedQueue = false
        isBuilding = true
        completedCount = 0
        totalCount = queueItems.count
        let batchStart = Date()
        queueStartDate = batchStart
        buildActivity = ProcessInfo.processInfo.beginActivity(
            options: .idleSystemSleepDisabled,
            reason: "Building NXNative games"
        )

        Task {
            var succeededCount = 0
            var failedCount = 0
            var processedIDs: [String] = []

            while let nextQueueIdx = queueItems.firstIndex(where: { $0.status == .queued }) {
                if stopRequested {
                    markRemainingStopped()
                    break
                }

                let id = queueItems[nextQueueIdx].id
                processedIDs.append(id)
                guard let idx = games.firstIndex(where: { $0.id == id }) else {
                    queueItems.remove(at: nextQueueIdx)
                    totalCount = queueItems.count
                    continue
                }

                cancelCurrentRequested = false
                if followActiveBuild {
                    inspectedLogGameID = id
                }
                let activeGame = games[idx]
                let activeName = effectiveAppName(for: activeGame)
                let retentionPolicy = effectiveWorkFolderRetentionPolicy(for: activeGame)
                let activeTitleID = effectiveTitleID(for: activeGame)
                let hasCustomScript = GameScanner.customBuildScriptURL(in: activeGame.folderURL) != nil
                currentBuildName = activeName
                currentStepProgress = 0
                currentStepLabel = ""
                currentBuildETASeconds = nil
                currentStageTotal = 0
                lineBuffer = ""
                logLineBuffer = ""
                let gameStart = Date()
                currentBuildStartDate = gameStart
                games[idx].status = .building

                queueItems[nextQueueIdx].status = .building
                queueItems[nextQueueIdx].progress = 0
                queueItems[nextQueueIdx].stepLabel = ""
                queueItems[nextQueueIdx].startDate = gameStart
                queueItems[nextQueueIdx].duration = nil
                queueItems[nextQueueIdx].etaSeconds = nil

                let header = "=== [#\(nextQueueIdx + 1)] Building \(activeName) ===\n"
                appendLog(header, for: id)

                let exitCode = await runBuild(for: activeGame)
                let elapsed = Date().timeIntervalSince(gameStart)
                let postBuildGameIdx = games.firstIndex(where: { $0.id == id })
                if let postBuildGameIdx {
                    games[postBuildGameIdx].lastBuildDuration = elapsed
                }
                let durationStr = formatDuration(elapsed)

                if let finishedQueueIdx = queueItems.firstIndex(where: { $0.id == id }) {
                    queueItems[finishedQueueIdx].duration = elapsed
                    if stopRequested {
                        queueItems[finishedQueueIdx].status = .cancelled
                        if let postBuildGameIdx {
                            games[postBuildGameIdx].status = .cancelled
                        }
                        appendLog("\n=== Cancelled \(activeName) after \(durationStr) ===\n\n", for: id)
                    } else if cancelCurrentRequested {
                        cancelCurrentRequested = false
                        queueItems[finishedQueueIdx].status = .cancelled
                        if let postBuildGameIdx {
                            games[postBuildGameIdx].status = .cancelled
                        }
                        appendLog("\n=== Cancelled \(activeName) after \(durationStr) ===\n\n", for: id)
                    } else if exitCode == 0 {
                        succeededCount += 1
                        queueItems[finishedQueueIdx].status = .succeeded
                        queueItems[finishedQueueIdx].progress = 1.0
                        if let postBuildGameIdx {
                            games[postBuildGameIdx].status = .succeeded
                        }
                        appendLog("\n=== Finished \(activeName) (exit 0) in \(durationStr) ===\n\n", for: id)
                        if hasCustomScript {
                            await deployBuiltApps(for: postBuildGameIdx.map { games[$0] } ?? activeGame)
                        }
                        if retentionPolicy == .deleteAll {
                            let gameFolderURL = activeGame.folderURL
                            let buildRootURL = customBuildRootURL
                            let titleID = activeTitleID
                            let cleanup = await Task.detached(priority: .utility) {
                                let folders = GameScanner.buildWorkFolders(
                                    in: gameFolderURL,
                                    buildRootURL: buildRootURL,
                                    titleID: titleID
                                )
                                guard !folders.isEmpty else {
                                    return (removed: [String](), errors: [String](), freedBytes: Int64(0))
                                }
                                return Self.removeWorkFolders(folders)
                            }.value
                            if !cleanup.removed.isEmpty {
                                let freedText = cleanup.freedBytes > 0 ? " (freed \(formatBytes(cleanup.freedBytes)))" : ""
                                appendLog("Auto-cleaned build folders\(freedText): \(cleanup.removed.joined(separator: ", "))\n", for: id)
                            }
                            if !cleanup.errors.isEmpty {
                                appendLog("Auto-cleanup failed: \(cleanup.errors.joined(separator: "; "))\n", for: id)
                            }
                        }
                    } else {
                        failedCount += 1
                        queueItems[finishedQueueIdx].status = .failed(exitCode)
                        games[idx].status = .failed(exitCode)
                        appendLog("\n=== Failed \(activeName) (exit \(exitCode)) in \(durationStr) ===\n\n", for: id)
                    }
                }

                await refreshBuildInfo(for: id)
                completedCount += 1
            }

            if stopRequested {
                markRemainingStopped()
            }

            let totalElapsed = Date().timeIntervalSince(batchStart)
            let wasStopped = stopRequested
            if let activity = buildActivity {
                ProcessInfo.processInfo.endActivity(activity)
                buildActivity = nil
            }
            isBuilding = false
            currentBuildName = ""
            currentBuildStartDate = nil
            queueStartDate = nil
            currentStepProgress = 0
            currentStepLabel = ""
            currentBuildETASeconds = nil
            currentStageTotal = 0
            lineBuffer = ""
            logLineBuffer = ""
            activeProcess = nil

            if !wasStopped {
                sendCompletionNotification(
                    succeeded: succeededCount,
                    failed: failedCount,
                    totalDuration: formatDuration(totalElapsed),
                    singleGameName: processedIDs.count == 1 ? games.first(where: { $0.id == processedIDs[0] }).map { effectiveAppName(for: $0) } : nil
                )
            }
        }
    }

    private func sendCompletionNotification(succeeded: Int, failed: Int, totalDuration: String, singleGameName: String?) {
        if let app = NSApp, !app.isActive {
            app.requestUserAttention(.informationalRequest)
        }
        guard Bundle.main.bundleIdentifier != nil else { return }

        let content = UNMutableNotificationContent()
        if let name = singleGameName {
            content.title = failed == 0 ? "Build Succeeded: \(name)" : "Build Failed: \(name)"
            content.body = "Completed in \(totalDuration)."
        } else {
            content.title = failed == 0 ? "All Builds Succeeded" : "Builds Finished with Errors"
            if failed == 0 {
                content.body = "Built \(succeeded) game\(succeeded == 1 ? "" : "s") in \(totalDuration)."
            } else {
                content.body = "\(succeeded) succeeded, \(failed) failed in \(totalDuration)."
            }
        }
        content.sound = .default

        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }

    private func markRemainingStopped() {
        for i in queueItems.indices where queueItems[i].status == .queued {
            queueItems[i].status = .cancelled
        }
        for i in games.indices where games[i].status == .queued {
            games[i].status = .cancelled
        }
    }

    func stripANSI(_ text: String) -> String {
        guard let regex = Self.ansiRegex else { return text }
        let range = NSRange(text.startIndex ..< text.endIndex, in: text)
        return regex.stringByReplacingMatches(in: text, range: range, withTemplate: "")
    }

    func stripNonSGRANSI(_ text: String) -> String {
        guard let regex = Self.nonSGRANSIRegex else { return text }
        let range = NSRange(text.startIndex ..< text.endIndex, in: text)
        return regex.stringByReplacingMatches(in: text, range: range, withTemplate: "")
    }

    private func appendBounded(_ chunk: String, to log: inout String) {
        log.append(chunk)
        if log.count > Self.maxLogCharacters {
            let overflow = log.count - Self.maxLogCharacters
            let trimStart = log.index(log.startIndex, offsetBy: overflow)
            if let newlineIdx = log[trimStart...].firstIndex(of: "\n") {
                log.removeSubrange(log.startIndex ... newlineIdx)
            } else {
                log.removeSubrange(log.startIndex ..< trimStart)
            }
        }
    }

    func appendLog(_ text: String, for id: String) {
        logLineBuffer.append(text)
        let lines = logLineBuffer.components(separatedBy: .newlines)
        guard lines.count > 1 else { return }
        logLineBuffer = lines.last ?? ""

        var displayChunk = ""
        var plainFallbackChunk = ""

        for rawLine in lines.dropLast() {
            let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty,
               trimmed.hasPrefix("{"),
               let event = BuildProgressEvent.parse(line: trimmed)
            {
                applyProgressEvent(event)
                if let formatted = formattedLogLine(for: event) {
                    displayChunk.append(formatted)
                    displayChunk.append("\n")
                }
            } else {
                let cleaned = stripNonSGRANSI(rawLine)
                displayChunk.append(cleaned)
                displayChunk.append("\n")
                plainFallbackChunk.append(stripANSI(rawLine))
                plainFallbackChunk.append("\n")
            }
        }

        if !displayChunk.isEmpty {
            appendBounded(displayChunk, to: &globalLog)
            if let idx = games.firstIndex(where: { $0.id == id }) {
                appendBounded(displayChunk, to: &games[idx].log)
            }
            logRevision &+= 1
        }
        if !plainFallbackChunk.isEmpty {
            parseProgress(from: plainFallbackChunk)
        }
    }

    func applyProgressEvent(_ event: BuildProgressEvent) {
        switch event {
        case let .stage(k, n, name, step):
            if n > 0 {
                currentStageTotal = n
            }
            let total = max(currentStageTotal, max(n, 1))
            let baseProgress = min(max(Double(max(k - 1, 0)) / Double(total), 0.0), 1.0)
            let label = formatStageStepLabel(k: k, n: currentStageTotal, name: name, step: step)
            updateActiveProgress(progress: baseProgress, label: label, etaSeconds: nil)

        case let .step(k, name, step):
            let label = formatStageStepLabel(k: k, n: currentStageTotal, name: name, step: step)
            updateActiveProgress(progress: currentStepProgress, label: label, etaSeconds: nil)

        case let .progress(k, name, step, done, total, _, _, note, fraction, etaSeconds):
            let stageFraction: Double = if let fraction {
                min(max(fraction, 0.0), 1.0)
            } else if total > 0 {
                min(max(done / total, 0.0), 1.0)
            } else {
                0.0
            }
            let overallProgress: Double = if currentStageTotal > 0, k > 0 {
                min(max((Double(k - 1) + stageFraction) / Double(currentStageTotal), 0.0), 1.0)
            } else {
                stageFraction
            }
            let detail = note.isEmpty ? step : "\(step) (\(note))"
            let label = formatStageStepLabel(k: k, n: currentStageTotal, name: name, step: detail)
            updateActiveProgress(progress: overallProgress, label: label, etaSeconds: etaSeconds)

        case let .stageEnd(k, name, _, _, _, _):
            if currentStageTotal > 0, k > 0 {
                let completedProgress = min(max(Double(k) / Double(currentStageTotal), 0.0), 1.0)
                let label = formatStageStepLabel(k: k, n: currentStageTotal, name: name, step: "")
                updateActiveProgress(progress: completedProgress, label: label, etaSeconds: nil)
            }

        case .shadersStale, .game, .say, .unknown:
            break
        }
    }

    private func updateActiveProgress(progress: Double, label: String, etaSeconds: Double?) {
        currentStepProgress = progress
        if !label.isEmpty {
            currentStepLabel = label
        }
        currentBuildETASeconds = etaSeconds

        if let activeIdx = queueItems.firstIndex(where: { $0.status == .building }) {
            queueItems[activeIdx].progress = progress
            if !label.isEmpty {
                queueItems[activeIdx].stepLabel = label
            }
            queueItems[activeIdx].etaSeconds = etaSeconds
        }
    }

    private func formatStageStepLabel(k: Int, n: Int, name: String, step: String) -> String {
        let prefix = (k > 0 && n > 0) ? "[\(k)/\(n)] " : ""
        let core = !step.isEmpty ? step : name
        return "\(prefix)\(core)".trimmingCharacters(in: .whitespaces)
    }

    private func formattedLogLine(for event: BuildProgressEvent) -> String? {
        switch event {
        case let .stage(k, n, name, step):
            let prefix = (k > 0 && n > 0) ? "[\(k)/\(n)] " : ""
            return step.isEmpty ? "\(prefix)\(name)" : "\(prefix)\(name) — \(step)"
        case let .stageEnd(k, name, ok, warn, summary, elapsedSeconds):
            let icon = ok ? (warn ? "⚠" : "✓") : "✗"
            let elapsed = formatDuration(elapsedSeconds)
            return summary.isEmpty
                ? "\(icon) [\(k)] \(name) (\(elapsed))"
                : "\(icon) [\(k)] \(name): \(summary) (\(elapsed))"
        case let .shadersStale(reason, oldValue, newValue, count):
            return "Rebuilding \(count) shader libraries (\(reason): \(oldValue) → \(newValue))"
        case let .say(message, _):
            return message.isEmpty ? nil : message
        case .step, .progress, .game, .unknown:
            return nil
        }
    }

    func parseProgress(from chunk: String) {
        lineBuffer.append(chunk)
        let lines = lineBuffer.components(separatedBy: .newlines)
        guard lines.count > 1 else { return }
        lineBuffer = lines.last ?? ""

        for rawLine in lines.dropLast() {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty, let regex = Self.stepRegex else { continue }
            let nsRange = NSRange(line.startIndex ..< line.endIndex, in: line)
            guard let match = regex.firstMatch(in: line, range: nsRange),
                  let stepRange = Range(match.range(at: 2), in: line),
                  let totalRange = Range(match.range(at: 3), in: line),
                  let descRange = Range(match.range(at: 4), in: line),
                  let step = Int(line[stepRange]),
                  let total = Int(line[totalRange]),
                  total > 0
            else {
                continue
            }

            let isDone = match.range(at: 1).location != NSNotFound
            var subProgress = 0.0
            if isDone {
                subProgress = 1.0
            } else if let pctRegex = Self.percentRegex,
                      let pctMatch = pctRegex.firstMatch(in: line, range: nsRange),
                      let pctRange = Range(pctMatch.range(at: 1), in: line),
                      let pct = Double(line[pctRange])
            {
                subProgress = min(max(pct / 100.0, 0.0), 1.0)
            }

            let progress = min(max((Double(step - 1) + subProgress) / Double(total), 0.0), 1.0)
            currentStepProgress = progress

            let rawDesc = String(line[descRange])
            let shortDesc = rawDesc
                .components(separatedBy: ":")
                .first?
                .trimmingCharacters(in: CharacterSet(charactersIn: " …")) ?? rawDesc
            let stepText = "[\(step)/\(total)] \(shortDesc)"
            currentStepLabel = stepText

            if let activeIdx = queueItems.firstIndex(where: { $0.status == .building }) {
                queueItems[activeIdx].progress = progress
                queueItems[activeIdx].stepLabel = stepText
            }
        }
    }

    private func refreshXcrunCache() async {
        await Task.detached(priority: .userInitiated) {
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
            proc.arguments = ["-k", "-sdk", "macosx", "--find", "metal"]
            proc.standardOutput = FileHandle.nullDevice
            proc.standardError = FileHandle.nullDevice
            do {
                try proc.run()
                proc.waitUntilExit()
            } catch {
                Self.logger.warning("Failed to refresh xcrun cache: \(error.localizedDescription)")
            }
        }.value
    }

    /// Returns the parent directory where the built `.app` bundle should be placed.
    func outputDirectoryURL(for game: GameEntry) -> URL {
        GameScanner.builtAppURL(
            for: effectiveAppName(for: game),
            gamesRootURL: gamesRootURL,
            flatOutputLayout: useFlatOutputLayout
        ).deletingLastPathComponent()
    }

    /// Builds CLI arguments passed to `scripts/build_ipa_from_nsp.py` for the given game.
    func buildScriptArguments(for game: GameEntry, preparedIconURL: URL? = nil) -> [String] {
        var args: [String] = [
            "scripts/build_ipa_from_nsp.py",
            game.folderURL.path,
        ]

        if !effectiveIsSwitch2(for: game) {
            let keys = prodKeysPath.trimmingCharacters(in: .whitespacesAndNewlines)
            if !keys.isEmpty {
                args.append("-k")
                args.append(keys)
            }
        }

        args.append("--platform")
        args.append("mac-app")
        args.append("--progress")
        args.append("json")
        args.append("--app-name")
        args.append(effectiveAppName(for: game))
        args.append("-o")
        args.append(outputDirectoryURL(for: game).path)
        if let buildRoot = customBuildRootURL {
            args.append("--build-root")
            args.append(buildRoot.path)
        }
        if effectiveWorkFolderRetentionPolicy(for: game) == .keepShaderCacheOnly {
            args.append("--no-keep-extracted")
        }

        if let iconURL = game.iconURL {
            let buildIconURL = preparedIconURL ?? GameScanner.prepareBuildIcon(from: iconURL) ?? iconURL
            args.append("--icon")
            args.append(buildIconURL.path)
        }
        if let titleID = effectiveTitleID(for: game) {
            args.append("--title-id")
            args.append(titleID)
        }

        let signIdentity = macSignIdentity.trimmingCharacters(in: .whitespacesAndNewlines)
        if !signIdentity.isEmpty {
            args.append("--mac-sign")
            args.append(signIdentity)
        }

        return args
    }

    func runBuild(for game: GameEntry) async -> Int32 {
        let gameID = game.id
        let folderURL = game.folderURL
        let outputDir = outputDirectoryURL(for: game)
        let currentBuildRootMode = buildRootMode
        let buildRootDir = customBuildRootURL
        let repoURL = nxnativeRepoURL
        let extraPathSnapshot = extraPath
        let iconURL = game.iconURL

        enum LaunchPrepResult {
            case custom(executable: URL, arguments: [String], workingDirectory: URL)
            case standard(
                executable: URL,
                prefixArgs: [String],
                workingDirectory: URL,
                extraEnv: [String: String],
                preparedIconURL: URL?
            )
            case failure(String)
        }

        let prep = await Task.detached(priority: .userInitiated) { () -> LaunchPrepResult in
            if let customScriptURL = GameScanner.customBuildScriptURL(in: folderURL) {
                let scriptContents = (try? String(contentsOf: customScriptURL, encoding: .utf8)) ?? ""
                if scriptContents.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    return .failure("Error: Custom build.sh is empty — add commands or delete build.sh to use the standard build.\n")
                }
                return .custom(
                    executable: URL(fileURLWithPath: "/bin/bash"),
                    arguments: [customScriptURL.lastPathComponent],
                    workingDirectory: folderURL
                )
            }

            if let unmountedVolume = PreflightChecker.unmountedVolumeName(for: outputDir) {
                return .failure(
                    "Error: Volume '\(unmountedVolume)' is not mounted for output folder \(outputDir.path). Connect or mount the drive before building.\n"
                )
            }
            do {
                try FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)
            } catch {
                return .failure("Error: Failed to create output directory at \(outputDir.path): \(error.localizedDescription)\n")
            }

            if currentBuildRootMode == .custom {
                guard let buildRootDir else {
                    return .failure("Error: Intermediate Build Folder is set to Custom Folder, but no folder path is configured.\n")
                }
                if let unmountedVolume = PreflightChecker.unmountedVolumeName(for: buildRootDir) {
                    return .failure(
                        "Error: Volume '\(unmountedVolume)' is not mounted for intermediate build folder \(buildRootDir.path). Connect or mount the drive before building.\n"
                    )
                }
                do {
                    try FileManager.default.createDirectory(at: buildRootDir, withIntermediateDirectories: true)
                } catch {
                    return .failure("Error: Failed to create intermediate build folder at \(buildRootDir.path): \(error.localizedDescription)\n")
                }
            }

            let venvDir = repoURL.appendingPathComponent(".venv")
            let venvPython = venvDir.appendingPathComponent("bin/python3")
            var prefixArgs: [String] = []
            var env = ["PYTHONUNBUFFERED": "1"]
            let executable: URL
            if let resolvedPython = PreflightChecker.autoDetectPython(
                repoURL: repoURL,
                repoExists: FileManager.default.fileExists(atPath: repoURL.path),
                extraPath: extraPathSnapshot
            ) {
                executable = URL(fileURLWithPath: resolvedPython)
                if resolvedPython == venvPython.path {
                    env["VIRTUAL_ENV"] = venvDir.path
                }
            } else {
                executable = URL(fileURLWithPath: "/usr/bin/env")
                prefixArgs.append("python3")
            }

            let preparedIcon = iconURL.flatMap { GameScanner.prepareBuildIcon(from: $0) }
            return .standard(
                executable: executable,
                prefixArgs: prefixArgs,
                workingDirectory: repoURL,
                extraEnv: env,
                preparedIconURL: preparedIcon
            )
        }.value

        let executableURL: URL
        let arguments: [String]
        let workingDirectory: URL
        var extraEnv: [String: String] = [:]

        switch prep {
        case let .failure(message):
            appendLog(message, for: gameID)
            return -1
        case let .custom(executable, args, workDir):
            executableURL = executable
            arguments = args
            workingDirectory = workDir
        case let .standard(executable, prefixArgs, workDir, env, preparedIcon):
            await refreshXcrunCache()
            executableURL = executable
            arguments = prefixArgs + buildScriptArguments(for: game, preparedIconURL: preparedIcon)
            workingDirectory = workDir
            extraEnv = env
        }

        let cmdPreview = ([executableURL.lastPathComponent] + arguments).joined(separator: " ")
        appendLog("Running: \(cmdPreview)\n", for: gameID)

        let (logStream, logContinuation) = AsyncStream.makeStream(of: String.self)
        let logTask = Task { @MainActor [weak self] in
            for await chunk in logStream {
                self?.appendLog(chunk, for: gameID)
            }
        }

        let exitCode = await withCheckedContinuation { continuation in
            let process = Process()
            process.executableURL = executableURL
            process.arguments = arguments
            process.currentDirectoryURL = workingDirectory

            var env = ProcessInfo.processInfo.environment
            let currentPath = env["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin"
            let trimmedExtra = extraPath.trimmingCharacters(in: .whitespacesAndNewlines)
            env["PATH"] = trimmedExtra.isEmpty ? currentPath : "\(trimmedExtra):\(currentPath)"
            for (k, v) in extraEnv {
                env[k] = v
            }
            process.environment = env

            let pipe = Pipe()
            process.standardInput = FileHandle.nullDevice
            process.standardOutput = pipe
            process.standardError = pipe

            let handle = pipe.fileHandleForReading
            handle.readabilityHandler = { fileHandle in
                let data = fileHandle.availableData
                guard !data.isEmpty, let chunk = String(data: data, encoding: .utf8) else { return }
                logContinuation.yield(chunk)
            }

            process.terminationHandler = { proc in
                handle.readabilityHandler = nil
                let remaining = handle.readDataToEndOfFile()
                if !remaining.isEmpty, let tail = String(data: remaining, encoding: .utf8) {
                    logContinuation.yield(tail)
                }
                logContinuation.finish()
                continuation.resume(returning: proc.terminationStatus)
            }

            self.activeProcess = process
            do {
                try process.run()
            } catch {
                handle.readabilityHandler = nil
                logContinuation.yield("Failed to launch process: \(error.localizedDescription)\n")
                logContinuation.finish()
                continuation.resume(returning: -1)
            }
        }

        await logTask.value
        return exitCode
    }
}
