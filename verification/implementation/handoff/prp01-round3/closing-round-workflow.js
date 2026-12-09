export const meta = {
  name: 'prp01-closing-round',
  description: 'Close the PRP-01 fix pass: the last wording amendment, spec-only killers of the D-U mutants, a stronger keeps helper with its red and green re-runs, a check of every equivalent mutant, the code docs, and a closing review with the full suite',
  phases: [
    { title: 'Prepare', detail: 'amendment fix5; keeps helpers; D-U killers and the mutation table; equivalence checks' },
    { title: 'Check', detail: 'check of the amendment, fix loop; the code docs' },
    { title: 'Close', detail: 'closing review and the full suite' },
  ],
}

const REPO = '/Users/admin/Documents/ZTronLPOptimizer'
const SCR = '/private/tmp/claude-501/s/998976848963/scratchpad/prp01'
const H = `${REPO}/verification/implementation/handoff`
const EV = `${H}/evidence-prp01`
const DEC = `${H}/DECISIONS-PRP-01-fix-pass.md`
const T = `${REPO}/Tests/ZTronLPCoreTests`
const SF = `${T}/PropagationTests+SecondFindings.swift`
const FF = `${T}/PropagationTests+FixFindings.swift`
const MF = `${T}/PropagationTests+Mutants.swift`
const PROTO = `${H}/precheck-prp01/amended.py`
const MUT = `${SCR}/mut`
const V1 = `${SCR}/snap/v1/Propagation.swift`
const V2 = `${SCR}/snap/v2/Propagation.swift`
const V3 = `${SCR}/snap/v3/Propagation.swift`

const CTX = `
CONTEXT (you have nothing else; read the files named here).

Project: ZTronLPOptimizer, a Swift LP/MILP solver at ${REPO} (Swift 6, swift-testing). The bound propagator
\`LinearPropagator\` (Sources/ZTronLPCore/Model/Propagation.swift) answers to the solver's incumbent test
\`IncumbentRule.admits\` (Sources/ZTronLPBranchAndBound/IncumbentRule.swift, spec §4.1): it must never exclude a point
that rule admits, as the rule computes it in doubles, and \`.infeasible\` must mean that no admitted point exists. A fix
pass is closing: first build (D-A ... D-L; ${V1}), second build (D-M ... D-T; ${V2}), third build (D-U: at τ = ±0 the
τ part of E and E′ is 0 whatever S; ${V3}, the code now in the repository). The third build is verified: 71 propagator
tests and 19 RowActivity tests pass, the full suite passes (1,099 tests, 3 skipped), fuzz 648,000 problems with 0
violations, differential 33,072 problems bit for bit with the prototype except a known split at τ = −∞ / NaN τ, and the
closing review found no blocking point.

Sources of truth: ${DEC} (decisions D-A ... D-U, the sections after each build); SPECIFICATION-v0.2.md §8.2 "The
propagator" (grep -n "### 8.2"), rows PRP-01.1 ... PRP-01.6 and 01.8 (grep -n "^| PRP-01\\."), §13.17; the amendment
scripts in ${H}/amendments/ (\`git -C ${REPO} diff -- SPECIFICATION-v0.2.md\` shows them all); the prototype ${PROTO}
(rule="second" = D-A, B, C, D, F, G, N, O, P, Q, S, T, U; \`Propagator(lp, Tolerances(tau, 1e-6), rule="second",
activity="swift", allowance="running", rounding="swift")\` mirrors the Swift code; run with \`python3 -I -B\`; its one-pass
tighten is O(n²), keep rows short). Test files that must keep passing: PropagationTests.swift (20),
PropagationTests+Defects.swift (17, never edited), +FixFindings.swift (5), +SecondFindings.swift (6), +Mutants.swift (23).
Durable evidence (scripts cited by the tests' doc comments): ${EV}/ (exact/, recheck/, second-findings/,
refute-round2/, amend-round3/, mutation/). Cite scripts there, never scratch paths.

Constants: τ = Tolerances.primalFeasibility = 1e-7 by default; r = 1e4·2⁻⁵²; 2⁻¹⁰⁷⁴ = Double.leastNonzeroMagnitude.
Swift commands, each with its exit code and never piped: \`swift build --build-tests > <log> 2>&1; echo "exit $?"\`;
\`swift test --skip-build --filter <Suite> --xunit-output <x.xml> > <log> 2>&1; echo "exit $?"\` (swift-testing writes
<x>-swift-testing.xml; read it when counts matter). Python: python3 -I -B. Never commit, never push, never touch git state.
DISK IS NEARLY FULL (about 6.5 GiB free): no new package copies; \`df -h /System/Volumes/Data\` before each build; stop and
report below 3 GiB. Only the clones ${SCR}/clones/c1, c2, c3 exist; each agent uses only the clone its task names. Your
final output is data for an orchestrator: concrete, terse, with numbers.
`

const CHECK = {
  type: 'object',
  properties: {
    pass: { type: 'boolean' }, new_decision_needed: { type: 'boolean' },
    findings: { type: 'array', items: { type: 'object', properties: { where: { type: 'string' }, severity: { type: 'string', enum: ['blocking', 'minor'] }, problem: { type: 'string' }, evidence: { type: 'string' }, suggested_change: { type: 'string' } }, required: ['where', 'severity', 'problem', 'evidence', 'suggested_change'] } },
    summary: { type: 'string' },
  },
  required: ['pass', 'new_decision_needed', 'findings', 'summary'],
}
const AMEND_OUT = {
  type: 'object',
  properties: { script_path: { type: 'string' }, replacements: { type: 'array', items: { type: 'string' } }, lint_exit: { type: 'number' }, journal_note: { type: 'string' }, stopped_for_a_decision: { type: 'boolean' }, notes: { type: 'string' } },
  required: ['script_path', 'replacements', 'lint_exit', 'journal_note', 'stopped_for_a_decision', 'notes'],
}
const KEEPS_OUT = {
  type: 'object',
  properties: { changes: { type: 'string' }, red_v1_fixfindings: { type: 'string' }, red_v2_secondfindings: { type: 'string' }, green_v3: { type: 'string' }, strength_check: { type: 'string' }, records: { type: 'string' }, notes: { type: 'string' } },
  required: ['changes', 'red_v1_fixfindings', 'red_v2_secondfindings', 'green_v3', 'strength_check', 'records', 'notes'],
}
const MUT_OUT = {
  type: 'object',
  properties: {
    table: { type: 'string' }, counts: { type: 'string' }, new_tests: { type: 'array', items: { type: 'string' } }, kills_of_new_tests: { type: 'string' },
    variants: { type: 'string' }, rejected_killers: { type: 'string' }, survivors: { type: 'string' }, files: { type: 'string' }, notes: { type: 'string' },
  },
  required: ['table', 'counts', 'new_tests', 'kills_of_new_tests', 'variants', 'rejected_killers', 'survivors', 'files', 'notes'],
}
const EQUIV = {
  type: 'object',
  properties: { verdicts: { type: 'array', items: { type: 'object', properties: { id: { type: 'string' }, equivalent: { type: 'boolean' }, argument: { type: 'string' }, search: { type: 'string' }, killing_test: { type: 'string' } }, required: ['id', 'equivalent', 'argument', 'search', 'killing_test'] } }, summary: { type: 'string' } },
  required: ['verdicts', 'summary'],
}
const DOCS_OUT = {
  type: 'object',
  properties: { docs_changed: { type: 'string' }, code_unchanged_check: { type: 'string' }, build_exit: { type: 'number' }, propagation_tests: { type: 'string' }, propagation_tests_exit: { type: 'number' }, rowactivity_tests_exit: { type: 'number' }, notes: { type: 'string' } },
  required: ['docs_changed', 'code_unchanged_check', 'build_exit', 'propagation_tests', 'propagation_tests_exit', 'rowactivity_tests_exit', 'notes'],
}
const REVIEW = {
  type: 'object',
  properties: { summary: { type: 'string' }, full_suite: { type: 'string' }, findings: { type: 'array', items: { type: 'object', properties: { id: { type: 'string' }, severity: { type: 'string', enum: ['blocking', 'minor'] }, where: { type: 'string' }, problem: { type: 'string' }, evidence: { type: 'string' } }, required: ['id', 'severity', 'where', 'problem', 'evidence'] } } },
  required: ['summary', 'full_suite', 'findings'],
}
const blockingOf = (c) => (c && c.findings ? c.findings.filter((f) => f.severity === 'blocking') : [])

const FIX5 = `
THE POINTS OF THIS LAST WORDING PASS (all text; the orchestrator's decisions; no rule changes):
1. D-M's bound (PRP-01.4 and D-M's displayed formula): the τ term read alone is negative at τ < 0; write it
   max(τ, 0)·(1 + 3r + γ_i)·(n_i + 1)·ulp(S) (the sentence after it already says "for τ > 0 only").
2. The corners where E is +∞ (§8.2 once, D-U's list, and any row that repeats it): add a product that overflows at a
   finite τ, in the τ part (the factor times τ, or that times S) or in the magnitude part (the factor times Σ) — the same
   harmless +∞ (no bound, no failure). Example from the check: x0 + x1 ≤ 1, x in [0, 1], τ = 1e308: E = E′ = +∞ with S = 2.
3. D-M's j (PRP-01.4 and D-M): "the terms taken out whose products are nonzero and below 2⁻⁹⁶⁸" (an exact zero product
   is not stepped).
4. The measure of a kept continuous coordinate (§8.2 "Outside the promise", PRP-01.8, D-S, D-T, the section after the
   second build): "an infinite bound keeps every value" becomes "a missing bound (−∞ below, +∞ above) keeps every value"
   (a bound infinite the wrong way, lower +∞ or upper −∞, is a crossing and keeps none).
5. PRP-01.5's D-U instance: "ru + E = 100000000.00133239" becomes "ru + E rounded up = 100000000.00133239 (to nearest
   ...237)" wherever the value is quoted (spec and decisions).
6. D-M's "13 against 12 for an integer x at τ = 0": say that the one-pass implied value is 12.000000000000002 and an
   integer column's bound is that value rounded down (12), against tighten's 13.
7. If §8.2, a row or a decision says that a NaN bound is never reported as a crossing: add "unless the other bound is
   infinite the wrong way" (crosses returns true for lower NaN with upper −∞, and for upper NaN with lower +∞: its first
   test, lower == +∞ or upper == −∞, comes before any comparison with NaN).
8. PRP-01.8's tests (\`propagationKeepsEveryFeasiblePoint\`, \`noAdmittedPointIsExcluded\`) are a later step (PRP-01.7 and
   01.8 are not built in this fix pass): change nothing there but the measure of point 4.
9. Decisions file only: the scripts it cites as scratch now live under
   verification/implementation/handoff/evidence-prp01/: \`R3-amend/dm_bound.py\`, \`du_tests.py\`, \`du_fuzz.py\` are in
   amend-round3/; \`mut/PropagationTests+Kills.swift\` is mutation/PropagationTests+Kills.round1.swift.txt. Cite them
   there (D-M, D-U, "Mutation survivors"). Where the text says "a scratch patch" or "a scratch differential", leave it:
   those were not kept.
`

phase('Prepare')
const prepared = await parallel([
  () => agent(`${CTX}
YOUR TASK: THE LAST WORDING AMENDMENT. Write ${H}/amendments/amend_prp01_round2_fix5.py in the style of
amend_prp01_round2_fix4.py (rep(old, new) asserting exactly one occurrence; text wrapped as §8.2 is, about 92 columns;
rows one line; one journal line appended to verification/implementation/STEPS.jsonl, step "PRP-01.6", event "note",
saying what changed, that the points are the orchestrator's, and that the work ran on Opus 5.5 at the owner's request).
Dry-run on copies first, then run once, lint (\`python3 -I ${REPO}/Scripts/spec-lint.py ${REPO}/SPECIFICATION-v0.2.md;
echo "exit $?"\` must exit 0), and mirror every change in ${DEC} (in place where a decision's text changes, and a short
section "The last wording pass (2026-12-04)" listing the points). Check each changed value with the prototype.
${FIX5}
Change nothing else.`, { label: 'amend:fix5', phase: 'Prepare', schema: AMEND_OUT, model: 'opus', effort: 'xhigh' }),
  () => agent(`${CTX}
YOUR TASK: A STRONGER \`keeps\` HELPER, WITH ITS RED AND GREEN RE-RUNS. In ${FF} and ${SF} the helper skips any infinite
bound (\`lower.isInfinite || ...\`, \`upper.isInfinite || ...\`), so a bound infinite the wrong way (lower +∞, upper −∞),
which excludes every finite point, would pass unnoticed. Make each side skip only a missing bound: \`lower == -.infinity
|| ...\` and \`upper == .infinity || ...\`; update the helper's doc comment ("a missing bound, −∞ below or +∞ above, keeps
every value; at τ = −∞ its room is NaN"); nothing else in either file (the Defects file is never edited; the Mutants
file's helper already rejects a wrong-way bound at finite τ: leave it). Then in the clone ${SCR}/clones/c1 (only it may
change; it holds FuzzAdmitted*.swift scratch files, leave them), each run into ${SCR}/D4-keeps/<run>/ with xml:
(1) the first build: copy ${V1} over the clone's Sources/ZTronLPCore/Model/Propagation.swift (the clone's other Sources
from the repository: \`rsync -a --delete ${REPO}/Sources/ <clone>/Sources/\` first), copy PropagationTests.swift,
+Defects, +FixFindings, +SecondFindings and RowActivityTests.swift from the repository and +Mutants.swift from
${SCR}/snap/v3/ (another agent is adding tests to the repository's copy) into the clone's Tests/ZTronLPCoreTests/, build, \`--filter PropagationTestsFixFindings\`: 5 of 5 fail with 54
issues, per test as the record ${H}/redgreen-prp01/fixfindings-on-first-build.xml (F1 12, F1e 9, F2 18, F3 4, F4 11);
(2) the second build (${V2}): \`--filter PropagationTestsSecondFindings\`: the 3 DEFECT tests fail with 12 issues (8, 2, 2)
at the expectations that pin D-U, the 2 demonstrations and the control pass, as in ${SCR}/D3-red/r1/second-swift-testing.xml;
also \`--filter PropagationTests\` on the second build (record it); (3) the third build (the repository's Sources):
\`--filter PropagationTests\` all pass (PropagationTests 20, Defects 17, FixFindings 5, SecondFindings 6, Mutants 23)
and \`--filter RowActivityTests\` 19. Compare each red run with its earlier record test by test with
\`python3 -I ${SCR}/redgreen.py BEFORE.xml AFTER.xml [Suite]\`. (4) Strength check: in a scratch test file in the clone
(removed at the end), call the new and the old helper logic on a propagator whose working lower bound you set to +∞ via
setBounds (or the public API that can make it so) and show the new helper rejects a finite point and the old accepted it;
if the API cannot produce such a state, say so and show it on the helper logic alone. Restore the clone's Sources from the
repository at the end (diff -rq clean).`, { label: 'tests:keeps', phase: 'Prepare', schema: KEEPS_OUT, model: 'opus', effort: 'xhigh' }),
  () => agent(`${CTX}
YOUR TASK: FINISH THE MUTATION RUN ON THE THIRD BUILD. The run is complete: ${MUT}/results4.tsv (M00 baseline and 191
mutants of ${MUT}/mutants2.py, re-mapped to the third build; logs in ${MUT}/logs4/; runner ${MUT}/run4.sh; applier
${MUT}/apply2.py; the previous agent's notes ${MUT}/verdicts4.json, its scratch killers ${MUT}/m4/PropagationTests+Mut4.swift
and ${MUT}/kill4.sh). Work only in the clone ${SCR}/clones/c3 and in ${MUT}, ${EV}/mutation/ and ${MF}.
1. The table: every mutant killed (which tests), killed by timeout, equivalent (argument), or surviving. Re-run any
   mutant whose line is not a clean result.
2. Spec-only killers of the D-U mutants that survive (expected: M282, D-U dropped only in the one-pass E′ of the public
   impliedBounds; M286, M287, M288, D-U applied below a threshold of |τ|): add to ${MF} two tests in the file's style,
   using its helpers (drainedPropagator, keeps, room, its verbatim admits copy), each with a doc comment (clause, mutants it
   kills, instance, the source script of every value: put new scripts in ${EV}/exact-round3/):
   - D-U in the one-pass E′: \`1e308·(x0 + x1 + x2) ≤ 1\`, x0 in [0, ∞), x1, x2 in [0, 1e-300] at τ = 0 and −0:
     \`impliedBounds(row: 0, entry: 0).upper\` is finite (D-U: E′ is finite, so the bound is given) and keeps the admitted
     point (1.00000000000222e-308, 0, 0) by the promise's measure (upper + room(upper) ≥ x0); no equality pin;
   - a tiny nonzero τ keeps its τ part: \`x − 1e300·y ≤ 0\`, x in [0, 1], y in [0, 0], τ = 2⁻¹⁰⁷⁴: the rule admits
     (4.940656458434406e-24, 2⁻¹⁰⁷⁴) (check by bisection on the rule in doubles and with the admits copy); both
     \`impliedBounds(row: 0, entry: 0)\` and one drained \`tighten(row: 0)\` keep it by the promise's measure.
   Show in c3: the build passes \`--filter PropagationTestsMutants\` three times; each of M282, M286, M287, M288, applied
   with apply2.py, fails at an #expect of the test that names it, and now fails \`--filter PropagationTests\`; the new tests
   pass on the conforming variants that apply to the third build (${SCR}/recheck/variants/apply_variant.py and its V1-V4;
   re-map a variant's text if it changed, and say so); restore c3 after each (diff -rq clean).
3. The other survivors (M23, M25, M26, M28, M53 and any new one): show why no spec-only test kills them. Run the scratch
   killers k3-k6 of ${MUT}/m4/PropagationTests+Mut4.swift on the build, on their mutants and on the variants (V3 = one-pass
   E′, no running-sum residue; any variant that computes the widening in another order the spec allows): a killer that
   fails on a conforming variant pins what the spec leaves open (the running sums' residue, D-M's excess, or a bit pattern)
   and stays out of the repository. Say for each survivor whether it can break the promise (exclude an admitted point or
   answer .infeasible wrongly) and why not.
4. Copy results4.tsv, the final table, the killers you rejected (as a scratch file, labelled) and every new script into
   ${EV}/mutation/ and ${EV}/exact-round3/. The Mutants file is the only repository file you edit.`, { label: 'mutants:finish', phase: 'Prepare', schema: MUT_OUT, model: 'opus', effort: 'xhigh' }),
  () => agent(`${CTX}
YOUR TASK: TRY TO REFUTE EVERY EQUIVALENCE CLAIM OF THE MUTATION RUN. Read ${MUT}/mutants2.py (each mutant's edits, applied
to the repository's Propagation.swift) and ${MUT}/results4.tsv (the mutants that survived the 71 tests), and the claims in
${MUT}/verdicts4.json: M90, M97, M101, M201, M221, M222, M223, M250, M251, M255, M256, M289, M292 argued equivalent, and any
other surviving mutant results4.tsv shows that is not M23, M25, M26, M28, M53, M282, M286, M287, M288. For each: read the
mutated code against the original, look for an input where the two differ in any public result (a bound, a verdict, work,
the queue, impliedBounds, rowAllowance), by reasoning and by search (the prototype with the mutant injected where it maps;
Swift probes in the clone ${SCR}/clones/c2 only, with the mutant applied by
\`python3 -I -B ${MUT}/apply2.py\` adapted to c2: copy the mutated file there yourself, never touch c3; restore c2's
Sources from the repository at the end, diff -rq clean). equivalent=false only with a concrete input and both outputs;
then give a killing test that uses only the public API and asserts only what the amended spec promises.`, { label: 'equiv:verify', phase: 'Prepare', schema: EQUIV, model: 'opus', effort: 'high' }),
])
let amend = prepared[0]
const keeps = prepared[1]
const mutation = prepared[2]
const equiv = prepared[3]
if (!amend || amend.stopped_for_a_decision || amend.lint_exit !== 0) {
  log('the amendment did not complete: the orchestrator decides')
  return { stoppedAt: 'amendment', amend, keeps, mutation, equiv }
}

phase('Check')
const checkPrompt = (round, extra) => `${CTX}
YOUR TASK: CHECK THE LAST WORDING AMENDMENT (round ${round}). Read-only. The script(s): ${H}/amendments/amend_prp01_round2_fix5.py${round > 1 ? ' and the fix scripts after it' : ''}.
${FIX5}
Blocking: a point stated wrongly (check each value and corner with the prototype and by hand), a point missing, a
contradiction between §8.2, a row, the decisions or another sentence, a change beyond the points, lint not exiting 0
(\`python3 -I ${REPO}/Scripts/spec-lint.py ${REPO}/SPECIFICATION-v0.2.md; echo "exit $?"\`). Minor: wording.${extra || ''}`
let check = await agent(checkPrompt(1, `\nTHE AUTHOR'S REPORT:\n${JSON.stringify(amend, null, 1)}`), { label: 'check:fix5', phase: 'Check', schema: CHECK, model: 'opus', effort: 'high' })
const amendHistory = [{ round: 1, amend, check }]
for (let round = 1; round <= 2 && blockingOf(check).length > 0 && !(check && check.new_decision_needed); round++) {
  amend = await agent(`${CTX}
YOUR TASK: FIX THE LAST WORDING AMENDMENT (round ${round}). Write ${H}/amendments/amend_prp01_round2_fix${round + 5}.py (same
style), dry-run, run, lint (exit 0), mirror in ${DEC}, one journal note. Fix every blocking finding below by text alone;
if one needs a rule to change, set stopped_for_a_decision and explain.
FINDINGS:\n${JSON.stringify(check.findings, null, 1)}`, { label: `amend:fix:r${round}`, phase: 'Check', schema: AMEND_OUT, model: 'opus', effort: 'xhigh' })
  if (!amend || amend.stopped_for_a_decision) break
  check = await agent(checkPrompt(round + 1, `\nTHE FIX:\n${JSON.stringify(amend, null, 1)}`), { label: `check:fix5:r${round + 1}`, phase: 'Check', schema: CHECK, model: 'opus', effort: 'high' })
  amendHistory.push({ round: round + 1, amend, check })
}
if (blockingOf(check).length > 0 || (amend && amend.stopped_for_a_decision)) {
  log('the last amendment is not settled: the orchestrator decides')
  return { stoppedAt: 'amendment', amendHistory, keeps, mutation, equiv }
}

const docs = await agent(`${CTX}
YOUR TASK: THE CODE DOCS, LAST. In the repository edit only doc comments of Sources/ZTronLPCore/Model/Propagation.swift
(no code; keep a copy first in ${SCR}/D4-docs/, create it). Make them true of the code and of the amended spec:
1. CR3-m1: the \`crosses\` doc says "False when a bound is NaN, as every comparison with it is", and the type doc (about
   lines 41-43) says "A NaN bound is kept too and is never reported": \`crosses\` returns true for lower NaN with upper −∞
   and for upper NaN with lower +∞ (its first test comes before any comparison with NaN). Say so.
2. CR3-m2: rowAllowance's "When E is not finite" (and every other doc list of +∞ corners) leaves out a product that
   overflows at a finite τ (the τ part: the factor times τ, or that times S; the magnitude part: the factor times Σ).
3. The cost section of tighten and any doc that states D-M's bound: the τ term as max(τ, 0)·(1 + 3r + γ_i)·(n_i + 1)·ulp(S);
   j counts nonzero products below 2⁻⁹⁶⁸; any "infinite bound keeps every value" becomes "a missing bound (−∞ below, +∞
   above)"; any other sentence the last amendment changed (\`git -C ${REPO} diff\` of the spec since
   amend_prp01_round2_fix5.py: read the script).
Then: show the code is unchanged (strip comments from ${V3} and from the edited file, e.g. with a small Python script that
drops // lines and trailing // comments outside string literals, and diff: empty); \`swift build --build-tests\` in the
repository (log in ${SCR}/D4-docs/), \`--filter PropagationTests\` (xml; counts per suite) and \`--filter RowActivityTests\`.
Wait before building until no other agent builds in the repository: \`pgrep -fl "swift-build|swift-test" | grep -v clones\`
must be empty.
THE AMENDMENT:\n${JSON.stringify(amend, null, 1)}\nTHE MUTANTS FILE CHANGES:\n${JSON.stringify(mutation ? mutation.new_tests : null)}`,
  { label: 'docs:code', phase: 'Check', schema: DOCS_OUT, model: 'opus', effort: 'xhigh' })

phase('Close')
const review = await agent(`${CTX}
YOUR TASK: THE CLOSING REVIEW (Opus 5.5 · xhigh), with the full suite. Read-only on the repository.
1. Read \`git -C ${REPO} diff -- Sources Tests\` and the untracked test files (the whole fix pass), and this round's changes:
   \`diff ${V3} ${REPO}/Sources/ZTronLPCore/Model/Propagation.swift\` (doc comments only: check it), the keeps helpers of
   FixFindings and SecondFindings, the new tests of the Mutants file, the amendment amend_prp01_round2_fix5.py (and any fix
   after it) against the docs. Every doc sentence true of the code; every test a row names present with its values; no
   scratch path cited in a repository file (grep for /private/tmp and "scratch"); every script a test cites exists under
   ${EV}/; nothing outside the allowed files changed (\`git -C ${REPO} status --short\`: Propagation.swift and the propagator
   test files are the build's; the spec, the journal, the decisions, the amendments, the prototype and the handoff folder
   are the orchestrator's).
2. In the clone ${SCR}/clones/c2: \`rsync -a --delete ${REPO}/Sources/ <c2>/Sources/\`, copy every file of ${REPO}/Tests over
   (rsync -a --delete ${REPO}/Tests/ <c2>/Tests/), README.md present, diff -rq clean; build; the whole suite
   \`swift test --skip-build --xunit-output ${SCR}/D4-suite/full.xml > ${SCR}/D4-suite/full.log 2>&1; echo "exit $?"\` (create the
   folder): counts per target from the xml, every failure, the skipped tests, the known issues.
3. The reports of this round below: check each claim you can (re-run a red/green comparison with ${SCR}/redgreen.py; read
   the mutation table; spot-check an equivalence argument).
Findings: blocking only for a broken promise, a false doc, a missing or wrong test, a failing suite, a repository file
citing scratch; minor otherwise.
THE REPORTS:\n${JSON.stringify({ keeps, mutation, equiv, amendHistory, docs }, null, 1)}`,
  { label: 'review:closing', phase: 'Close', schema: REVIEW, model: 'opus', effort: 'xhigh' })

return { stoppedAt: null, amendHistory, keeps, mutation, equiv, docs, review }
