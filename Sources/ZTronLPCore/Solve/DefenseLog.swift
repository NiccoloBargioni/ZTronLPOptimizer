// The record of the risk defenses (specification v0.2 §13.0): what fired in a solve.

/// One firing of a defense.
public struct DefenseEvent: Sendable, Hashable {
    /// Which defense fired.
    public enum Kind: Sendable, Hashable, CaseIterable, CustomStringConvertible {
        case postsolveRepaired
        case invalidCut
        case hotStartDisagreed
        case finalCheckFailed
        case presolveLostTheOptimum
        case escapeCheckContradiction
        case governorLimit
        case fillFallback
        case updateDemoted
        case memoryUnaccounted
        case pruneNotConfirmed
        case symmetryRowsInvalid
        case proofContradiction
        case pointRulesDisagreed

        public var description: String {
            switch self {
            case .postsolveRepaired: "the postsolved answer was wrong and was solved again"
            case .invalidCut: "a cut removed a point known to be feasible"
            case .hotStartDisagreed: "a hot start and a cold solve disagreed"
            case .finalCheckFailed: "the final check refused the returned point"
            case .presolveLostTheOptimum: "the presolve removed the optimum"
            case .escapeCheckContradiction: "the escape check found a better point of the original problem"
            case .governorLimit: "the governor stopped a feature at its work limit"
            case .fillFallback: "the factorization fell back because of its fill"
            case .updateDemoted: "the basis update was demoted"
            case .memoryUnaccounted: "memory was in use that the ledger did not account for"
            case .pruneNotConfirmed: "a pruned node was not confirmed"
            case .symmetryRowsInvalid: "the symmetry rows were not valid"
            case .proofContradiction: "a proof contradicted a known point"
            case .pointRulesDisagreed: "a point was taken that only one of the two rules for points passes"
            }
        }
    }

    public var kind: Kind
    /// What the defense saw, in one line.
    public var detail: String

    public init(kind: Kind, detail: String) {
        self.kind = kind
        self.detail = detail
    }
}

/// The events of one solve, repeats merged and their number bounded.
package struct DefenseLog: Sendable {
    /// The events held, in the order of their first recording.
    package private(set) var events: [DefenseEvent] = []
    /// The recordings refused because the log was full.
    package private(set) var dropped = 0

    package init() {}

    package mutating func record(_ kind: DefenseEvent.Kind, _ detail: String) {
        add(DefenseEvent(kind: kind, detail: detail))
    }

    /// Records every event of `other` and takes over its count of dropped ones.
    package mutating func merge(_ other: DefenseLog) {
        for event in other.events { add(event) }
        dropped += other.dropped
    }

    /// A repeat of a held event changes nothing; past the capacity a new one is only counted.
    private mutating func add(_ event: DefenseEvent) {
        guard !events.contains(event) else { return }
        guard events.count < CoreConstants.defenseLogCapacity else {
            dropped += 1
            return
        }
        events.append(event)
    }

    /// One warning line per event held.
    package var warnings: [String] { events.map { "defense: \($0.kind.description) (\($0.detail))" } }
}
