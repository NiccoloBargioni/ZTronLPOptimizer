#if !DEBUG
import Foundation
import ZTronLPOptimizer

/// The instances of the MIPLIB 2017 collection that the stability tests of §2.3 name, read from
/// `.corpora/miplib2017/collection.zip` at the package root (STB-08.1). The zip is not part of
/// the repository: without it `instance(_:)` answers `nil`, and the tests are disabled
/// (`MIPLIB2017Corpus.isAvailable`), which the run reports as skipped.
///
/// The members are `<name>.mps.gz`, found by basename as `Scripts/miplib/run-panel.py` does,
/// because a collection may keep them under a folder. `/usr/bin/unzip` and `/usr/bin/gunzip`
/// are system tools; each runs as a `Process` with an absolute path and no shell.
enum MIPLIB2017Corpus {
    /// What went wrong with a zip that is there.
    enum Failure: Error, CustomStringConvertible {
        case notAMember(name: String, zip: String)
        case toolFailed(tool: String, status: Int32)

        var description: String {
            switch self {
            case .notAMember(let name, let zip): return "\(name).mps.gz is not a member of \(zip)"
            case .toolFailed(let tool, let status): return "\(tool) ended with status \(status)"
            }
        }
    }

    /// The package root, found from this file's location: …/Tests/ZTronLPIntegrationTests/<file>.
    static func packageRoot(filePath: String = #filePath) -> URL {
        URL(fileURLWithPath: filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    }

    /// `.corpora/miplib2017/collection.zip` under the package root. `.corpora` may be a symbolic
    /// link to a folder elsewhere.
    static let defaultZip = packageRoot().appendingPathComponent(".corpora/miplib2017/collection.zip")

    /// Whether the zip exists. A test carries `.enabled(if: MIPLIB2017Corpus.isAvailable, …)`:
    /// a missing corpus is a skipped test, never an early `return` that would count as a pass.
    static var isAvailable: Bool { FileManager.default.fileExists(atPath: defaultZip.path) }

    /// The instance `name`, or `nil` where the zip is not there. A zip without the member, and a
    /// tool that fails, throw.
    ///
    /// The member is extracted by `unzip -p`, piped through `gunzip`, into a new temporary
    /// directory under `temporaryRoot`, which is removed after the read, whether it succeeds or
    /// not. A test hands in a folder of its own as `temporaryRoot` to see that (review of group
    /// STB-08, finding 5); every other caller takes the system's temporary directory.
    static func instance(
        _ name: String, zip: URL = MIPLIB2017Corpus.defaultZip,
        temporaryRoot: URL = FileManager.default.temporaryDirectory
    ) throws -> CompiledLP? {
        guard FileManager.default.fileExists(atPath: zip.path) else { return nil }
        let member = try memberPath(of: name, in: zip)
        let directory = temporaryRoot
            .appendingPathComponent("miplib2017-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: directory) }
        let mps = directory.appendingPathComponent(name + ".mps")
        guard FileManager.default.createFile(atPath: mps.path, contents: nil) else {
            throw CocoaError(.fileWriteUnknown)
        }
        let output = try FileHandle(forWritingTo: mps)
        defer { try? output.close() }

        // unzip -p <zip> <member> | gunzip > <name>.mps. The member is a pattern for unzip:
        // the characters it would read as wildcards are escaped.
        let unzip = Process()
        unzip.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        unzip.arguments = ["-p", zip.path, escaped(member)]
        let gunzip = Process()
        gunzip.executableURL = URL(fileURLWithPath: "/usr/bin/gunzip")
        gunzip.arguments = ["-c"]
        let pipe = Pipe()
        unzip.standardOutput = pipe
        gunzip.standardInput = pipe
        gunzip.standardOutput = output
        try unzip.run()
        try gunzip.run()
        // The parent must not hold the pipe's ends, or gunzip never sees the end of its input.
        try? pipe.fileHandleForWriting.close()
        try? pipe.fileHandleForReading.close()
        unzip.waitUntilExit()
        gunzip.waitUntilExit()
        guard unzip.terminationStatus == 0 else { throw Failure.toolFailed(tool: "unzip", status: unzip.terminationStatus) }
        guard gunzip.terminationStatus == 0 else { throw Failure.toolFailed(tool: "gunzip", status: gunzip.terminationStatus) }
        return try MPSFormat.read(contentsOf: mps)
    }

    /// The path inside the zip of the member whose basename is `<name>.mps.gz`.
    private static func memberPath(of name: String, in zip: URL) throws -> String {
        let list = Process()
        list.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        list.arguments = ["-Z1", zip.path]
        let pipe = Pipe()
        list.standardOutput = pipe
        try list.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        list.waitUntilExit()
        guard list.terminationStatus == 0 else { throw Failure.toolFailed(tool: "unzip -Z1", status: list.terminationStatus) }
        let wanted = name + ".mps.gz"
        let names = String(decoding: data, as: UTF8.self).split(separator: "\n").map(String.init)
        guard let member = names.first(where: { $0.split(separator: "/").last.map(String.init) == wanted }) else {
            throw Failure.notAMember(name: name, zip: zip.path)
        }
        return member
    }

    /// `unzip` reads `*`, `?`, `[`, `]` and `\` in a member argument as a pattern.
    private static func escaped(_ member: String) -> String {
        var text = ""
        for character in member {
            if "*?[]\\".contains(character) { text.append("\\") }
            text.append(character)
        }
        return text
    }
}
#endif
