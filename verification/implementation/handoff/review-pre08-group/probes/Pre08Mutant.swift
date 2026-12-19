import Foundation

enum Pre08Mutant {
    static let name: String = ProcessInfo.processInfo.environment["PRE08_MUTANT"] ?? ""
}
