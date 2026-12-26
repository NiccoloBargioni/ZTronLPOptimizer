# Review of DEF-04.3 (the BOUNDS reader of check_solution.py), by claude-opus-5-6

Line numbers: `kits/DEF-04.3/Scripts/miplib/check_solution.py`. Everything is RAN unless "read" is said.
Test runs: `review.log` (9 findings red, 12 confirmations green). The same on kit 10: 9 red, 12 green.
The brief's command `python3 -I -m unittest <file>` cannot find a file (with `-I` the current folder is
not on the path); use `python3 -I <file>` or `python3 -I -m unittest discover -s <folder> -p <file>`.

## Findings (class ReviewDEF04Step3FindingTests)

Critical: none on a real file. F2 is one by the letter of the brief (see there).

### High
F1. **The default of marker-integer columns is tested by nothing.** `read_model`, `for j in m.integer - m.bounded`.
With the loop deleted (a binary may then be 2: a false "✓"), m3.expected, m3-sc, the three lines of row 1 on m1
and, in kit 10, `selftest-check.sh` all stay green: `12 of 12`, exit 0. The code itself is right.
It matters: 20 of the 600 smallest instances of the collection have such columns (a1c1s1 192, qap10 4150,
eil33-2 4516, nag 1350).
Test: `test_theGroupsChecksNoticeWhenTheDefaultOfMarkerIntegerColumnsIsGone`.
Smallest repair: a marker column without a bound in m3 (and in m3.expected, with the count line).

### Medium
F2. **A second set of bounds is read over the first, silently.** `read_bound`: the set name is not looked at.
`UP B1 x 4`, `UP B2 x 10` gives x in [0, 10]. Kit 10's checker then accepts x = 10: exit 0, `"accepted": true`.
HiGHS 1.16.1 keeps the first (4) and warns. The header says of RHS that a second set "is refused and not read
over the first"; of BOUNDS it says nothing. By the letter of the brief this is a false "✓"; graded medium because
none of the 915 instances surveyed has two set names or one bound type twice on a column, and the package's
reader does the same (read), so the two agree on the wrong model.
Test: `test_aSecondSetOfBoundsIsNotReadOverTheFirst`. Repair: exit 2 at a second set name.
F3. **m3's `pl` and `fr` do not test PL and the upper half of FR**: both columns have no upper bound before their
line, so "PL does nothing" and "FR clears only the lower bound" stay green.
Tests: `test_theStepsCheckNoticesWhenPLDoesNothing`, `test_theStepsCheckNoticesWhenFRLeavesTheUpperBound`.
Repair: an `UP` line before each of the two in m3.mps.
F4. **A false sentence in the header**: "An upper bound below zero that is the first bound line of its column also
removes the lower bound 0". Only UP does it; `UI B x -5` gives the empty `[0, -5]`. The package (read)
also does it for UP only, so the sentence is what is wrong.
Test: `test_theHeadersSentenceOnUpperBoundsBelowZeroHoldsForUI`. Repair: "A UP bound below zero".

### Low
F5. `FR x zz`, zz no column: read as column x with a dummy value `zz`; x is freed. The third field is not asked to be
a number. HiGHS and the package do the same. Test: `test_aFreeBoundWhoseThirdFieldIsNeitherAColumnNorANumberIsRefused`.
Repair: in the 3-field form without a third column, `number(fields[2])`.
F6. `UP B x 4 $y note` with a column `$y`: exit 2. The package documents this position as a comment always.
Test: `test_aCommentAfterAFullBoundMayStartWithTheNameOfAColumn`.
F7. `UP $B x 4` (a set name with `$`): exit 2; the package (read) and HiGHS read it. Test: `test_aSetNameMayStartWithADollar`.
Repair of both: look for a comment from field 3 on, and keep a name only there.
F8. `UP B x 1e5000`: a traceback, exit 1 (Python prints no integer above 4300 digits). Only `--dump` prints it;
the judging form of kit 10 does not crash. Test: `test_aBoundOfMoreDigitsThanPythonPrintsIsNoTraceback`.
F6 to F8 are refusals or crashes that show; no such line was seen in a real file.

## The row

| Clause | |
|---|---|
| UP, LO, FX, FR, MI, PL, BV, LI, UI | met |
| any other type exits with code 2 | met (SC, SI, BL, XX tried) |
| a marker-integer column without a BOUNDS line gets the default `MPSFormat` documents | met: [0, 1]; HiGHS has the same default |
| the count of such columns is printed | met in `--dump`; the JSON line of steps 4 and 5 does not carry it (read) |
| `--dump` of m3.mps prints the nine intervals of m3.expected | met (F3: two of the nine test little) |
| a file with an SC bound exits 2, message naming the line | met: "m3-sc.mps line 12: the bound type SC is not read" |

## What is sound
- Independence: imports `re`, `sys`, `fractions`; no float, `math`, `round` or division on the path of a bound.
- Real files: bounds and integrality of 54 instances equal, column by column, to the model HiGHS 1.16.1 writes back
  (`scratch/real.py`; 46 of `collection.zip`, 8 of MIPLIB 3), 13 of them with marker defaults, others with MI, FR, UI,
  BV with and without a number, `UP` below zero after another bound line, `UP 1e+20`, names such as `x$Essen_Dor@1100`
  and `xnsf...b`. None misread; the one refused is an INDICATORS file (below).
- Survey of the BOUNDS sections of the 915 smallest files (`scratch/survey.py`, stopped at 480 s): no SC, no `inf` text,
  no two-field or five-field line, no `UP` below zero as a first bound line.
- Open readings judged right: a number of 1e20 or more taken as written (no verdict changes at a real point);
  `UP` below zero as the first bound line frees the lower bound, as the package documents. Readers differ here:
  HiGHS 1.16.1 keeps the lower bound 0 and calls such a model infeasible. No surveyed file has the case.
- Time: 600,000 bound lines cost 4.8 s of processor time on the loaded machine.

## Mutants (27, `scratch/mut.py`)
Against the step's own checks (m3, m3-sc, row 1's lines on m1) 15 are killed (`SC read as UP`, first run as a mutant
that changes nothing, was made again and only run against my confirmations: killed there) and these survive: no marker
default; default not counted; PL no-op; FR lower only; MI also clears the upper bound; `UP` below zero without "first";
that rule on UI too; `UP` 0 frees the lower bound; `inf` not read; `inf` on the wrong side accepted; an unknown column skipped.
My confirmations kill 26 of 27; "the rule on UI too" survives them (it is F4's open reading).

## Seen in other steps
- Step 1: INDICATORS is refused (exit 2). 39 of the 915 surveyed instances have it, the package reads them since IO-02,
  and kit 10 still refuses (`fillomino7x7-0i`: "line 45808: the section INDICATORS is not read"): no point of theirs can be checked.
- Step 5: `selftest-check.sh` compares neither m2.expected nor m3.expected and does not run m3-sc.mps. With unknown bound
  types skipped instead of refused, kit 10 still prints `12 of 12`.
- Step 1 (read, not run): `number` builds `1e999999999` in full; such a text would hang the checker.

## Not checked
The 150 largest instances; the package's own reader by running it (read only); instances with rows compared (steps 1, 2);
a run of the checker on a package point.
