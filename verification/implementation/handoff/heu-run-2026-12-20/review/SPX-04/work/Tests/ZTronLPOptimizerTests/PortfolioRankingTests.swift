import Testing
import ZTronLPOptimizer

// What a portfolio returns when no strategy concludes: "the best of what came back". The
// strategies here are stand-ins that return a prepared result in an order the test fixes, so
// nothing depends on which engine happens to be faster.

/// A strategy that returns a prepared record: at once, or only after the strategy it follows
/// has returned. It raises `done` as the last thing it does.
private struct Scripted: SolverStrategy {
    let name: String
    let record: SolveRecord
    var follows: StopFlag? = nil
    let done = StopFlag()

    var engineName: String { name }

    func solve(_ problem: CompiledLP, context: SolveContext) async throws -> SolveRecord {
        if let follows {
            let start = Deadline.now
            while !follows.isSet, secondsSince(start) < 20 {
                try? await Task.sleep(nanoseconds: 1_000_000)
            }
            // The other strategy has returned; its result is a few instructions away from the
            // portfolio. Leave it far more time than that to arrive first.
            try? await Task.sleep(nanoseconds: 300_000_000)
        }
        done.set()
        return record
    }
}

private func problem(_ sense: ObjectiveSense) -> CompiledLP {
    CompiledLP(
        a: SparseCSC.fromTriplets(rows: 1, cols: 1, [(row: 0, col: 0, value: 1.0)]), c: [1], sense: sense,
        xl: [0], xu: [100], rl: [0], ru: [100])
}

/// One strategy of a scripted portfolio.
private struct Member {
    let name: String
    let status: SolveStatus
    var objective: Double? = nil
    var bound: Double? = nil
}

/// Runs a portfolio of `members` (in list order) whose results reach it in the order
/// `arrival` (positions in `members`), and returns its analysis. The portfolio has a thread for
/// every strategy, so all of them run at once on any machine.
private func race(_ members: [Member], arrival: [Int], sense: ObjectiveSense = .minimize) async throws -> PortfolioAnalysis {
    precondition(arrival.sorted() == Array(members.indices))
    var strategies = members.map {
        Scripted(name: $0.name, record: SolveRecord(status: $0.status, objectiveValue: $0.objective, bound: $0.bound))
    }
    for k in 1..<arrival.count {
        strategies[arrival[k]].follows = strategies[arrival[k - 1]].done
    }
    var context = SolveContext()
    context.threads = members.count
    return try await Portfolio(strategies).solve(problem(sense), context: context)
}

private let stopped = SolveStatus.feasible(stoppedBy: .timeLimit)

@Suite struct PortfolioRankingTests {
    @Test func theBestIncumbentIsReturnedWhicheverArrivesFirst() async throws {
        // Minimization: 10 arrives first, 5 second. In both list orders.
        let worse = Member(name: "fastWorse", status: stopped, objective: 10, bound: 1)
        let better = Member(name: "slowBetter", status: .feasible(stoppedBy: .nodeLimit), objective: 5, bound: 2)
        let first = try await race([worse, better], arrival: [0, 1])
        let second = try await race([better, worse], arrival: [1, 0])
        // Maximization: 5 arrives first, 10 second.
        let low = Member(name: "fastLow", status: stopped, objective: 5, bound: 30)
        let high = Member(name: "slowHigh", status: stopped, objective: 10, bound: 20)
        let third = try await race([low, high], arrival: [0, 1], sense: .maximize)
        // Three incumbents arriving worst first.
        let three = try await race(
            [
                Member(name: "seven", status: stopped, objective: 7),
                Member(name: "three", status: stopped, objective: 3),
                Member(name: "five", status: stopped, objective: 5),
            ], arrival: [0, 2, 1])
        #expect(first.objectiveValue == 5 && first.winner == "slowBetter", "\(first.winner): \(String(describing: first.objectiveValue))")
        #expect(second.objectiveValue == 5 && second.winner == "slowBetter", "\(second.winner): \(String(describing: second.objectiveValue))")
        #expect(third.objectiveValue == 10 && third.winner == "slowHigh", "\(third.winner): \(String(describing: third.objectiveValue))")
        #expect(three.objectiveValue == 3 && three.winner == "three", "\(three.winner): \(String(describing: three.objectiveValue))")
        // The analysis is the winner's own: its status, its bound; the others keep theirs.
        #expect(first.status == .feasible(stoppedBy: .nodeLimit))
        #expect(first.bound == 2)
        #expect(first.others.map(\.strategy) == ["fastWorse"])
        #expect(first.others.map(\.status) == [stopped])
        #expect(three.others.count == 2)
    }

    @Test func equalIncumbentsGoToTheStrategyListedFirst() async throws {
        let a = Member(name: "listedFirst", status: stopped, objective: 4, bound: 1)
        let b = Member(name: "listedSecond", status: stopped, objective: 4, bound: 3)
        let early = try await race([a, b], arrival: [0, 1])
        #expect(early.winner == "listedFirst")
        let late = try await race([a, b], arrival: [1, 0])
        #expect(late.winner == "listedFirst")
        #expect(late.bound == 1)
    }

    @Test func anIncumbentWithoutAUsableObjectiveLosesToOneThatHasIt() async throws {
        let blank = Member(name: "blank", status: stopped, objective: nil)
        let notANumber = Member(name: "nan", status: stopped, objective: .nan)
        let real = Member(name: "real", status: stopped, objective: 1e9)
        let first = try await race([blank, real], arrival: [0, 1])
        let second = try await race([notANumber, real], arrival: [0, 1], sense: .maximize)
        #expect(first.winner == "real")
        #expect(second.winner == "real")
        // Two of them: the one listed first.
        let third = try await race([blank, notANumber], arrival: [0, 1])
        #expect(third.winner == "blank")
    }

    /// Control: the order of the status classes is what it was, whatever arrives first.
    @Test func statusClassesStillDecideBeforeTheObjective() async throws {
        let failure = Member(name: "failure", status: .numericalFailure("stalled"))
        let nothing = Member(name: "nothing", status: .noSolution(stoppedBy: .timeLimit), bound: 0)
        let undecided = Member(name: "undecided", status: .infeasibleOrUnbounded)
        let incumbent = Member(name: "incumbent", status: stopped, objective: 50)
        let all = try await race([failure, nothing, undecided, incumbent], arrival: [0, 1, 2, 3])
        #expect(all.winner == "incumbent" && all.objectiveValue == 50)
        #expect(all.others.map(\.strategy) == ["failure", "nothing", "undecided"])
        let noIncumbent = try await race([failure, nothing, undecided], arrival: [0, 1, 2])
        #expect(noIncumbent.winner == "undecided" && noIncumbent.status == .infeasibleOrUnbounded)
        let neither = try await race([failure, nothing], arrival: [0, 1])
        #expect(neither.winner == "nothing" && neither.bound == 0)
        let onlyFailure = try await race([failure], arrival: [0])
        #expect(onlyFailure.winner == "failure")
    }

    /// Control: a conclusion ends the race, also against a better-looking incumbent.
    @Test func aConclusionStillWinsOverAnyIncumbent() async throws {
        let proven = Member(name: "proven", status: .optimal, objective: 10, bound: 10)
        let incumbent = Member(name: "incumbent", status: stopped, objective: 5)
        let first = try await race([incumbent, proven], arrival: [0, 1])
        #expect(first.winner == "proven" && first.status == .optimal && first.objectiveValue == 10)
        let second = try await race([proven, incumbent], arrival: [0, 1])
        #expect(second.winner == "proven" && second.status == .optimal)
    }
}

extension PortfolioRankingTests {
    /// Three incumbents, every order in which their results can arrive: one answer.
    @Test func theAnswerDoesNotDependOnTheOrderOfArrival() async throws {
        let members = [
            Member(name: "seven", status: stopped, objective: 7, bound: 1),
            Member(name: "three", status: .feasible(stoppedBy: .nodeLimit), objective: 3, bound: 2),
            Member(name: "alsoThree", status: stopped, objective: 3, bound: 2.5),
        ]
        for arrival in [[0, 1, 2], [0, 2, 1], [1, 0, 2], [1, 2, 0], [2, 0, 1], [2, 1, 0]] {
            let analysis = try await race(members, arrival: arrival)
            #expect(analysis.winner == "three", "arrival \(arrival): \(analysis.winner)")
            #expect(analysis.status == .feasible(stoppedBy: .nodeLimit) && analysis.bound == 2, "arrival \(arrival)")
            #expect(analysis.others.map(\.strategy) == ["seven", "alsoThree"], "arrival \(arrival)")
        }
    }
}
