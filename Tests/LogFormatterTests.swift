import AppKit
import Foundation
@testable import nxCompile
import Testing

@Suite("LogFormatter")
struct LogFormatterTests {
    @Test("attributedString parses ANSI SGR colors and strips escape sequences")
    func ansiParsingAndStripping() {
        let raw = "\u{1B}[1;32mSuccess\u{1B}[0m plain \u{1B}[31mFail\u{1B}[0m"
        let result = LogFormatter.attributedString(for: raw, fontSize: 12)
        #expect(result.attributed.string == "Success plain Fail")

        let successColor = result.attributed.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor
        let failColor = result.attributed.attribute(.foregroundColor, at: 14, effectiveRange: nil) as? NSColor
        #expect(successColor == NSColor.systemGreen)
        #expect(failColor == NSColor.systemRed)
        #expect(result.endState == .default)
    }

    @Test("attributedString highlights semantic banners, warnings, and errors")
    func semanticHighlighting() {
        let raw = """
        === [#2] Building Demo ===
        === Finished Demo (exit 0) in 4s ===
        Deployed Demo.app → 📁 /Applications/Demo.app
        [2/5] Compiling module
        main.cpp:10: warning: unused variable
        main.cpp:12: error: undeclared identifier
        """
        let result = LogFormatter.attributedString(for: raw, fontSize: 11.5)
        let nsString = result.attributed.string as NSString

        let buildingLoc = nsString.range(of: "=== [#2] Building").location
        let bannerLoc = nsString.range(of: "=== Finished").location
        let deployedLoc = nsString.range(of: "Deployed Demo.app").location
        let warningLoc = nsString.range(of: "warning:").location
        let errorLoc = nsString.range(of: "error:").location

        #expect((result.attributed.attribute(.foregroundColor, at: buildingLoc, effectiveRange: nil) as? NSColor) == NSColor.controlAccentColor)
        #expect((result.attributed.attribute(.foregroundColor, at: bannerLoc, effectiveRange: nil) as? NSColor) == NSColor.systemGreen)
        #expect((result.attributed.attribute(.foregroundColor, at: deployedLoc, effectiveRange: nil) as? NSColor) == NSColor.systemGreen)
        #expect((result.attributed.attribute(.foregroundColor, at: warningLoc, effectiveRange: nil) as? NSColor) == NSColor.systemOrange)
        #expect((result.attributed.attribute(.foregroundColor, at: errorLoc, effectiveRange: nil) as? NSColor) == NSColor.systemRed)
    }

    @Test("countIssues and filterIssueLines match errors and warnings while preserving ANSI")
    func issueFilteringAndCounting() {
        let raw = """
        [1/3] Starting
        \u{1B}[33mmain.c: warning: implicit conversion\u{1B}[0m
        Normal output line
        fatal error: file not found
        """
        #expect(LogFormatter.countIssues(in: raw) == 2)
        let filtered = LogFormatter.filterIssueLines(in: raw)
        #expect(filtered.contains("warning: implicit conversion"))
        #expect(filtered.contains("fatal error: file not found"))
        #expect(!filtered.contains("Normal output line"))
        #expect(LogFormatter.stripANSI(filtered).contains("\u{1B}") == false)
    }

    @Test("stripNonSGRANSI preserves color codes while removing cursor control sequences")
    @MainActor
    func stripNonSGR() {
        let manager = BuildManager(previewGames: [])
        let raw = "\u{1B}[2K\u{1B}[32mOK\u{1B}[0m\u{1B}]0;Title\u{07}"
        let cleaned = manager.stripNonSGRANSI(raw)
        #expect(cleaned == "\u{1B}[32mOK\u{1B}[0m")
    }

    @Test("BuildFailureDiagnoser classifies high-signal failures with recovery actions")
    func diagnoseKnownFailures() {
        let keysDiag = BuildFailureDiagnoser.diagnose(
            log: "Error: prod.keys not found at /tmp/prod.keys\n=== Failed Test (exit 1) ===",
            exitCode: 1
        )
        #expect(keysDiag.action == .openBuildToolsSettings)
        #expect(keysDiag.detailLine?.contains("prod.keys") == true)

        let pythonDiag = BuildFailureDiagnoser.diagnose(
            log: "ModuleNotFoundError: No module named 'zstandard'",
            exitCode: 1
        )
        #expect(pythonDiag.action == .openHealthCheck)

        let diskDiag = BuildFailureDiagnoser.diagnose(
            log: "OSError: [Errno 28] No space left on device",
            exitCode: 1
        )
        #expect(diskDiag.action == .cleanBuildFolders)

        let signDiag = BuildFailureDiagnoser.diagnose(
            log: "codesign failed with exit code 1",
            exitCode: 1
        )
        #expect(signDiag.action == .openBuildToolsSettings)

        let shaderDiag = BuildFailureDiagnoser.diagnose(
            log: "[RED] the split shader tables differ from game profile 0100DCD01E9EE000's:\nshader_pairs.tsv: 0 row(s) only in the profile, 2 only in the split",
            exitCode: 1
        )
        #expect(shaderDiag.title == "Shader Profile Mismatch")
        #expect(shaderDiag.action == .jumpToError)
    }

    @Test("BuildFailureDiagnoser ignores Running command echo and banner lines")
    func diagnoseIgnoresRunningCommandLine() {
        let log = """
        === [#1] Building Game ===
        Running: python3 scripts/build_ipa_from_nsp.py /Volumes/Games/Game -k /Volumes/Keys/prod.keys --platform mac-app
        ✗ [3] shader split (2s)
        === Failed Game (exit 1) ===
        """
        let diag = BuildFailureDiagnoser.diagnose(log: log, exitCode: 1)
        #expect(diag.title == "Build Failed (exit 1)")
        #expect(diag.action == .jumpToError)
        #expect(diag.detailLine == "✗ [3] shader split (2s)")
    }

    @Test("BuildFailureDiagnoser diagnoses file access errors without misattributing Python tracebacks")
    func diagnoseFileAccessOverTraceback() {
        let log = """
        Traceback (most recent call last):
          File "/Volumes/Development/Projects/nxnative/scripts/build_ipa_from_nsp.py", line 540, in is_package
            with open(path, 'rb') as f: h = f.read(0x104)
        OSError: [Errno 9] Bad file descriptor
        """
        let diag = BuildFailureDiagnoser.diagnose(log: log, exitCode: 1)
        #expect(diag.title == "Source File Access Failed")
        #expect(diag.action == .jumpToError)
        #expect(diag.detailLine == "OSError: [Errno 9] Bad file descriptor")
        #expect(diag.steps.count >= 3)
    }

    @Test("BuildFailureDiagnoser falls back to last error line for unknown failures")
    func diagnoseFallbackErrorLine() {
        let diag = BuildFailureDiagnoser.diagnose(
            log: "Translating shaders...\nerror: Metal shader compilation failed at pass 3\n=== Failed Game (exit 2) ===",
            exitCode: 2
        )
        #expect(diag.action == .jumpToError)
        #expect(diag.title == "Build Failed (exit 2)")
        #expect(diag.detailLine == "error: Metal shader compilation failed at pass 3")
    }

    @Test("attributedString polishes timestamps, steps, commands, flags, and auto-clean lines")
    func polishedLogHierarchy() {
        let raw = """
        Running: python3 scripts/build_ipa_from_nsp.py /Volumes/Games/Demo --platform mac-app
        [06:05:04] game profile: 0400486024DEC000
        [5/7] Mac shaders
        [06:11:18] building all shaders; --seen-shaders builds only seen shaders
        ✓ [5] Mac shaders: 42,847 of 42,847 shaders ready (42m 32s)
        Auto-cleaned build folders (freed 65.44 GB): 0400486024DEC000_build
        """
        let result = LogFormatter.attributedString(for: raw, fontSize: 11.5)
        let nsString = result.attributed.string as NSString
        let boldFont = NSFont.monospacedSystemFont(ofSize: 11.5, weight: .semibold)

        let runningLoc = nsString.range(of: "Running:").location
        let cmdLoc = nsString.range(of: "python3").location
        let timestampLoc = nsString.range(of: "[06:05:04]").location
        let stepBadgeLoc = nsString.range(of: "[5/7]").location
        let stepTitleLoc = nsString.range(of: "Mac shaders").location
        let flagLoc = nsString.range(of: "--seen-shaders").location
        let durationLoc = nsString.range(of: "(42m 32s)").location
        let autoCleanLoc = nsString.range(of: "Auto-cleaned").location
        let freedLoc = nsString.range(of: "(freed 65.44 GB)").location

        #expect((result.attributed.attribute(.foregroundColor, at: runningLoc, effectiveRange: nil) as? NSColor) == NSColor.tertiaryLabelColor)
        #expect((result.attributed.attribute(.foregroundColor, at: cmdLoc, effectiveRange: nil) as? NSColor) == NSColor.secondaryLabelColor)
        #expect((result.attributed.attribute(.foregroundColor, at: timestampLoc, effectiveRange: nil) as? NSColor) == NSColor.tertiaryLabelColor)
        #expect((result.attributed.attribute(.foregroundColor, at: stepBadgeLoc, effectiveRange: nil) as? NSColor) == NSColor.controlAccentColor)
        #expect((result.attributed.attribute(.font, at: stepTitleLoc, effectiveRange: nil) as? NSFont) == boldFont)
        #expect((result.attributed.attribute(.foregroundColor, at: flagLoc, effectiveRange: nil) as? NSColor) == NSColor.controlAccentColor)
        #expect((result.attributed.attribute(.foregroundColor, at: durationLoc, effectiveRange: nil) as? NSColor) == NSColor.secondaryLabelColor)
        #expect((result.attributed.attribute(.foregroundColor, at: autoCleanLoc, effectiveRange: nil) as? NSColor) == NSColor.systemTeal)
        #expect((result.attributed.attribute(.font, at: freedLoc, effectiveRange: nil) as? NSFont) == boldFont)
    }
}
