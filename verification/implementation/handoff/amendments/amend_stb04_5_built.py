"""Row STB-04.5 of SPECIFICATION-v0.2.md, NOTES.md and the journal: what was built (2026-12-08).
Exact replacements and appended text; nothing is written unless each anchor is found once and
the notes do not hold the section yet."""
import datetime, json, pathlib, sys

ROOT = pathlib.Path(__file__).resolve().parents[4]
SPEC = ROOT / "SPECIFICATION-v0.2.md"
NOTES = ROOT / "verification/implementation/NOTES.md"
JOURNAL = ROOT / "verification/implementation/STEPS.jsonl"

WHAT_OLD = "`addProduct(_:_:)` and `value`. | `errorFreeSums`"
WHAT_BUILT = (
    " Built: the three are `package`, in `ZTronLPNumerics` (the row names no access level; `package` is what STB-04.6 "
    "and the tests need, so Appendix A has no entry; the other reading is `public` with an entry there). `twoSum` is "
    "Knuth's, six operations and no branch on the sizes. `CompensatedSum` is the Sum2 and Dot2 of Ogita, Rump and "
    "Oishi: `high`, the running sum as a plain loop has it; `low`, the plain sum of what each addition and each "
    "product rounded away; `value` is the two together. It is `Sendable` and its two parts are private. It is not "
    "exact in general: what the additions of `low` round away is lost. Where exactness ends, each with its test: "
    "`twoProduct`'s error is exact for a product that is finite and at least 2^-968 in magnitude, or with a factor of "
    "zero, and below that it is the amount rounded, zero included; `twoSum`'s error is not a number for a sum that is "
    "not finite, and for a finite sum at the very top of the range (−3·2^970 and the largest double, in that order; "
    "exact in the other order); a `CompensatedSum` that met a term that is not finite, or a sum or product that "
    "overflows, has a `value` that is not a number, where a plain loop has an infinity. Not replaced: the private "
    "`CompensatedSum` of `FarkasCertificate.swift` (the same sum) and the `NeumaierSum` of `DualBound.swift`."
)
TEST_OLD = "where a plain loop gives 0. | Fable 5.2 · xhigh"
TEST_BUILT = (
    " Built: `DoubleDoubleTests`, 9 tests, written first. Against a compile stub that keeps nothing of the rounding "
    "18 expectations fail in 8 of them (`handoff/redgreen-stb04/stb04.5-red.txt`; `anEmptySumIsZero` passes there), "
    "on the step 9 of 9 pass (`stb04.5-green.txt`); `ZTronLPNumericsTests` 97 tests in 10 suites pass "
    "(`stb04.5-numerics-target.txt`). Beside the row's test: `twoSum` and `twoProduct` each on 2,000 pairs of whole "
    "numbers, compared in `Int` (the tests ask that at least 200 of the additions and 100 of the products round; the "
    "same code run as a script before the step counted 361 and 145); a sum of products of which one rounds; and one "
    "test for each sentence on where exactness ends (`belowTheFloorAProductLosesWhatItRoundsAway`, "
    "`whatTheLowPartRoundsAwayIsLost`, `whatIsNotFiniteIsNotANumber`, `atTheTopOfTheRangeAFiniteSumCanHaveNoError`). "
    "81 s in the journal. Closed with `--no-build`: the build with warnings as errors was not run (the two recorded "
    "builds show no warning); no mutation. No Lean: the step has no claim over the rationals; its claims are about "
    "doubles and are tested on whole numbers."
)

SECTION = "## Error-free sums and products (STB-04.5) — for STB-04.6 to 04.8"
NOTES_TEXT = f"""
{SECTION}

- **Built** (81 s in the journal, tests first; asked for by the owner by id):
  `Sources/ZTronLPNumerics/DoubleDouble.swift`, all three `package`:
  `twoSum(_:_:) -> (sum:, error:)`, `twoProduct(_:_:) -> (product:, error:)`, and
  `struct CompensatedSum: Sendable` with `init()`, `add(_:)`, `addProduct(_:_:)`, `value`.
  A file that imports `ZTronLPNumerics` writes `var r = CompensatedSum()`, `r.addProduct(a, x)`
  per term, `r.value`. The private `CompensatedSum` of `FarkasCertificate.swift` is the same
  sum under `add(_:times:)` and is not replaced; `DualBound.swift` keeps its `NeumaierSum`.
- **Traps for STB-04.6 and 04.7:**
  - A term that is not finite, or a sum or product that overflows, leaves `value` not a
    number, where a plain loop has an infinity. A residual read through `max`, or compared with
    `<`, passes a NaN over: `‖r‖∞` and "falls by a factor of 4" must say what they do with it.
  - `value` is not exact: `low` is a plain sum. On a row whose terms cancel to the last digit
    it is the sum as if in about twice the precision (Ogita, Rump and Oishi; their bound is
    cited, not tested here), not the rounding of the exact sum.
  - Nothing is `@inlinable`: from `ZTronLPSimplex` each term is a call into another module.
    Not measured.
  - `twoSum` at the very top of the range has a finite sum and an error that is not a number
    (−3·2^970 and the largest double, in that order). No solver number is near it; it is a
    test because the file says where exactness ends.
- **Tests** (`Tests/ZTronLPNumericsTests/DoubleDoubleTests.swift`, new, 9): the row's
  `errorFreeSums`; `twoSum` and `twoProduct` on 2,000 pairs of whole numbers each, compared in
  `Int`; `aSumOfProductsKeepsWhatEachProductRoundedAway`; `anEmptySumIsZero`; four tests of
  where exactness ends.
- **Shown by no test:** no mutation was run. Never red, because they pass against the stub:
  `anEmptySumIsZero`, the lines on the plain loops, the rounded sums and products themselves,
  `below.error == 0`, the two counts, the line that adds the terms in cancelling pairs.
- Runs (`handoff/redgreen-stb04/`): `stb04.5-red.txt` (18 expectations in 8 tests),
  `stb04.5-green.txt` (9 of 9), `stb04.5-numerics-target.txt` (97 tests in 10 suites pass).
  Before the step, in the scratchpad only: the tests and the file compiled together as a
  script, 38 checks, none failing. That run is what showed the sentence first drafted for
  `twoSum` ("exact whenever the sum is finite") to be false at the top of the range.
- Not run: the build with warnings as errors, any mutation. `Scripts/lint.sh` fails as before
  the step, on `UnscaledResolveTests.swift` (rules C3 and C6), and names neither new file.
  No Lean: no claim over the rationals.
- **The row's review (Opus 5.5 · high, this step) is owed**: `step.py start STB-04.6` will
  refuse until it is recorded.
"""

NOTE = (
    "Asked for by the owner by id (2026-12-08, 'From Specification-v0.2, implement STB-04.5'). Built by this "
    "session, Fable 5.2, no agent; no other session was working in the checkout (list_sessions). Before start, "
    "nothing in the checkout: the tests and the file were drafted in the scratchpad and compiled together as a "
    "script (38 checks, none failing; it showed the sentence first drafted for twoSum, 'exact whenever the sum is "
    "finite', to be false at the top of the range). Tests first: DoubleDoubleTests (Tests/ZTronLPNumericsTests, new, "
    "9 tests). Red against a compile stub that keeps nothing of the rounding: 18 expectations in 8 tests "
    "(handoff/redgreen-stb04/stb04.5-red.txt). Source: Sources/ZTronLPNumerics/DoubleDouble.swift (new): twoSum, "
    "twoProduct, struct CompensatedSum, all package (the row names no access level; no Appendix A entry). Green: 9 "
    "of 9 (stb04.5-green.txt); ZTronLPNumericsTests 97 tests in 10 suites pass (stb04.5-numerics-target.txt). Closed "
    "with --no-build: the build with warnings as errors was not run. Scripts/lint.sh fails as before the step "
    "(UnscaledResolveTests.swift, rules C3 and C6) and names neither new file. No mutation. No Lean: no claim over "
    "the rationals. The row's Built text and NOTES.md written after done "
    "(handoff/amendments/amend_stb04_5_built.py). The row's review (Opus 5.5 high, this step) is owed and was not "
    "started: put to the owner."
)

spec = SPEC.read_text()
notes = NOTES.read_text()
for old in (WHAT_OLD, TEST_OLD):
    if spec.count(old) != 1:
        sys.exit(f"{spec.count(old)} matches, nothing written: {old[:60]}")
if SECTION in notes:
    sys.exit("the notes already hold the section, nothing written")
for built in (WHAT_BUILT, TEST_BUILT):
    if "|" in built:
        sys.exit("a cell text holds a column separator, nothing written")
head, tail = WHAT_OLD.split(" | ", 1)
spec = spec.replace(WHAT_OLD, head + WHAT_BUILT + " | " + tail)
cell, rest = TEST_OLD.split(" | ", 1)
spec = spec.replace(TEST_OLD, cell + TEST_BUILT + " | " + rest)
SPEC.write_text(spec)
NOTES.write_text(notes.rstrip("\n") + "\n" + NOTES_TEXT)
stamp = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
with JOURNAL.open("a") as journal:
    journal.write(json.dumps({"step": "STB-04.5", "event": "note", "time": stamp, "text": NOTE},
                             ensure_ascii=False) + "\n")
print("row STB-04.5, NOTES.md and the journal amended")
