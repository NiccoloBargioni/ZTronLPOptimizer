// MARK: - Findings

/// One failing test a finding of the review of group SPX-01 that has no test yet: both are
/// about what two tests of step 7 read. The findings of the six step reviews and of the
/// author keep their own tests (`report.md` lists them).
///
/// The code is right in both; the finding is the test. So neither test here can show the
/// defect on the engine, and neither turns green when the author's test is repaired: each
/// shows, on a stand-in, that what the author's test reads is the same with the thing it
/// names broken. They are the attempt at a red test; the tests that fail under the mutants
/// are in `ReviewSPX01GroupConfirmationTests`. Take a test out when the author's test reads
/// more (a count of the allocator's requests; a digest of what the kernel is handed).
@Suite(.serialized) struct ReviewSPX01GroupFindingTests {
    /// Medium. `DualLoopTests.thePrimalBreakpointBufferIsReused` reads the capacity of
    /// `primalBreakpoints` after 100 iterations, at the end and after a second run, and asks
    /// that it is at least two a row and the same. A buffer that is released and reserved
    /// again at every ratio test has that capacity each time: with the primal loop doing so
    /// (mutant M1, plant 5) the test passes, as do the netlib pin and the whole of
    /// `DualLoopTests`, and the loop asks the allocator for an array at every ratio test of
    /// phase 1 (`ReviewSPX01GroupConfirmationTests.anIterationOfThePrimalLoopAsksForNoArray`
    /// fails there). Here: what the test reads, on a buffer kept and on one made anew.
    @Test func whatTheBreakpointTestReadsTellsABufferThatIsKeptFromOneMadeAnewAtEveryRatioTest() async throws {
        let m = 444  // degen2
        var kept: [PrimalBreakpoint] = []
        kept.reserveCapacity(2 * m)
        kept.removeAll(keepingCapacity: true)
        let readOnTheKeptBuffer = kept.capacity
        // What a loop that does not keep its buffer does at each ratio test.
        var anew: [PrimalBreakpoint] = []
        anew.reserveCapacity(2 * m)
        let readOnTheNewBuffer = anew.capacity
        #expect(
            readOnTheNewBuffer != readOnTheKeptBuffer || readOnTheNewBuffer < 2 * m,
            "capacity \(readOnTheKeptBuffer) on the kept buffer, \(readOnTheNewBuffer) on one made anew: the test passes on both")
    }

    /// Medium. `DualLoopTests.theKernelScanFillsTheEnginesBuffers` ("filled in place at each
    /// scan") reads the sizes of the three scan arrays after a run on share2b and the run's
    /// objective. It passes with the three arrays made anew at every scan (plant 6), with the
    /// eligibility codes written for the nonbasic columns only, so that a column that entered
    /// the basis keeps the code it had (plant 2), and with the costs of phase 2 handed over in
    /// phase 1 (plant 3): the engine looks at every candidate again, so the answer stands,
    /// and the sizes are n in all three. No test of the step reads what the arrays hold
    /// (`theCandidateKernelIsHandedWhatItWasHandedBeforeTheGroup` does, and fails under plants
    /// 2 and 3). Here: what the test reads, on arrays written in place and on arrays made anew
    /// with a stale code in them.
    @Test func whatTheKernelScanTestReadsTellsArraysWrittenInPlaceFromArraysMadeAnewOrLeftStale() async throws {
        let n = 79  // share2b
        var inPlace = [UInt8](repeating: PricingEligibility.none, count: n)
        for j in 0..<n { inPlace[j] = PricingEligibility.increase }
        // Made anew, and the code of column 0, which is basic now, not written.
        var anew = [UInt8](repeating: PricingEligibility.none, count: n)
        for j in 1..<n { anew[j] = PricingEligibility.increase }
        anew[0] = PricingEligibility.decrease
        #expect(inPlace.count != anew.count, "\(inPlace.count) and \(anew.count) entries: the sizes the test reads are the same, and it reads nothing else of the arrays")
    }
}

// MARK: - Confirmations

/// What the review of group SPX-01 found to hold, each as a test that is green on the tree
/// after step 7 and that a mutant of the review turned red (`report.md`, "Mutants").
@Suite(.serialized) struct ReviewSPX01GroupConfirmationTests {
    typealias F = ReviewSPX01GroupFamily
    typealias A = ReviewSPX01GroupAllocations

    static func digest(_ lines: [String]) -> UInt64 {
        var h: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in lines.joined(separator: "\n").utf8 { h = (h ^ UInt64(byte)) &* 0x0000_0100_0000_01b3 }
        return h
    }

    /// Row SPX-01.7, "No pricing or ratio-test change". The primal method on 540 seeded LPs
    /// in nine families (degenerate packing and covering rows, transport, boxes, free
    /// columns, equalities that start in phase 1, wide boxes that flip): a whole scaled run,
    /// six starts from a parent's basis on that engine, an unscaled run and a run with the
    /// defaults of `Simplex(.primal)`. 4,584 runs, 88,029 iterations, 45,287 of them in
    /// phase 1. The digest of status, iterations, phase-1 iterations, factorizations, the
    /// bits of the objective and the point of every run is the one of the sources before the
    /// group (`group/tree-base`, the same file of families run there: 0 of 4,584 lines
    /// differ). The digest of the trace hashes is the one of this tree with the primal loop
    /// of kit 6 put back (mutant M1, its check every 50 iterations and its arrays made anew,
    /// each alone and both: 0 of 540 LPs with a run that differs).
    @Test func thePrimalRunsOfTheFamiliesAreToTheBitThoseBeforeTheGroup() async throws {
        var lines: [String] = [], hashes: [String] = []
        var iterations = 0, phase1 = 0
        for name in F.names {
            for seed in 0..<F.seeds {
                let records = try await F.runs(F.lp(name, seed), .primal, seed: seed) { engine in
                    let hash = engine.pivotTraceHash
                    engine.pivotTraceHash = 0
                    return hash
                }
                for (k, r) in records.enumerated() {
                    lines.append(
                        "\(name) \(seed) \(k) \(r.status) i\(r.iterations) p\(r.phase1) f\(r.factorizations) o\(String(r.objective, radix: 16)) x\(String(r.point, radix: 16))")
                    hashes.append(String(r.hash, radix: 16))
                    iterations += r.iterations
                    phase1 += r.phase1
                }
            }
        }
        print("REVIEW SPX-01 group, primal runs: \(lines.count) runs, \(iterations) iterations, \(phase1) in phase 1, digest 0x\(String(Self.digest(lines), radix: 16)), of the hashes 0x\(String(Self.digest(hashes), radix: 16))")
        #expect(lines.count == 4_584 && iterations == 88_029 && phase1 == 45_287, "\(lines.count) runs, \(iterations) iterations, \(phase1) in phase 1")
        #expect(Self.digest(lines) == 0x5039_28bb_3fce_adfc, "status, counts, objective and point: 0x\(String(Self.digest(lines), radix: 16))")
        #expect(Self.digest(hashes) == 0x27e5_4251_496e_d5df, "the pivots: 0x\(String(Self.digest(hashes), radix: 16))")
    }

    /// The other half of "no pricing change": what a candidate kernel is handed. With an
    /// honest kernel forced, on 36 LPs of six families, the digest of every array of every
    /// scan (costs, duals, weights, eligibility codes) and of the runs they price is the one
    /// of the sources before the group, where the three arrays were made anew at each scan
    /// (`group/tree-base`, the same lines). An entry left from an earlier scan or run would
    /// show here: the codes of the columns that are basic are written at every scan, and the
    /// costs are zeros in phase 1.
    @Test func theCandidateKernelIsHandedWhatItWasHandedBeforeTheGroup() async throws {
        let (lines, scans) = try await ReviewSPX01GroupKernelRuns.lines()
        let digest = ReviewSPX01GroupKernelRuns.digest(lines)
        print("REVIEW SPX-01 group, kernel: \(lines.count) LPs, \(scans) scans, digest 0x\(String(digest, radix: 16))")
        #expect(lines.count == 36 && scans > 5_000, "\(lines.count) LPs, \(scans) scans")
        #expect(digest == 0x3102_4977_6d49_3739, "0x\(String(digest, radix: 16))")
    }

    /// The buffers of step 7 hold nothing a later run reads. A whole run of the primal method
    /// from the all-logical basis on an engine whose run before it was ended in the middle
    /// (an iteration limit at a third and at two thirds of the run, a stop flag raised by the
    /// candidate kernel at its scan in the middle, a dual run ended by its cutoff) is the run
    /// of a new engine: status, iterations, phase-1 iterations, factorizations, the bits of
    /// the objective and of the point, the trace hash. With and without a candidate kernel
    /// (the engine's scan arrays are read only with one).
    @Test func aRunOfThePrimalMethodEndedInTheMiddleLeavesNothingForTheNextRun() async throws {
        var tally = ReviewSPX01GroupState.Tally()
        for family in ["equalities", "wideBoxes", "constructed", "maybeInfeasible", "transport"] {
            try await ReviewSPX01GroupState.coldRunsAfterAnEndedRun(family, seeds: 0..<10, &tally)
        }
        let record: Comment =
            "\(tally.compared) runs after an ended run, \(tally.endedInTheMiddle) of them after one ended in the middle; \(tally.statuses.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }); differing: \(tally.differing.prefix(4))"
        print("REVIEW SPX-01 group, a run after a run: \(record)")
        #expect(tally.differing.isEmpty, record)
        #expect(tally.compared >= 340 && tally.endedInTheMiddle >= 330, record)
        #expect((tally.statuses["cancellation stopped"] ?? 0) >= 45 && (tally.statuses["dual with a cutoff cutoff"] ?? 0) >= 90, record)
    }

    /// The same for an engine that then solves another node: a node from the root's basis
    /// after a node that was ended in the middle (an iteration limit at half of its
    /// iterations, a stop flag at the kernel's scan in the middle, three failing residual
    /// checks, which end the run in a numerical failure) is that node after a node that ran to
    /// its answer. Compared where both engines load the root's basis for the second node.
    @Test func aNodeEndedInTheMiddleLeavesNothingForTheNextNode() async throws {
        var tally = ReviewSPX01GroupState.Tally()
        for family in ["equalities", "wideBoxes", "constructed", "maybeInfeasible", "transport"] {
            try await ReviewSPX01GroupState.nodesAfterAnEndedNode(family, seeds: 0..<10, &tally)
        }
        let record: Comment =
            "\(tally.compared) second nodes, \(tally.endedInTheMiddle) after a node that ended otherwise than the whole one; \(tally.statuses.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }); differing: \(tally.differing.prefix(4))"
        print("REVIEW SPX-01 group, a node after a node: \(record)")
        #expect(tally.differing.isEmpty, record)
        #expect(tally.compared >= 90 && tally.endedInTheMiddle >= 90, record)
        #expect((tally.statuses["failure failure"] ?? 0) >= 30 && (tally.statuses["cancellation stopped"] ?? 0) >= 15, record)
    }

    /// Row SPX-01.7, "every array created inside the iteration loop of the primal method
    /// becomes an engine-owned buffer". Counted with the hook of the system's allocator, on
    /// an LP of 331 rows and 419 columns, as the requests of 256 bytes or more (an array of m
    /// numbers asks for 2,680) that 40 more iterations of one run make, by the frame of the
    /// package that made them: none in phase 1 (60 iterations, each with the long-step ratio
    /// test), none in phase 2, none in either with a candidate kernel scanning (the kernel's
    /// own arrays are the test's, and are not counted). Before the group the same count was
    /// 0.925 an iteration in phase 1 (the breakpoints) and 0.05 in phase 2 (the check every
    /// 50 iterations).
    @Test func anIterationOfThePrimalLoopAsksForNoArray() async throws {
        for (label, covering) in [("phase 1", true), ("phase 2", false)] {
            for kernel in [false, true] {
                var context = SolveContext()
                let scans = ReviewSPX01GroupScans()
                if kernel {
                    context.metal = .forced
                    context.accelerator = ReviewSPX01GroupKernel(scans: scans)
                }
                let r = try await A.perPivot(A.lp(rows: 331, columns: 419, covering: covering), .primal, context: context)
                let own = r.sites.filter { $0.site.symbol != "(not in the package)" }
                let record: Comment =
                    "\(label)\(kernel ? ", kernel (\(scans.scans) scans)" : ""): \(own.map(\.perPivot).reduce(0, +)) requests of 256 bytes or more an iteration from the package over \(r.pivots) iterations (\(r.phase1) of the longer run in phase 1); \(own.prefix(4).map { "\($0.perPivot) of \($0.sizes) at \($0.site.outerSymbol.suffix(60))" })"
                print("REVIEW SPX-01 group, allocations, primal loop, \(record)")
                #expect(own.isEmpty, record)
                #expect(covering ? r.phase1 == 60 : r.phase1 == 0, record)
                #expect(!kernel || scans.scans >= 60, record)
            }
        }
    }

    /// The dual loop after the group, on the same LP: three requests of the bytes of an array
    /// of m numbers an iteration, all three from the update of the dual steepest-edge weights
    /// (`Vec.multiply` twice and `Vec.clip`, `SimplexEngine+Dual.swift` lines 848, 850 and
    /// 852: finding M1 of the review of step 3, open, and as old as the sources before the
    /// group, where the count is the same). This test holds the rest: no other frame of the
    /// package asks for an array.
    @Test func anIterationOfTheDualLoopAsksForNoArrayBesideTheThreeOfItsWeightUpdate() async throws {
        let r = try await A.perPivot(A.lp(rows: 331, columns: 419, covering: true), .dual)
        let own = r.sites.filter { $0.site.symbol != "(not in the package)" }
        let known = own.filter { ($0.site.symbol.contains("3VecO8multiply") || $0.site.symbol.contains("3VecO4clip")) && $0.site.outerSymbol.contains("7runDual") }
        let other = own.filter { !(($0.site.symbol.contains("3VecO8multiply") || $0.site.symbol.contains("3VecO4clip")) && $0.site.outerSymbol.contains("7runDual")) }
        let record: Comment =
            "\(own.map(\.perPivot).reduce(0, +)) requests of 256 bytes or more an iteration over \(r.pivots) iterations, \(known.map(\.perPivot).reduce(0, +)) of them from the weight update; others: \(other.prefix(4).map { "\($0.perPivot) of \($0.sizes) at \($0.site.outerSymbol.suffix(60))" })"
        print("REVIEW SPX-01 group, allocations, dual loop: \(record)")
        #expect(other.isEmpty, record)
        #expect(known.map(\.perPivot).reduce(0, +) <= 3, record)
    }

    /// A second pin, beside the 26 netlib literals of step 2: the sequence of pivots of the
    /// dual method from the all-logical basis on twelve seeded degenerate LPs (packing and
    /// covering rows of ones with costs 1, 2, 3; transport; unit boxes), unscaled, the trace
    /// hash and the iteration count of each. Each of the twelve moves when the order of equal
    /// ratios is the one before SPX-01.1 (a stable sort by the ratio alone, a later candidate
    /// winning the second pass only when strictly larger): with that order put back (mutant
    /// M1, `REVIEW_OLD_ORDER=1`) this test fails on all twelve, and 85 of 300 such sequences
    /// move.
    @Test func theDualSequencesOfTwelveDegenerateLPsArePinned() async throws {
        let pins: [(family: String, seed: Int, hash: UInt64, iterations: Int)] = [
            ("packing", 0, 0x3762_32d3_b1c1_79fb, 18), ("packing", 4, 0x50d9_3c92_ef53_a78b, 19), ("packing", 14, 0x990d_b200_ff83_1039, 17),
            ("cover", 3, 0x6c6d_45ac_49c4_d2f7, 22), ("cover", 6, 0x8cbf_2bb5_52cb_6cab, 24), ("cover", 12, 0xfcd1_d1ba_ad21_6784, 17),
            ("transport", 1, 0xd87e_3082_9338_0af4, 52), ("transport", 2, 0x3fc2_f9e5_9ebb_cbdb, 44), ("transport", 3, 0xe36b_a1e5_3a12_6e70, 46),
            ("unitBoxes", 5, 0x98bd_a125_a895_f5ad, 20), ("unitBoxes", 8, 0x3dd6_eea4_032a_8b2a, 16), ("unitBoxes", 13, 0x2b64_9753_aac1_8118, 16),
        ]
        var gate = WorkGate(deadline: .none)
        var moved: [String] = []
        for pin in pins {
            var engine = F.strategy(.dual, scaling: .none).makeEngine(for: F.lp(pin.family, pin.seed), context: SolveContext())
            let outcome = try await engine.run(method: .dual, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
            if engine.pivotTraceHash != pin.hash || outcome.iterations != pin.iterations {
                moved.append("\(pin.family) \(pin.seed): 0x\(String(engine.pivotTraceHash, radix: 16)) in \(outcome.iterations) iterations")
            }
        }
        #expect(moved.isEmpty, "\(moved.count) of \(pins.count) sequences moved: \(moved)")
    }
}
