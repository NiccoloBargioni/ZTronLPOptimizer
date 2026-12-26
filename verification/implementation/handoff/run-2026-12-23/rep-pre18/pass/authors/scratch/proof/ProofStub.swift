// The proof run only, never part of a kit: beside the sources of S/base, the names that the repair's tests use.
// Nothing in those sources calls them, so every solve is the one of S/base.
import ZTronLPCore

extension Simplex {
    package enum MappedCertificate: Sendable { case proves, passes, fails }

    package func mappedCertificate(
        of claim: inout SimplexAnalysis, by run: SimplexOutcome, presolve pre: Presolve, on original: CompiledLP
    ) -> MappedCertificate { .fails }

    package static func mappedClaimStandsWarning(secondSolveEnded ending: SolveStatus) -> String {
        "proof run: no claim stands (\(ending))"
    }
}
