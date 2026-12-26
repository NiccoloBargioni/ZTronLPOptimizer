// The names of the presolve's rules, for the messages that say which of them fired
// (specification v0.2 §13.1: the event of step DEF-01.4, the audit of step DEF-01.8).

extension Presolve.Options.Rules {
    /// Every single rule with the name of its member, in the order of the bits.
    package static let names: [(rule: Presolve.Options.Rules, name: String)] = [
        (.fixedColumns, "fixedColumns"), (.singletonRows, "singletonRows"), (.emptyRows, "emptyRows"),
        (.emptyColumns, "emptyColumns"), (.integerRounding, "integerRounding"), (.redundantRows, "redundantRows"),
        (.forcingRows, "forcingRows"), (.dominatedColumns, "dominatedColumns"), (.slackColumns, "slackColumns"),
        (.freeColumnSingletons, "freeColumnSingletons"), (.duplicateRows, "duplicateRows"),
        (.duplicateColumns, "duplicateColumns"), (.boundTightening, "boundTightening"),
        (.integerRows, "integerRows"), (.coefficientTightening, "coefficientTightening"),
        (.doubletonEquations, "doubletonEquations"), (.probing, "probing"),
    ]

    /// The names of the members of this set, in the order of the bits, joined by ", ": one
    /// name for a single rule, "none" for the empty set. A bit without a member has no name.
    package var name: String {
        let members = Self.names.filter { contains($0.rule) }.map(\.name)
        return members.isEmpty ? "none" : members.joined(separator: ", ")
    }
}

extension Presolve.Statistics {
    /// The rules that fired, each with how often, in the order of the bits:
    /// "singletonRows 3, forcingRows 1"; "none" when no rule fired.
    package var firedRules: String {
        let fired = Presolve.Options.Rules.names.compactMap { entry -> String? in
            let count = self.fired(entry.rule)
            return count > 0 ? "\(entry.name) \(count)" : nil
        }
        return fired.isEmpty ? "none" : fired.joined(separator: ", ")
    }
}
