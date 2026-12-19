# Review of group IO-01 (`$` comments in MPS)

Reviewer: Opus 5.5 · medium (the row's review, the whole group), read-only, on frozen copies of
`refs/steps/IO-01.2` and of the tree before IO-01.1. 115,130 tokens, 7 tool calls, 5.1 minutes.
A sub-agent cannot write a report file: the session saved this from the reviewer's final
message, with the wording of the findings as returned. The reviewer's Python model of the
tokenizer is `reviewer-model.py` beside it.

No high-severity defect and no regression found; every expected number in the tests checked.

**F1 (low; defect against the row's letter, and a design question): fixed format counts positions, not "field 3".**
With a blank set name, field 3 is position 0 (RHS, RANGES) or 1 (BOUNDS), and those positions are never dropped.
`              $ note` in RHS (`$` at column 15) is refused with "incomplete line" (before and after; not a regression),
where the row's reading would skip it. `aNameMayStartWithADollarInFieldTwo` reads `fixed("UP", "", "$x", "4")`
(`$` at column 15, field 3) as a bound on `$x`: the opposite of the row's literal rule. In free format position
counting is the only possible reading; in fixed format the field numbers are known. Red test for the row's reading:
a fixed model whose RHS holds `"              $ note"` reads as the model without the line. The owner's choice, or a switch.

**F2 (medium; test gap): removing `dropFirst()` survives.** The search then finds k = 0: in RHS/RANGES `k <= 5`
holds and the line becomes `[]`, skipped without a word; in COLUMNS and BOUNDS k = 0 stops the search and a later
comment is kept. Kill tests: free RHS without a set name `    $r 5` gives `$r` the value 5; `    $x obj 1 c1 1   $ comment` reads.

**F3 (low; test gap and design question): the ROWS branch is an equivalent mutant.** `k == 2` → `false`, `k == 3`
or `k >= 2` changes nothing observable (the ROWS parser never reads past `tokens[1]`); `k >= 1` is killed by ` L $r`.

**F4 (low; test gap): weakened ranges survive where only the message changes.** COLUMNS `k == 1 || k == 3 || k == 5`
→ `k >= 1`: at k = 2, 4, ≥ 6 both refuse, only the message differs; kill with `    x c1 $5` → "'$5' is not a number".
RHS/RANGES `k <= 5` → `true`: on `    c1 5 c2 1 c3 2 $ c` today seven tokens are read with set `c1` and refused
("'c2' is not a number"); the mutant reads three pairs. BOUNDS `k <= 4` → `true` is equivalent.

**F5 (low; test gap): `first(where:)` → `last(where:)` survives.** No test line holds two `$` fields.
Kill: `    x obj 1 c1 1   $ was $3` must read.

**F6 (low; false sentence): doc comment of `droppingComment`, "a `$` where a number belongs is not a number".**
True only in COLUMNS; RHS/RANGES drop at every position 1–5 and BOUNDS at 2–4: `rhs c1 $5` → `[rhs, c1]` →
"'c1' is not a number" (misleading); `c1 $5` → "incomplete line"; `UP x $5` → "needs a column and a value".

**F7 (low; false sentence): the doc comment quotes wairoa's line with its spacing collapsed** as "line 319,610";
read in fixed columns that text puts the `$` at k = 2 and is refused. The file has `$` at column 40.

**F8 (low; false sentences): the demonstration's doc comment ("a name that starts with `$` where field 3 or field 5
stands … reads as a comment") and item 24 ("in field 3 (or field 5)")** are false for fixed lines with a blank set
name (F1): there `$r` in RHS/RANGES field 3 and `$x` in BOUNDS field 3 read as names.

**F9 (low; incomplete sentence): item 24's "as the second pair of a COLUMNS line its coefficient is dropped without
a word"** leaves out RHS and RANGES: `    rhs c1 5 $r 1` or `    c1 5 $r 1` reads c1 = 5 and `$r` keeps 0 silently;
the old reader read `$r = 1`.

**F10 (medium): item 24 and repair (a) leave out the fixed-format writer.** `write(lp, free: false)` keeps a name of
at most 8 characters that passes `usable`, which does not test `$`; its file is refused since IO-01.1 like the free
writer's. Red test: the finding's model written with `free: false` and read with `fixedColumns` reads back.

**F11 (design question): repair (b) is under-specified.** "Declared" must include the objective row and the dropped
`N` rows (`ignoredRows`), or a file whose objective is `$obj` is still refused; (b) must apply only where a name
belongs (at k = 5 in COLUMNS or at a value position a declared name still refuses the line); a comment whose first
word is a declared name mostly refuses (`x $r is ignored`: 4 fields), and misreads silently only when a number follows.

**On the finding (question C).** Real and correctly stated for the free writer (`x $r 1` → k = 1 → `[x]`, refused;
`UP BND $y 4` → k = 2). The before/after evidence is sound.

**On cost (question G).** Nothing allocates per line; only a cut line allocates one `Array(tokens[..<k])`. 52.7 s
against 51.2 s on ivu59 is noise.

**Holds.** Every section's positions match the builder's reading, free and fixed (ROWS 2; COLUMNS 1, 3, 5;
RHS/RANGES 1–5; BOUNDS 2–4, including `FR set col 0 $`). OBJSENSE/OBJSECT lines, MARKER lines (a comment at k = 3
dropped), tabs and CRLF are unaffected. The free→fixed fallback: the comment rule never changes which parse wins;
only the message of a file refused both ways can change. No other regression (RHS/RANGES without a set name, BOUNDS
with and without set names and dummy values, ivu59's and rvb-sub's ROWS lines). Expected numbers recomputed and
right for all new tests. Mutants killed: dropping `k==1`, `k==3`, `k==5` in COLUMNS; `k<=4`, `k<=3`, dropping k = 1
in RHS/RANGES; `k==4` only, `k>=3`, `k<=3`, `k>=1` in BOUNDS; `ends` inverted for any one section; `first == "$"` →
`== "$"`. Records (`after.jsonl` counts, red/green logs) match the Built texts.
