#if !DEBUG
import Testing
import ZTronLPOptimizer

/// Repair of group DEF-01, finding I: the relaxation of MIPLIB 2017's `supportcase35` is
/// unbounded, and the default dual simplex answered `.optimal` with -76800 (specification v0.2
/// §4.1, §4.2). HiGHS 1.16.1 answers "unbounded" by three methods. The witness below is checked
/// here and was checked in rational arithmetic beside the file: no column and no row stops it by
/// any amount, and its cost is -7.15e-7. A point of the model with the objective -448327.52 is
/// known, so -76800 is no optimum by any tolerance either.
///
/// Release builds only, and skipped without the collection, as `MIPLIB2017StabilityTests` is. Its
/// `supportcase35IsBounded` asserts the wrong answer; these are its twins with the right one.
@Suite(.serialized, .enabled(if: MIPLIB2017Corpus.isAvailable, "the MIPLIB 2017 collection is not at .corpora/miplib2017/collection.zip"))
struct UnboundedRelaxationCorpusTests {
    /// One solve for the tests of this suite.
    static let solved = Task<(lp: CompiledLP, answer: SimplexAnalysis), any Error> {
        guard let lp = try MIPLIB2017Corpus.instance("supportcase35") else { throw CancellationError() }
        var context = SolveContext()
        // Not what the tests are about: 41 s on a machine with little else to do, and more than
        // 120 s have been seen beside other builds.
        context.timeLimit = 600
        let answer = try await Simplex(.dual).solve(lp, context: context)
        print("DEF-01 I supportcase35: \(answer.status), objective \(String(describing: answer.objectiveValue)), \(answer.iterations) iterations, \(answer.seconds) s, warnings \(answer.warnings)")
        return (lp, answer)
    }

    /// The five columns, each moved by 1.
    static let loop = ["x1157", "x4737", "x4757", "x4777", "x11011"]

    @Test func theRelaxationFallsForEverAlongFiveColumns() throws {
        let lp = try #require(try MIPLIB2017Corpus.instance("supportcase35"))
        var ray = [Double](repeating: 0, count: lp.n)
        for name in Self.loop { ray[try #require(lp.names.columns.firstIndex(of: name), "\(name)")] = 1 }
        #expect(lp.rayCheck(ray, tolerance: 0) == nil)
        #expect(lp.rayCheck(ray) == 0, "the rule of §4.1 refuses it for its fall alone")
    }

    @Test func anUnboundedRelaxationIsNotAnsweredOptimal() async throws {
        let (_, answer) = try await Self.solved.value
        #expect(answer.status != .optimal, "objective \(String(describing: answer.objectiveValue))")
        // A run that stops at the limit has answered nothing.
        #expect(answer.status.stopReason == nil, "\(answer.status)")
    }

    @Test func theRelaxationIsAnsweredUnboundedWithARayThatHoldsExactly() async throws {
        let (lp, answer) = try await Self.solved.value
        #expect(answer.status == .unbounded, "\(answer.status)")
        let ray = try #require(answer.primalRay)
        #expect(lp.rayCheck(ray, tolerance: 0) == nil, "\(String(describing: lp.rayCheck(ray, tolerance: 0)))")
        let point = lp.maxViolation(at: try #require(answer.primal))
        #expect(point.bounds <= 1e-6 && point.rows <= 1e-6, "\(point)")
    }

    /// The other two linear engines, which claim nothing themselves: the primal simplex ended
    /// `.optimal` with -76800 within every tolerance, after 14,487 iterations. What they answer
    /// comes from presolve's record of a column that improves for ever.
    @Test(arguments: ["primal simplex", "interior point"])
    func noOtherEngineAnswersAnOptimumEither(_ engine: String) async throws {
        let lp = try #require(try MIPLIB2017Corpus.instance("supportcase35"))
        var context = SolveContext()
        context.timeLimit = 600
        let answer: any SolutionAnalysis
        if engine == "primal simplex" {
            answer = try await Simplex(.primal).solve(lp, context: context)
        } else {
            answer = try await InteriorPoint().solve(lp, context: context)
        }
        print("DEF-01 I supportcase35, \(engine): \(answer.status), \(String(describing: answer.objectiveValue)), \(answer.seconds) s, \(answer.warnings)")
        #expect(answer.status == .unbounded, "\(answer.status), \(String(describing: answer.objectiveValue))")
    }
}
#endif
