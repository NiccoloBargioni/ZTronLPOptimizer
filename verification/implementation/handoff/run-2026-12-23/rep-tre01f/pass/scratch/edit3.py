import pathlib
P = pathlib.Path("/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg")
p = P / "Sources/ZTronLPBranchAndBound/BranchAndBound.swift"; t = p.read_text(encoding="utf-8")
def sub(old, new):
    global t
    assert t.count(old) == 1, (t.count(old), old[:80]); t = t.replace(old, new)
sub("""        // What the tree proves is of the points that meet the sides as the search reads them: a node
        // LP without a point is closed""", """        // What the answer says without the two second searches below.
        let (first, said) = (status, warnings)
        // What the tree proves is of the points that meet the sides as the search reads them: a node
        // LP without a point is closed""")
sub("            if status == .optimal ? isAdmitted && isOpen : !isAdmitted && summary.closeReason == .complete {\n",
    "            if first == .optimal, isAdmitted ? isOpen : status != .optimal {\n")
sub("""                    warnings.append(Self.admittedPointWarning(problem.objective(at: held)))
                    if second.status != .optimal { warnings.append(Self.openPartWarning) }
""", """                    warnings = said + (Knob.note ? warnings.suffix(2) : []) + [Self.admittedPointWarning(problem.objective(at: held))]
                    if second.status != .optimal { warnings.append(Self.openPartWarning) }
""")
p.write_text(t, encoding="utf-8")
q = P / "Tests/ZTronLPBranchAndBoundTests/ZZProbeF1.swift"; t = q.read_text(encoding="utf-8")
sub("""    /// TRE01_WIT = a file of lines""", """    /// TRE01_RULES = names of models of TRE01_IN: the integer ends that the root presolve moves further than the same presolve
    /// of the problem with its sides as the rule for incumbents reads them, with rules taken out one at a time and alone.
    @Test func rules() async throws {
        let environment = ProcessInfo.processInfo.environment
        guard let input = environment["TRE01_IN"], let names = environment["TRE01_RULES"] else { return }
        typealias Rules = Presolve.Options.Rules
        let one: [(String, Rules)] = [
            ("singletonRows", .singletonRows), ("integerRounding", .integerRounding), ("redundantRows", .redundantRows),
            ("forcingRows", .forcingRows), ("dominatedColumns", .dominatedColumns), ("boundTightening", .boundTightening),
            ("integerRows", .integerRows), ("coefficientTightening", .coefficientTightening), ("duplicateRows", .duplicateRows),
        ]
        for (name, lp) in ZZF1Probe.models(in: try String(contentsOfFile: input, encoding: .utf8)) where names.split(separator: ",").contains(Substring(name)) {
            let wide = lp.withSidesAsAdmitted(feasibility: 1e-7)
            func ends(_ rules: Rules) -> String {
                func run(_ p: CompiledLP) -> CompiledLP {
                    Presolve.run(p, tolerances: .default, mode: .boundsOnly, options: .init(rules: rules, boundTighteningTolerance: .column)).reduced
                }
                let (a, b) = (run(lp), run(wide))
                let lost = lp.integerColumns.map(Int.init).filter { b.xl[$0] < a.xl[$0] || b.xu[$0] > a.xu[$0] }
                return lost.isEmpty ? "none" : lost.map { "x\\($0) [\\(a.xl[$0]), \\(a.xu[$0])] against [\\(b.xl[$0]), \\(b.xu[$0])]" }.joined(separator: ", ")
            }
            print("RULES \\(name) all: \\(ends(.all))")
            for (word, rule) in one {
                print("RULES \\(name) without \\(word): \\(ends(Rules.all.subtracting(rule)))")
                print("RULES \\(name) \\(word) with integerRounding alone: \\(ends([rule, .integerRounding]))")
            }
        }
    }

    /// TRE01_CORPUS = a folder of MPS files: for each, the time of the reading's own work beside the root presolve's and the root LP's, and
    /// the search with a node limit by both engines.
    @Test func corpus() async throws {
        let environment = ProcessInfo.processInfo.environment
        guard let folder = environment["TRE01_CORPUS"], let output = environment["TRE01_OUT"] else { return }
        let clock = ContinuousClock()
        var out = ""
        for file in try FileManager.default.contentsOfDirectory(atPath: folder).sorted() where file.hasSuffix(".mps") {
            let lp = try MPSFormat.read(contentsOf: URL(fileURLWithPath: folder + "/" + file)).compiled()
            let strategy = BranchAndBound(engine: Simplex(.primal), nodeLimit: Int(environment["TRE01_NODES"] ?? "") ?? 500, deterministic: true)
            var pre: Presolve?
            let presolving = clock.measure { pre = strategy.rootPresolve(lp, tolerances: .default) }
            let reading = clock.measure { _ = strategy.reading(of: lp, searched: pre!.reduced) }
            for (name, engine) in [("primal", Simplex(.primal)), ("dual", Simplex(.dual))] {
                let own = BranchAndBound(engine: engine, nodeLimit: strategy.nodeLimit, deterministic: true)
                let answer = try await own.solve(lp, context: SolveContext(timeLimit: 60, threads: 1))
                out += "\\(file)\\t\\(name)\\t\\(ZZF1Probe.status(answer.status))\\t\\(answer.objectiveValue.map { "\\($0)" } ?? "-")\\t\\(answer.bound.map { "\\($0)" } ?? "-")\\t\\(answer.nodesProcessed)\\t\\(answer.lpIterations)\\tseconds \\(answer.seconds)\\tpresolve \\(presolving)\\treading \\(reading)\\t\\(answer.warnings.filter { $0.contains("NARROW") || $0.contains("SECOND") })\\n"
            }
        }
        try out.write(toFile: output, atomically: true, encoding: .utf8)
    }

    /// TRE01_WIT = a file of lines""")
q.write_text(t, encoding="utf-8")
