# Review of step 1, row DEF-04.1 (reviewer: claude-opus-5-6)

Under review: `Scripts/miplib/check_solution.py` (213 lines, new) and `selftest/m1.mps` (new), kit DEF-04.1.
Critical: none. High: none. Medium: 2. Low: 4. All six findings are also red on kit DEF-04.10.
Tests: `findings/test_review_def04_step1_findings.py` (6, all red) and `…_confirmations.py` (17, all green, on
kits 1 and 10); output of both in `review.log`. Run them as `python3 -I <file>`: with `-I -m unittest <file>`
Python 3.10 leaves the folder off its path and does not find the module.

## Findings

**M1, medium, RAN. A number of more than 4300 digits ends in a traceback and exit 1.** Lines 83 and 204.
`test_aNumberOfMoreThan4300DigitsIsReadOrEndsWithExit2`.
`--dump` on a coefficient `0.` + 5000 digits: `ValueError: Exceeds the limit (4300) for integer string
conversion`, exit 1. The docstring promises exit 2 and one line, and exit 1 means "rejected" from step 5 on.
`verdict.py` is not misled (read: it wants the JSON line, not the code), so no false ✗ follows there. No file of
the sample has such a number.
Smallest repair: `except ValueError` in `number`, raised again as `Unreadable`; or `sys.set_int_max_str_digits(0)`.

**M2, medium, RAN. No self-test notices a reader that loses the sense.** Lines 48, 164-165, 171-172.
`test_aReaderThatLosesTheSenseTurnsASelftestRed`.
Two mutants, `MAX` read as `min` and the word on the `OBJSENSE` line ignored, leave the row's command green, and on
kit 10 also `m2.expected`, `m3.expected` and `selftest-check.sh` (12 of 12). The clause "OBJSENSE (also on one
line)" therefore has no test; `m2.mps` has `OBJSENSE MAX`, but `m2.expected` has no `sense` line. The code is right
today. It matters because `run-panel.py` (step 8, about line 173 of kit 10) takes "better" from the checker's
`sense`: read as `min`, a worse point of a maximization model would replace the stored one. Medium and not high
because none of the sampled files has an OBJSENSE section.
Smallest repair: the line `sense max` in `m2.expected`.

**L1, low, RAN. A comment after two pairs is refused when its first word is a row's name.** Lines 87-93, 176.
`test_aCommentAfterTwoPairsMayStartWithTheNameOfARow`. `x c1 1 c2 2 $r has no entry` with a row `$r`: exit 2.
No name can stand at that position, and the package's doc comment (COLUMNS position 5) says it is a comment.
Smallest repair: ask `is_name` at positions 1 and 3 only.

**L2, low, RAN. A huge exponent is expanded.** Line 83. `test_aHugeExponentIsRefusedAndNotExpanded`.
`1e30000000`: not ended after 60 s of wall time (10 s of CPU on the loaded machine).
Smallest repair: refuse an exponent beyond, say, 4 digits.

**L3, low, RAN. A fixed-layout file whose names hold a blank is refused.** Line 156.
`test_theFixedLayoutIsReadWhereANameHoldsABlank`. The row asks for whitespace-split fields and the docstring and
the author's report say this limit openly; design §13.4 asks for "fixed and free format", and the package falls
back to columns (read, not run). The refusal is never a misreading (confirmed), and no sampled file needs it.
Smallest repair: one sentence in §13.4, or the column fallback.

**L4, low, RAN. The section OBJSECT is refused.** Line 169. `test_theSectionOBJSECTIsRead`. §13.4 asks for "the
sections the package reads"; the package reads OBJSECT (read, not run). Exit 2, never silent; no sampled file has it.
Smallest repair: read it, or name the exception in §13.4.

## The row, clause by clause

| Clause | Result |
|---|---|
| whitespace-split fields | met (blank, tab, also form feed and vertical tab) |
| `*` lines are comments | met (first character only, as in the package) |
| `$` fields are comments | met, except L1; a declared row's name is kept as a name, like the package |
| NAME | met |
| OBJSENSE, also on one line | met; no self-test holds it (M2) |
| ROWS | met; the first N row is the objective, later ones are dropped with their entries |
| COLUMNS with INTORG / INTEND | met |
| ENDATA | met; a file without it is refused |
| `selftest/m1.mps` added | met; every coefficient checked by hand against the text |
| Done when: 3 rows, 4 columns (2 integer), 9 entries | met, RAN: `rows 3`, `columns 4 (2 integer)`, `entries 9`, exit 0 |

Independence: met. Imports are `re`, `sys`, `fractions.Fraction`; no `float`, float literal, `math`, `round(` or
`/`. Values go from text to `Fraction` directly.

## Real files (RAN, `scratch/scan.py`, `scan2.py`)

Each file's part up to RHS (step 1 refuses RHS by design) plus `ENDATA`, through `read_model`, compared with a
second reader written for this review (`str.split` and `Decimal`): rows, types, columns, integer columns, sense,
objective row and every coefficient.
- 10 files of `miplib3`: the same. 196 files of `collection.zip` (of 1065): the same. None refused.
- Met there: markers, zero coefficients, long decimals, two further N rows, one `$` comment
  (neos-5044663-wairoa, line 319,610).
- Not met there: OBJSENSE, tabs, names that are not ASCII, a repeated entry, a column that comes back, `$` names,
  odd field counts. The first three and `$` names are covered by hand-written texts only.
- Cost: 1.55 s of CPU and 46 MB for 500,000 entries (synthetic, `scratch/cost.py`).

## Mutants (RAN; `scratch/mutants.log`, `mut_mine.log`)

18 mutants. The row's own command turns red on 6: `*` lines, `$` in ROWS, `$` in COLUMNS, INTORG, INTEND, the
second pair. It stays green on 12: `$` row names, one-line OBJSENSE, two-line OBJSENSE, MAX as min, no ENDATA,
second entry overwrites, unknown row skipped, column comes back, row twice, last N row as objective, value through
a float, sign lost.
With all self-tests of kit 10, "sign lost" turns red; "second entry" and "unknown row" were not run there (the text
occurs twice); the other 9 still survive. "Value through a float" among them is worth a line to the reviewers of
steps 2 and 4: no self-test holds the exactness itself.
The confirmation tests of this review turn red on all 18.

## Judged, not findings

- `entries` leaves out the objective's coefficients: said in the docstring, and the row's 9 needs it.
- Refused though the package takes them: a repeated entry (the package adds), a column that comes back, a second N
  row of the same name, `MAXIMISE`. All are documented refusals with a line number, none occurs in the sample.
- A column that starts inside the markers and goes on after them is integer, as in the package.

## Not checked

- The files of `collection.zip` outside the sample, among them nearly all of the largest; time and memory on those.
- The package itself was not run; its behaviour is from the doc comments and code of `MPSFormat.swift`.
- RHS, RANGES, BOUNDS and everything after step 1, except the self-tests run on kit 10.
