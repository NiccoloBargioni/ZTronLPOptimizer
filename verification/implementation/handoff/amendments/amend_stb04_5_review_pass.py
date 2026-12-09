"""Row STB-04.5 of SPECIFICATION-v0.2.md, NOTES.md and the journal: after the row's review, at
the owner's word (2026-12-08, "Yes, do both"): the sentences the review found wrong, corrected,
and what was done for its test gaps. Exact replacements; nothing is written unless each anchor
is found once in its file."""
import datetime, json, pathlib, sys

ROOT = pathlib.Path(__file__).resolve().parents[4]
SPEC = ROOT / "SPECIFICATION-v0.2.md"
NOTES = ROOT / "verification/implementation/NOTES.md"
JOURNAL = ROOT / "verification/implementation/STEPS.jsonl"

SPEC_EDITS = [
    # Finding 6.
    ("`CompensatedSum` is the Sum2 and Dot2 of Ogita, Rump and Oishi: `high`",
     "`CompensatedSum` is the Sum2 of Ogita, Rump and Oishi for sums and, for products, their Dot2 but for the "
     "order in which the two errors of a step reach the low part, so that some results differ in the last digit "
     "and the paper's bound is not this sum's to the letter (corrected after the review, finding 6: this said "
     "\"the Sum2 and Dot2\"): `high`"),
    # Findings 2 and 4.
    ("Where exactness ends, each with its test: `twoProduct`'s error is exact for a product that is finite and at "
     "least 2^-968 in magnitude, or with a factor of zero, and below that it is the amount rounded, zero included;",
     "Where exactness ends, each with its test (the factor of zero had none before the review, finding 2): "
     "`twoProduct`'s error is exact for a product that is finite and at least 2^-968 in magnitude, and with a "
     "factor of zero beside a finite one; the floor is on the safe side, 2^-969 would do and a smaller product "
     "can be exact too, and under 2^-969 the error can be the amount rounded, zero included (corrected after the "
     "review, finding 4: this read as if the floor were where exactness ends);"),
    # Finding 5.
    ("has a `value` that is not a number, where a plain loop has an infinity. Not replaced:",
     "has a `value` that is not a number, where a plain loop has an infinity or no number either, and so has one "
     "that met the pair of `twoSum` above, over finite terms whose plain sum is finite (corrected after the "
     "review, finding 5: this said only \"where a plain loop has an infinity\"). Not replaced:"),
    # What was done after the review.
    ("the count reads the function's own sum, and the row's \"exactly 1\" is compared as doubles. | Fable 5.2 · xhigh",
     "the count reads the function's own sum, and the row's \"exactly 1\" is compared as doubles. After the "
     "review, at the owner's word (2026-12-08, \"Yes, do both\"), by the session, no agent: the sentences of "
     "findings 2 and 4 to 8 corrected in the file, the test file, this row and the notes, with no line of code "
     "changed in `Sources/` (in the test file the two counts now read the numbers, as their comment said); 7 "
     "tests added for findings 1 to 6, so `DoubleDoubleTests` has 16 and `ZTronLPNumericsTests` 104 tests in 10 "
     "suites pass (`stb04.5-review-gaps-run.txt`, `stb04.5-review-gaps-numerics-target.txt`). Mutants M1 to M5, "
     "in a package of the file alone in the scratchpad (`stb04.5-review-mutants.py`, `.tsv`): each passes the "
     "step's nine tests and is killed by the new ones. Recorded as 8 fixed of 8. Left as it is: the same "
     "sentence on Dot2 in `FarkasCertificate.swift`, which is not this step's. | Fable 5.2 · xhigh"),
]

NOTES_EDITS = [
    # Finding 5.
    ("    number, where a plain loop has an infinity. A residual read through `max`, or compared with\n",
     "    number, where a plain loop has an infinity or no number either (a NaN term, the two\n"
     "    infinities together; corrected after the review, finding 5). A residual read through\n"
     "    `max`, or compared with\n"),
    # Finding 6.
    ("    it is the sum as if in about twice the precision (Ogita, Rump and Oishi; their bound is\n"
     "    cited, not tested here), not the rounding of the exact sum.\n",
     "    it is the sum as if in about twice the precision, not the rounding of the exact sum.\n"
     "    That is Ogita, Rump and Oishi's bound for their Sum2, which `add` is; `addProduct` is\n"
     "    their Dot2 but for the order of the two errors of a step, so their bound is cited for\n"
     "    the kind of accuracy and is not this file's to the letter; nothing of it is tested here\n"
     "    (corrected after the review, finding 6).\n"),
    # Finding 5, the finite case.
    ("    (−3·2^970 and the largest double, in that order). No solver number is near it; it is a\n"
     "    test because the file says where exactness ends.\n",
     "    (−3·2^970 and the largest double, in that order), and a `CompensatedSum` that is handed\n"
     "    the two in that order has no number, though the plain sum is finite (added after the\n"
     "    review, finding 5). No solver number is near it; it is a test because the file says\n"
     "    where exactness ends.\n"),
    ("- No review is owed in the group now: STB-04.6 can start.\n",
     """- **After the review of STB-04.5, at the owner's word** (asked "Should I correct the sentences
  and close the three test gaps myself, with no agent (about 10 minutes)?": "Yes, do both").
  By the session, no agent. Recorded as 8 fixed of 8.
  - Sentences: the comments of `DoubleDouble.swift` (the floor, the factor of zero, what a
    plain loop has, the order of Dot2, "double-double"), the header and one count of the test
    file, the row and three traps above (`handoff/amendments/amend_stb04_5_review_pass.py`).
    No line of code changed in `Sources/`: the file differs from `refs/steps/STB-04.5` in
    comment lines only, and the other 101 source files equal it. In the test file the two
    counts now read `a + b` and `a * b`, as their comment said, where they read the
    function's own sum and product.
  - Tests, 7 new, green (`DoubleDoubleTests` has 16): `aNegativeRoundingErrorKeepsItsSign`
    (finding 1), `aFactorOfZeroLeavesNothingOut` (2), `belowTheFloorTheErrorIsTheAmountRounded`
    (3), `theFloorIsOnTheSafeSide` (4), `aSumCanBeNoNumberWhereAPlainLoopHasOne` and
    `whereAPlainLoopHasNoNumberTheSumHasNoneEither` (5),
    `theSumOfProductsIsNotThePapersDot2ToTheLetter` (6: the paper's order written out in the
    test, on the reviewer's three products; the two results are one last digit apart).
  - Mutants M1 to M5 (`handoff/redgreen-stb04/stb04.5-review-mutants.py`, `.tsv`): the sign of
    an addition's error lost, the sign of a product's error lost, an error of 1 for a factor
    of zero, an error of 0 below the floor, the paper's order. Each passes the step's nine
    tests and is killed by the new ones. Run in a package made of the file alone in the
    scratchpad (the file imports nothing): about 4 s a mutant, nothing mutated in the checkout.
  - Runs: `stb04.5-review-gaps-run.txt` (16 of 16), `stb04.5-review-gaps-numerics-target.txt`
    (104 tests in 10 suites pass). Not run: the build with warnings as errors, the other
    targets (no line of code changed).
  - **Left as it is:** `FarkasCertificate.swift:28` says of its own private sum, the same one,
    "Sum2 and Dot2"; it is not this step's file. Not taken up: the reviewer's proposal to
    match the paper's order (M5 is that order; it passes the step's nine tests).
- No review is owed in the group now: STB-04.6 can start.
"""),
]

NOTE = (
    "After the review, at the owner's word (2026-12-08, asked 'Should I correct the sentences and close the three "
    "test gaps myself, with no agent (about 10 minutes)?': 'Yes, do both'). By this session, no agent. Sentences "
    "of findings 2 and 4 to 8 corrected in DoubleDouble.swift (comment lines only: the file's code lines equal "
    "refs/steps/STB-04.5, the other 101 source files equal it), in the test file (header; the two counts now read "
    "a + b and a * b, as their comment said), in the row and in three traps of NOTES.md "
    "(handoff/amendments/amend_stb04_5_review_pass.py). Seven tests added, green, DoubleDoubleTests now 16: "
    "aNegativeRoundingErrorKeepsItsSign (1), aFactorOfZeroLeavesNothingOut (2), "
    "belowTheFloorTheErrorIsTheAmountRounded (3), theFloorIsOnTheSafeSide (4), "
    "aSumCanBeNoNumberWhereAPlainLoopHasOne and whereAPlainLoopHasNoNumberTheSumHasNoneEither (5), "
    "theSumOfProductsIsNotThePapersDot2ToTheLetter (6). Mutants M1 to M5 in a package of the file alone in the "
    "scratchpad (handoff/redgreen-stb04/stb04.5-review-mutants.py, .tsv): each passes the step's nine tests and is "
    "killed by the new ones. Runs: stb04.5-review-gaps-run.txt (16 of 16), "
    "stb04.5-review-gaps-numerics-target.txt (104 tests in 10 suites pass). Not run: the build with warnings as "
    "errors, the other targets. Left as it is: the same sentence on Dot2 in FarkasCertificate.swift:28, not this "
    "step's file; the reviewer's proposal to match the paper's order. Recorded as 8 fixed of 8."
)


def apply(path, edits):
    text = path.read_text()
    for old, _ in edits:
        if text.count(old) != 1:
            sys.exit(f"{text.count(old)} matches in {path.name}, nothing written: {old[:70]}")
    for old, new in edits:
        text = text.replace(old, new)
    return text


for _, new in SPEC_EDITS:
    if new.count("|") != (1 if new.endswith("| Fable 5.2 · xhigh") else 0):
        sys.exit("a cell text holds a column separator, nothing written")
spec, notes = apply(SPEC, SPEC_EDITS), apply(NOTES, NOTES_EDITS)
SPEC.write_text(spec)
NOTES.write_text(notes)
stamp = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
with JOURNAL.open("a") as journal:
    journal.write(json.dumps({"step": "STB-04.5", "event": "note", "time": stamp, "text": NOTE},
                             ensure_ascii=False) + "\n")
print("row STB-04.5, NOTES.md and the journal amended after the review")
