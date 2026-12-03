# Brief: design the fixes for the verification findings of ZTronLPOptimizer (design-only run)

You are one design agent in a sequence. Agents run **one at a time**, each on a few *issues*. An
issue groups the findings of `VERIFICATION-FINDINGS.md` that describe one defect. Your prompt
names your track code, your issues and anything specific to them. This file holds what all
agents share. Read it once, completely, before you start.

## 1. What the owner asked for

> For each finding, thoroughly design a fix, a test that proves the fix, and prove that it does
> not introduce new defects. Make an .md to walk through the fixes (in small, max 5 minutes work
> packages), but do not implement yet. Another independent agent will do that when I decide so.

and, for this run:

> Fix cycles MUST not run. Only the design for fixes. [...] put on safeguards to prevent using
> all my weekly usage.

So the deliverable is a **design on paper**, written as work packages that an independent agent
with no context can execute later, one small package at a time. Nothing is implemented, built or
run now, anywhere: not in the repository and not in a copy of it. An earlier run of this task
used up the owner's whole weekly usage allowance before it produced a result. **Economy of
tokens is a hard requirement of this run, on a par with correctness.**

## 2. Hard rules

1. **Design only. Never build, test or run the package.** No `swift build`, `swift test`,
   `swift run`, `swift package`, `xcodebuild`, no execution of any binary under `.build/` or
   `verification/probes/`, no `git clone`, no copy of the repository, no applying your own edits
   to a tree to "see if it works". The correctness of your design is argued from the source,
   not observed. `python3` for a small hand computation (an oracle value, an enumeration of a
   tiny model) is allowed.
2. **The repository `/Users/admin/Documents/ZTronLPOptimizer` is read-only for you**, except
   your own output folder (rule 3). Never edit, create, move or delete anything else there. No
   `git` command that changes state. Read files, `grep`, read-only `git log/show/blame`.
3. **Your workspace**, called `$WS` in this brief:

   ```
   /Users/admin/Documents/ZTronLPOptimizer/verification/design-recovered/plan
   ```

   Write only inside `$WS/<TRACK>/` (create it if needed). It is a durable folder; nothing else
   under `$WS` is yours to change.
4. **No network. Do not delegate**: no subagents, no workflows, no other sessions.
5. **Spend tokens deliberately.**
   - Start from your issue's input packet (section 3). Do **not** read
     `VERIFICATION-FINDINGS.md`, `README.md`, `SPECIFICATION-v0.2.md` or `HANDBOOK.md` whole:
     they total 640 kB. `grep -n` for what you need and read the line range (the findings file
     has very long lines; a packet gives the range of each finding).
   - Read source with `grep -n` and ranged reads around the stated location. Read a whole source
     file only when the fix needs it. Do not re-read a file you have already read.
   - One issue at a time, in the order given. Write the issue's file as soon as that issue is
     done; then go on. Do not polish finished files.
   - No long deliberation over style. If a decision is the owner's, pick the option closest to
     the documented contract, note the alternative in two lines, move on.
   - Size of a section: as long as exactness needs and no longer. Typically 8 to 15 kB per
     issue; a documentation-only, refuted or info issue 2 to 5 kB; 25 kB is a ceiling, to be
     approached only by a critical defect with several packages. Do not restate the finding;
     reference it by ID.
   - If an issue turns out far larger than expected (more than about 8 source files to
     understand, or a redesign of an engine component), stop on it: write the section with the
     root cause, the design options and what remains open, mark it `Fix kind: needs owner
     decision`, and continue with the next issue.
6. **Never claim a run you did not make.** You run nothing, so your output never says "passes",
   "fails with", "reproduced" or a measured number of your own. Say "expected", and say why.
   Numbers quoted from a finding or a skeptic's note are attributed to it.
7. **Stay inside your issues.** If you see another defect, mention it in your summary; do not
   design a fix for it. If your fix needs something another track owns (section 6), depend on it
   by ID and say what you assume.

## 3. Inputs

- **`$WS/input/<ISSUE>.md`: your issue's input packet.** Every finding of the issue as recorded
  by its finder (claim, observed, why wrong, location, reproduction command, probe output), its
  verification status, the line range of its full text in `VERIFICATION-FINDINGS.md`, and the
  paths of the skeptics' notes where there are any. Start here.
- `verification/cycle-{A,B}/verdicts/<ID>-{reproduce,contract,combined}.md`: the skeptics' full
  notes where a finding was verified. Read the one for a finding whose diagnosis you doubt or
  whose status is not a plain confirmation. A finding marked *pending* / "not yet checked" is
  its finder's claim only: **check its diagnosis against the source yourself.**
- `verification/probes/cycle-{A,B}/Slots/<slot>/*.swift`: the probe programs behind the
  reproduction commands (slot `F4` belongs to finder F4, `V091` to a verifier). They use the
  public API and are the best source for the exact model of a reproduction, hence for your
  test. Read the relevant function (`grep -n` for the probe line's label); do not run anything.
- `$WS/../proto/<OLD-AGENT>/`: unvalidated test drafts that the interrupted earlier run left
  (file names tell the issue). If one covers your issue you may start your test from it; treat
  it as a draft whose claims were never confirmed.
- `$WS/EXAMPLE-section.md`: a filled skeleton of the output format (3 kB).
- The code: `Sources/`, `Tests/`, `Package.swift`, `Scripts/`, `.github/workflows/ci.yml`.
- The contract: `README.md` (§2 API, §3 risks, §4 "Known defects and limits", §5 measured
  numbers), `HANDBOOK.md` (decisions 1–18, known gaps), `SPECIFICATION-v0.2.md` §2 and §8.
  Only by `grep` and range.

Line numbers in findings refer to commit `d9afebe`; the sources have not changed since (HEAD is
`3130157`).

## 4. How to work on one issue

1. **Understand.** Read the packet, then the code around the stated location. Establish the
   root cause yourself, in the source: which lines, which values, why. Trace the reproduction's
   values through those lines by hand. Do not take the finder's diagnosis on trust; a finder can
   be wrong about the cause even when the symptom is real. If, reading the source, you conclude
   that the finding cannot be right, say so (`Reproduced here: not run; the source contradicts
   the finding because …`) and design only what is still warranted (often a test that locks in
   the correct behaviour, or a documentation fix).
2. **Design the pin.** The test that shows the defect on today's code, in the test target of the
   code under test, in the style of the neighbouring tests (read one neighbouring test file's
   head for the imports and helpers: Swift Testing, `import Testing`, `@Suite`, `@Test`,
   `#expect`; `@testable import` only where that target already uses it). Its failing
   expectations are wrapped in `withKnownIssue("<finding id>: <what is wrong>") { … }`, so that
   the tree stays green while the defect exists. That wrapped test is the **pin**.
   - A pin must be safe while the defect exists: deterministic (fixed seeds), expected under
     about 60 s in a debug build and under about 1 GB, and it must end even if the engine
     ignores a limit. Prefer the probe's exact model: it is known to show the defect.
   - A defect that traps the process cannot be pinned with `withKnownIssue`; then there is no
     pin package and the fix package carries the test.
3. **Design the fix.** The smallest change that removes the root cause for the whole family of
   inputs, not for the reproduction instance. The fix package also removes the `withKnownIssue`
   wrapper. The test includes at least one input beyond the finding's literal reproduction (a
   second member of the family, or a small sweep) and one **control**: a nearby well-posed input
   whose result must not change. Find, with `grep`, the existing tests that exercise the changed
   code and check by reading that their expectations still hold; if one asserts the defect, the
   plan changes it and says so.
4. **Write it down** as the issue's section (section 7), with the packages cut so that each one
   is at most five minutes of work for the later executor and leaves the tree building and
   green (section 5). Every code block must be code you would stand behind without a compiler:
   check each API you call against its declaration (`grep -n "func name"`), each `FIND` text
   against the file (copy it from a ranged read, do not retype it), each import against
   `Package.swift`.
5. **Check the plan's text** with the checker (section 8). It is a text-only dry run; it must
   report 0 errors for your files.

## 5. Design rules

**R1. A status is a claim; make it true or do not make it.** `.optimal` claims a point that is
feasible within the documented tolerances on the problem as given (unscaled, not presolved) and
a proof of optimality (within the gap, for a MILP). `.infeasible` claims a valid Farkas
certificate where the engine returns one, `.unbounded` a valid ray. A fix first tries to make the
engine reach the right answer. Where the engine's safeguards cannot, it returns an honest weaker
status that exists today (`.numericalFailure(reason)`, `.infeasibleOrUnbounded`,
`.feasible(stoppedBy:)`) and a warning, never the false strong one. Do not add a case to a public
enum (it breaks exhaustive switches in client code); if you believe one is needed, design
without it and raise it under "Decisions for the owner".

**R2. Root cause, narrowest owner, whole family.** No special case for the reproduction. No
tolerance loosened until the test passes.

**R3. Smallest behaviour delta.** Outside the defect's trigger set the result should be
identical to today's (same pivots, nodes, events), because that is what makes "no new defects"
provable. If your fix changes behaviour on well-posed inputs (a different search path, a
different iteration count), say so, and name the tests that record such numbers, so that the executor re-checks them.

**R4. Tolerances.** Every tolerance comes from `Tolerances` or is a named constant with a
comment that says what it protects (specification §2.2). State what a relative tolerance is
relative to.

**R5. Rules that carry over** (README, HANDBOOK, specification §2.2): Swift 6 language mode with
zero warnings (`-warnings-as-errors`); `Scripts/lint.sh` holds (no `nonisolated(unsafe)`, no
global mutable state, no new `@unchecked Sendable`, no blocking primitive); every loop whose
length depends on the problem reaches the caller's `WorkGate`/deadline; determinism (no
randomness, no dependence on thread timing where `deterministic: true`); layering (a target
imports only what `Package.swift` gives it; `ZTronLPCore` stays pure Swift); public API by
addition only (list every public declaration you add or whose documented behaviour changes).

**R6. Documentation is part of the fix.** If the fix removes a documented defect or changes
documented behaviour, a `docs` package updates README §4/§2, HANDBOOK and the doc comments
involved. If the finding is that the documentation is wrong and the behaviour is right, fix the
documentation and add a test that pins the documented behaviour, so the two cannot drift apart
again. Numbers that need a quiet machine to re-measure (README §5 timings) are not invented:
write the package that re-measures them, with the exact command.

**R7. A test that cannot fail is fixed by making it able to fail, and by showing it.** Strengthen
the test, then prove it with a **mutation**: a small temporary change to the source under which
the old test passed and the new test fails. You do not run it; you argue from the source why the old test passes and the new
test fails under it. The package carries it as a `**MUTATE**` block (the later executor applies
it, observes, and reverts; the checker validates its FIND and never applies it).

**R8. Refuted and info findings** still get a section: what the skeptic found, why no code
changes (or which small documentation or test package is still worth doing).

**R9. Honest uncertainty.** If two fixes are defensible and the choice is a product decision
(change the behaviour or change the documentation; which status to report), pick the one closest
to the documented contract, design it fully, and record the alternative under "Decisions for
the owner" with what would change.

### What a work package is here

The specification (§2.4) defines a work package as agentic coding tool time with a "done when"
made of commands. This plan uses the same notion with a five-minute ceiling:

- **At most 5 minutes** from reading the package to its "done when" passing: one small edit set
  and one build-and-test cycle. As a rule: at most two source files and one test file, about 60
  changed source lines or 120 test lines. Split anything bigger.
- **Self-contained.** The executor has not read this brief, the findings or your reasoning. The
  package holds the exact text to find and the exact text to write.
- **Leaves the tree building and green.** Known issues recorded through `withKnownIssue` count as
  green. So: the pin package adds the wrapped test; preparatory fix packages add helpers that
  nothing calls yet, with their own unit tests; the package that changes the behaviour also
  removes the wrapper (a wrapper whose issue no longer occurs fails the test).
- **"Done when" is a command and an outcome**, e.g. `swift test --filter IncumbentValidityTests`
  passes with 1 known issue; or passes with no known issue. The last package of an issue also
  names the target-level filter that guards against regressions.
- Standing conditions of every package, not repeated in each:
  `swift build --build-tests -Xswiftc -warnings-as-errors` and `Scripts/lint.sh`.

Package kinds: `pin` (adds the wrapped test; touches only tests), `fix` (changes sources; may
unwrap a pin), `test` (adds or strengthens tests that pass on today's code, usually with a
mutation proof), `docs`, `script` (shell scripts, CI), `gate` (runs commands and records
results; no edits).

## 6. Who owns what

| Agent | Issues | Area |
|---|---|---|
| CM | CM-01 … CM-05 | Core model: presolve, basis expansion, `maxViolation`, lowering, duals of lowered constraints |
| IO | IO-01 … IO-06 | MPS and LP readers and writers |
| SXA | SX-01 … SX-05 | Simplex: crossed bounds, false infeasibility, dual stall, `.unbounded` objective, A2-07 |
| SXB | SX-06 … SX-10 | Simplex: refinement pass, scaling and the final answer, two documentation claims |
| IPA | IP-01 … IP-05 | Interior point: which status it reports |
| IPB | IP-06 … IP-11 | Interior point: `crossover: .none`, limits inside crossover, documentation, tests |
| BBA | BB-01 … BB-07 | Branch and bound: incumbents, objective step, bound and gap |
| BBB | BB-08 … BB-14 | Branch and bound: memory-budget tests, determinism, counters, events, documentation |
| CPA | CP-01 … CP-04 | CP-SAT: converting the model to integers |
| CPB | CP-05 … CP-09 | CP-SAT: search, limits, analysis fields, corpus tests |
| RTA | RT-01 … RT-03 | Runtime: cancellation latency, `Conditioned` after a stop, the time-limit test |
| RTB | RT-04 … RT-09 | Runtime: threads, `Portfolio`, events, Metal |
| PI | PI-01 … PI-11 | Package integrity: corpus tests, lint, scripts, README numbers, layering documentation |

Files where tracks meet. Keep every `FIND` block as small as uniqueness allows (typically 1 to 6
lines) and local to what you change, so that another track's edit elsewhere in the same file
does not break yours:

| File | Tracks |
|---|---|
| `Sources/ZTronLPSimplex/Simplex.swift`, `SimplexEngine+Driver.swift` | SXA, SXB (and CM-02, IP through crossover) |
| `Sources/ZTronLPCore/Model/Presolve.swift` | CM, SXA (crossed bounds) |
| `Sources/ZTronLPCore/Solve/Analysis.swift`, `Status.swift` | CM-05, BBB (doc of `bound`, of `.infeasibleOrUnbounded`), IPB, CPB |
| `Sources/ZTronLPInteriorPoint/IPMWorker.swift`, `InteriorPoint.swift` | IPA, IPB, RTA (cancellation checks) |
| `Sources/ZTronLPBranchAndBound/*.swift` | BBA, BBB |
| `Sources/ZTronLPCPSAT/*.swift` | CPA (`CPModel.swift`), CPB (the rest) |
| `Sources/ZTronLPOptimizer/Portfolio.swift`, `Conditioned.swift` | RTA (`Conditioned`), RTB (`Portfolio`) |
| `README.md`, `HANDBOOK.md` | all; edit only the sentences your issue is about |

Agreed across tracks, so that separate designs fit together:

- **The doc comment of `SolutionAnalysis.bound`** (`Sources/ZTronLPCore/Solve/Analysis.swift`,
  "Proven bound; equals `objectiveValue` when optimal") is rewritten by **BB-12** only. Its
  meaning: the proven bound on the optimum in the model's sense; on `.optimal` it lies within
  the gap tolerances of `objectiveValue` and equals it only when the gap is zero. Other tracks
  write their own engine's doc comments consistently with that and do not edit this line.
- **The doc comment of `SolveStatus.infeasibleOrUnbounded`** (`Status.swift`) is rewritten by
  **BB-14** only; IP-10 documents the interior point's side in README and in its own files.
- **A check that a dual ray is a Farkas certificate** of the problem as given belongs to
  **SX-02**. If your issue needs the same check, write `needs SX-02` and say what you assume of it
  (do not write a second one).
- **`CompiledLP.maxViolation(at:)`** changes in **CM-03** only (NaN becomes a violation). If you
  rely on it to verify a point, your design must be correct both before and after CM-03.
- **Crossed bounds** (`xl > xu`, `rl > ru`) are **SX-01**'s, wherever the fix lands (it may be in
  Core). Other tracks do not add their own crossed-bound checks.
- **README §5 "ill-conditioned" table** is **PI-02**'s. **README §4 defect entries**: the track
  that fixes or redefines the defect edits its entry.

## 7. Output: one file per issue, plus a summary

Write `$WS/<TRACK>/<ISSUE-ID>.md` for each issue (for example `$WS/BBA/BB-01.md`) in
exactly this shape. `$WS/EXAMPLE-section.md` is a filled skeleton that passes the checker;
copy its structure.

````markdown
### BB-01 — <title: the defect in one line, in plain words>

| | |
|---|---|
| Findings | A4-01 (critical, confirmed 2/2) · B4-01 (critical, pending) |
| Severity | critical |
| Fix kind | code (or: test, docs, script, none) |
| Reproduced here | not run (design-only); finding status: <confirmed n/m, pending, refuted, info>; <one line: what the source shows> |
| Source files | `Sources/…` |
| Test files | `Tests/…` (new) |
| Packages | BB-01.1 – BB-01.4 · 17 min |

#### Root cause
The mechanism, shown in the source: file, function, the decisive lines quoted, the values that
flow through them on the reproduction. Say where your diagnosis differs from the finder's.

#### Fix design
What changes and where. Why this design. The alternatives you considered and why each was
rejected. Public declarations added or changed. Decisions for the owner, if any.

#### Test that proves the fix
What the test builds; the oracle that makes the expected value independent of the code under
test (hand computation, enumeration, a certificate checked numerically, a second engine); why it
fails today; why it passes after the fix; the extra family members and the control.

#### Proof that the fix introduces no new defects
1. **Change surface.** Every declaration modified or added; the public API difference.
2. **Behaviour delta.** The exact predicate on inputs or states under which observable behaviour
   changes. Why the code path is unchanged outside it.
3. **Inside the delta.** For each case: what happened before (and which contract sentence it
   broke), what happens now, why that satisfies the contract.
4. **Callers.** Every call site of what changed (found with grep, listed) and why each is safe.
5. **Existing tests.** Which tests exercise the changed code; which expectations change, if any,
   and why that is a correction and not a regression.
6. **Numerics.** For a new check or tolerance: the margin between legitimate round-off and the
   threshold, derived, so that it cannot fire on a correct answer.
7. **Concurrency, cancellation, lint.** No new shared mutable state; stop checks preserved;
   lint rules hold.
8. **Cost.** The added work per solve, node or iteration, as a bound.
9. **Determinism.** Whether deterministic runs stay identical, and how you know.
10. **What is not validated.** Nothing was built or run. List what the executor must watch
    when it applies the packages: the code you are least sure compiles, the expectation most
    likely to need adjusting, the regression filters to run.

#### Work packages

**BB-01.1 — Pin: <what the test shows>** · pin · 4 min · needs —
- *Files:* `Tests/ZTronLPBranchAndBoundTests/IncumbentValidityTests.swift` (new).
- *Do:* one or two sentences.

**CREATE** `Tests/ZTronLPBranchAndBoundTests/IncumbentValidityTests.swift`
```swift
…the whole file…
```
- *Done when:* `swift test --filter IncumbentValidityTests` passes with 1 known issue.

**BB-01.2 — <what this step changes>** · fix · 5 min · needs BB-01.1
- *Files:* `Sources/ZTronLPBranchAndBound/TreeSearch.swift`, `Tests/…/IncumbentValidityTests.swift`.
- *Do:* …

**EDIT** `Sources/ZTronLPBranchAndBound/TreeSearch.swift`
**FIND**
```swift
…whole lines, exactly as they are in the file at this point of the plan…
```
**REPLACE**
```swift
…their replacement…
```
- *Done when:* `swift test --filter IncumbentValidityTests` passes with no known issue;
  `swift test --filter ZTronLPBranchAndBoundTests` passes.
````

Rules of the format (the checker enforces most of them):

- The issue heading is `### XX-NN — title`. Use `####` for the five subsections and nothing
  deeper. No other `###` or higher heading in the file.
- A package header is one line: `**XX-NN.K — title** · kind · N min · needs …` with `needs —`
  when it needs nothing. `needs` lists package IDs (`BB-01.1`) or whole issues (`SX-02`), comma
  separated. Number packages 1, 2, 3 … in the order they are to be applied; a package's needs
  come before it.
- Each package has the three bullets `- *Files:*`, `- *Do:*`, `- *Done when:*`, each starting
  at column 0.
- Edits are directives at column 0, each followed by fenced code blocks at column 0:
  `**CREATE** \`path\`` (one block: the whole new file), `**APPEND** \`path\`` (one block, added
  at the end of the file), `**DELETE** \`path\``, `**EDIT** \`path\`` followed by one or more
  `**FIND**` block / `**REPLACE**` block pairs, and `**MUTATE** \`path\`` (same shape as EDIT;
  a temporary change the executor applies, observes and reverts; the checker validates its FIND
  and does not apply it).
- A `FIND` block is whole lines with their exact indentation and must occur exactly once in the
  file as it stands at that point of the plan (after every earlier package of your track). An
  empty `REPLACE` block deletes the lines.
- Paths are relative to the package root. Use a longer fence (four backticks) around content
  that itself contains a three-backtick fence.
- One edit set per package; do not put two alternative edits in one package.
- Do not use line numbers as instructions (they shift); use them only when quoting today's code
  in "Root cause", as `file:line`.
- Keep prose plain and exact, in the manner of `SPECIFICATION-v0.2.md` §8.4. No filler.

Do **not** write a summary file. Your final message carries the summary instead (section 9),
at most 40 lines:

- a table: issue · findings · fix kind · packages · minutes · confidence in the design (high/medium/low, with the reason when not high);
- **Validation**: the checker's last line (section 8). Nothing else was run; say so;
- **Behaviour changes on well-posed inputs** (R3), if any, with the tests that would show them;
- **Public API**: every declaration added or whose documented behaviour changes;
- **Decisions for the owner**: each with your recommendation and the alternative;
- **Cross-track notes**: files you touch that section 6 lists as shared, what you assume from
  other tracks, anything another track should know;
- **Not done / not validated**: plainly.

## 8. The checker

```
$WS/check.sh <TRACK>
```

parses the sections of your track in issue order (yours and those earlier agents of the track
left), validates the format, and dry-runs every edit **in memory** against the repository
(nothing is written, nothing is built). It must end with `0 error(s)` as far as your files are
concerned. A `FIND` that fails means your text does not match the file: read the lines again and
copy them. Then run

```
$WS/check.sh all
```

once: all tracks' sections in the global order (CM, IO, SXA, SXB, IPA, IPB, BBA, BBB, CPA, CPB,
RTA, RTB, PI). If an error there is in *another* track's section and is caused by your edit
(both change the same lines), do not touch that section: make your `FIND` smaller if that
resolves it, otherwise report it in your summary under "Cross-track notes".

## 9. What to return

Your final message to the coordinator is the summary of section 7, at most 40 lines: the table
(one line per issue), the checker's last line, then only the headings that have content
(behaviour changes, public API, decisions for the owner, cross-track notes, not done). Terse:
one line per point. Everything else is in the issue files.
