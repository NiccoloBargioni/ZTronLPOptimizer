## 1. Purpose and scope

The verification of Nov 18 reported 110 findings; counting the same defect once leaves 75
issues. This document gives, for each of the 75:

- **the root cause**, shown in the source;
- **the fix design**, with the alternatives that were rejected and why;
- **a test that proves the fix**: it fails on today's code for the reason the finding gives and
  passes after the fix, with an oracle that does not depend on the code under test;
- **a proof that the fix introduces no new defects**: the exact set of inputs whose behaviour
  changes, why behaviour is unchanged outside it, every caller, every existing test that
  exercises the change, the numerical margins, the cost, and the evidence from a dry run;
- **work packages** of at most five minutes each that carry the exact edits.

{{N_ISSUES}} issues, {{N_PACKAGES}} packages ({{KIND_COUNTS}}), {{N_MINUTES}} minutes of tool
time at the upper bounds ({{N_HOURS}} hours), {{N_FILES}} files touched.

**Not in this plan:** new features (the sparse LU, cuts and presolve of
[SPECIFICATION-v0.2.md](SPECIFICATION-v0.2.md) are untouched), performance work, and the 105
skeptic checks the interrupted verification still owes. For a pending finding the pin test of
its issue does the skeptic's job: it either reproduces the defect inside the package's own test
suite or it does not, and section 5 lists the outcome for each.

## 3. Ground rules

### 3.1 What a work package is

The unit is the one [SPECIFICATION-v0.2.md §2.4](SPECIFICATION-v0.2.md) defines, agentic coding
tool time, with a ceiling of **five minutes** instead of thirty, measured from reading the
package to its "done when" passing:

- one small edit set and one build-and-test cycle;
- as a rule at most two source files and one test file;
- self-contained: the package holds the exact text to find and the exact text to write, so
  it can be executed without reading the design above it;
- it leaves the package building and its tests green (a failure recorded through
  `withKnownIssue` counts as green: it is reported, and the run passes);
- a "done when" made of commands, not judgement.

A package that is not done after ten minutes is stopped, and what was found is reported; it is
not finished by improvising (§3.5).

Standing "done" conditions of every package, not repeated in each:

```bash
swift build --build-tests -Xswiftc -warnings-as-errors
```

```bash
Scripts/lint.sh
```

Filters in "done when" are for `swift test --filter`. Tests that read the MIPLIB or SATLIB
corpora need them fetched (`Scripts/fetch-miplib.sh`, `Scripts/fetch-satlib.sh`) or
`ZTRONLP_CORPORA` pointing at them.

### 3.2 Kinds of package, and how a defect is pinned before it is fixed

| Kind | What it does | State it leaves |
|---|---|---|
| `pin` | Adds the test that shows the defect, wrapped in `withKnownIssue("<finding>: …")`. Touches tests only. | Green, with one more known issue. If the defect does not occur, the wrapper itself fails ("Known issue was not recorded"): the finding is then not reproduced and its fix packages are not executed. |
| `fix` | Changes sources. Preparatory fix packages add helpers that nothing calls yet, with their own unit tests. The package that changes the behaviour also removes the wrapper from the pin. | Green; one known issue fewer when the wrapper goes. |
| `test` | Adds or strengthens tests that pass on today's code: for a test that could not fail, with a **mutation** that shows it now can. | Green. |
| `docs` | README, HANDBOOK, specification, doc comments. | Green. |
| `script` | Shell scripts and the CI workflow. | Green. |
| `gate` | Runs commands and records results; no edits. | Unchanged. |

So every defect is first made visible in the package's own test report and stays visible until
the package that fixes it removes the wrapper. Swift Testing reports the two states like this:

```text
━ Test aPointWithNaNIsNeverReportedAsFeasible() passed after 0.001 seconds with 1 known issue.
✘ Test aKnownIssueThatDoesNotOccur() recorded an issue at X.swift:14:23: Known issue was not recorded
```

### 3.3 How to read a package

```text
**BB-01.2 — title** · fix · 5 min · needs BB-01.1
- *Files:* the files the package touches.
- *Do:* what to do, in a sentence or two.
(directives)
- *Done when:* the command and the outcome that end the package.
```

`needs` lists the packages, or whole issues, that must be done first. The directives are
executed in the order written:

| Directive | Meaning |
|---|---|
| **CREATE** `path` | Create the file with exactly the content of the code block that follows. |
| **EDIT** `path` | For each **FIND** / **REPLACE** pair that follows: the FIND block is whole lines that occur exactly once in the file as it stands at this point of the plan; replace them with the REPLACE block. An empty REPLACE block deletes the lines. |
| **APPEND** `path` | Add the code block at the end of the file. |
| **DELETE** `path` | Delete the file. |
| **MUTATE** `path` | A temporary change, written like an EDIT, that proves a test can fail: apply it, run the command the package names, see the stated failure, then revert it. It is never left in the tree. |

Paths are relative to the package root. Line numbers appear only in quotations of today's
code (`file:line`, as of `3130157`); they are not instructions.

### 3.4 Rules that carry over

These bind every fix, and each proof says how its fix meets them:

- **A status is a claim.** `.optimal` claims a point that is feasible within the documented
  tolerances on the problem as given, not on its scaled or presolved copy, and a proof of
  optimality (within the gap, for a MILP). `.infeasible` claims a certificate where the engine
  returns one. A fix first makes the engine reach the right answer; where its safeguards cannot,
  it reports an honest weaker status that exists today, with a warning. No case is added to a
  public enum.
- **Root cause, whole family.** No special case for the reproduction, no tolerance loosened
  until a test passes. Each proving test carries a second member of the family and a control
  whose result must not change.
- **Smallest behaviour delta.** Outside a defect's trigger set the result is the one of today,
  pivot for pivot and node for node; where a fix changes behaviour on well-posed inputs, its
  section says so and gives the measurement.
- **Tolerances** come from `Tolerances` or are named constants with a comment
  (specification §2.2).
- **Concurrency, liveness, determinism, layering** (v0.1 §12; HANDBOOK): Swift 6 language mode
  with zero warnings; `Scripts/lint.sh` holds; no new `@unchecked Sendable`; every loop whose
  length depends on the problem reaches the caller's `WorkGate`; `deterministic: true` stays
  identical from run to run; a target imports only what `Package.swift` gives it.
- **Public API by addition only.** Section 5 lists every public declaration added and every
  documented behaviour that changes.
- **Documentation is part of the fix.** A fix that removes a documented defect or changes
  documented behaviour carries the `docs` package that says so.

### 3.5 When a package does not go as written

The plan was checked against `3130157`. If the tree has moved, or a package depends on one that
was skipped, an instruction can fail to apply. Then:

- **A FIND block does not occur exactly once.** Stop. Do not edit by resemblance. Report the
  package and the file; the design above the package says what the edit is for, which is what
  a corrected package must preserve.
- **A pin's wrapper fails with "Known issue was not recorded".** The defect does not occur in
  this tree. Stop that issue: do not execute its fix packages. Report it.
- **A "done when" fails.** Stop. Revert the package's edits (`git checkout -- <files>`, and
  delete created files) so the tree is green again, and report the command's output.
- **A test outside the package fails that passed before.** That is a regression until shown
  otherwise: stop and report, with the test's output.

One commit per package (or per issue) keeps every one of these reversible; when to commit is
the owner's call.
