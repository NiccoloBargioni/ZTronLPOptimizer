
extension PresolveMILPTests {
    /// Written after the stop as well: what the fingerprints of
    /// `ProbingTests.aRunWithoutProbingIsWhatItWasBeforeTheGroup` (420 models, four runs)
    /// and `CliqueTableTests.theRestOfAResultIsWhatItWasBeforeTheGroup` (320 models, five
    /// runs) pinned. Both hash everything a result shows, and both have runs in mode
    /// `.reduceMILP` under `Rules.milp`. Computed here as they compute them, with the
    /// member `.doubletonEquations` left out of every run's rules, they are the two
    /// numbers of before: nothing but the rule moved them. Counted: on how many of the
    /// models of the first one the rule fires under `Rules.milp`.
    @Test func withoutTheDoubletonMemberTheFingerprintsOfTheProbingGroupsAreTheOnesOfBefore() {
        let left: Rules = [.integerRows, .doubletonEquations]
        let probingRuns: [(String, Presolve.Mode, Rules)] = [
            ("reduceMILP/milp", .reduceMILP, .milp), ("reduceMILP/all", .reduceMILP, .all),
            ("full/milp", .full, .milp), ("boundsOnly/milp", .boundsOnly, .milp),
        ]
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        var lines = 0
        var models = 0
        var firedOn = 0
        for (name, lp) in ReviewMPR01Support.fingerprintFamilies(lps: 40, mixed: 300) {
            for (label, mode, rules) in probingRuns {
                let pre = Presolve.run(lp, mode: mode, options: .init(rules: rules.subtracting(left)))
                ReviewMPR01Support.mix("\(name)\t\(label)\t\(ProbingTests.whole(pre))\n", into: &hash)
                lines += 1
            }
            models += 1
            let with = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: Rules.milp.subtracting(.integerRows)))
            if with.statistics.fired(.doubletonEquations) > 0 { firedOn += 1 }
        }
        #expect(lines == 1680)
        #expect(hash == 1_706_415_927_732_343_413, "ProbingTests' fingerprint without the member: \(hash)")

        var cliqueModels: [(String, CompiledLP)] = []
        for seed in 0..<UInt64(200) { cliqueModels.append(("binary \(seed)", CliqueTableTests.binaryModel(seed))) }
        cliqueModels += ReviewMPR01Support.fingerprintFamilies(lps: 10, mixed: 60)
        var cliqueHash: UInt64 = 0xcbf2_9ce4_8422_2325
        var cliqueLines = 0
        for (name, lp) in cliqueModels {
            for (label, mode, rules) in CliqueTableTests.runs {
                let pre = Presolve.run(lp, mode: mode, options: .init(rules: rules.subtracting(left)))
                ReviewMPR01Support.mix("\(name)\t\(label)\t\(ProbingTests.whole(pre))\n", into: &cliqueHash)
                cliqueLines += 1
            }
        }
        #expect(cliqueLines == 1600)
        #expect(cliqueHash == 10_678_624_405_203_931_432, "CliqueTableTests' fingerprint without the member: \(cliqueHash)")
        print(
            "MPR-03.6 (after the stop) the fingerprints of the probing groups without the member: \(hash) and"
                + " \(cliqueHash); with it the rule fires on \(firedOn) of the \(models) models of the first")
        #expect(firedOn > 0)
    }
}
