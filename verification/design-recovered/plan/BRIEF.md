# Brief: design the fixes for the verification findings of ZTronLPOptimizer

You are one of 13 design agents. Each owns a disjoint set of *issues*. An issue groups the
findings of `VERIFICATION-FINDINGS.md` that describe one defect. Your prompt names your agent
code, your issues and where their findings are. This file holds what all 13 share. Read it
completely before you start.

## 1. What the owner asked for

> For each finding, thoroughly design a fix, a test that proves the fix, and prove that it does
> not introduce new defects. Make an .md to walk through the fixes (in small, max 5 minutes work
> packages), but do not implement yet. Another independent agent will do that when I decide so.

So the deliverable is a **design**, written as work packages that an independent agent with no
context can execute later, one small package at a time. Nothing is implemented in the owner's
repository now. To make the design trustworthy you dry-run it in a private throwaway clone:
the tests you design must be seen failing on today's code and passing with your fix, and the
existing tests must be seen to stay green. The clone is evidence, not a deliverable.

## 2. Hard rules

1. **The repository `/Users/admin/Documents/ZTronLPOptimizer` is read-only for you.** Never edit,
   create, move or delete a file there. Never run `swift build`, `swift test`, `swift run`,
   `git commit`, `git checkout`, `git stash` or any script there. You may read files, `grep`, and
   run read-only `git log/show/diff/blame`.
2. **Your workspace** is the scratch directory below, called `$SP` in this brief:

   ```
   /private/tmp/claude-501/-Users-admin--claude-spares-spare-MLHkY0/86d7a3ac-5b6c-42ff-878f-01dfa91cbec8/scratchpad
   ```

   - `$SP/plan/<AGENT>/`: your output files (section 7). Create the directory.
   - `$SP/proto/<AGENT>/`: your private clone. Make it once:
     `git clone --quiet --local /Users/admin/Documents/ZTronLPOptimizer $SP/proto/<AGENT>`.
     Inside it you may edit, build, test, commit and stash freely. Never push.
   - Touch nothing else under `$SP` (other agents work in `$SP/plan/<OTHER>` and `$SP/proto/<OTHER>`).
3. **No network.** Do not fetch anything. The MIPLIB and SATLIB corpora are already on disk: run
   tests in the clone with `ZTRONLP_CORPORA=/Users/admin/Documents/ZTronLPOptimizer/.corpora`.
4. **Do not delegate.** Do the work yourself; do not start subagents or workflows.
5. **The machine is shared and often heavily loaded** (other builds run on it). Build and test
   with `-j 4`. Run filtered tests only (`swift test --filter …`), never the whole suite; the
   whole suite, the release corpus and the Thread Sanitizer run are done once, after all tracks
   are merged. Give every long command a timeout (the Bash tool's `timeout`, or
   `perl -e 'alarm shift; exec @ARGV' 900 <command>`). Use a release build only if a finding does
   not reproduce in debug. A test that depends on timing can fail under load: re-run it alone
   before you conclude anything from it.
6. **Never claim a run you did not make.** Every "passes", "fails with …", count or number in
   your output must come from a command you ran in your clone. If you could not validate
   something, write "not validated" and why.
7. **Stay inside your issues.** If you see another defect, mention it in your summary; do not
   design a fix for it. If your fix needs something another track owns (section 6), depend on it
   by ID and say what you assume.

Measured in a fresh clone on this machine: `swift build --build-tests -j 6` takes 30 s to a few
minutes depending on load (about 560 MB of disk); `swift test --filter <Suite>` on a built tree
takes about 15 s.

## 3. Inputs

- `VERIFICATION-FINDINGS.md` (repository root): every finding with its claim, observation,
  reason, location, reproduction command, probe output and the skeptics' verdicts. Your prompt
  gives the line range of each of your findings and of your area's summary block. Read those
  ranges completely; they are long lines.
- `verification/cycle-A/F<k>-*.json`, `verification/cycle-B/F<k>-*.json`: the same findings as
  structured records (`id, title, severity, claim, observed, whyWrong, location, repro, evidence`).
- `verification/cycle-{A,B}/verdicts/<ID>-{reproduce,contract,combined}.md`: the skeptics' full
  notes where a finding was verified. A finding marked *pending* has no verdict: it is its
  finder's claim, and **you are the first to check it**.
- `verification/probes/cycle-{A,B}/Slots/<slot>/*.swift`: the probe programs behind the
  reproduction commands (slot `F4` belongs to finder F4, `V091` to a verifier). They use the public
  API and are the best source for the exact model of a reproduction. Read them; do not build
  there. Already-built probe binaries may exist under `verification/probes/cycle-*/.build/`; you
  may execute one directly (with a timeout) to see today's behaviour, but never run `swift build`
  or `swift run` in that directory.
- The code: `Sources/`, `Tests/`, `Package.swift`, `Scripts/`, `.github/workflows/ci.yml`.
- The contract: `README.md` (§2 API, §3 risks, §4 "Known defects and limits", §5 measured
  numbers), `HANDBOOK.md` (decisions 1–18, known gaps), `SPECIFICATION-v0.2.md` §2 (ground rules,
  what a work package is) and §8 (the format of work packages this plan imitates).

Findings carry a verification status: *confirmed n/m* (skeptics reproduced it), *pending* (not
yet checked by anyone but its finder), *refuted*, or *n/a* (info, not verified). Line numbers in
findings refer to commit `d9afebe`; the sources have not changed since (HEAD is `3130157`).

## 4. How to work on one issue

1. **Understand.** Read the findings, the verdicts, the probe source and the code around the
   stated location. Establish the root cause yourself, in the source: which lines, which values,
   why. Do not take the finder's diagnosis on trust; several findings are pending and a finder
   can be wrong about the cause even when the symptom is real.
2. **Pin.** In your clone, write the test that shows the defect on today's code, in the test
   target of the code under test, in the style of the neighbouring tests (Swift Testing:
   `import Testing`, `@Suite`, `@Test`, `#expect`; a target's `Support` helpers; `@testable import`
   only where that target already uses it). Run it and see it fail for the reason the finding
   gives. Then wrap the failing expectations in `withKnownIssue("<finding id>: <what is wrong>") { … }`
   and run again: the test now passes "with 1 known issue". That wrapped test is the **pin**.
   - If the defect does not reproduce, try the probe's exact model, then a release build. If it
     still does not, the finding is not confirmed: say so (section 7, "Reproduced here: no"), say
     what you ran, and design only what is still warranted (often a test that locks in the correct
     behaviour, or a documentation fix). Do not design a fix for a defect you could not observe.
   - A pin must be safe while the defect exists: deterministic (fixed seeds), under about 60 s in
     a debug build, under about 1 GB, and it must end even if the engine ignores a limit (choose
     sizes accordingly). It must hold in debug and in release.
   - A defect that traps the process cannot be pinned with `withKnownIssue`; then there is no pin
     package and the fix package carries the test.
3. **Fix.** Design the smallest change that removes the root cause for the whole family of
   inputs, not for the reproduction instance. Apply it in the clone, remove the `withKnownIssue`
   wrapper, and run: the pin's filter (green, no known issue), then the whole test target of the
   code you changed and the targets that depend on it (see `Package.swift`). The test must
   include at least one input beyond the finding's literal reproduction (a second member of the
   family, or a small sweep) and one **control**: a nearby well-posed input whose result must
   not change. If an existing test breaks, either your fix is wrong or that test asserted the
   defect; decide which, and say so.
4. **Write it down** as the issue's section (section 7), with the packages cut so that each one
   is at most five minutes of work and leaves the tree building and green (section 5).
5. **Check the plan against the clone** with `plancheck.py` (section 8): applied to the pristine
   tree, your packages must reproduce your clone's tree exactly. Then validate the two states
   that matter: all pins on unmodified sources (each records its known issue), and the final
   state (warnings-as-errors build, lint, your targets' tests).

Write each issue's file as soon as that issue is done, so that finished work survives if you
are interrupted.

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
different iteration count), say so, and measure it on the tests that record such numbers.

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
the old test passed and the new test fails. Run the mutation in your clone, record the result,
revert. The package carries it as a `**MUTATE**` block (validated, never applied).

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

Write `$SP/plan/<AGENT>/<ISSUE-ID>.md` for each issue (for example `$SP/plan/BBA/BB-01.md`) in
exactly this shape. `$SP/plan/EXAMPLE-section.md` is a filled skeleton that passes the checker;
copy its structure.

````markdown
### BB-01 — <title: the defect in one line, in plain words>

| | |
|---|---|
| Findings | A4-01 (critical, confirmed 2/2) · B4-01 (critical, pending) |
| Severity | critical |
| Fix kind | code (or: test, docs, script, none) |
| Reproduced here | yes: <the pin's failure on 3130157, one line> (or: no: <what you ran>) |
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
10. **Evidence from the scratch run.** The commands you ran in your clone and their outcome
    lines (test counts, known issues), including the regression targets.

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

Then write `$SP/plan/<AGENT>/SUMMARY.md`:

- a table: issue · findings · reproduced here (yes/no) · fix kind · packages · minutes;
- **Validation**: the final commands you ran in the clone and their outcome lines: the `plancheck`
  lines (plain and `--compare`), the pin-state run, the warnings-as-errors build, `Scripts/lint.sh`,
  each test filter with its counts;
- **Behaviour changes on well-posed inputs** (R3), if any, with the measurements;
- **Public API**: every declaration added or whose documented behaviour changes;
- **Decisions for the owner**: each with your recommendation and the alternative;
- **Cross-track notes**: files you touch that section 6 lists as shared, what you assume from
  other tracks, anything another track should know;
- **Not done / not validated**: plainly.

## 8. The checker

```
python3 -I $SP/plan/plancheck.py --external-needs --list $SP/plan/<AGENT>/??-??.md
```

parses your files in issue order, validates the format, and dry-runs every edit against the
pristine repository. It must report `0 error(s)`. Then:

```
python3 -I $SP/plan/plancheck.py --external-needs --compare $SP/proto/<AGENT> $SP/plan/<AGENT>/??-??.md
```

must report that the dry-run result equals your clone: every file your packages touch is
byte-identical there, and the clone has no modified file that no package touches. This is what
ties the plan to the tree you validated. Useful options: `--kinds pin --write-into DIR` writes
only the pins into a checkout (to validate the pin state: stash or reset your clone to pristine
first, write the pins, build, run the pin filters, see each known issue, then restore your
work); `--upto XX-NN.K --write-into DIR` writes the state after one package (to check that an
intermediate package of a longer fix compiles and is green).

How Swift Testing reports the two outcomes you rely on (seen on this toolchain):

```text
━ Test aPointWithNaNIsNeverReportedAsFeasible() passed after 0.001 seconds with 1 known issue.
✘ Test aKnownIssueThatDoesNotOccur() recorded an issue at X.swift:14:23: Known issue was not recorded
```

## 9. What to return

Your final message to the coordinator is short: the table of your issues (reproduced? fix kind,
packages, minutes), the checker's last line for the plain run and for `--compare`, the outcome
lines of your final validation, and the points that need the coordinator's attention (decisions
for the owner, cross-track assumptions, anything not validated). Everything else is in the files.
