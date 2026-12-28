import Foundation

/// The mutants of the pass rep-reduce21b, by name in the environment. NOT in the kit.
package enum ZZSwitch {
    private static let names = Set((ProcessInfo.processInfo.environment["ZZ_MUTANT"] ?? "").split(separator: ",").map(String.init))
    package static func on(_ name: String) -> Bool { !names.isEmpty && names.contains(name) }
}
