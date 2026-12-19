# Review of group PRE-18: certificates, the solve without presolve (specification v0.2 §7.5)

You are the reviewer the row names for this group (Opus 5.5 at high effort; the whole group:
steps PRE-18.1 to PRE-18.5). The package is a linear and mixed-integer solver in Swift 6
with Swift Testing. Its presolve has rules P2 to P8 beyond the v0.1 rules, and for those no
ray of the reduced problem is mapped back. §7.5 of the design: when any of P2 to P8 fired
and the reduced problem ends infeasible, unbounded, or neither can be told, the engine
solves the problem as given without presolve and returns that answer and its certificate.

- **PRE-18.1** two planted generators (`Sources/ZTronLPTestSupport/Generators.swift`) and
  `plantedCertificateInstancesSurvivePresolve`.
- **PRE-18.2**, **PRE-18.3** the rule in `Simplex.solve`: a reduced problem that ends
  infeasible; one that ends unbounded or undecided.
- **PRE-18.4** the rule in `InteriorPoint.solve`.
- **PRE-18.5** a test only: no second solve where only v0.1 rules fired.

The steps were built today by the authors the rows name, each in a scratch copy, and
applied by the session. None has been reviewed. `authors/` holds what each author reported,
with its own doubts: **test those doubts first.** `step18.k.diff` is each step.

## Where you work

Only in this folder: `/private/tmp/claude-501/s/665872153694/scratchpad/pre18/review`.

- `pkg/` is a full copy of the package with the whole group applied. Build, run, change
  and break it as you like; run **one swift command at a time**, each wrapped in
  `caffeinate -i` (the machine sleeps when idle). The first build is a full one (about
  100 s). `pkg/.corpora` is a link to the project's corpus files: read, never write.
  Suites that are red on purpose (open findings kept as failing tests) are the names in
  `logs/whole-with-the-group.red.txt`. The whole suite takes five to seven minutes: run a
  filter.
- `spec.md`: §7.5 and §4.1 of the design and the rows of PRE-18 as they stand.

Do not write anywhere else. Do not touch `/Users/admin/Documents/ZTronLPOptimizer`. No
network, no downloads, no sub-agents, no git commands that change anything.

## What to look for

1. **A wrong answer first.** With the rule in, does any default solve (`Simplex(.dual)`,
   `Simplex(.primal)`, `InteriorPoint()`) return a status, a point, an objective or a
   certificate the problem as given does not have? Compare with the same solve without
   presolve on: the two planted families; the planted instances of the presolve's own
   tests; the netlib fixtures; small problems of your own that are infeasible or unbounded
   only narrowly, or only after a rule of P2 to P8 has fired. Is the certificate returned
   one of the problem as given, checked there?
2. **The second solve itself.** Does it run under the same deadline (the time that is
   left, not a fresh limit), honour cancellation and the stop reasons, send the progress
   listener one `.finished` and each warning once, and report seconds and iterations that
   a caller can read? What does a warm start (a basis, an incremental start of the branch
   and bound) do through it? Can it loop, or solve a third time?
3. **Where the rule must not fire.** Only v0.1 rules fired; the presolve is off; the
   presolve's own verdict or its record of a column that improves forever (their paths
   existed before this group: are they as they were?); a reduced problem that ends
   optimal, stopped by a limit, or in a numerical failure (is "neither can be told" what
   the code takes it to be, and nothing else?).
4. **What the rule costs.** On the planted instances, the netlib fixtures and the presolve
   tests' families: how many default solves now solve twice, and is each of them one the
   rule is for?
5. **Each step against its row** (`spec.md`), and **what the comments and the
   specification say against the code**, where a later step or a caller would rely on the
   sentence. Step 1's unbounded plant is not the row's: the session changed it because the
   presolve decides the row's own; is the plant that was built one the presolve leaves for
   a reason that will hold?

## Budget and what you hand over

About 20 minutes of work; at 30 minutes stop and report what you have (note `date` when
you start). One swift command at a time.

- Findings by severity (critical: a wrong answer; high: a wrong claim a later step relies
  on, or a loss on healthy models; medium; low), each with where, what, the model, the
  numbers measured, and the test. Then gaps (what no test would notice), each with its
  test. Then what you confirmed and how. Then what you did not look at.
- `findings/<Name>FindingTests.swift`: each finding as a bare failing test in a suite of
  its own, red on purpose, no repair. `gaps/…GapTests.swift`: green tests that close a gap.
  `confirmations/…Tests.swift`: green tests of what you confirmed, where one is worth
  keeping. Every file compiles and runs in `pkg/` (say the filter and paste the result
  lines into `logs/`).
- Repair nothing. You cannot write a report file: your final message is the whole report
  (the counts by severity, each finding, the gaps, what you confirmed, the files).
