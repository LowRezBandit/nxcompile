import AppKit
import Foundation
@testable import nxCompile
import Testing
import UniformTypeIdentifiers

@Suite("GameScanner Package Parsing")
struct GameScannerParsingTests {
    @Test("classifyPackageKinds classifies base, update, dlc, and combined packages")
    func classifyKinds() {
        #expect(GameScanner.classifyPackageKinds(filename: "Game [0100ABCD12340000][v0].nsp", explicitKind: nil, totalCount: 2) == [.base])
        #expect(GameScanner.classifyPackageKinds(filename: "Game [0100ABCD12340800][v65536].nsp", explicitKind: nil, totalCount: 2) == [.update])
        #expect(GameScanner.classifyPackageKinds(filename: "Game [0100ABCD12340001][v0].nsp", explicitKind: nil, totalCount: 2) == [.dlc])
        #expect(GameScanner.classifyPackageKinds(filename: "Game + Update + DLC.nsp", explicitKind: nil, totalCount: 1) == [.base, .update, .dlc])
        #expect(GameScanner.classifyPackageKinds(filename: "Custom.nsp", explicitKind: .dlc, totalCount: 3) == [.dlc])
        #expect(GameScanner.classifyPackageKinds(filename: "OnlyFile.nsp", explicitKind: nil, totalCount: 1) == [.base])
    }

    @Test("extractPackageVersion prefers public semver over internal version")
    func extractVersion() {
        #expect(GameScanner.extractPackageVersion(from: "Game [v65536].nsp", kinds: [.update]) == "v65536")
        #expect(GameScanner.extractPackageVersion(from: "Game [v0].nsp", kinds: [.base]) == nil)
        #expect(GameScanner.extractPackageVersion(from: "Game [Update v1.2.3][v131072].nsp", kinds: [.update]) == "v1.2.3")
        #expect(GameScanner.extractPackageVersion(from: "Game [1.4.0].nsp", kinds: [.update], headerVersion: 262_144) == "v1.4.0")
        #expect(GameScanner.extractPackageVersion(from: "Diablo II Resurrected [0100726014352800][v2293760](1.0.35).nsp", kinds: [.update], headerVersion: 2_293_760) == "v1.0.35")
    }

    @Test("cleanPackageName and extractDLCDescriptor strip tags cleanly")
    func cleanNames() {
        #expect(GameScanner.cleanPackageName("Super Mario Game [0100123456780000][v0].nsp", kinds: [.base]) == "Super Mario Game")
        #expect(GameScanner.cleanPackageName("hr-Super_Mario_Game.nsp", kinds: [.base]) == "Super Mario Game")
        #expect(GameScanner.cleanPackageName("Game [0100123456780001][Season Pass DLC][v0].nsp", kinds: [.dlc]) == "Season Pass")
        #expect(GameScanner.extractDLCDescriptor(from: "Game [0100123456780001][USA][Expansion Pack AOC][v0]") == "Expansion Pack")
    }
}

@Suite("GameScanner Version Comparison")
struct GameScannerVersionTests {
    @Test("extractDottedVersion finds dotted semver strings")
    func extractDotted() {
        #expect(GameScanner.extractDottedVersion(from: "v1.2.3") == "1.2.3")
        #expect(GameScanner.extractDottedVersion(from: "v131072 · v2.0.1") == "2.0.1")
        #expect(GameScanner.extractDottedVersion(from: "v65536") == nil)
    }

    @Test("compareDottedVersions handles different component counts")
    func compareVersions() {
        #expect(GameScanner.compareDottedVersions("1.0", "1.0.0") == .orderedSame)
        #expect(GameScanner.compareDottedVersions("1.2", "1.10.0") == .orderedAscending)
        #expect(GameScanner.compareDottedVersions("2.0.0", "1.9.9") == .orderedDescending)
    }

    @Test("availableUpdateVersion detects newer update package")
    func availableUpdate() {
        let built = [
            BuildArtifactInfo(
                appName: "TestGame",
                version: "1.0.0",
                buildDate: Date(timeIntervalSince1970: 1000),
                commit: "abc123",
                chain: nil,
                sizeBytes: nil
            ),
        ]
        let packages = [
            SourcePackageInfo(
                id: "update.nsp",
                kinds: [.update],
                displayName: "TestGame",
                version: "v131072 · v1.2.0",
                rawFilename: "TestGame [Update v1.2.0][v131072].nsp",
                titleID: nil
            ),
        ]
        let folder = URL(fileURLWithPath: "/tmp")
        #expect(GameScanner.availableUpdateVersion(for: built, sourcePackages: packages, folderURL: folder) == "v1.2.0")
    }

    @Test("availableUpdateVersion detects newly added DLC and unversioned update files by modification date")
    func availableUpdateDetectsNewDLCAndUpdateFiles() throws {
        let fm = FileManager.default
        let folder = fm.temporaryDirectory
            .appendingPathComponent("nxcompile-update-detect-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: folder) }

        let oldDate = Date(timeIntervalSince1970: 1_000_000)
        let buildDate = Date(timeIntervalSince1970: 2_000_000)
        let newDate = Date(timeIntervalSince1970: 3_000_000)

        let built = [
            BuildArtifactInfo(
                appName: "TestGame",
                version: "1.2.0",
                buildDate: buildDate,
                commit: "abc123",
                chain: nil,
                sizeBytes: nil
            ),
        ]

        // 1. Old DLC (before buildDate) should NOT recommend an update
        let oldDLCName = "TestGame [DLC].nsp"
        let oldDLCURL = folder.appendingPathComponent(oldDLCName)
        try Data("old".utf8).write(to: oldDLCURL)
        try fm.setAttributes([.modificationDate: oldDate], ofItemAtPath: oldDLCURL.path)

        let oldDLCPkg = SourcePackageInfo(
            id: oldDLCName,
            kinds: [.dlc],
            displayName: "TestGame",
            version: nil,
            rawFilename: oldDLCName,
            titleID: nil
        )
        #expect(GameScanner.availableUpdateVersion(for: built, sourcePackages: [oldDLCPkg], folderURL: folder) == nil)

        // 2. Newly added DLC (after buildDate) should recommend "DLC"
        let newDLCName = "TestGame [DLC 2].nsp"
        let newDLCURL = folder.appendingPathComponent(newDLCName)
        try Data("new".utf8).write(to: newDLCURL)
        try fm.setAttributes([.modificationDate: newDate], ofItemAtPath: newDLCURL.path)

        let newDLCPkg = SourcePackageInfo(
            id: newDLCName,
            kinds: [.dlc],
            displayName: "TestGame",
            version: nil,
            rawFilename: newDLCName,
            titleID: nil
        )
        #expect(GameScanner.availableUpdateVersion(for: built, sourcePackages: [oldDLCPkg, newDLCPkg], folderURL: folder) == "DLC")

        // 3. Newly added update file alongside an old update file (even without a higher dotted version) should be detected
        let newUpdateName = "TestGame [Update][v1.2.0].nsp"
        let newUpdateURL = folder.appendingPathComponent(newUpdateName)
        try Data("upd".utf8).write(to: newUpdateURL)
        try fm.setAttributes([.modificationDate: newDate], ofItemAtPath: newUpdateURL.path)

        let newUpdatePkg = SourcePackageInfo(
            id: newUpdateName,
            kinds: [.update],
            displayName: "TestGame",
            version: "v1.2.0",
            rawFilename: newUpdateName,
            titleID: nil
        )
        #expect(GameScanner.availableUpdateVersion(for: built, sourcePackages: [newUpdatePkg], folderURL: folder) == "v1.2.0")
        #expect(GameScanner.availableUpdateVersion(for: built, sourcePackages: [newUpdatePkg, newDLCPkg], folderURL: folder) == "v1.2.0 + DLC")
    }
}

@Suite("Icon Discovery & Normalization")
struct IconDiscoveryTests {
    private func makeSolidPNG(width: Int, height: Int) throws -> Data {
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let ctx = try #require(CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        ctx.setFillColor(red: 0.2, green: 0.5, blue: 0.8, alpha: 1.0)
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let cgImage = try #require(ctx.makeImage())
        let rep = NSBitmapImageRep(cgImage: cgImage)
        return try #require(rep.representation(using: .png, properties: [:]))
    }

    @Test("findIcon respects base name priority and per-title matching")
    func iconPriority() throws {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("nxnative-icon-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }

        let pngData = try makeSolidPNG(width: 64, height: 64)
        let legacy = folder.appendingPathComponent("1024-mac.png")
        let gameCover = folder.appendingPathComponent("game-cover.png")
        let cover = folder.appendingPathComponent("cover.png")
        let icon = folder.appendingPathComponent("icon.png")
        let tidCover = folder.appendingPathComponent("cover-0100111111110000.png")

        try pngData.write(to: legacy)
        #expect(GameScanner.findIcon(in: folder)?.url.lastPathComponent == "1024-mac.png")

        try pngData.write(to: gameCover)
        #expect(GameScanner.findIcon(in: folder)?.url.lastPathComponent == "game-cover.png")

        try pngData.write(to: cover)
        #expect(GameScanner.findIcon(in: folder)?.url.lastPathComponent == "cover.png")

        try pngData.write(to: icon)
        #expect(GameScanner.findIcon(in: folder)?.url.lastPathComponent == "icon.png")

        try pngData.write(to: tidCover)
        #expect(GameScanner.findIcon(in: folder, titleID: "0100111111110000")?.url.lastPathComponent == "cover-0100111111110000.png")
    }

    @Test("prepareBuildIcon normalizes square image to 1024x1024 rounded PNG")
    func normalizeSquareIcon() throws {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("nxnative-norm-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }

        let srcURL = folder.appendingPathComponent("cover.png")
        try makeSolidPNG(width: 200, height: 200).write(to: srcURL)

        let outURL = try #require(GameScanner.prepareBuildIcon(from: srcURL, outputDirectory: folder))
        let outImage = try #require(NSImage(contentsOf: outURL))
        var rect = NSRect(origin: .zero, size: outImage.size)
        let cgImage = try #require(outImage.cgImage(forProposedRect: &rect, context: nil, hints: nil))
        #expect(cgImage.width == 1024)
        #expect(cgImage.height == 1024)

        // Calling prepareBuildIcon again on an already-normalized icon must not double-pad it.
        let secondPassURL = try #require(GameScanner.prepareBuildIcon(from: outURL, outputDirectory: folder))
        #expect(secondPassURL.standardizedFileURL == outURL.standardizedFileURL)
    }

    @Test("prepareBuildIcon re-normalizes external 1024x1024 PNGs and saveNormalizedIcon persists per-title icon")
    func normalizeAndSaveIcon() throws {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("nxnative-save-icon-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }

        // External 1024x1024 PNG without our normalization marker must still be normalized.
        let externalURL = folder.appendingPathComponent("external.png")
        try makeSolidPNG(width: 1024, height: 1024).write(to: externalURL)

        let savedTitleURL = try #require(
            GameScanner.saveNormalizedIcon(from: externalURL, in: folder, titleID: "0100111111110000")
        )
        #expect(savedTitleURL.lastPathComponent == "icon-0100111111110000.png")
        #expect(GameScanner.findIcon(in: folder, titleID: "0100111111110000")?.url.standardizedFileURL == savedTitleURL.standardizedFileURL)

        let savedDefaultURL = try #require(
            GameScanner.saveNormalizedIcon(from: externalURL, in: folder, titleID: nil)
        )
        #expect(savedDefaultURL.lastPathComponent == "icon.png")
    }

    @Test("formattedSourceSummary summarizes unique source package kinds")
    @MainActor
    func formattedSourceSummary() {
        let manager = BuildManager()
        let folder = URL(fileURLWithPath: "/tmp/test-game")

        let emptyGame = GameEntry(
            id: "empty",
            name: "Empty",
            folderURL: folder,
            iconImage: nil,
            iconURL: nil,
            sourcePackages: [],
            detectedTitleID: nil,
            hasSwitch2Source: false
        )
        #expect(manager.formattedSourceSummary(for: emptyGame) == nil)

        let combinedGame = GameEntry(
            id: "combined",
            name: "Combined",
            folderURL: folder,
            iconImage: nil,
            iconURL: nil,
            sourcePackages: [
                SourcePackageInfo(id: "dlc2", kinds: [.dlc], displayName: "DLC 2", version: nil, rawFilename: "dlc2.nsp", titleID: nil),
                SourcePackageInfo(id: "base", kinds: [.base, .update], displayName: "Base+Upd", version: "1.1.0", rawFilename: "base.nsp", titleID: nil),
                SourcePackageInfo(id: "dlc1", kinds: [.dlc], displayName: "DLC 1", version: nil, rawFilename: "dlc1.nsp", titleID: nil),
            ],
            detectedTitleID: "0100111111110000",
            hasSwitch2Source: false
        )
        #expect(manager.formattedSourceSummary(for: combinedGame) == "Base + Update + DLC")
    }

    @Test("readmeFileURL and readGameReadme locate dm/games/<TITLE_ID>/readme.md")
    @MainActor
    func gameReadmeLookup() throws {
        let tempRepo = FileManager.default.temporaryDirectory
            .appendingPathComponent("nxnative-readme-test-\(UUID().uuidString)", isDirectory: true)
        let gameDir = tempRepo
            .appendingPathComponent("dm", isDirectory: true)
            .appendingPathComponent("games", isDirectory: true)
            .appendingPathComponent("0100000011D90000", isDirectory: true)
        try FileManager.default.createDirectory(at: gameDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRepo) }

        let readmeURL = gameDir.appendingPathComponent("readme.md")
        try "# Game Notes\n- Works cleanly".write(to: readmeURL, atomically: true, encoding: .utf8)

        let manager = BuildManager(previewGames: [])
        let resolved = manager.readmeFileURL(for: "0100000011d90000", repoURL: tempRepo)
        #expect(resolved?.standardizedFileURL == readmeURL.standardizedFileURL)
        #expect(try manager.readGameReadme(for: "0100000011D90000", repoURL: tempRepo) == "# Game Notes\n- Works cleanly")
        #expect(manager.readmeFileURL(for: "0100FFFFFFFF0000", repoURL: tempRepo) == nil)
        #expect(try manager.readGameReadme(for: "0100FFFFFFFF0000", repoURL: tempRepo) == nil)
    }

    @Test("MarkdownBlockParser parses headings, lists, blockquotes, code blocks, and paragraphs")
    func markdownBlockParser() {
        let md = """
        # Title

        Intro paragraph.

        - Item A
        - Item B

        1. First
        2. Second

        > Caution

        ```sh
        echo hi
        ```
        """
        let blocks = MarkdownBlockParser.parse(md)
        #expect(blocks == [
            .heading(level: 1, text: "Title"),
            .paragraph(text: "Intro paragraph."),
            .bulletList(items: ["Item A", "Item B"]),
            .numberedList(items: ["First", "Second"]),
            .blockquote(text: "Caution"),
            .codeBlock(language: "sh", code: "echo hi"),
        ])
    }

    @Test("MarkdownBlockParser parses pipe tables")
    func markdownTableParser() {
        let md = """
        | Key | Value |
        | --- | :--- |
        | `FOO` | **Bar** |
        | `BAZ` | 1 |
        """
        let blocks = MarkdownBlockParser.parse(md)
        #expect(blocks == [
            .table(
                headers: ["Key", "Value"],
                rows: [
                    ["`FOO`", "**Bar**"],
                    ["`BAZ`", "1"],
                ]
            ),
        ])
    }

    @Test("readBuildInfo reads Info.plist provenance fields")
    func readBuildInfoFields() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("nxnative-buildinfo-test-\(UUID().uuidString)", isDirectory: true)
        let contentsDir = root
            .appendingPathComponent("Test Game.app", isDirectory: true)
            .appendingPathComponent("Contents", isDirectory: true)
        try FileManager.default.createDirectory(at: contentsDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let plist: [String: Any] = [
            "CFBundleShortVersionString": "1.2.3",
            "CFBundleIdentifier": "com.nxnative.testgame",
            "LSMinimumSystemVersion": "14.0",
            "DMCommit": "abc1234",
            "DMChain": "llvm-18",
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try data.write(to: contentsDir.appendingPathComponent("Info.plist"))

        let results = GameScanner.readBuildInfo(for: ["Test Game"], gamesRootURL: root, flatOutputLayout: true)
        let info = try #require(results.first)
        #expect(info.version == "1.2.3")
        #expect(info.bundleIdentifier == "com.nxnative.testgame")
        #expect(info.minimumSystemVersion == "14.0")
        #expect(info.commit == "abc1234")
        #expect(info.chain == "llvm-18")
    }

    @Test("PreflightChecker validates repo, sources, python, and optional assets")
    func preflightChecks() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("nxnative-preflight-test-\(UUID().uuidString)", isDirectory: true)
        let repoDir = root.appendingPathComponent("nxnative", isDirectory: true)
        let scriptsDir = repoDir.appendingPathComponent("scripts", isDirectory: true)
        let dmGamesDir = repoDir.appendingPathComponent("dm/games", isDirectory: true)
        let venvBinDir = repoDir.appendingPathComponent(".venv/bin", isDirectory: true)
        let sourcesDir = root.appendingPathComponent("sources", isDirectory: true)
        try FileManager.default.createDirectory(at: scriptsDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: dmGamesDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: venvBinDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: sourcesDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        #expect(PreflightChecker.needsOnboarding(sourcesPath: sourcesDir.path, nxnativeRepoPath: repoDir.path) == true)

        try "#!/usr/bin/env python3\n".write(to: scriptsDir.appendingPathComponent("build_ipa_from_nsp.py"), atomically: true, encoding: .utf8)
        try "title_id\tname\n".write(to: dmGamesDir.appendingPathComponent("settings.tsv"), atomically: true, encoding: .utf8)
        let venvPython = venvBinDir.appendingPathComponent("python3")
        let mockProbe = #"printf '{"version":[3,13,2],"arch":"arm64","ext_managed":false,"missing":[]}\n'"#
        try "#!/bin/sh\n\(mockProbe)\n".write(to: venvPython, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: venvPython.path)

        #expect(PreflightChecker.needsOnboarding(sourcesPath: sourcesDir.path, nxnativeRepoPath: repoDir.path) == false)

        let checks = PreflightChecker.runChecks(config: PreflightChecker.Configuration(
            sourcesPath: sourcesDir.path,
            nxnativeRepoPath: repoDir.path,
            prodKeysPath: root.appendingPathComponent("missing.keys").path,
            extraPath: ""
        ))
        let byID = Dictionary(uniqueKeysWithValues: checks.map { ($0.id, $0) })
        #expect(byID["nxnative-repo"]?.status == .passed)
        #expect(byID["sources-folder"]?.status == .passed)
        #expect(byID["python"]?.status == .passed)
        #expect(byID["pypkgs"]?.status == .passed)
        #expect(byID["prod-keys"]?.status == .warning)
        #expect(byID["nx-extract"]?.status == .warning)
    }

    @Test("removeWorkFolder deletes folders containing read-only files and subdirectories")
    func removeReadOnlyWorkFolder() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory
            .appendingPathComponent("nxnative-rm-test-\(UUID().uuidString)", isDirectory: true)
        let buildFolder = root.appendingPathComponent("010047700D540000_build", isDirectory: true)
        let nestedDir = buildFolder.appendingPathComponent("locked_dir", isDirectory: true)
        try fm.createDirectory(at: nestedDir, withIntermediateDirectories: true)
        defer {
            try? fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: buildFolder.path)
            try? fm.removeItem(at: root)
        }

        let lockedFile = nestedDir.appendingPathComponent("readonly.bin")
        try Data([0x01, 0x02]).write(to: lockedFile)
        try fm.setAttributes([.posixPermissions: 0o444], ofItemAtPath: lockedFile.path)
        try fm.setAttributes([.posixPermissions: 0o555], ofItemAtPath: nestedDir.path)

        try BuildManager.removeWorkFolder(buildFolder)
        #expect(fm.fileExists(atPath: buildFolder.path) == false)
    }

    @Test("buildWorkFolders includes .app.key files and removeWorkFolder deletes them")
    func buildWorkFoldersIncludesAppKeyFiles() throws {
        let fm = FileManager.default
        let gameFolder = fm.temporaryDirectory
            .appendingPathComponent("nxnative-key-test-\(UUID().uuidString)", isDirectory: true)
        let buildDir = gameFolder.appendingPathComponent("01006F8002326000_build", isDirectory: true)
        let keyFile = gameFolder.appendingPathComponent("Animal Crossing - New Horizons.app.key")
        let keyDir = gameFolder.appendingPathComponent("ignored.app.key", isDirectory: true)
        let nspFile = gameFolder.appendingPathComponent("Game.nsp")
        try fm.createDirectory(at: buildDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: keyDir, withIntermediateDirectories: true)
        try Data([0xAA, 0xBB]).write(to: keyFile)
        try Data([0x00]).write(to: nspFile)
        defer { try? fm.removeItem(at: gameFolder) }

        let found = GameScanner.buildWorkFolders(in: gameFolder)
        let paths = Set(found.map(\.standardizedFileURL.path))
        #expect(paths.contains(buildDir.standardizedFileURL.path))
        #expect(paths.contains(keyFile.standardizedFileURL.path))
        #expect(!paths.contains(keyDir.standardizedFileURL.path))
        #expect(!paths.contains(nspFile.standardizedFileURL.path))

        try BuildManager.removeWorkFolder(keyFile)
        #expect(!fm.fileExists(atPath: keyFile.path))
    }

    @Test("scanGames matches built .app by DMTitleID when bundle name differs from source folder")
    func scanGamesMatchesBuiltAppByDMTitleID() async throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory
            .appendingPathComponent("nxcompile-tid-match-\(UUID().uuidString)", isDirectory: true)
        let sources = root.appendingPathComponent("sources", isDirectory: true)
        let gameFolder = sources.appendingPathComponent("Some Game Folder", isDirectory: true)
        let appsDir = root.appendingPathComponent("Applications", isDirectory: true)
        let appContents = appsDir.appendingPathComponent("Custom Renamed App.app/Contents", isDirectory: true)
        try fm.createDirectory(at: gameFolder, withIntermediateDirectories: true)
        try fm.createDirectory(at: appContents, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }

        try Data([0x00]).write(to: gameFolder.appendingPathComponent("Some Game [01001B300B9BE000][v0].nsp"))
        let plist: [String: Any] = [
            "CFBundleDisplayName": "Custom Renamed App",
            "CFBundleShortVersionString": "1.2.0",
            "DMTitleID": "01001b300b9be000",
        ]
        let plistData = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try plistData.write(to: appContents.appendingPathComponent("Info.plist"))

        let games = await GameScanner.scanGames(
            sourcesURL: sources,
            gamesRootURL: appsDir,
            flatOutputLayout: true,
            metadataCache: [:],
            previousByID: [:],
            savedChecked: [],
            useSavedChecked: false
        )

        let entry = try #require(games.first)
        #expect(entry.detectedTitleID == "01001B300B9BE000")
        #expect(entry.buildInfo.count == 1)
        #expect(entry.buildInfo.first?.version == "1.2.0")
        #expect(entry.builtAppURLs.count == 1)
    }

    @Test("supportedIconExtensions includes avif and UTType resolves it")
    func avifIconSupport() {
        #expect(GameScanner.supportedIconExtensions.contains("avif"))
        let avifType = UTType(filenameExtension: "avif")
        #expect(avifType != nil)
    }

    @Test("scanGames detects built .app in both flat and nested custom output folders")
    func scanGamesCustomFlatAndNestedLayouts() async throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("nxnative-layout-scan-\(UUID().uuidString)", isDirectory: true)
        let sources = root.appendingPathComponent("Sources", isDirectory: true)
        let gameFolder = sources.appendingPathComponent("Test Game", isDirectory: true)
        let flatOutput = root.appendingPathComponent("FlatOutput", isDirectory: true)
        let nestedOutput = root.appendingPathComponent("NestedOutput", isDirectory: true)
        let flatAppContents = flatOutput.appendingPathComponent("Test Game.app/Contents", isDirectory: true)
        let nestedAppContents = nestedOutput.appendingPathComponent("Test Game/Test Game.app/Contents", isDirectory: true)

        try fm.createDirectory(at: gameFolder, withIntermediateDirectories: true)
        try fm.createDirectory(at: flatAppContents, withIntermediateDirectories: true)
        try fm.createDirectory(at: nestedAppContents, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }

        try Data([0x00]).write(to: gameFolder.appendingPathComponent("Test Game [01001B300B9BE000][v0].nsp"))
        let plist: [String: Any] = [
            "CFBundleDisplayName": "Test Game",
            "CFBundleShortVersionString": "2.0.0",
        ]
        let plistData = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try plistData.write(to: flatAppContents.appendingPathComponent("Info.plist"))
        try plistData.write(to: nestedAppContents.appendingPathComponent("Info.plist"))

        let flatGames = await GameScanner.scanGames(
            sourcesURL: sources,
            gamesRootURL: flatOutput,
            flatOutputLayout: true,
            metadataCache: [:],
            previousByID: [:],
            savedChecked: [],
            useSavedChecked: false
        )
        let flatEntry = try #require(flatGames.first)
        #expect(flatEntry.buildInfo.first?.version == "2.0.0")
        #expect(flatEntry.builtAppURLs == [flatOutput.appendingPathComponent("Test Game.app")])

        let nestedGames = await GameScanner.scanGames(
            sourcesURL: sources,
            gamesRootURL: nestedOutput,
            flatOutputLayout: false,
            metadataCache: [:],
            previousByID: [:],
            savedChecked: [],
            useSavedChecked: false
        )
        let nestedEntry = try #require(nestedGames.first)
        #expect(nestedEntry.buildInfo.first?.version == "2.0.0")
        #expect(nestedEntry.builtAppURLs == [nestedOutput.appendingPathComponent("Test Game/Test Game.app")])
    }

    @Test("buildWorkFolders matches titleID in shared custom build root without affecting other games")
    func buildWorkFoldersSharedBuildRootAndCleanup() async throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("nxnative-buildroot-scan-\(UUID().uuidString)", isDirectory: true)
        let sources = root.appendingPathComponent("Sources", isDirectory: true)
        let gameAFolder = sources.appendingPathComponent("Game A", isDirectory: true)
        let gameBFolder = sources.appendingPathComponent("Game B", isDirectory: true)
        let gamesOut = root.appendingPathComponent("GamesOut", isDirectory: true)
        let buildRoot = root.appendingPathComponent("BuildRoot", isDirectory: true)

        try fm.createDirectory(at: gameAFolder, withIntermediateDirectories: true)
        try fm.createDirectory(at: gameBFolder, withIntermediateDirectories: true)
        try fm.createDirectory(at: gamesOut, withIntermediateDirectories: true)
        try fm.createDirectory(at: buildRoot, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }

        let tidA = "0100AAAA00001000"
        let tidB = "0100BBBB00002000"
        try Data([0x00]).write(to: gameAFolder.appendingPathComponent("Game A [\(tidA)][v0].nsp"))
        try Data([0x00]).write(to: gameBFolder.appendingPathComponent("Game B [\(tidB)][v0].nsp"))

        // Shared --build-root contains lowercase/mixed-case work folders for both games,
        // plus a legacy leftover folder inside Game A's source folder.
        let buildA = buildRoot.appendingPathComponent("\(tidA.lowercased())_build", isDirectory: true)
        let surveyA = buildRoot.appendingPathComponent("\(tidA)_survey", isDirectory: true)
        let buildB = buildRoot.appendingPathComponent("\(tidB)_build", isDirectory: true)
        let legacyA = gameAFolder.appendingPathComponent("legacy_build", isDirectory: true)
        try fm.createDirectory(at: buildA, withIntermediateDirectories: true)
        try fm.createDirectory(at: surveyA, withIntermediateDirectories: true)
        try fm.createDirectory(at: buildB, withIntermediateDirectories: true)
        try fm.createDirectory(at: legacyA, withIntermediateDirectories: true)

        let scanned = await GameScanner.scanGames(
            sourcesURL: sources,
            gamesRootURL: gamesOut,
            flatOutputLayout: true,
            buildRootURL: buildRoot,
            metadataCache: [:],
            previousByID: [:],
            savedChecked: [],
            useSavedChecked: false
        )

        let entryA = try #require(scanned.first { $0.id == "Game A" })
        let entryB = try #require(scanned.first { $0.id == "Game B" })

        #expect(Set(entryA.workFolders.map(\.lastPathComponent)) == Set(["legacy_build", "\(tidA.lowercased())_build", "\(tidA)_survey"]))
        #expect(entryB.workFolders.map(\.lastPathComponent) == ["\(tidB)_build"])

        // Deleting Game A's work folders must leave Game B's work folder intact.
        let cleanup = BuildManager.removeWorkFolders(entryA.workFolders)
        #expect(cleanup.errors.isEmpty)
        #expect(!fm.fileExists(atPath: buildA.path))
        #expect(!fm.fileExists(atPath: surveyA.path))
        #expect(!fm.fileExists(atPath: legacyA.path))
        #expect(fm.fileExists(atPath: buildB.path))
    }

    @Test("scanGames falls back to alternate layout by appName when DMTitleID is absent")
    func scanGamesAlternateLayoutFallbackWithoutDMTitleID() async throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("nxnative-altlayout-\(UUID().uuidString)", isDirectory: true)
        let sources = root.appendingPathComponent("Sources", isDirectory: true)
        let gameFolder = sources.appendingPathComponent("Mario Kart World", isDirectory: true)
        let gamesOut = root.appendingPathComponent("GamesOut", isDirectory: true)
        let nestedAppContents = gamesOut.appendingPathComponent("Mario Kart World/Mario Kart World.app/Contents", isDirectory: true)

        try fm.createDirectory(at: gameFolder, withIntermediateDirectories: true)
        try fm.createDirectory(at: nestedAppContents, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }

        try Data([0x00]).write(to: gameFolder.appendingPathComponent("Mario Kart World.nsp"))
        // Info.plist intentionally omits DMTitleID (e.g., Switch 2 or custom build.sh bundle)
        let plist: [String: Any] = [
            "CFBundleDisplayName": "Mario Kart World",
            "CFBundleShortVersionString": "1.0.0",
        ]
        let plistData = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try plistData.write(to: nestedAppContents.appendingPathComponent("Info.plist"))

        let games = await GameScanner.scanGames(
            sourcesURL: sources,
            gamesRootURL: gamesOut,
            flatOutputLayout: true,
            metadataCache: [:],
            previousByID: [:],
            savedChecked: [],
            useSavedChecked: false
        )

        let entry = try #require(games.first)
        #expect(entry.buildInfo.count == 1)
        #expect(entry.buildInfo.first?.version == "1.0.0")
        #expect(entry.builtAppURLs == [gamesOut.appendingPathComponent("Mario Kart World/Mario Kart World.app")])
    }

    @Test("scanGames produces deterministic order across concurrent folder scans")
    func scanGamesDeterministicOrdering() async throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("nxnative-order-\(UUID().uuidString)", isDirectory: true)
        let sources = root.appendingPathComponent("Sources", isDirectory: true)
        let gamesOut = root.appendingPathComponent("GamesOut", isDirectory: true)
        try fm.createDirectory(at: sources, withIntermediateDirectories: true)
        try fm.createDirectory(at: gamesOut, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }

        let names = ["Zelda", "alpha", "Mario", "beta", "Donkey Kong", "Xenoblade", "Bayonetta", "Metroid"]
        for name in names {
            let folder = sources.appendingPathComponent(name, isDirectory: true)
            try fm.createDirectory(at: folder, withIntermediateDirectories: true)
            try Data([0x00]).write(to: folder.appendingPathComponent("\(name).nsp"))
        }

        let games = await GameScanner.scanGames(
            sourcesURL: sources,
            gamesRootURL: gamesOut,
            metadataCache: [:],
            previousByID: [:],
            savedChecked: [],
            useSavedChecked: false
        )

        let expected = names.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
        #expect(games.map(\.name) == expected)
    }

    @Test("FolderSnapshot matches direct filesystem parsing for packages, build.sh, icons, and work folders")
    func folderSnapshotParity() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("nxnative-snapshot-parity-\(UUID().uuidString)", isDirectory: true)
        let folder = root.appendingPathComponent("TestGame", isDirectory: true)
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }

        let nspURL = folder.appendingPathComponent("TestGame [01001B300B9BE000][v0].nsp")
        try Data("payload".utf8).write(to: nspURL)
        try "#!/bin/zsh\necho hi\n".write(to: folder.appendingPathComponent("build.sh"), atomically: true, encoding: .utf8)
        let workDir = folder.appendingPathComponent("01001b300b9be000_build", isDirectory: true)
        try fm.createDirectory(at: workDir, withIntermediateDirectories: true)

        let snapshot = try #require(GameScanner.FolderSnapshot(folderURL: folder))
        #expect(GameScanner.parseSourcePackages(in: folder, metadataCache: [:], snapshot: snapshot)
            == GameScanner.parseSourcePackages(in: folder, metadataCache: [:]))
        #expect(GameScanner.customBuildScriptURL(in: folder, snapshot: snapshot)?.standardizedFileURL
            == GameScanner.customBuildScriptURL(in: folder)?.standardizedFileURL)
        #expect(GameScanner.buildWorkFolders(in: folder, snapshot: snapshot).map(\.standardizedFileURL)
            == GameScanner.buildWorkFolders(in: folder).map(\.standardizedFileURL))
        let directSig = try #require(GameScanner.fileSignature(for: nspURL))
        let snapSig = try #require(GameScanner.fileSignature(for: nspURL, snapshot: snapshot))
        #expect(snapSig.size == directSig.size)
        #expect(abs(snapSig.modTime - directSig.modTime) < 0.001)
    }

    @Test("parseSourcePackages reuses cached .nup metadata when size and mtime match")
    func nupMetadataCacheHit() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("nxnative-nup-cache-\(UUID().uuidString)", isDirectory: true)
        let folder = root.appendingPathComponent("Switch2Game", isDirectory: true)
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }

        let nupURL = folder.appendingPathComponent("Game.nup")
        try Data("not-a-real-nup-header".utf8).write(to: nupURL)
        let sig = try #require(GameScanner.fileSignature(for: nupURL))

        let cachedRecord = PackageContentRecord(
            kind: "Patch",
            titleID: "0400123456780000",
            version: 65536
        )
        let cache: [String: CachedPackageMetadata] = [
            nupURL.path: CachedPackageMetadata(
                fileSize: sig.size,
                modTime: sig.modTime,
                contents: [cachedRecord]
            ),
        ]

        let packages = GameScanner.parseSourcePackages(in: folder, metadataCache: cache)
        let pkg = try #require(packages.first)
        #expect(pkg.kinds == [.update])
        #expect(pkg.titleID == "0400123456780000")
    }

    @Test("readBuildArtifactInfo defers bundle size walk when skipBundleSize is true")
    func deferredBundleSize() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("nxnative-skip-size-\(UUID().uuidString)", isDirectory: true)
        let appContents = root.appendingPathComponent("TestGame.app/Contents", isDirectory: true)
        let macOSDir = appContents.appendingPathComponent("MacOS", isDirectory: true)
        try fm.createDirectory(at: macOSDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }

        let plist: [String: Any] = [
            "CFBundleDisplayName": "TestGame",
            "CFBundleShortVersionString": "1.0.0",
            "CFBundleExecutable": "nxnative",
        ]
        let plistData = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try plistData.write(to: appContents.appendingPathComponent("Info.plist"))
        try Data(repeating: 0xAA, count: 8192).write(to: macOSDir.appendingPathComponent("nxnative"))

        let appURL = root.appendingPathComponent("TestGame.app")
        let skipped = try #require(GameScanner.readBuildArtifactInfo(at: appURL, skipBundleSize: true))
        #expect(skipped.info.sizeBytes == nil)

        let full = try #require(GameScanner.readBuildArtifactInfo(at: appURL, skipBundleSize: false))
        #expect((full.info.sizeBytes ?? 0) > 0)
    }

    @Test("IconThumbnailCache caches downscaled thumbnails and invalidates when mtime changes")
    @MainActor
    func iconThumbnailCacheInvalidation() async throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("nxnative-thumb-cache-\(UUID().uuidString)", isDirectory: true)
        let cacheDir = root.appendingPathComponent("cache", isDirectory: true)
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }

        let iconURL = root.appendingPathComponent("icon.png")
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let ctx = try #require(CGContext(
            data: nil,
            width: 512,
            height: 512,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        ctx.setFillColor(red: 0.2, green: 0.6, blue: 0.9, alpha: 1.0)
        ctx.fill(CGRect(x: 0, y: 0, width: 512, height: 512))
        let cgImg = try #require(ctx.makeImage())
        let pngData = try #require(NSBitmapImageRep(cgImage: cgImg).representation(using: .png, properties: [:]))
        try pngData.write(to: iconURL)
        try fm.setAttributes([.modificationDate: Date(timeIntervalSince1970: 1_700_000_000)], ofItemAtPath: iconURL.path)

        let cache = IconThumbnailCache(cacheDirectory: cacheDir)
        let thumb1 = try #require(await cache.thumbnail(for: iconURL, maxPixelSize: 96))
        #expect(thumb1.size.width <= 96)
        let cachedFiles1 = try fm.contentsOfDirectory(at: cacheDir, includingPropertiesForKeys: nil)
        #expect(cachedFiles1.count == 1)

        // Updating mtime must produce a new cache key and new thumbnail entry
        try fm.setAttributes([.modificationDate: Date(timeIntervalSince1970: 1_700_001_000)], ofItemAtPath: iconURL.path)
        let thumb2 = try #require(await cache.thumbnail(for: iconURL, maxPixelSize: 96))
        #expect(thumb2.size.width <= 96)
        let cachedFiles2 = try fm.contentsOfDirectory(at: cacheDir, includingPropertiesForKeys: nil)
        #expect(cachedFiles2.count == 2)
    }
}
