import AppKit
import Foundation
@testable import nxCompile
import Testing

@Suite("PackageHeaderReader")
struct PackageHeaderReaderTests {
    private func makeTempFile(_ data: Data, extension ext: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("nxnb-test-\(UUID().uuidString).\(ext)")
        try data.write(to: url)
        return url
    }

    private func appendUInt32LE(_ value: UInt32, to data: inout Data) {
        var le = value.littleEndian
        withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
    }

    private func appendUInt64LE(_ value: UInt64, to data: inout Data) {
        var le = value.littleEndian
        withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
    }

    @Test("readNupContents parses Application, Patch, and AddOnContent records")
    func readNupContentsValid() throws {
        var data = Data(repeating: 0, count: 0x80)
        // Magic "NUP\x01"
        data[0] = 0x4E; data[1] = 0x55; data[2] = 0x50; data[3] = 0x01
        let tocOffset: UInt64 = 0x80
        let npkg = 3
        let tocSize = UInt64(0x30 + npkg * 0x40)

        var offData = Data()
        appendUInt64LE(tocOffset, to: &offData)
        appendUInt64LE(tocSize, to: &offData)
        data.replaceSubrange(0x08 ..< 0x18, with: offData)

        var npkgData = Data()
        appendUInt32LE(UInt32(npkg), to: &npkgData)
        data.replaceSubrange(0x48 ..< 0x4C, with: npkgData)

        var toc = Data(repeating: 0, count: Int(tocSize))
        // Magic "TOC\x01"
        toc[0] = 0x54; toc[1] = 0x4F; toc[2] = 0x43; toc[3] = 0x01

        let entries: [(titleID: UInt64, version: UInt32, kind: UInt8)] = [
            (0x0400_1234_5678_0000, 0, 0),
            (0x0400_1234_5678_0800, 65536, 1),
            (0x0400_1234_5678_0001, 0, 2),
        ]
        for (i, entry) in entries.enumerated() {
            let base = 0x30 + i * 0x40
            var tidBytes = Data()
            appendUInt64LE(entry.titleID, to: &tidBytes)
            toc.replaceSubrange(base ..< (base + 8), with: tidBytes)

            var verBytes = Data()
            appendUInt32LE(entry.version, to: &verBytes)
            toc.replaceSubrange((base + 0x14) ..< (base + 0x18), with: verBytes)

            toc[base + 0x18] = entry.kind
        }
        data.append(toc)

        let url = try makeTempFile(data, extension: "nup")
        defer { try? FileManager.default.removeItem(at: url) }

        let records = try #require(PackageHeaderReader.readNupContents(at: url))
        #expect(records.count == 3)
        #expect(records[0] == PackageContentRecord(kind: "Application", titleID: "0400123456780000", version: 0))
        #expect(records[1] == PackageContentRecord(kind: "Patch", titleID: "0400123456780800", version: 65536))
        #expect(records[2] == PackageContentRecord(kind: "AddOnContent", titleID: "0400123456780001", version: 0))
    }

    @Test("readNupContents returns nil for invalid magic")
    func readNupContentsInvalidMagic() throws {
        let url = try makeTempFile(Data(repeating: 0xAA, count: 0x100), extension: "nup")
        defer { try? FileManager.default.removeItem(at: url) }
        #expect(PackageHeaderReader.readNupContents(at: url) == nil)
    }

    @Test("readPFS0TitleID extracts title ID from .tik or .cnmt.xml entry")
    func readPFS0TitleIDValid() throws {
        var strTable = Data()
        strTable.append(contentsOf: "readme.txt\0".utf8)
        strTable.append(contentsOf: "0100300012f2a000.tik\0".utf8)

        var header = Data()
        header.append(contentsOf: [0x50, 0x46, 0x53, 0x30]) // "PFS0"
        appendUInt32LE(2, to: &header) // fileCount
        appendUInt32LE(UInt32(strTable.count), to: &header)
        appendUInt32LE(0, to: &header) // reserved

        // 2 * 24-byte file entries
        header.append(Data(repeating: 0, count: 2 * 24))
        header.append(strTable)

        let url = try makeTempFile(header, extension: "nsp")
        defer { try? FileManager.default.removeItem(at: url) }

        let titleID = PackageHeaderReader.readPFS0TitleID(at: url)
        #expect(titleID == "0100300012F2A000")
    }
}
