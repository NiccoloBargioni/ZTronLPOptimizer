"""STB-04.7: the residual refinement loop in SimplexEngine.refine.

usage: python3 -I stb04_7_edit.py <package root> <check|stub|final|tests>

check  counts every anchor, writes nothing
stub   the constant and a refineResidual() that does nothing, not called from refine
final  the step: the loop, its three calls in refine, refine's doc comment
tests  appends the step's tests to RefinementTests.swift
"""
import pathlib
import sys

root = pathlib.Path(sys.argv[1])
mode = sys.argv[2]
here = pathlib.Path(__file__).resolve().parent
driver = root / "Sources/ZTronLPSimplex/SimplexEngine+Driver.swift"
tests = root / "Tests/ZTronLPSimplexTests/RefinementTests.swift"

ANCHOR_FUNCTION = """        factor.ftran(&work)
        for k in 0..<m { x[Int(head[k])] += work[k] }
        return norm
    }

"""

CONSTANT = """    /// The most calls of `residualCorrection` on one answer: the passes of specification v0.2
    /// §4.3 (§4.9).
    static var residualRefinementPasses: Int { 3 }

"""

LOOP_DOC = """    /// Refines the basic values of the answer `refine` is about to leave (specification v0.2
    /// §4.3): `residualCorrection` is called while the residual it returns falls by a factor
    /// of at least 4 from one call to the next, and at most `residualRefinementPasses` times.
    ///
    /// A call returns ‖r‖∞ as it was before its own correction, so what a correction left is
    /// known only from the next call. The first call corrects; unless its residual was not
    /// finite, a second one follows; a third follows when the second returned at most a
    /// quarter of what the first returned. Every call that is made corrects: the correction
    /// of the last call is applied and is not measured, also when the correction before it
    /// left more than it found (`verification/lean/ResidualRefinementLoop.lean`).
    ///
    /// Without a factorization of the current basis (`hasFactor`) no call would correct
    /// anything, and none is made.
"""

LOOP_FINAL = LOOP_DOC + """    mutating func refineResidual() {
        guard hasFactor else { return }
        var previous = Double.infinity
        for _ in 0..<Self.residualRefinementPasses {
            let residual = residualCorrection()
            // A residual that is not finite was not corrected. A quarter of infinity is
            // infinity: the first residual is compared with nothing.
            guard residual.isFinite, residual <= previous / 4 else { break }
            previous = residual
        }
    }

"""

LOOP_STUB = LOOP_DOC + """    mutating func refineResidual() {}

"""

DOC_OLD = """    /// leaves without an optimal basis (or cannot start, rounding being at the level of the
    /// tolerances).
    mutating func refine(gate: inout WorkGate) async throws {
"""

DOC_NEW = """    /// leaves without an optimal basis (or cannot start, rounding being at the level of the
    /// tolerances).
    ///
    /// Last, where the answer that stands is the vertex of a basis whose factorization the
    /// engine holds — the basis the pass started from, when it is optimal at the tighter
    /// tolerances, when rounding leaves nothing to refine, or when the pass gave up; the basis
    /// it pivoted to, when the pass was accepted — the basic values are refined by
    /// `refineResidual`, before the run measures the answer. An answer that stands on the
    /// method's own iterates (`standOnUpdatedAnswer`) is left as it is, and so is one put back
    /// after a stop signal, for which nothing is factored. A run whose tolerances are already
    /// at `refinedTolerance` leaves at the first line, and nothing is refined.
    mutating func refine(gate: inout WorkGate) async throws {
"""

E2_OLD = """            if let updated, primalInfeasibility().max > 0 || dualInfeasibility() > tol.dualFeasibility {
                reinstate(updated)
                try await standOnUpdatedAnswer(because: Self.vertexNotOptimal)
            }
            await warnIfIllConditioned()
            return
        }
        let entry = tol
"""

E2_NEW = """            if let updated, primalInfeasibility().max > 0 || dualInfeasibility() > tol.dualFeasibility {
                reinstate(updated)
                try await standOnUpdatedAnswer(because: Self.vertexNotOptimal)
            } else {
                refineResidual()
            }
            await warnIfIllConditioned()
            return
        }
        let entry = tol
"""

E3_OLD = """            // Optimal at the tighter tolerances as well: the usual case.
            tol = entry
            await warnIfIllConditioned()
"""

E3_NEW = """            // Optimal at the tighter tolerances as well: the usual case.
            tol = entry
            refineResidual()
            await warnIfIllConditioned()
"""

END_OLD = """            }
        }
        await warnIfIllConditioned()
    }

    /// Why `refine` falls back on the method's own answer although the basis is intact.
"""

END_NEW = """            }
        }
        // The vertex the pass was accepted on, or the one the run returned to.
        refineResidual()
        await warnIfIllConditioned()
    }

    /// Why `refine` falls back on the method's own answer although the basis is intact.
"""

TEST_ANCHOR = """            let start = engine.x.map(\\.bitPattern)
            #expect(engine.residualCorrection() == .infinity)
            #expect(engine.x.map(\\.bitPattern) == start)
        }
    }
}
"""


floor_tests = root / "Tests/ZTronLPSimplexTests/RoundingFloorWarningTests.swift"

# `demonstration_aColumnMayBeReturnedAFewUlpsOutsideItsBound` shows an answer as it is. The
# loop changes that answer: the row is met, and its warning is gone.
DEMONSTRATION = (
    (
        """    /// bound, inside the feasibility tolerance. The record says so: `violation.bounds` is that
    /// excess, and the row, still missed by more than the threshold, has the warning. Whether a
    /// point may be returned outside a column bound at all is the owner's question. (The three
    /// findings noticed with it are failing tests in `LargeTermRowFindingTests`.)
""",
        """    /// bound, inside the feasibility tolerance. The record says so: `violation.bounds` is that
    /// excess. Since STB-04.7 the residual refinement that ends the engine's pass moves x until
    /// the row is met: the row is not missed by more than the threshold and has no warning.
    /// Before that step it was missed by more, and had the warning (the run without the pass
    /// still shows it: `aLargeTermRowIsMetAfterThePass` in `ResidualRefinementTests`). Whether
    /// a point may be returned outside a column bound at all is the owner's question. (The
    /// three findings noticed with it are failing tests in `LargeTermRowFindingTests`.)
""",
    ),
    (
        """            #expect((analysis.violation?.rows ?? 0) > Violation.reportThreshold, "presolve \\(presolve)")
            #expect(Self.roundingWarnings(analysis).count == 1, "presolve \\(presolve): \\(analysis.warnings)")
""",
        """            #expect((analysis.violation?.rows ?? .infinity) <= Violation.reportThreshold, "presolve \\(presolve)")
            #expect(Self.roundingWarnings(analysis).isEmpty, "presolve \\(presolve): \\(analysis.warnings)")
""",
    ),
)


def count(text, old):
    return text.count(old)


source = driver.read_text()
test_text = tests.read_text()
anchors = {
    "function": (source, ANCHOR_FUNCTION),
    "doc": (source, DOC_OLD),
    "E2": (source, E2_OLD),
    "E3": (source, E3_OLD),
    "end": (source, END_OLD),
    "tests end": (test_text, TEST_ANCHOR),
}
bad = False
for name, (text, old) in anchors.items():
    n = count(text, old)
    if mode == "check":
        print(f"{name}: {n}")
    if n != 1:
        bad = True
if mode == "check":
    print("already has refineResidual:", "func refineResidual" in source, "| tests:", "ResidualRefinementTests" in test_text)
    sys.exit(1 if bad else 0)

if mode == "tests":
    assert count(test_text, TEST_ANCHOR) == 1 and test_text.endswith(TEST_ANCHOR), "the test file does not end where expected"
    assert "ResidualRefinementTests" not in test_text
    floor_text = floor_tests.read_text()
    for old, new in DEMONSTRATION:
        assert count(floor_text, old) == 1, old[:60]
        floor_text = floor_text.replace(old, new)
    tests.write_text(test_text + (here / "stb04_7_tests.swift").read_text())
    floor_tests.write_text(floor_text)
    print("tests appended, the demonstration of the large-term row brought up to date")
    sys.exit(0)

assert "func refineResidual" not in source or mode == "final", "already edited"
if mode == "stub":
    assert count(source, ANCHOR_FUNCTION) == 1
    source = source.replace(ANCHOR_FUNCTION, ANCHOR_FUNCTION + CONSTANT + LOOP_STUB)
    driver.write_text(source)
    print("stub written")
elif mode == "final":
    if "func refineResidual" in source:
        assert count(source, LOOP_STUB) == 1, "a stub that is not this script's"
        source = source.replace(LOOP_STUB, LOOP_FINAL)
    else:
        assert count(source, ANCHOR_FUNCTION) == 1
        source = source.replace(ANCHOR_FUNCTION, ANCHOR_FUNCTION + CONSTANT + LOOP_FINAL)
    for old, new in ((DOC_OLD, DOC_NEW), (E2_OLD, E2_NEW), (E3_OLD, E3_NEW), (END_OLD, END_NEW)):
        assert count(source, old) == 1, old[:60]
        source = source.replace(old, new)
    driver.write_text(source)
    print("final written")
else:
    sys.exit("unknown mode")
