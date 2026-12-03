import Foundation
import Testing

// The dependency graph is stated three times: in Package.swift (the `dependencies:` of each
// target and its `// MARK: Layer N` comments), in the `import` lines of the sources, and in
// prose (Package.swift's header, HANDBOOK "Targets" and decision 1). These tests read the
// first two from the files and hold them against each other and against the rule the prose
// states, so that none of the three can drift from the others unnoticed.

/// What Package.swift says about its targets, read from its text.
struct ManifestGraph {
    /// Layer of each target declared under a `// MARK: Layer N` comment.
    var layer: [String: Int] = [:]
    /// Declared dependencies of each target, as module names.
    var dependencies: [String: Set<String>] = [:]
    /// Module names of the products of other packages (`Atomics`, `HeapModule`).
    var productModules: Set<String> = []

    /// The string literals of a line: the odd pieces when it is split at its quotation marks.
    static func quoted(_ line: String) -> [String] {
        line.split(separator: "\"", omittingEmptySubsequences: false)
            .enumerated().filter { $0.offset % 2 == 1 }.map { String($0.element) }
    }

    init(manifest: String) {
        var products: [String: String] = [:]    // `heap` → "HeapModule"
        var inTargets = false
        var currentLayer: Int? = nil
        var target: String? = nil
        var pending: String? = nil              // the text of a dependency list still open
        for raw in manifest.split(separator: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("let "), line.contains("Target.Dependency"), let module = Self.quoted(line).first {
                products[String(line.dropFirst(4).prefix { $0 != ":" })] = module
                productModules.insert(module)
            }
            if line == "targets: [" { inTargets = true }
            guard inTargets else { continue }
            if line.hasPrefix("// MARK: ") {
                let prefix = "// MARK: Layer "
                currentLayer = line.hasPrefix(prefix) ? Int(line.dropFirst(prefix.count)) : nil
            }
            if line.hasPrefix("name: \""), let name = Self.quoted(line).first {
                target = name
                dependencies[name] = []
                if let currentLayer { layer[name] = currentLayer }
            }
            if line.hasPrefix("dependencies: [") { pending = "" }
            guard let owner = target, let list = pending else { continue }
            let joined = list + " " + line
            guard joined.contains("]") else {
                pending = joined
                continue
            }
            pending = nil
            let inside = joined.split(separator: "[", maxSplits: 1).last?.split(separator: "]").first ?? ""
            for token in inside.split(separator: ",") {
                let item = token.trimmingCharacters(in: .whitespaces)
                if item.isEmpty { continue }
                let module = item.hasPrefix("\"") ? String(item.dropFirst().dropLast()) : products[item] ?? item
                dependencies[owner]?.insert(module)
            }
        }
    }
}

@Suite struct LayeringTests {
    /// The package root, found from this file's location.
    static let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    static func manifest() throws -> ManifestGraph {
        ManifestGraph(manifest: try String(contentsOf: root.appendingPathComponent("Package.swift"), encoding: .utf8))
    }

    /// The modules each target under Sources/ imports, from the `import` lines of its files.
    static func imports() throws -> [String: Set<String>] {
        let sources = root.appendingPathComponent("Sources", isDirectory: true)
        var result: [String: Set<String>] = [:]
        for directory in try FileManager.default.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil) {
            guard let files = FileManager.default.enumerator(at: directory, includingPropertiesForKeys: nil) else { continue }
            var modules: Set<String> = []
            var swiftFiles = 0
            for case let file as URL in files where file.pathExtension == "swift" {
                swiftFiles += 1
                for raw in try String(contentsOf: file, encoding: .utf8).split(separator: "\n") {
                    // `import X`, `@_exported import X`, `@testable import X`, `import struct X.Y`.
                    var words = raw.split(separator: " ").map(String.init)
                    while let first = words.first, first.hasPrefix("@") { words.removeFirst() }
                    guard words.count >= 2, words[0] == "import" else { continue }
                    modules.insert(String(words[words.count - 1].prefix { $0 != "." }))
                }
            }
            if swiftFiles > 0 { result[directory.lastPathComponent] = modules }
        }
        return result
    }

    /// A target imports exactly the package modules that Package.swift gives it: nothing it
    /// was not given, and nothing given that no file of it uses.
    @Test func everyTargetImportsExactlyWhatTheManifestGivesIt() throws {
        let manifest = try Self.manifest()
        let imports = try Self.imports()
        let packageModules = Set(manifest.dependencies.keys).union(manifest.productModules)
        #expect(imports.count == 11, "targets with Swift sources: \(imports.keys.sorted())")
        for (target, modules) in imports.sorted(by: { $0.key < $1.key }) {
            let imported = modules.intersection(packageModules)
            let declared = try #require(manifest.dependencies[target], "\(target) is not a target of Package.swift")
            let message = "\(target): declared and never imported \(declared.subtracting(imported).sorted()), imported and not declared \(imported.subtracting(declared).sorted())"
            if target == "ZTronLPCPSAT" {
                withKnownIssue("A7-07, B7-07: ZTronLPCPSAT is given HeapModule, OrderedCollections and BitCollections and imports none of them") {
                    #expect(imported == declared, "\(message)")
                }
            } else {
                #expect(imported == declared, "\(message)")
            }
        }
    }

    /// The rule of HANDBOOK "Targets": a layer imports only the layers beneath it. The one
    /// exception is decision 1 (`ZTronLPInteriorPoint` imports `ZTronLPSimplex`, its neighbour
    /// in layer 3, for crossover-lite), and it is checked to exist, so the prose that names it
    /// stays true as well.
    @Test func aLayerImportsOnlyTheLayersBeneathIt() throws {
        let manifest = try Self.manifest()
        let imports = try Self.imports()
        #expect(manifest.layer.count == 10, "layers read from Package.swift: \(manifest.layer)")
        let exception = (from: "ZTronLPInteriorPoint", to: "ZTronLPSimplex")
        for (target, layer) in manifest.layer.sorted(by: { $0.key < $1.key }) {
            for module in (imports[target] ?? []).sorted() {
                guard let other = manifest.layer[module] else { continue }
                if target == exception.from && module == exception.to {
                    #expect(other == layer, "decision 1 is an import inside one layer")
                    continue
                }
                #expect(other < layer, "\(target) (layer \(layer)) imports \(module) (layer \(other))")
            }
        }
        #expect(imports[exception.from]?.contains(exception.to) == true)
        // `ZTronLPCore` is pure Swift: no Accelerate, no C shim, no Metal.
        #expect(imports["ZTronLPCore"]?.isDisjoint(with: ["Accelerate", "CLAPACKShim", "Metal"]) == true)
    }
}
