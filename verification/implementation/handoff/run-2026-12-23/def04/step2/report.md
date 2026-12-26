# Review of DEF-04.2 (RHS, RANGES, the objective constant) — claude-opus-5-6

Lines are of `kits/DEF-04.2/Scripts/miplib/check_solution.py`. Tests: `findings/test_review_def04_step2_findings.py`
(10 tests, all red), `findings/test_review_def04_step2_confirmations.py` (14, all green); output in `review.log`.
**Run them as `python3 -I <file>`**: `python3 -I -m unittest <file>`, as the brief has it, ends in
`ModuleNotFoundError`, because `-I` takes the current folder off the path (RAN).

## Findings

### Critical
1. **A right-hand side or range written on a line that starts in column 1 with `RHS` or `RANGES` is dropped
   without a word** (lines 212-223). RAN. `test_a_right_hand_side_or_range_on_the_section_line_is_read_or_refused`.
   A set named `RHS` whose lines are not indented (`RHS g 5`) is taken for a section line; its fields are not looked at.
   `scratch/a/hdr.mps` (min x, g: x >= 5 on such a line, l: x <= 10): the checker of step 8 on the point x = 0:
   `{"accepted": true, "reasons": [], "objective": 0, ...}`, exit 0. HiGHS 1.16.1 reads the line and answers x = 5,
   objective 5; GLPK refuses the file ("line 11: invalid use of RHS indicator record"). The package's reader drops the
   line too (`MPSFormat.swift` 280-296, read), so the search would claim x = 0 and the checker would confirm it.
   RANGES the same (`scratch/a/rng2.mps`: HiGHS x = 7, the checker accepts x = 20).
   Weight: critical by the brief's definition (a false ✓); **no such line in the 870 files of the collection scanned**, so
   no verdict of the corpus is touched.
   Smallest repair (not built): a section line other than NAME and OBJSENSE with a second field that is no `$` comment: Unreadable.

### High
None.

### Medium
2. **"so a second set of right-hand sides is refused and not read over the first" (lines 32-34) is false** when the two
   sets name different rows: they are merged. RAN. `test_a_second_set_is_refused_also_when_it_names_other_rows`.
   `s1 l 10` / `s2 g 5` gives both sides; `s2 cost 9` changes the constant. HiGHS merges as well, the package too (read);
   GLPK refuses ("multiple RHS vectors not supported"). No file scanned has two set names in a section.
   Repair: keep the first set name per section and refuse another, or correct the sentence.
3. **A traceback and exit 1 where exit 2 with one line is promised** (lines 54-55; `dump` 254, 259; `number` 116 is step 1's):
   a value of more than 4300 digits (`1e5000`, `1e-5000`, a text of 5000 digits) is a ValueError of Python's integer
   conversion. RAN. `test_a_value_with_five_thousand_digits_ends_with_exit_2_or_0_and_no_traceback`. Exit 1 is the code
   of a rejected point from step 5 on. With a point, step 8's checker evaluates `l <= 1e5000` correctly (exit 0): the
   text of 5000 digits still ends in the traceback and exit 1 there (RAN). Repair: `sys.set_int_max_str_digits(0)`, or catch ValueError in `main`.
4. **The row's test does not test "every number becomes a Fraction from its text"**: every value of `m2.expected` is dyadic
   (5/2, 13/4, 7/4). With `Fraction(float(text))` the comparison is green, and `selftest-check.sh` of step 8 prints
   `12 of 12`. RAN. `test_the_rows_test_turns_red_when_a_number_goes_through_a_float`. Only the hand command of row 4 shows
   it (row violation 2.8e-17 instead of 0, still accepted). Repair: one value such as 0.1 in m2's RHS and RANGES.

### Low
5. The three refusals and skips of `read_side` (a row given twice, an unknown row, a value on a second N row) are in no
   self-test: taken out, the row's test is green and `selftest-check.sh` says 12 of 12. RAN.
   `test_the_rows_test_turns_red_when_a_refusal_of_the_reader_is_taken_out`.
6. No script compares a dump with `m2.expected`, up to kit 10 (grep, RAN): the row's test was made by hand.
   `test_a_script_of_the_package_compares_the_dump_with_m2_expected`. The points of `selftest-check.sh` catch the same ten mutants.
7. "A row given twice in one of the two sections: exit 2" does not hold for an N row after the first; the package refuses
   it. No verdict depends on it. RAN. `test_a_second_value_of_a_dropped_n_row_is_refused`.
8. `s g 5 l 6 $r is another row` with a declared row `$r`: refused; the package drops the comment (no name can stand after two
   pairs). The checker's text says so of itself. RAN. `test_a_comment_after_two_pairs_may_start_with_the_name_of_a_row`.
9. `inf` in RHS: exit 2; the package reads it as no bound and step 3 reads it in BOUNDS. In no file scanned. RAN.
   `test_an_infinite_right_hand_side_is_read_as_no_bound`.
10. `1e99999999` does not end within 20 s (`number` builds 10^99999999; seen in step 1, reached here). RAN.
   `test_a_huge_exponent_ends_within_ten_seconds`.

## The row against the code
| Clause | |
|---|---|
| RHS read; an objective-row entry is minus the constant | met (both senses) |
| RANGES: N none; G [rhs, rhs+abs r]; L [rhs-abs r, rhs]; E by the sign | met (each sign, 0 and -0, with and without a right-hand side) |
| every number a Fraction from its text | met in the code; not tested by m2 (finding 4) |
| m2.mps hand-written, one row of each type with a range, constant 5 | met (N, and two each of G, L, E) |
| `--dump` prints the six intervals and the constant as in m2.expected | met: RAN, diff empty; m2.expected holds those 7 lines of the dump, not all of it |

Independence: imports `re`, `sys`, `fractions`; no `float(`, `math.`, `round(` or division. The refusal of a row given twice
and the merging of sets are the package's documented reading, written anew.

## Sound
- **58 real files read the same** as by a second reader (`scratch/real.py`: each line from its right end, `Decimal`; BOUNDS,
  INDICATORS cut out): 48 of the collection, all 10 of `miplib3`; 7 of them with ranges (dsbmip 51, neos-1223462 35,
  neos-3045796-mogo 19, mod011 17, gus-sch 10, rentacar 2, p2m2p1m1p0n100 1). None differs (`scratch/real.log`).
- **What real files have** (`scratch/scan-1MB.log`, `big.log`: the 592 smallest and 278 larger ones, 870 of 1065): ranges
  only positive and only on G and L where the type was counted (the 592), none on an E row and none negative in the 278;
  no value on the objective row or on a dropped N row; no second set name, no row given twice, no `$`, no `inf`, no 1e20
  or more, no section line with fields. So the E rule, negative ranges and the constant rest on hand-written tests alone.
  Two files (diameterc-*) name rows of LAZYCONS in RHS: the section is refused by the checker (exit 2) and by the package.
- Open choices of the author: the dump's `constant` and `row` lines alone in `m2.expected`: right. Refusing a row given
  twice: right, as the package.

## Mutants (`scratch/mutants.log`: the row's test / selftest-check.sh of step 8)
Killed by the row's test, 10 of 14: the constant's sign; G without abs; L without abs; G range downwards; E sign ignored; E range
ignored; a line without set name; only the first pair; the objective's range as its constant; `$` not cut.
Survive both: float; given twice; dropped N row; unknown row.

## Not checked
195 files of the collection (the 147 largest and 48 of about 1 MB) were not scanned; time and memory on the largest;
names with blanks in the fixed layout (documented as not read); INDICATORS, BOUNDS (later steps). HiGHS and GLPK were
run on the hand-written files only. The package's reader was read, not run.

A slip: one read-only `git log -0` was run with the owner's repository as its folder (no output, nothing changed).
