import Foundation
@testable import nxCompile
import Testing

@Suite("PreflightChecker Diagnostics")
struct PreflightCheckerTests {
    @Test("parsePythonProbeOutput passes for Python 3.12+ arm64 with all packages installed")
    func pythonProbeAllPassed() throws {
        let json = #"{"version":[3,13,2],"arch":"arm64","ext_managed":false,"missing":[]}"#
        let result = try #require(PreflightChecker.parsePythonProbeOutput(json, pythonPath: "/opt/homebrew/bin/python3"))

        #expect(result.python.status == .passed)
        #expect(result.python.detail.contains("3.13.2"))
        #expect(result.python.detail.contains("arm64"))
        #expect(result.packages.status == .passed)
    }

    @Test("parsePythonProbeOutput warns when Python is older than 3.12 or not arm64")
    func pythonProbeVersionAndArchWarnings() throws {
        let oldVerJSON = #"{"version":[3,11,9],"arch":"arm64","ext_managed":false,"missing":[]}"#
        let oldVer = try #require(PreflightChecker.parsePythonProbeOutput(oldVerJSON, pythonPath: "/usr/bin/python3"))
        #expect(oldVer.python.status == .warning)
        #expect(oldVer.python.detail.contains("3.12+"))

        let intelJSON = #"{"version":[3,12,4],"arch":"x86_64","ext_managed":false,"missing":[]}"#
        let intel = try #require(PreflightChecker.parsePythonProbeOutput(intelJSON, pythonPath: "/usr/local/bin/python3"))
        #expect(intel.python.status == .warning)
        #expect(intel.python.detail.contains("arm64"))
    }

    @Test("parsePythonProbeOutput fails when required pip packages are missing and notes EXTERNALLY-MANAGED")
    func pythonProbeMissingPackages() throws {
        let json = #"{"version":[3,13,1],"arch":"arm64","ext_managed":true,"missing":["capstone>=5,<6","nsz","backports.zstd"]}"#
        let result = try #require(PreflightChecker.parsePythonProbeOutput(json, pythonPath: "/opt/homebrew/bin/python3"))

        #expect(result.python.status == .passed)
        #expect(result.packages.status == .failed)
        #expect(result.packages.detail.contains("capstone>=5,<6"))
        #expect(result.packages.detail.contains("nsz"))
        #expect(result.packages.detail.contains("EXTERNALLY-MANAGED"))
        #expect(result.packages.repairAction == .pipInstall(
            pythonPath: "/opt/homebrew/bin/python3",
            packages: ["capstone>=5,<6", "nsz", "backports.zstd"],
            breakSystemPackages: true
        ))
    }

    @Test("PreflightRepairAction formats command summaries and executable arguments")
    func repairActionFormatting() throws {
        let metal = PreflightRepairAction.downloadMetalToolchain
        #expect(metal.isAutomated == true)
        #expect(metal.buttonTitle == "Download Metal")
        #expect(metal.commandSummary == "xcodebuild -downloadComponent MetalToolchain")
        #expect(metal.executableAndArguments?.executable == "/usr/bin/xcodebuild")
        #expect(metal.executableAndArguments?.arguments == ["-downloadComponent", "MetalToolchain"])

        let brew = PreflightRepairAction.brewInstall(brewPath: "/opt/homebrew/bin/brew", formulas: ["xcodegen", "zstd"])
        #expect(brew.isAutomated == true)
        #expect(brew.buttonTitle == "Install xcodegen, zstd")
        #expect(brew.commandSummary == "brew install xcodegen zstd")
        #expect(brew.executableAndArguments?.arguments == ["install", "xcodegen", "zstd"])

        let pip = PreflightRepairAction.pipInstall(pythonPath: "/opt/homebrew/bin/python3", packages: ["lz4", "nsz"], breakSystemPackages: true)
        #expect(pip.isAutomated == true)
        #expect(pip.commandSummary == "/opt/homebrew/bin/python3 -m pip install --break-system-packages lz4 nsz")
        #expect(pip.executableAndArguments?.arguments == ["-m", "pip", "install", "--break-system-packages", "lz4", "nsz"])

        let url = try #require(URL(string: "https://brew.sh"))
        let open = PreflightRepairAction.openURL(url, label: "Get Homebrew")
        #expect(open.isAutomated == false)
        #expect(open.executableAndArguments == nil)
        #expect(open.buttonTitle == "Get Homebrew")
    }

    @Test("PreflightRepairRunner skips non-automated actions cleanly")
    func repairRunnerNoAutomatedActions() async throws {
        let runner = PreflightRepairRunner()
        let url = try #require(URL(string: "https://brew.sh"))
        let result = await runner.run(
            actions: [.openURL(url, label: "Get Homebrew")],
            extraPath: "",
            onLine: { _ in }
        )
        #expect(result.succeeded == true)
    }

    @Test("parsePythonProbeOutput returns nil for malformed JSON")
    func pythonProbeMalformedJSON() {
        #expect(PreflightChecker.parsePythonProbeOutput("", pythonPath: "/usr/bin/python3") == nil)
        #expect(PreflightChecker.parsePythonProbeOutput("not-json", pythonPath: "/usr/bin/python3") == nil)
        #expect(PreflightChecker.parsePythonProbeOutput(#"{"version":[3]}"#, pythonPath: "/usr/bin/python3") == nil)
    }

    @Test("isValidRepoRoot requires both build_ipa_from_nsp.py and dm/games/settings.tsv")
    func validRepoRootRequiresSettingsTSV() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("nxcompile-repo-test-\(UUID().uuidString)", isDirectory: true)
        let scriptsDir = root.appendingPathComponent("scripts", isDirectory: true)
        let dmGamesDir = root.appendingPathComponent("dm/games", isDirectory: true)
        try FileManager.default.createDirectory(at: scriptsDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: dmGamesDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        try "#!/usr/bin/env python3\n".write(to: scriptsDir.appendingPathComponent("build_ipa_from_nsp.py"), atomically: true, encoding: .utf8)
        #expect(PreflightChecker.isValidRepoRoot(root) == false)

        try "title_id\tname\n".write(to: dmGamesDir.appendingPathComponent("settings.tsv"), atomically: true, encoding: .utf8)
        #expect(PreflightChecker.isValidRepoRoot(root) == true)
    }

    @Test("autoDetectRepoRoot finds repo via NXNATIVE_REPO or upward directory walk")
    func autoDetectRepoRoot() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("nxcompile-autorepo-\(UUID().uuidString)", isDirectory: true)
        let repoDir = root.appendingPathComponent("nxnative", isDirectory: true)
        let nestedDir = repoDir.appendingPathComponent("gui/Sources", isDirectory: true)
        let scriptsDir = repoDir.appendingPathComponent("scripts", isDirectory: true)
        let dmGamesDir = repoDir.appendingPathComponent("dm/games", isDirectory: true)
        try FileManager.default.createDirectory(at: nestedDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: scriptsDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: dmGamesDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        try "#!/usr/bin/env python3\n".write(to: scriptsDir.appendingPathComponent("build_ipa_from_nsp.py"), atomically: true, encoding: .utf8)
        try "title_id\tname\n".write(to: dmGamesDir.appendingPathComponent("settings.tsv"), atomically: true, encoding: .utf8)

        let fromEnv = PreflightChecker.autoDetectRepoRoot(
            savedPath: nil,
            environment: ["NXNATIVE_REPO": repoDir.path],
            searchSeeds: []
        )
        #expect(fromEnv?.standardizedFileURL == repoDir.standardizedFileURL)

        let fromWalk = PreflightChecker.autoDetectRepoRoot(
            savedPath: root.appendingPathComponent("missing").path,
            environment: [:],
            searchSeeds: [nestedDir]
        )
        #expect(fromWalk?.standardizedFileURL == repoDir.standardizedFileURL)
    }

    @Test("autoDetectProdKeys checks env vars, home locations, and volumes while ignoring empty files")
    func autoDetectProdKeys() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory
            .appendingPathComponent("nxcompile-keys-\(UUID().uuidString)", isDirectory: true)
        let home = root.appendingPathComponent("home", isDirectory: true)
        let volumes = root.appendingPathComponent("volumes", isDirectory: true)
        let emptyKeysDir = home.appendingPathComponent(".switch", isDirectory: true)
        let ryujinxDir = home.appendingPathComponent("Library/Application Support/Ryujinx/system", isDirectory: true)
        let volumeKeysDir = volumes.appendingPathComponent("SwitchDrive/keys", isDirectory: true)
        try fm.createDirectory(at: emptyKeysDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: ryujinxDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: volumeKeysDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }

        // Empty 0-byte file should be ignored
        let emptyKeys = emptyKeysDir.appendingPathComponent("prod.keys")
        try Data().write(to: emptyKeys)
        #expect(PreflightChecker.autoDetectProdKeys(
            savedPath: emptyKeys.path,
            environment: [:],
            homeDirectory: home,
            volumesDirectory: volumes
        ) == nil)

        // Directory without prod.keys should be rejected
        #expect(PreflightChecker.autoDetectProdKeys(
            savedPath: emptyKeysDir.path,
            environment: [:],
            homeDirectory: home,
            volumesDirectory: volumes
        ) == nil)

        // Symlinked prod.keys should be skipped
        let symlinkTarget = root.appendingPathComponent("real-prod.keys")
        let symlinkKeys = root.appendingPathComponent("link-prod.keys")
        try Data("keydata".utf8).write(to: symlinkTarget)
        try fm.createSymbolicLink(at: symlinkKeys, withDestinationURL: symlinkTarget)
        #expect(PreflightChecker.autoDetectProdKeys(
            savedPath: symlinkKeys.path,
            environment: [:],
            homeDirectory: home,
            volumesDirectory: volumes
        ) == nil)

        // Saved directory containing prod.keys should resolve to <dir>/prod.keys
        let savedDir = root.appendingPathComponent("saved-dir", isDirectory: true)
        try fm.createDirectory(at: savedDir, withIntermediateDirectories: true)
        let savedDirKeys = savedDir.appendingPathComponent("prod.keys")
        try Data("keydata".utf8).write(to: savedDirKeys)
        #expect(PreflightChecker.autoDetectProdKeys(
            savedPath: savedDir.path,
            environment: [:],
            homeDirectory: home,
            volumesDirectory: volumes
        ) == savedDirKeys.standardizedFileURL.path)

        // Volume fallback when home has no valid keys
        let volKeys = volumeKeysDir.appendingPathComponent("prod.keys")
        try Data("keydata".utf8).write(to: volKeys)
        #expect(PreflightChecker.autoDetectProdKeys(
            savedPath: nil,
            environment: [:],
            homeDirectory: home,
            volumesDirectory: volumes
        ) == volKeys.standardizedFileURL.path)

        // Home emulator directory takes precedence over volumes
        let ryuKeys = ryujinxDir.appendingPathComponent("prod.keys")
        try Data("keydata".utf8).write(to: ryuKeys)
        #expect(PreflightChecker.autoDetectProdKeys(
            savedPath: nil,
            environment: [:],
            homeDirectory: home,
            volumesDirectory: volumes
        ) == ryuKeys.standardizedFileURL.path)

        // Env var takes precedence over home scan
        let envKeys = root.appendingPathComponent("env-prod.keys")
        try Data("keydata".utf8).write(to: envKeys)
        #expect(PreflightChecker.autoDetectProdKeys(
            savedPath: nil,
            environment: ["PROD_KEYS": envKeys.path],
            homeDirectory: home,
            volumesDirectory: volumes
        ) == envKeys.standardizedFileURL.path)
    }

    @Test("autoDetectPython prefers repo .venv over PATH")
    func autoDetectPython() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory
            .appendingPathComponent("nxcompile-py-\(UUID().uuidString)", isDirectory: true)
        let repo = root.appendingPathComponent("nxnative", isDirectory: true)
        let venvBin = repo.appendingPathComponent(".venv/bin", isDirectory: true)
        let extraBin = root.appendingPathComponent("extra-bin", isDirectory: true)
        try fm.createDirectory(at: venvBin, withIntermediateDirectories: true)
        try fm.createDirectory(at: extraBin, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }

        let extraPy = extraBin.appendingPathComponent("python3")
        try "#!/bin/sh\nexit 0\n".write(to: extraPy, atomically: true, encoding: .utf8)
        try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: extraPy.path)

        // Without .venv, prefers extraPath
        #expect(PreflightChecker.autoDetectPython(
            repoURL: repo,
            repoExists: true,
            extraPath: extraBin.path
        ) == extraPy.path)

        // With .venv, prefers .venv/bin/python3
        let venvPy = venvBin.appendingPathComponent("python3")
        try "#!/bin/sh\nexit 0\n".write(to: venvPy, atomically: true, encoding: .utf8)
        try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: venvPy.path)

        #expect(PreflightChecker.autoDetectPython(
            repoURL: repo,
            repoExists: true,
            extraPath: extraBin.path
        ) == venvPy.path)
    }

    @Test("unmountedVolumeName detects unmounted /Volumes paths and ignores mounted or local paths")
    func unmountedVolumeDetection() {
        let mounted = [URL(fileURLWithPath: "/Volumes/Development")]

        #expect(PreflightChecker.unmountedVolumeName(
            for: URL(fileURLWithPath: "/Volumes/STORAGE/Games"),
            mountedVolumeURLs: mounted
        ) == "STORAGE")

        #expect(PreflightChecker.unmountedVolumeName(
            for: URL(fileURLWithPath: "/Volumes/Development/Projects"),
            mountedVolumeURLs: mounted
        ) == nil)

        #expect(PreflightChecker.unmountedVolumeName(
            for: URL(fileURLWithPath: "/tmp/Games"),
            mountedVolumeURLs: mounted
        ) == nil)
    }

    @Test("runChecks reports unmounted volume failures and SMB build-root warning")
    func runChecksVolumeAndSMBWarnings() throws {
        let fm = FileManager.default
        let tempRoot = fm.temporaryDirectory.appendingPathComponent("nxnative-preflight-vol-\(UUID().uuidString)", isDirectory: true)
        let sourcesDir = tempRoot.appendingPathComponent("Sources", isDirectory: true)
        let outputDir = tempRoot.appendingPathComponent("Output", isDirectory: true)
        let buildRootDir = tempRoot.appendingPathComponent("BuildRoot", isDirectory: true)
        try fm.createDirectory(at: sourcesDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: outputDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: buildRootDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tempRoot) }

        // Unmounted output & build-root volumes fail cleanly
        let unmountedChecks = PreflightChecker.runChecks(config: PreflightChecker.Configuration(
            sourcesPath: "/Volumes/STORAGE/SwitchDumps",
            nxnativeRepoPath: tempRoot.path,
            prodKeysPath: "",
            extraPath: "",
            gamesRootPath: "/Volumes/STORAGE/NXGames",
            buildRootMode: .custom,
            customBuildRootPath: "/Volumes/FastSSD/BuildRoot",
            mountedVolumeURLsOverride: []
        ))
        let srcItem = try #require(unmountedChecks.first { $0.id == "sources-folder" })
        let outItem = try #require(unmountedChecks.first { $0.id == "output-folder" })
        let buildItem = try #require(unmountedChecks.first { $0.id == "build-root-folder" })
        #expect(srcItem.status == .failed)
        #expect(srcItem.detail.contains("STORAGE"))
        #expect(outItem.status == .failed)
        #expect(outItem.detail.contains("STORAGE"))
        #expect(buildItem.status == .failed)
        #expect(buildItem.detail.contains("FastSSD"))

        // Network sourcesPath + .insideSource emits non-blocking SMB tip
        let smbInsideChecks = PreflightChecker.runChecks(config: PreflightChecker.Configuration(
            sourcesPath: sourcesDir.path,
            nxnativeRepoPath: tempRoot.path,
            prodKeysPath: "",
            extraPath: "",
            gamesRootPath: outputDir.path,
            buildRootMode: .insideSource,
            customBuildRootPath: "",
            isSourcesNetworkVolumeOverride: true
        ))
        let smbTip = try #require(smbInsideChecks.first { $0.id == "smb-build-root-tip" })
        #expect(smbTip.status == .warning)
        #expect(smbTip.isRequired == false)

        // Switching to .custom buildRootMode clears the SMB tip
        let smbCustomChecks = PreflightChecker.runChecks(config: PreflightChecker.Configuration(
            sourcesPath: sourcesDir.path,
            nxnativeRepoPath: tempRoot.path,
            prodKeysPath: "",
            extraPath: "",
            gamesRootPath: outputDir.path,
            buildRootMode: .custom,
            customBuildRootPath: buildRootDir.path,
            isSourcesNetworkVolumeOverride: true
        ))
        #expect(!smbCustomChecks.contains { $0.id == "smb-build-root-tip" })
        #expect(smbCustomChecks.first { $0.id == "build-root-folder" }?.status == .passed)
    }

    @Test("readDMSHChain and classifyFreshness detect shadersStale, behind, upToDate, and notInHistory")
    func appFreshnessClassification() throws {
        let fm = FileManager.default
        let repoDir = fm.temporaryDirectory
            .appendingPathComponent("nxcompile-freshness-\(UUID().uuidString)", isDirectory: true)
        let headerDir = repoDir.appendingPathComponent("dm/gfx/nvn", isDirectory: true)
        try fm.createDirectory(at: headerDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: repoDir) }

        let headerURL = headerDir.appendingPathComponent("dmsh_chain.h")
        try "#define DMSH_CHAIN \"chain-v2\" // shader ABI\n".write(to: headerURL, atomically: true, encoding: .utf8)
        #expect(PreflightChecker.readDMSHChain(at: repoDir) == "chain-v2")
        #expect(PreflightChecker.stripDirtySuffix("abc1234+dirty") == "abc1234")

        func runGit(_ args: [String]) throws -> String {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/git")
            p.arguments = args
            p.currentDirectoryURL = repoDir
            let pipe = Pipe()
            p.standardOutput = pipe
            p.standardError = pipe
            try p.run()
            p.waitUntilExit()
            return String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        }

        _ = try runGit(["init"])
        _ = try runGit(["config", "user.email", "test@example.com"])
        _ = try runGit(["config", "user.name", "Test"])
        _ = try runGit(["add", "."])
        _ = try runGit(["commit", "-m", "initial"])
        let defaultBranch = try runGit(["rev-parse", "--abbrev-ref", "HEAD"])
        let firstCommit = try runGit(["rev-parse", "--short=12", "HEAD"])

        // Create an orphan/side branch commit not in main history
        _ = try runGit(["checkout", "--orphan", "other-branch"])
        try "side\n".write(to: repoDir.appendingPathComponent("side.txt"), atomically: true, encoding: .utf8)
        _ = try runGit(["add", "side.txt"])
        _ = try runGit(["commit", "-m", "side commit"])
        let sideCommit = try runGit(["rev-parse", "--short=12", "HEAD"])

        _ = try runGit(["checkout", defaultBranch])
        try "second\n".write(to: repoDir.appendingPathComponent("second.txt"), atomically: true, encoding: .utf8)
        _ = try runGit(["add", "second.txt"])
        _ = try runGit(["commit", "-m", "second"])
        let headCommit = try runGit(["rev-parse", "--short=12", "HEAD"])

        let toolchain = PreflightChecker.readToolchainInfo(at: repoDir, extraPath: "")
        #expect(toolchain.chain == "chain-v2")
        #expect(toolchain.headCommit == headCommit)

        func makeArtifact(commit: String, chain: String?) -> BuildArtifactInfo {
            BuildArtifactInfo(
                appName: "Test.app",
                version: "1.0.0",
                buildDate: Date(),
                commit: commit,
                chain: chain,
                sizeBytes: nil
            )
        }

        let stale = PreflightChecker.classifyFreshness(
            for: makeArtifact(commit: headCommit, chain: "chain-v1"),
            toolchain: toolchain,
            repoURL: repoDir,
            gitPath: "/usr/bin/git"
        )
        #expect(stale == .shadersStale(appChain: "chain-v1", repoChain: "chain-v2"))

        let upToDate = PreflightChecker.classifyFreshness(
            for: makeArtifact(commit: "\(headCommit)+dirty", chain: "chain-v2"),
            toolchain: toolchain,
            repoURL: repoDir,
            gitPath: "/usr/bin/git"
        )
        #expect(upToDate == .upToDate)

        let behind = PreflightChecker.classifyFreshness(
            for: makeArtifact(commit: firstCommit, chain: "chain-v2"),
            toolchain: toolchain,
            repoURL: repoDir,
            gitPath: "/usr/bin/git"
        )
        #expect(behind == .behind(commits: 1))

        let notInHistory = PreflightChecker.classifyFreshness(
            for: makeArtifact(commit: sideCommit, chain: "chain-v2"),
            toolchain: toolchain,
            repoURL: repoDir,
            gitPath: "/usr/bin/git"
        )
        #expect(notInHistory == .notInHistory)
    }
}
