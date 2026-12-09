"""STB-04.7, after its review: failing tests for findings 1, 4 and 6, a demonstration for
finding 3, and the sentences of finding 7. No line of code is changed in Sources/.

usage: python3 -I stb04_7_review_edit.py <package root> <check|tests|sentences>
"""
import pathlib
import sys

root = pathlib.Path(sys.argv[1])
mode = sys.argv[2]
here = pathlib.Path(__file__).resolve().parent
driver = root / "Sources/ZTronLPSimplex/SimplexEngine+Driver.swift"
tests = root / "Tests/ZTronLPSimplexTests/RefinementTests.swift"
floor_tests = root / "Tests/ZTronLPSimplexTests/RoundingFloorWarningTests.swift"

DRIVER = (
    # refineResidual: which calls correct.
    (
        """    /// A call returns ‖r‖∞ as it was before its own correction, so what a correction left is
    /// known only from the next call. The first call corrects; unless its residual was not
    /// finite, a second one follows; a third follows when the second returned at most a
    /// quarter of what the first returned. Every call that is made corrects: the correction
    /// of the last call is applied and is not measured, also when the correction before it
    /// left more than it found (`verification/lean/ResidualRefinementLoop.lean`).
""",
        """    /// A call returns ‖r‖∞ as it was before its own correction, so what a correction left is
    /// known only from the next call. A call whose residual is not finite corrects nothing
    /// and ends the loop. Otherwise the first call corrects and a second call follows, and a
    /// third follows when the second returned at most a quarter of what the first returned.
    /// Each call that returns a finite residual corrects, the last one too: what its
    /// correction left is not measured, also when the correction before it left more than it
    /// found (`verification/lean/ResidualRefinementLoop.lean`).
""",
    ),
    # refine: the older sentence, true of the pivots only since the loop.
    (
        """    /// The pass can only replace an optimal answer by a better one. If it ends in anything
    /// but an optimal basis — a limit, a stop signal, a numerical failure, or a verdict of
    /// infeasible or unbounded, which at these tolerances is not to be trusted — the engine
    /// returns to the basis it started from, and that answer stands.
""",
        """    /// The pivots of the pass can only replace an optimal answer by a better one. If it ends
    /// in anything but an optimal basis — a limit, a stop signal, a numerical failure, or a
    /// verdict of infeasible or unbounded, which at these tolerances is not to be trusted —
    /// the engine returns to the basis it started from, and that answer stands. (The residual
    /// refinement that comes last, below, is not held to that: what it leaves is not measured.)
""",
    ),
    # refine: the paragraph of the step.
    (
        """    /// Last, where the answer that stands is the vertex of a basis whose factorization the
    /// engine holds — the basis the pass started from, when it is optimal at the tighter
    /// tolerances, when rounding leaves nothing to refine, or when the pass gave up; the basis
    /// it pivoted to, when the pass was accepted — the basic values are refined by
    /// `refineResidual`, before the run measures the answer. An answer that stands on the
    /// method's own iterates (`standOnUpdatedAnswer`) is left as it is, and so is one put back
    /// after a stop signal, for which nothing is factored. A run whose tolerances are already
    /// at `refinedTolerance` leaves at the first line, and nothing is refined.
""",
        """    /// Last, where the answer that stands is the vertex of a basis that the engine holds a
    /// factorization of — the basis the pass started from, when it is optimal at the tighter
    /// tolerances, when rounding leaves nothing to refine, or when the pass gave up; the basis
    /// it pivoted to, when the pass was accepted — the basic values are refined by
    /// `refineResidual`, before the outcome is made and `Simplex` measures the answer. That
    /// factorization is fresh, except after an accepted pass, where it can carry updates. The
    /// values the refinement moves are not compared with their bounds again. An answer that
    /// stands on the method's own iterates (`standOnUpdatedAnswer`) is left as it is, and so
    /// is one put back after a stop signal, for which nothing is factored. A run whose two
    /// feasibility tolerances are both at `refinedTolerance` or under, or whose problem has no
    /// row, leaves at the first line, and nothing is refined.
""",
    ),
)

TESTS = (
    (
        """    /// floor, or it is not above the unrefined one. Compared as plain numbers the two are the
    /// rounding of different sums there (the first demonstration below has the runs).
""",
        """    /// floor, or it is not above the unrefined one. Under the floor a difference between the
    /// two is rounding: of another vertex where the pass pivoted, of values the loop moved by
    /// units in the last place where it did not (the first demonstration below has the runs).
""",
    ),
    (
        """    /// residual the second call returns is at most a quarter of the one the first returned.
    /// On the vertices of the family, as the runs leave them and moved off the vertex, the
    /// loop leaves the iterates those calls leave, bit for bit; both lengths occur.
""",
        """    /// residual the second call returns is at most a quarter of the one the first returned.
    /// On the vertices of the family, as the runs without the pass leave them and moved off the
    /// vertex, the loop leaves the iterates those calls leave, bit for bit; both lengths occur.
    /// The calls are written out as the step read the row: the test holds the loop to that
    /// reading, not to the count of corrections of §4.3.
""",
    ),
    (
        """    /// `verification/lean/ResidualRefinementLoop.lean`). On the vertices of the family, as the
    /// runs leave them and moved off the vertex, it is no more than the last residual a call
    /// returned.
""",
        """    /// `verification/lean/ResidualRefinementLoop.lean`). On the vertices of the family, as the
    /// runs without the pass leave them and moved off the vertex, it is no more than the last
    /// residual a call returned, to a millionth of it.
""",
    ),
    (
        """    /// The loop, seen in a record. x is in [0, 1], y in [1, 2], and the row is
    /// 1e12·x − 1e12·y ≥ 1e-3: one unit in the last place of x is 2.2e-4 in the row. The run
    /// without the pass returns the row missed by more than 1e-6. With the pass x is moved
    /// until the row is met to 1e-6, and stays within 8 units in the last place of its bound.
""",
        """    /// The loop, seen in a record. x is in [0, 1], y in [1, 2], and the row is
    /// 1e12·x − 1e12·y ≥ 1e-3: one unit in the last place of x is 2.2e-4 in the row, and no
    /// point satisfies the model (it asks x − y ≥ 1e-15 where x ≤ 1 ≤ y). The run without the
    /// pass returns the row missed by more than 1e-6. The run with the pass returns x further
    /// above its bound (5 units in the last place where it was 4, when the step was built),
    /// within 8 of them, and the row met to 1e-6: the row's violation has gone into the
    /// column's. That it is the loop which moves x is seen in the run against the stub
    /// (`handoff/redgreen-stb04/stb04.7-red.txt`): this test compares a run without the pass
    /// with a run with it.
""",
    ),
    (
        """    /// The row's words, on Hilbert LPs of orders 6 to 14: a run with the pass that keeps the
    /// basis of the run without it should report no larger a row violation, the rounding floor
    /// apart. The two runs differ by the loop alone.
""",
        """    /// The row's words, on Hilbert LPs of orders 6 to 14: a run with the pass that keeps the
    /// basis of the run without it should report a row violation that is at most the unrefined
    /// one, or at most the largest rounding floor (the reading of the row's test: a maximum).
    /// The run that fails (order 13, free columns, the dual method) is above the unrefined one
    /// by one unit in the last place, an eighth of the floor: read as "the unrefined one plus
    /// the floor" the words hold (`demonstration_readAsASumTheRowsWordsHoldOnOrders6To14`).
    /// In that run `refine` does not refactor at its entry, so the two runs differ by the loop
    /// alone; in a run where it does they would differ by the recomputed vertex as well.
""",
    ),
)

FLOOR = (
    (
        """    /// excess. Since STB-04.7 the residual refinement that ends the engine's pass moves x until
    /// the row is met: the row is not missed by more than the threshold and has no warning.
    /// Before that step it was missed by more, and had the warning (the run without the pass
    /// still shows it: `aLargeTermRowIsMetAfterThePass` in `ResidualRefinementTests`). Whether
    /// a point may be returned outside a column bound at all is the owner's question. (The
    /// three findings noticed with it are failing tests in `LargeTermRowFindingTests`.)
""",
        """    /// excess. Since STB-04.7 the residual refinement that ends the engine's pass leaves x
    /// further above its bound, where the row is met: the row is not missed by more than the
    /// threshold and has no warning, so that the model, which no point satisfies, is answered
    /// "optimal" with no rounding floor warning. Before that step the row was missed by more,
    /// and had the warning (the run without the pass still shows it:
    /// `aLargeTermRowIsMetAfterThePass` in `ResidualRefinementTests`). Whether a point may be
    /// returned outside a column bound at all is the owner's question. (The three findings
    /// noticed with it are failing tests in `LargeTermRowFindingTests`.)
""",
    ),
)

TEST_END = """            #expect(kept > 0, "no run keeps its basis")
    }
}
"""


def apply(text, pairs, name):
    for old, new in pairs:
        if text.count(old) != 1:
            sys.exit(f"{name}: {text.count(old)} matches, nothing written: {old[:70]!r}")
        text = text.replace(old, new)
    return text


source = driver.read_text()
test_text = tests.read_text()
floor_text = floor_tests.read_text()

if mode == "check":
    for name, text, pairs in (("driver", source, DRIVER), ("tests", test_text, TESTS), ("floor tests", floor_text, FLOOR)):
        for old, _ in pairs:
            print(f"{name}: {text.count(old)}  {old.splitlines()[0].strip()[:60]}")
    print("tests end as expected:", test_text.endswith(TEST_END.replace("            #expect", "        #expect")),
          "| already has the review's tests:", "After the review of STB-04.7" in test_text)
    sys.exit(0)

if mode == "tests":
    assert "After the review of STB-04.7" not in test_text, "already appended"
    assert test_text.rstrip("\n").endswith("}"), "the test file does not end with a closing brace"
    tests.write_text(test_text + (here / "stb04_7_review_tests.swift").read_text())
    print("the review's tests appended")
elif mode == "sentences":
    source = apply(source, DRIVER, "driver")
    test_text = apply(test_text, TESTS, "tests")
    floor_text = apply(floor_text, FLOOR, "floor tests")
    driver.write_text(source)
    tests.write_text(test_text)
    floor_tests.write_text(floor_text)
    print("sentences corrected in three files")
else:
    sys.exit("unknown mode")
