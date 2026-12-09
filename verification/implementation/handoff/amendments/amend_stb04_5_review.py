"""Row STB-04.5 of SPECIFICATION-v0.2.md, NOTES.md and the journal: the row's review (2026-12-08),
recorded with nothing repaired. Exact replacements; nothing is written unless each anchor is
found once."""
import datetime, json, pathlib, sys

ROOT = pathlib.Path(__file__).resolve().parents[4]
SPEC = ROOT / "SPECIFICATION-v0.2.md"
NOTES = ROOT / "verification/implementation/NOTES.md"
JOURNAL = ROOT / "verification/implementation/STEPS.jsonl"

ROW_OLD = "its claims are about doubles and are tested on whole numbers. | Fable 5.2 · xhigh"
ROW_REVIEW = (
    " Review (Opus 5.5 · high, 2026-12-08, `handoff/review-stb04-5/report.md`): 8 findings, none a defect of the "
    "code; recorded as 0 fixed, nothing repaired, no test added. 1 and 3, test gaps, each with a mutant the "
    "reviewer computed in a model and nobody ran: no `CompensatedSum` test meets a negative rounding error "
    "(`low += error.magnitude` passes at either line), and below the floor only a rounded amount of zero is "
    "tested. 2: \"or with a factor of zero\" has no test, so \"each with its test\" is false of it. 4: the floor of "
    "`twoProduct` is sufficient and not necessary (2^-969 would do), \"exactly when\" reads in both directions, and "
    "a factor of zero beside an infinite one gives no number. 5: \"where a plain loop has an infinity\" is false "
    "for a term that is not a number and for the two infinities together, and no sentence says that a "
    "`CompensatedSum` can be not a number over finite terms whose plain sum is finite (−3·2^970, then the largest "
    "double). 6: the sum is not the paper's Dot2 to the letter (it adds the product's error and the sum's error to "
    "`low` one after the other, the paper adds the two together first), so the paper's bound is not literally its "
    "bound. 7 and 8, comments of the test file: the count reads the function's own sum, and the row's \"exactly 1\" "
    "is compared as doubles."
)

NOTES_OLD = (
    "- **The row's review (Opus 5.5 · high, this step) is owed**: `step.py start STB-04.6` will\n"
    "  refuse until it is recorded.\n"
)
NOTES_NEW = """- **The review of STB-04.5** (Opus 5.5 · high, 2026-12-08, `handoff/review-stb04-5/report.md`;
  129k tokens, 14 tool calls, 8.1 minutes, quoted 130k and 5; at the owner's word, "Yes, run
  it"; no other session was running it). 8 findings, none a defect of the code; recorded as
  0 fixed; nothing repaired, no test added. The reviewer ran no Swift: its numbers are from a
  model of the file and the nine tests in Python, in exact fractions, which reproduced the
  counts 361 and 145 and the first failing pairs of the red run.
  - 1 and 3, test gaps, each with a surviving mutant (computed, not run): every rounding
    error that reaches `CompensatedSum` in the tests is positive, zero or not a number, so
    `low += error.magnitude` passes at line 52 and at line 58; below the floor of `twoProduct`
    only a rounded amount of zero is tested, so an error forced to 0 below 2^-968 passes.
  - 2: "or with a factor of zero" has no test; the row's "each with its test" is false of it.
  - 4 to 6, **sentences of the file, the row and the list of traps above**: the floor 2^-968
    is sufficient and not necessary (2^-969 would do; a product of 2^-1000 can be exact),
    "exactly when" reads in both directions, a factor of zero beside an infinite one gives no
    number; "where a plain loop has an infinity" is false for a term that is not a number and
    for the two infinities together; a `CompensatedSum` can be not a number over finite terms
    whose plain sum is finite (−3·2^970, then the largest double; it needs a term of exactly
    the largest magnitude, by the reviewer's argument); the sum is not the paper's Dot2 to the
    letter (the product's error and the sum's error go to `low` one after the other), so the
    bound cited above is the paper's for its own order, not this file's. The same sentence
    stands in `FarkasCertificate.swift:28`, written before this step.
  - 7 and 8, comments of the test file: "Counted on the numbers, not on the function" is
    false (lines 69 and 91 read the function's own sum and product, and `Int(_:)` of a NaN
    would trap); the header's "compared in `Int`" is not true of the row's own test.
  - **For STB-04.6 and 04.7 the reviewer found nothing beyond the traps above** and finding 5.
  - Read again by the session, by reading: all eight hold; the reviewer's counts and its
    example for finding 6 were not recomputed. `Sources/` (102 files) and the test file still
    equal `refs/steps/STB-04.5`.
- No review is owed in the group now: STB-04.6 can start.
"""

NOTE = (
    "The row's review, at the owner's word (2026-12-08, asked 'Should I run the row's review now (one Opus 5.5 "
    "high reviewer on the two new files, about 130k tokens and 5 minutes)?': 'Yes, run it'). No other session was "
    "running it. One Opus 5.5 high agent, read-only, on scratchpad copies of refs/steps/STB-04.5: 129k tokens, 14 "
    "tool calls, 8.1 minutes (quoted 130k and 5). It ran no Swift: a model of the file and the nine tests in "
    "Python, in exact fractions, which reproduced the counts and first failing pairs of the red run. 8 findings, "
    "none a defect of the code: 1 no CompensatedSum test meets a negative rounding error (low += error.magnitude "
    "survives at either line); 2 'or with a factor of zero' has no test; 3 below the floor of twoProduct only a "
    "rounded amount of zero is tested; 4 the floor 2^-968 is sufficient and not necessary, 'exactly when' reads in "
    "both directions, twoProduct(0, infinity) is no number; 5 'where a plain loop has an infinity' is false for a "
    "NaN term and for both infinities, and a CompensatedSum can be NaN over finite terms with a finite plain sum; "
    "6 the sum is not the paper's Dot2 to the letter, so its bound is not literally this file's; 7 and 8 two "
    "comments of the test file. All eight read again by the session and found to hold; the mutants were not run. "
    "Nothing repaired, no test added: Sources (102 files) and the test file equal refs/steps/STB-04.5. Report "
    "saved by the session from the agent's final message: handoff/review-stb04-5/report.md. Row and NOTES.md by "
    "handoff/amendments/amend_stb04_5_review.py. Recorded as 0 fixed; what to do with the findings is put to the "
    "owner."
)

spec = SPEC.read_text()
notes = NOTES.read_text()
if spec.count(ROW_OLD) != 1:
    sys.exit(f"{spec.count(ROW_OLD)} matches in the specification, nothing written")
if notes.count(NOTES_OLD) != 1:
    sys.exit(f"{notes.count(NOTES_OLD)} matches in the notes, nothing written")
if "|" in ROW_REVIEW:
    sys.exit("the cell text holds a column separator, nothing written")
cell, rest = ROW_OLD.split(" | ", 1)
SPEC.write_text(spec.replace(ROW_OLD, cell + ROW_REVIEW + " | " + rest))
NOTES.write_text(notes.replace(NOTES_OLD, NOTES_NEW))
stamp = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
with JOURNAL.open("a") as journal:
    journal.write(json.dumps({"step": "STB-04.5", "event": "note", "time": stamp, "text": NOTE},
                             ensure_ascii=False) + "\n")
print("row STB-04.5, NOTES.md and the journal amended for the review")
