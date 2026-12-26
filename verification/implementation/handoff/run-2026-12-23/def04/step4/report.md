# Review of DEF-04.4 (reader of points, exact evaluation, JSON line, exit codes)

Reviewer: claude-opus-5-6. Python 3.10.12. Lines are those of `kits/DEF-04.4/Scripts/miplib/check_solution.py`.
Outputs of both test files at the states after steps 4, 5 and 10: `review.log`. Everything below is RAN unless it says "read".

**No critical and no high finding.** The arithmetic of the step is right wherever it was tried. 4 medium, 2 low.
All six findings are still red on the kits of step 5 and step 10.

Command of the test files: `python3 -I <file>`. The brief's `python3 -I -m unittest <file>` cannot import a file by
its path (`-I` takes the folder off the path): ModuleNotFoundError.

## Findings
| # | Grade | Where | What | Test (`ReviewDEF04Step4FindingTests`) |
|---|---|---|---|---|
| 1 | medium | `read_point`, `len(fields) == 3 and fields[1] == "objective"` | A `# objective` line that is not exactly three fields is silently a comment. `# objective 99 (best)`, `# objective value 99`, `# objective` on a point of value 3: exit 0, `"reported": null`; with step 5's checker `"accepted": true, "reasons": []`: the wrong 99 is never compared. `# objective nan` is refused (exit 2), so a spoiled header is refused or ignored by its word count. Not critical: the runner writes three fields always, or leaves the line out (read, `writePoint`); a hand-edited or foreign file reaches it. The module's text ("any other line whose first field is `#` is a comment") allows it. | `test_anObjectiveLineThatCannotBeReadIsNotTakenForAComment` |
| 2 | medium | `number`, `decimal` | Python's limit of 4300 digits: `0.111…` (5000 digits), `1e5000`, `1.5e-5000` end in a `ValueError` traceback and exit 1, where the text promises exit 2 with a line; from step 5 on exit 1 means "rejected". Also from the model: right-hand side `-1e5000` (`scratch/edge.log`). 4299 digits and every double (1.797e308, 4.94e-324) are right. | `test_aVeryLongDecimalEndsInTheJSONLineOrInExitTwoWithALine` |
| 3 | medium | `number` (step 1's lines; the point's reader makes them reachable) | `x 1e999999999` or `1e-999999999`: no end within 20 s; the power of ten is computed in full. In a panel run it would last until step 7's limit of 900 s (read). | `test_aHugeExponentEndsTheCheckerInTime` |
| 4 | medium | the row's check, `selftest/m1-good.sol` | A checker whose `excess` is always 0 passes the row's command (all three violations of the only point are 0) and also step 5's `selftest-check.sh` (12 of 12: its acceptance compares by `beyond`, not by `excess`). Nothing kept in the package tests that `bound`, `boundAt`, `row`, `rowAt` are the largest excess. Medium and not high: the verdict takes `reasons`, not these numbers (read, `verdict.py`). | `test_aKeptTestSeesAnExcessThatIsAlwaysZero` |
| 5 | low | `read_point`, `fields[0] == "#"` | The model reader takes a column named `#`; its line `# 1` in the point is a comment, so a full point has `missingColumns` 1 and is rejected from step 5 on. No such name in the 330 smallest instances of the collection. | `test_aColumnNamedHashIsGivenByItsLine` |
| 6 | low | `USAGE`, module text | "2 for … a wrong command line, with one line on stderr that names the file and the line": the usage has two lines since this step; a file that cannot be opened has no line number. | `test_aWrongCommandLineGivesOneLineOnStderr` |

Smallest repairs seen (NOT built):
1. in `read_point`: when `fields[1:2] == ["objective"]` and `len(fields) != 3`, raise `Unreadable`.
2. and 3. in `number`: refuse with `Unreadable` a text of more than, say, 1000 digits or an exponent beyond ±1000, before `Fraction(...)`
   (products and sums of such numbers then stay below the 4300 digits, or lift that limit with `sys.set_int_max_str_digits(0)`).
4. one spoiled point with hand-written expected `bound`, `boundAt`, `row`, `rowAt`, `integrality` (one excess below and one above) in the selftest.
5. refuse a column named `#` when the model is read, with a line that says so.
6. "with the reason on stderr" in the text.

## The row, clause by clause
| Clause | |
|---|---|
| The `.sol` format: `# objective <v>`, `# status <s>`, then `name value` lines | met (finding 1 for a malformed first line) |
| Evaluation in `Fraction` | met: exact on 79 points of 34 real models |
| Largest excess over a bound | met |
| Largest excess over a row | met |
| Largest distance of an integer column from an integer | met |
| The objective | met, constant included, in the model's own sense |
| One JSON line | met |
| Done when: `m1.mps` with `m1-good.sol` shows three zeros and 7 exactly | met: run with `authors/scratch/t4.sh` in `G/pkg`: `DEF-04.4: GREEN`, exit 0 |

The author's readings, judged: numbers with every digit: sound. A missing column counts 0 in the sums and is reported: sound,
step 5 rejects it. `reported` null without a header: sound for an `unbounded` answer.

## Independence
Imports: `json`, `re`, `sys`, `fractions`. No `float`, no float literal, no `/` operator, no `math`; the one `round(` is on a
`Fraction` (exact, and either neighbour gives the same distance at a half). Held by `test_theCheckerIsAloneAndHasNoFloat`.

## What is sound (16 confirmations, green)
- **Real files:** `scratch/cmp.py`, an evaluator of the reviewer's own (`decimal`, 3000 digits, a trap on any inexact result, its own
  small MPS reader), against the checker on 34 instances of `collection.zip`: 68 random points (whole values; 17 digits in plain
  and exponent form, one column missing, one unknown) and 11 points that HiGHS wrote: `compared 79 bad 0` on
  objective, bound, row, integrality, sense and both counts, digit for digit. Features met: RANGES on G and L rows, a second N row,
  MI, FR, FX, BV, LI, UI, PL and negative UP bounds, exponents, a right-hand side on the objective row (`noswot`). Not met in the 330
  smallest: OBJSENSE sections, a negative RANGES value, a range on an N or E row, `$` or non-ASCII names.
- Both sides of bounds and rows, the largest and its name, a 0 outside its bounds, the nearest integer with negative values and halves.
- `1e16 + 1 - 1e16` is 1; `0.1 + 0.2 - 0.3` is 0; 60 digits are kept.
- `nan`, `inf`, hex, `1_0`, `1/2`, an Arabic digit, `1,5`, a name twice, a second objective line, one or three fields: exit 2, one line with the line's number.
- CRLF, tabs, bytes that are not UTF-8, no newline at the end, an empty point.
- **Cost** (`scratch/big.py`, `bmocbd`: 153,324 rows, 404,875 columns, 1.28 million entries): CPU 7.1 s model, 2.3 s point, 10.8 s
  evaluation (8.4 µs per entry), 0.56 GB. The wall time was about seven times the CPU time under today's load (3:20 for 30 s CPU,
  two evaluations and a scan included): at that load 900 s is reached at roughly 9 million entries. A measurement, no finding.

## Mutants (`scratch/mutants.py`, `scratch/mutants.log`)
22 mutants of the step's code. The row's own test kills 4 (integrality on every column, numbers through a float,
entries added instead of multiplied, the objective negated); **18 survive it**. With step 5's selftest beside it 4 more die
(integrality never, no constant, unknown names, missing columns); **14 survive every test kept in the package**: either side of `excess`
dropped, `excess` always 0, distance to the floor, last or first instead of largest, zeros skipped before the bounds, a name twice,
a second objective, `reported` null, JSON through floats, the sign lost, a missing column tested as 0, exit 1 for an unreadable file.
The reviewer's confirmations kill all 22.

## Seen in other steps (one line each, not findings here)
- step 5: with the **lower side of `beyond` removed** (no `>=` row and no lower bound is ever tested) `selftest-check.sh` still prints
  `12 of 12`: a false ✓ would pass the selftest. RAN on kit 5.
- step 1: files with an INDICATORS section are refused with exit 2 (3 of the 330 smallest: `supportcase27i`, `cvrpsimple2i`, `stoch-vrpvrp-s5v2c8vrp-v2c8i`);
  the package reads them since IO-02 (author's stated reading; the refusal itself was read, not run).

## Not checked
A point written by the runner (step 6); the largest instances (up to 1 GB packed); names with blanks in the fixed layout (step 1);
the acceptance rules (step 5) beyond the lines above; Python versions other than 3.10.12.
