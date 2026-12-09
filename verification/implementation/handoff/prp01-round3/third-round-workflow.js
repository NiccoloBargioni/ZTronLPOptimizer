export const meta = {
  name: 'prp01-third-round',
  description: 'Act on the verification of the second build: amend D-M (its cost bound) and add D-U (no NaN τ part at τ = ±0), the prototype with U, the final mutation-killing tests, red tests of this round, the third build, and a last verification (review, mutation, fuzz, the full suite, differential) with refutation',
  phases: [
    { title: 'Prepare', detail: 'amendment fix3 (D-M corrected, D-U, wording); prototype with U; the final PropagationTests+Mutants.swift' },
    { title: 'Red tests', detail: 'PropagationTests+SecondFindings.swift: red on the second build; amendment check' },
    { title: 'Settle', detail: 'red and green checks of the new tests, fix loops; stop if a new decision is needed' },
    { title: 'Build', detail: 'author: D-U and the docs; every test file passes unchanged' },
    { title: 'Prepare clones', detail: 'the third build into c1, c2, c3' },
    { title: 'Verify', detail: 'review; mutation on the final suite; fuzz regression; full suite then differential' },
    { title: 'Refute', detail: 'per line: run the reproducers, check the scope' },
  ],
}

const REPO = '/Users/admin/Documents/ZTronLPOptimizer'
const SCR = '/private/tmp/claude-501/s/998976848963/scratchpad/prp01'
const H = `${REPO}/verification/implementation/handoff`
const DEC = `${H}/DECISIONS-PRP-01-fix-pass.md`
const T = `${REPO}/Tests/ZTronLPCoreTests`
const SF = `${T}/PropagationTests+SecondFindings.swift`
const MF = `${T}/PropagationTests+Mutants.swift`
const FF = `${T}/PropagationTests+FixFindings.swift`
const PROTO = `${H}/precheck-prp01/amended.py`
const D2 = `${SCR}/w-d2-output.json`
const MUT = `${SCR}/mut`
const V1 = `${SCR}/snap/v1/Propagation.swift`
const V2 = `${SCR}/snap/v2/Propagation.swift`

const CTX = `
CONTEXT (you have nothing else; read the files named here).

Project: ZTronLPOptimizer, a Swift LP/MILP solver at ${REPO} (Swift 6, swift-testing). The bound propagator
\`LinearPropagator\` (Sources/ZTronLPCore/Model/Propagation.swift, RowActivity.swift beside it) answers to the solver's
incumbent test \`IncumbentRule.admits\` (Sources/ZTronLPBranchAndBound/IncumbentRule.swift, spec §4.1): it must never
exclude a point that rule admits, as the rule computes it in doubles, and \`.infeasible\` must mean that no admitted point
exists. A fix pass is under way: the first build (rule D-A ... D-L; source kept at ${V1}), the second build (D-M ... D-T;
the code now in the repository, a copy at ${V2}), and now a third round after the verification of the second build.

Sources of truth, in this order where they differ:
1. ${DEC}: decisions D-A ... D-T (sections "Decisions", "After the build and the first verification").
2. SPECIFICATION-v0.2.md: §8.2 "The propagator" (grep -n "### 8.2"), rows PRP-01.1 ... PRP-01.6 and 01.8
   (grep -n "^| PRP-01\\."), §13.17 (open questions), amended for the fix pass by the scripts in ${H}/amendments/
   (\`git -C ${REPO} diff -- SPECIFICATION-v0.2.md\` shows them all).
3. The prototype ${PROTO} (Python; rule="second" = D-A, B, C, D, F, G, N, O, P, Q, S, T; \`Propagator(lp,
   Tolerances(tau, 1e-6), rule="second", activity="swift", allowance="running", rounding="swift")\` mirrors the Swift
   code bit for bit; run with \`python3 -I -B\` from ${REPO}; its one-pass tighten is O(n²): keep rows short).
4. The tests that must keep passing unchanged: Tests/ZTronLPCoreTests/PropagationTests+Defects.swift (17, red before the
   first build), PropagationTests+FixFindings.swift (5, red on the first build: 54 issues), and the files this workflow
   adds. ${D2} holds the second round's full report (key "results": the five verification lines, their findings and
   refutations; "author"; "amendHistory"; "testHistory").

The verification of the second build (in ${D2}) found no break of the promise (fuzz: 1.54 million problems, 0
violations; differential: 51,444 problems, bit for bit with the prototype where it should be), and:
- DM-1 / C4R2-F1 (doc, both refuters agree): the cost D-M states for E′ from the running sums is false. Each upward
  addition after a dominant term keeps up to one ulp of it, so E′ of the dominant entry exceeds the one-pass value by
  about (n_i + 2k + 1)·ulp of the largest magnitude sum (k the bounds the call changed), not 2·ulp; the τ part likewise
  with ulp(u_i + Σ abs(a_ij)); a bound loosens by more than τ from Σ abs(a_ij·b_j) about 6.8·10¹⁹/n_i on, not only above
  3·10¹⁹. Measured: 10× the stated bound at n_i = 21, 99× at n_i = 201, 500× on crafted rows; sound everywhere. DM-2
  (minor): a term below 2^-968 is put in one place up and taken out one place down (Rounded.product steps it outward),
  so E′ keeps 2^-1074 where the one-pass sums nothing: D-M's bound needs an absolute part.
- C4R2-F2 (doc / not a defect): S = u_i + Σ abs(a_ij) over the continuous entries, summed once per call, can overflow
  (coefficients near 1e308); E′ from the running sums is then +∞ at τ > 0 (no bound) where the one-pass E′ is finite,
  and at τ = 0 it is 0·∞ = NaN. C4R2-F3 / R2-m1 (doc): rowAllowance is NaN at τ = ±0 when S overflows, and at τ = −∞
  when the magnitude sum overflows; with a NaN τ and an infinite b_j it is +∞; its doc says otherwise.
- Mutation (177 mutants): with the property tests of ${SCR}/clones/c3/Tests/ZTronLPCoreTests/PropagationTests+Mutants.swift
  (21 tests) and the recheck's four (${SCR}/recheck/MutRecheck.swift: killers of M24 and M27; MutRecheck2.swift:
  spec-only replacements of absoluteTermIsAddedLast and rowTestAllowanceCarriesTheAbsoluteTerm, which pinned more than
  the spec, shown by the conforming variants V1 and V2 in ${SCR}/recheck/variants/), 161 killed, 9 equivalent, 7
  survivors (M23, M26, M53 sound; M221, M223 differ only where E = NaN at τ = ±0; M25, M28 unresolved).
- Minor docs: R2-m4 (an integer column's working bound can be NaN when the problem's bound is NaN); the refutation of
  D-S and D-T (key amendHistory[0].refuteST): "only weakens" holds per evaluation, not for propagate's end state
  (thresholds make the fixed point path dependent: 15 of 63,000 problems at τ < 0); a room computed in doubles can
  reach about (r + 2^-53)·abs(b) outside a bound as given, which the third r of 3r covers; the measure of a kept point
  is NaN at an infinite bound when τ = −∞; the amendment check's 4 wording points (key amendHistory[0].check).
- Spec question for the owner (edges): at τ < 0 the sides test answers .infeasible for every equality row with small
  sides (x − y = 0, x and y in [0, 1e6], τ = −1e-7: .infeasible(row: 0) although (1e5, 1e5) is admitted; outside the
  promise by the sides exception, since Σ abs(a_ij·x_j) > abs(rl) + abs(ru)); using 2·max(τ, 0)·u_i in the threshold would
  only weaken.

DECISIONS OF THIS ROUND (the orchestrator's; to be written into the spec and the decisions file):
- D-M stays (the running sums stay doubles), with its cost restated correctly: the bound derived from the algorithm as
  PRP-01.4 states it, with an absolute part for terms below 2^-968, and the threshold where it passes τ; the overflow of S
  is part of the cost (E′ infinite where the one-pass value may be finite; a weakening, never a refusal).
- D-U: at τ = ±0 the τ part is 0, whatever S (the exact τ·S is 0: S is the sum of finite coefficients; the NaN came from
  the double S overflowing). Elsewhere a non-finite E stays as now: +∞ (no bound, no failure) when a term is counted
  infinite, at τ = +∞, or at τ > 0 with S overflowing; at τ = −∞ the τ part is −∞, and E is NaN there only when the
  magnitude sum overflows too (the rule admits nothing at τ = −∞ in a problem with a row); a NaN τ is outside the promise.
- The sides test at τ < 0 is unchanged; it goes to §13.17 as an open question with the instance and the option.

Constants: tau = Tolerances.primalFeasibility = 1e-7 by default; integrality tolerance 1e-6; r = 1e4 * 2^-52;
2^-1074 = Double.leastNonzeroMagnitude. Swift commands, each with its exit code and never piped:
\`swift build --build-tests > <log> 2>&1; echo "exit $?"\`; \`swift test --skip-build --filter <Suite> --xunit-output <x.xml> > <log> 2>&1; echo "exit $?"\`
(swift-testing writes <x>-swift-testing.xml; read it when counts matter). Python: python3 -I -B. Never commit, never push,
never touch git state. DISK IS NEARLY FULL (about 7 GiB free; the clones share blocks): no new package copies; check
\`df -h /System/Volumes/Data\` before each build and stop and report below 3 GiB. Only the clones ${SCR}/clones/c1, c2, c3
exist. Your final output is data for an orchestrator: concrete, terse, with numbers.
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
  properties: { script_path: { type: 'string' }, replacements: { type: 'array', items: { type: 'string' } }, dm_bound: { type: 'string' }, lint_exit: { type: 'number' }, journal_note: { type: 'string' }, stopped_for_a_decision: { type: 'boolean' }, notes: { type: 'string' } },
  required: ['script_path', 'replacements', 'dm_bound', 'lint_exit', 'journal_note', 'stopped_for_a_decision', 'notes'],
}
const PROTO_OUT = {
  type: 'object',
  properties: { how_to_use: { type: 'string' }, default_unchanged: { type: 'string' }, u_cases: { type: 'string' }, values_moved: { type: 'string' }, problems: { type: 'string' } },
  required: ['how_to_use', 'default_unchanged', 'u_cases', 'values_moved', 'problems'],
}
const MUTF_OUT = {
  type: 'object',
  properties: { file: { type: 'string' }, tests: { type: 'array', items: { type: 'string' } }, kills: { type: 'string' }, variants: { type: 'string' }, runs: { type: 'string' }, notes: { type: 'string' } },
  required: ['file', 'tests', 'kills', 'variants', 'runs', 'notes'],
}
const TESTS_OUT = {
  type: 'object',
  properties: {
    file: { type: 'string' },
    tests: { type: 'array', items: { type: 'object', properties: { name: { type: 'string' }, kind: { type: 'string', enum: ['defect', 'demonstration', 'control'] }, second_build_result: { type: 'string' }, expected_after_fix: { type: 'string' } }, required: ['name', 'kind', 'second_build_result', 'expected_after_fix'] } },
    fixfindings_changes: { type: 'string' }, red_run: { type: 'string' }, other_tests: { type: 'string' }, notes: { type: 'string' },
  },
  required: ['file', 'tests', 'fixfindings_changes', 'red_run', 'other_tests', 'notes'],
}
const AUTHOR_OUT = {
  type: 'object',
  properties: {
    files_changed: { type: 'array', items: { type: 'string' } }, implementation: { type: 'string' }, docs_changed: { type: 'string' },
    tests_changed: { type: 'string' }, build_exit: { type: 'number' }, propagation_tests: { type: 'string' },
    propagation_tests_exit: { type: 'number' }, all_defect_files_pass: { type: 'boolean' }, rowactivity_tests_exit: { type: 'number' },
    timings: { type: 'string' }, deviations: { type: 'string' }, believed_wrong: { type: 'string' },
  },
  required: ['files_changed', 'implementation', 'docs_changed', 'tests_changed', 'build_exit', 'propagation_tests', 'propagation_tests_exit', 'all_defect_files_pass', 'rowactivity_tests_exit', 'timings', 'deviations', 'believed_wrong'],
}
const FINDING_ITEMS = { type: 'array', items: { type: 'object', properties: {
  id: { type: 'string' }, severity: { type: 'string', enum: ['blocking', 'minor'] }, where: { type: 'string' }, problem: { type: 'string' },
  spec_basis: { type: 'string' }, reproducer: { type: 'string' }, expected: { type: 'string' }, actual: { type: 'string' }, prototype_says: { type: 'string' },
}, required: ['id', 'severity', 'where', 'problem', 'spec_basis', 'reproducer', 'expected', 'actual', 'prototype_says'] } }
const FINDINGS = { type: 'object', properties: { summary: { type: 'string' }, coverage: { type: 'string' }, findings: FINDING_ITEMS }, required: ['summary', 'coverage', 'findings'] }
const REFUTE = {
  type: 'object',
  properties: { verdicts: { type: 'array', items: { type: 'object', properties: {
    id: { type: 'string' }, refuted: { type: 'boolean' }, reason: { type: 'string' }, evidence: { type: 'string' },
    kind: { type: 'string', enum: ['code', 'rule', 'test', 'doc', 'not-a-defect'] },
  }, required: ['id', 'refuted', 'reason', 'evidence', 'kind'] } } },
  required: ['verdicts'],
}
const blockingOf = (c) => (c && c.findings ? c.findings.filter((f) => f.severity === 'blocking') : [])

const amendCheckPrompt = (round, extra) => `${CTX}
YOUR TASK: CHECK THE AMENDMENT OF THIS ROUND (round ${round}). Read-only. The script(s): ${H}/amendments/amend_prp01_round2_fix3.py${round > 1 ? ' and the fix scripts after it' : ''}
(\`git -C ${REPO} diff -- SPECIFICATION-v0.2.md\` shows every amendment; this round's are D-M's cost, D-U, the non-finite
corners of E, the wording points, R2-m4, the refutation's three minor points, §13.17 item 10). Blocking: D-M's restated
bound is not a true upper bound of the excess for the algorithm PRP-01.4 states (check it against every measured instance
in ${D2}: DM-1, DM-1b, DM-1t, C4R2-F1's two, DM-2's subnormal cases; recompute with the prototype, allowance="running"
against "onepass", and by hand), or its threshold is wrong; D-U or a non-finite corner stated wrongly (check with the
prototype after it gains U); a decision missing from §8.2 or from its row; a contradiction between §8.2, a row, the
decisions or another sentence; lint not exiting 0 (\`python3 -I ${REPO}/Scripts/spec-lint.py ${REPO}/SPECIFICATION-v0.2.md; echo "exit $?"\`).
Minor: wording. Set new_decision_needed when a finding cannot be fixed by text alone.${extra || ''}`

phase('Prepare')
const prepared = await parallel([
  () => agent(`${CTX}
YOUR TASK: THE AMENDMENT OF THIS ROUND. Write ${H}/amendments/amend_prp01_round2_fix3.py in the style of
amend_prp01_round2_fix2.py (rep(old, new) asserting exactly one occurrence; replacement text wrapped as the spec's §8.2 is,
about 92 columns, rows one line; one journal line appended to verification/implementation/STEPS.jsonl, step "PRP-01.6",
event "note", that says what changed, that the decisions are the orchestrator's, and that the work ran on Opus 5.5 at the
owner's request), run it once, lint (exit 0), and mirror every change in ${DEC} (D-M corrected in place with a note;
D-U added after D-T; the refined "only weakens" of D-S and D-T; and a new section "After the second build and its
verification (2026-12-04)" with the round's counts from ${D2}: the author's results, fuzz 1,540,000 problems and 21.4
million admitted points with 0 violations, differential 51,444 problems, mutation 177 mutants with 161 killed, 9
equivalent and 7 survivors (named, with why), the findings and what was done with each). The text:
1. D-M's cost, in PRP-01.4 and D-M (and wherever §8.2 refers to it): derive from the algorithm as PRP-01.4 states it (sums
   once per call over the stored entries, upward; old terms out rounded down, new in rounded up; E′ the sums less the
   entry's terms) a true upper bound of how far E′ from the running sums can exceed the one-pass value: the magnitude
   part in ulps of the largest magnitude sum the call held, counted by n_i and by k (the bounds the call changed); the τ
   part (τ ≥ 0) in ulps of u_i + Σ abs(a_ij); an absolute part for terms below 2^-968 (each stepped one place outward:
   in up, out down); and where the loosening passes τ (about 6.8·10¹⁹/n_i for k = 0 and abs(a_ik) = 1: derive it). Check
   your bound against every measured instance in ${D2} (DM-1, DM-1b, DM-1t, C4R2-F1, DM-2; the reproducers are in
   ${SCR}/D2-refute/differential/Refute_differential.swift and ${SCR}/D2-refute/edges/Refute_edges.swift) with the
   prototype (allowance="running" against "onepass", rule="second") and say each ratio excess/bound (all at most 1). Add
   the overflow of S: E′ from the running sums is then infinite where the one-pass value may be finite (C4R2-F2's row
   \`1e308·x0 + 1e308·x1 ≤ 1\`). It refuses nothing.
2. D-U in §8.2 (the τ part sentence) and PRP-01.4/01.5 (E and E′): at τ = ±0 the τ part is 0, whatever S. The non-finite
   corners of E as the orchestrator's decision above states them, in §8.2 once.
3. The amendment check's four wording points (${D2}, amendHistory[0].check.findings), R2-m4 (§8.2 and PRP-01.1: an integer
   column's working bounds are integers or infinite "unless τ is NaN, the given bound is NaN, or ..."), and the refutation's
   minor points (amendHistory[0].refuteST.findings): D-S's and D-T's "only weakens" is per evaluation (the end state of
   propagate can differ through the thresholds, which no admitted point notices); the room a bound as given has, computed in
   doubles, reaches about (r + 2^-53)·abs(b), which the magnitude factor's third r covers (say so where §8.2 says "at most
   r·|b|"); a kept continuous coordinate is measured within ρ(bound) of a finite bound only (an infinite bound keeps every
   value), in §8.2's "Outside the promise" and PRP-01.8.
4. §13.17 item 10 (after item 9): the sides test at τ < 0, with the instance above, that it is outside the promise by the
   sides exception, and the option (2·max(τ, 0)·u_i only weakens); a question for the owner.
5. Rows' tests: PRP-01.5's tests gain, at a feasibility tolerance of 0, the row \`1e308·x + 1e308·y ≤ 1e8\` with x and y
   continuous in [1e-300, 2e-300]: \`.infeasible(row: 0)\` (its minimum activity 2e8 is far above ru + E; E is NaN without
   D-U and the row test decides nothing); PRP-01.4's tests gain, at a feasibility tolerance of 0, a \`tighten\` of
   \`1e308·x0 + 1e308·x1 ≤ 1\` with x0 in [0, ∞) and x1 in [0, 1e-300] that gives x0 a finite upper bound (without D-U, +∞).
   Check both with the prototype after it gains U (or by hand: the exact τ part is 0) and give the values.
Change nothing else. dm_bound: the formula you wrote and the ratios.`, { label: 'amend:fix3', phase: 'Prepare', schema: AMEND_OUT, model: 'opus', effort: 'xhigh' }),
  () => agent(`${CTX}
YOUR TASK: PUT D-U INTO THE PROTOTYPE. Edit ${PROTO} only (keep a copy first in ${SCR}/D3-proto/, create it). Add D-U as the
decision letter "U" (at τ = ±0 the τ part of E and of E′ is 0 whatever S, in the one-pass sums and in the running sums of
D-L) and make rule="second" include it. Every other rule and the default stay byte for byte: re-run the stored scripts
beside the prototype and the D2 scripts in ${SCR}/D2-proto/ (rows_values, compare_ff, fixfindings_port.py) and show what
moves (only cases with τ = ±0 and S overflowing may move). Then give the values for: rowAllowance at τ = 0 and τ = −0 of
the row \`1e308·x + 1e308·y\` with x and y in [0, 1e-300] and in [1e-300, 2e-300] (atMinimum true and false, without nil
and each entry); propagate at τ = 0 on \`1e308·x + 1e308·y ≤ 1e8\`, x and y continuous in [1e-300, 2e-300] (verdict, work);
a drained tighten at τ = 0 of \`1e308·x0 + 1e308·x1 ≤ 1\`, x0 in [0, ∞), x1 in [0, 1e-300] (bounds), and the same at
τ = 1e-7 (+∞ expected: S overflows at τ > 0); each without U too.`, { label: 'proto:add-U', phase: 'Prepare', schema: PROTO_OUT, model: 'opus', effort: 'high' }),
  () => agent(`${CTX}
YOUR TASK: THE FINAL MUTATION-KILLING TESTS. Build ${MF} (suite \`PropagationTestsMutants\`, as in c3): start from
${SCR}/clones/c3/Tests/ZTronLPCoreTests/PropagationTests+Mutants.swift (21 tests), replace absoluteTermIsAddedLast and
rowTestAllowanceCarriesTheAbsoluteTerm by the spec-only replacements in ${SCR}/recheck/MutRecheck2.swift, and add the
killers of M24 and M27 from ${SCR}/recheck/MutRecheck.swift (each with a doc comment in the file's style: the clause, the
mutants it kills, the instance, the exact value's source script). Work in the clone ${SCR}/clones/c3 (its Sources are the
second build; check \`diff -rq ${REPO}/Sources ${SCR}/clones/c3/Sources\`): put the file there, build, run
\`--filter PropagationTestsMutants\` three times (all pass, no flaky timing); for every mutant the file names, apply it
(${MUT}/apply2.py with ${MUT}/mutants2.py), build, run the suite, restore: each fails at an #expect of a test that names
it; run the two replacements on the conforming variants V1 and V2 (${SCR}/recheck/variants/apply_variant.py): they pass;
restore c3 and check diff -rq. Then copy the file into ${MF} in the repository (the only repository file you create) and
remove it from c3. Report the kill table (mutant: test) and which survivors stay (M23, M26, M53, M221, M223, M25, M28, each
with why).`, { label: 'mutants:finalize', phase: 'Prepare', schema: MUTF_OUT, model: 'opus', effort: 'xhigh' }),
])
let amend = prepared[0]
const proto = prepared[1]
const mutf = prepared[2]
if (!amend || amend.stopped_for_a_decision || amend.lint_exit !== 0) {
  log('the amendment did not complete: the orchestrator decides')
  return { stoppedAt: 'amendment', amend, proto, mutf }
}

phase('Red tests')
const redBrief = (previous, checks) => `${CTX}
YOUR TASK: ${previous ? 'REVISE' : 'WRITE'} THE TESTS OF THIS ROUND. File ${SF} (create it), suite
\`@Suite("LinearPropagator: findings of the verification of the second build") struct PropagationTestsSecondFindings\`,
self-contained as PropagationTests+FixFindings.swift is (fileprivate helpers, its verbatim copy of IncumbentRule.admits).
Three kinds of test, each named so in its doc comment:
(a) DEFECT tests (red on the second build, green after D-U): rowAllowance at τ = 0 and at τ = −0 of a row whose continuous
    Σ abs(a_ij) overflows (\`1e308·x + 1e308·y\`, x and y in [0, 1e-300]) is not NaN and is at least the exact E (Python
    fractions: (3r + γ_i)·Σ abs(a_ij·b_j) + (n_i + 3)·2^-1074 at τ = 0; the script in ${SCR}/D3-tests/exact/, its name in the
    doc comment); \`propagate\` at τ = 0 on \`1e308·x + 1e308·y ≤ 1e8\`, x and y continuous in [1e-300, 2e-300], is
    \`.infeasible(row: 0)\` (no point is admitted: check it with the admits copy on a grid and argue it); a drained \`tighten\` at
    τ = 0 of \`1e308·x0 + 1e308·x1 ≤ 1\`, x0 in [0, ∞), x1 in [0, 1e-300], gives x0 a finite upper bound that keeps every
    admitted point.
(b) DEMONSTRATIONS of the documentation findings (they pass before and after: the code is right, a sentence was wrong):
    D-M's cost on DM-1, DM-1b, DM-1t, C4R2-F1's instances and a DM-2 subnormal one: tighten's bound minus the one-pass
    bound is at least 0 and at most the bound the amended PRP-01.4 states (amend's dm_bound below), and every admitted point
    is kept; the doc comment gives the excess measured against the old sentence's bound (10×, 99×, 6×, 500×) and names the
    reproducers that asserted the old sentence and failed on the second build (${SCR}/D2-refute/differential/,
    ${SCR}/D2-refute/edges/). C4R2-F2 at τ = 1e-7: tighten's bound is never tighter than the one-pass bound (here +∞
    against 1.0000000000111e-07) and keeps the admitted points.
(c) A CONTROL of the open question §13.17 item 10: x − y = 0 with x and y continuous in [0, 1e6] at τ = −1e-7 is
    \`.infeasible(row: 0)\` while the admits copy admits (1e5, 1e5): outside the promise by the sides exception (assert that
    Σ abs(a_ij·x_j) > abs(rl) + abs(ru) for that point); the doc comment says the owner may change it.
Also in ${FF}: fix the header's broken line wrap and its stale provenance note (rule "second" of the prototype now holds D-S
and D-T), and make its \`keeps\` helper skip an infinite bound (at τ = −∞ the room of an infinite bound is NaN; no current
test reaches it); nothing else there. RUN in the clone ${SCR}/clones/c1 (it may change; check \`df\` first): (1) the second
build: \`rsync -a --delete ${REPO}/Sources/ ${SCR}/clones/c1/Sources/\` (the repository's Sources are still the second build;
check \`cmp ${V2} ${REPO}/Sources/ZTronLPCore/Model/Propagation.swift\`), copy ${SF}, ${FF} and ${MF} into its
Tests/ZTronLPCoreTests/, build, run \`--filter PropagationTestsSecondFindings\` and \`--filter PropagationTests\` with xml into
${SCR}/D3-tests/r${previous ? 'N' : '0'}/: every defect test fails at the expectations that pin D-U, every demonstration and
control passes, and the other suites pass (PropagationTests 20, Defects 17, FixFindings 5, Mutants); (2) the first build for
FixFindings: copy ${V1} over the clone's Propagation.swift, build, run \`--filter PropagationTestsFixFindings\` (5 of 5 fail,
54 issues, as before your edit), then restore the clone's Sources from the repository.
${previous ? `YOUR PREVIOUS REPORT:\n${JSON.stringify(previous, null, 1)}\nTHE CHECKS (fix every blocking finding, take minor ones where right):\n${JSON.stringify(checks, null, 1)}\n` : ''}
THE AMENDMENT:\n${JSON.stringify(amend, null, 1)}\nTHE PROTOTYPE WITH U:\n${JSON.stringify(proto, null, 1)}`

const stage2 = await parallel([
  () => agent(redBrief(null, null), { label: 'tests:write', phase: 'Red tests', schema: TESTS_OUT, model: 'opus', effort: 'xhigh' }),
  () => agent(amendCheckPrompt(1, `\nTHE AUTHOR'S REPORT:\n${JSON.stringify(amend, null, 1)}\nTHE PROTOTYPE WITH U:\n${JSON.stringify(proto, null, 1)}`),
    { label: 'check:amendment', phase: 'Red tests', schema: CHECK, model: 'opus', effort: 'high' }),
])
let tests = stage2[0]
let amendCheck = stage2[1]

phase('Settle')
const amendHistory = [{ round: 1, amend, check: amendCheck }]
let needsDecision = amendCheck && amendCheck.new_decision_needed
for (let round = 1; round <= 2 && blockingOf(amendCheck).length > 0 && !needsDecision; round++) {
  amend = await agent(`${CTX}
YOUR TASK: FIX THE AMENDMENT (round ${round}). Write ${H}/amendments/amend_prp01_round2_fix${round + 3}.py (same style), run it,
lint (exit 0), mirror in ${DEC}, one journal note. Fix every blocking finding below by text alone; if one needs the rule to
change, do NOT decide it: set stopped_for_a_decision and explain the options.
FINDINGS:\n${JSON.stringify(amendCheck.findings, null, 1)}`, { label: `amend:fix:r${round}`, phase: 'Settle', schema: AMEND_OUT, model: 'opus', effort: 'xhigh' })
  if (!amend || amend.stopped_for_a_decision) { needsDecision = true; break }
  amendCheck = await agent(amendCheckPrompt(round + 1, `\nTHE FIX:\n${JSON.stringify(amend, null, 1)}`), { label: `check:amendment:r${round + 1}`, phase: 'Settle', schema: CHECK, model: 'opus', effort: 'high' })
  amendHistory.push({ round: round + 1, amend, check: amendCheck })
  needsDecision = amendCheck && amendCheck.new_decision_needed
}
if (needsDecision || blockingOf(amendCheck).length > 0) {
  log('the amendment is not settled: the orchestrator decides before the build')
  return { stoppedAt: 'amendment', amendHistory, proto, mutf, tests }
}

const testHistory = []
for (let round = 1; round <= 3; round++) {
  const checks = await parallel([
    () => agent(`${CTX}
YOUR TASK: CHECK THE TESTS OF THIS ROUND ON THE SECOND BUILD (round ${round}). Read-only on the repository. In the clone
${SCR}/clones/c1: rsync the repository's Sources (still the second build: \`cmp ${V2} ${REPO}/Sources/ZTronLPCore/Model/Propagation.swift\`
must exit 0; if not, stop and report), copy ${SF}, ${FF} and ${MF} into Tests/ZTronLPCoreTests/, build, run
\`--filter PropagationTestsSecondFindings\` and \`--filter PropagationTests\` with xml into ${SCR}/D3-red/r${round}/ (keep them: the
last round's is the record). Every DEFECT test fails at the expectations that pin D-U, with the values the defect
predicts (quote them); every DEMONSTRATION and CONTROL passes; the other suites pass; the admits copy is verbatim (diff it
against IncumbentRule.swift); only the propagator's API is used; FixFindings changed only in its header and its keeps
helper (\`diff\` it against ${SCR}/snap/v2/PropagationTests+FixFindings.swift). Blocking: a defect expectation that passes or
fails for another reason, a demonstration that fails, a crash, a wrong instance. new_decision_needed false unless the rule is wrong.
THE WRITER'S REPORT:\n${JSON.stringify(tests, null, 1)}`, { label: `check:red:r${round}`, phase: 'Settle', schema: CHECK, model: 'opus', effort: 'xhigh' }),
    () => agent(`${CTX}
YOUR TASK: CHECK THAT EVERY EXPECTATION OF ${SF} IS PROMISED BY THE AMENDED SPEC AND DELIVERED UNDER IT (round ${round}).
Read-only. For every expectation: compute it under the prototype's rule="second" with U (the report below), in the 8
configurations (activity exact/swift × allowance onepass/running × rounding exact/swift) where they apply, and by hand where
rounding matters; judge whether every faithful implementation of the amended §8.2, rows and decisions passes it (no exact
value the spec leaves open, no dependence on the order of summation or on D-L's excess beyond D-M's stated bound, no
admitted point the amended rule may exclude). The demonstrations of D-M check the amended bound: recompute each ratio.
Blocking: an expectation the amended rule does not deliver or does not promise. Minor: weak tests.
THE WRITER'S REPORT:\n${JSON.stringify(tests, null, 1)}\nTHE AMENDMENT:\n${JSON.stringify(amend, null, 1)}\nTHE PROTOTYPE:\n${JSON.stringify(proto, null, 1)}`,
      { label: `check:green:r${round}`, phase: 'Settle', schema: CHECK, model: 'opus', effort: 'xhigh' }),
  ])
  testHistory.push({ round, tests, checks })
  const blocking = checks.filter(Boolean).flatMap((c) => blockingOf(c))
  log(`tests of this round, round ${round}: ${blocking.length} blocking finding(s)`)
  if (checks.some((c) => !c)) return { stoppedAt: 'tests', amendHistory, proto, mutf, testHistory }
  if (blocking.length === 0) break
  if (round === 3) return { stoppedAt: 'tests', amendHistory, proto, mutf, testHistory }
  tests = await agent(redBrief(tests, checks), { label: `tests:revise:r${round}`, phase: 'Settle', schema: TESTS_OUT, model: 'opus', effort: 'xhigh' })
}

phase('Build')
const author = await agent(`${CTX}
YOUR TASK: THE THIRD BUILD. Work in the repository: Sources/ZTronLPCore/Model/Propagation.swift and
Tests/ZTronLPCoreTests/PropagationTests.swift only. Do NOT edit PropagationTests+Defects.swift, +FixFindings.swift,
+SecondFindings.swift or +Mutants.swift: all must pass as they are.
1. Read the amendment of this round (\`git -C ${REPO} diff -- SPECIFICATION-v0.2.md\`; the scripts amend_prp01_round2_fix3.py
   and after; the decisions' D-M, D-U and the last section), the SecondFindings file, then Propagation.swift whole.
2. Implement D-U: at τ = ±0 the τ part of E and of E′ is 0 whatever S, in rowAllowance, in impliedBounds' one-pass E′ and in
   tighten's running sums (AllowanceSums); nothing else in the arithmetic changes. Make the doc comments true: rowAllowance's
   non-finite corners as §8.2 now states them (R2-m1, C4R2-F3), the initializer's (R2-m4: a NaN bound is kept as given),
   tighten's D-M cost as PRP-01.4 now states it (DM-1, DM-2, C4R2-F2), and any other sentence this round's amendment changed.
3. PropagationTests.swift: the new instances the amended rows PRP-01.4 and 01.5 name (with their values); nothing else.
4. Run in ${REPO}: \`swift build --build-tests > ${SCR}/D3-author/build.log 2>&1; echo "exit $?"\` (create the folder),
   \`swift test --skip-build --filter PropagationTests --xunit-output ${SCR}/D3-author/prop.xml > ${SCR}/D3-author/prop.log 2>&1; echo "exit $?"\`
   (it runs PropagationTests, Defects, FixFindings, SecondFindings and Mutants) and the same with \`--filter RowActivityTests\`.
   All must pass; give the count per suite from the xml.
5. A value of a row or a test that does not come out under a faithful implementation is REPORTED, not bent; never edit a
   defect or mutation test file. Report the time of one tighten of a row of 10^5 entries (scratch measurement only).`,
  { label: 'author:third-build', phase: 'Build', schema: AUTHOR_OUT, model: 'opus', effort: 'xhigh' })
if (!author || author.build_exit !== 0 || author.propagation_tests_exit !== 0 || author.rowactivity_tests_exit !== 0 || !author.all_defect_files_pass) {
  log('the third build is not green: the orchestrator decides')
  return { stoppedAt: 'build', amendHistory, proto, mutf, testHistory, author }
}

phase('Prepare clones')
const prep = await agent(`${CTX}
YOUR TASK: PUT THE THIRD BUILD INTO THE CLONES c1, c2, c3 (no new clone). In each: \`rsync -a --delete ${REPO}/Sources/ <clone>/Sources/\`,
copy the repository's PropagationTests.swift, PropagationTests+Defects.swift, +FixFindings.swift, +SecondFindings.swift,
+Mutants.swift and RowActivityTests.swift into <clone>/Tests/ZTronLPCoreTests/ (keep FuzzAdmitted*.swift in c1; remove any
other scratch test file, listing it), copy ${REPO}/README.md into c2 (a test reads it); check \`diff -rq ${REPO}/Sources <clone>/Sources\`;
build one clone at a time (\`swift build --build-tests > ${SCR}/clones/<clone>.build4.log 2>&1; echo "exit $?"\`), \`df\` after
each; in c3 run \`swift test --skip-build --filter PropagationTests > ${SCR}/clones/c3.prop4.log 2>&1; echo "exit $?"\`. Below
3 GiB free: stop and report. Report exit codes, times, df.`, { label: 'prepare:clones', phase: 'Prepare clones', model: 'opus', effort: 'low' })

const brief = `THE AUTHOR'S REPORT:\n${JSON.stringify(author, null, 1)}\nTHE CLONES:\n${prep}`
const FIND_RULES = `
Report findings, not impressions. "blocking": the code breaks the promise (excludes an admitted point, or answers
.infeasible where an admitted point exists), contradicts the amended §8.2 / rows / decisions, crashes, or makes a tighten
worse than O(row length); "minor": docs, test strength, style. Every behavioral finding carries a reproducer: Swift test
code using only the propagator's API that FAILS on the third build, with expected and actual values, the sentence it rests
on, and what the prototype (rule="second" with U) says; run it before you report it. Outside the promise: the sides
exception, overflow of a row's Σ abs(a_ij·x_j), bounds infinite the wrong way, a NaN τ, a non-finite coefficient, D-M's
excess within its stated bound. A kept continuous coordinate lies within ρ(bound) = max(0, τ + r·abs(bound)) of each finite
bound. Do not edit the repository.`

const LINES = [
  { key: 'review', clone: null, effort: 'high', prompt: `
YOUR TASK: THE CLOSING REVIEW OF THE FIX PASS (Opus 5.5 · high). Read-only (probes with the prototype only). Read
\`git -C ${REPO} diff -- Sources Tests\` (the whole fix pass against the baseline), \`diff ${V2} ${REPO}/Sources/ZTronLPCore/Model/Propagation.swift\`
(this round), and Propagation.swift whole. Clause by clause: every sentence of the amended §8.2 and of rows PRP-01.1 ... 01.6
and 01.8 against the code and PropagationTests.swift (each test a row names exists with the row's instances and values);
every decision D-A ... D-U built as written; each of the 8 findings of ${H}/review-prp01-6/REVIEW.md fixed (say how) or open;
doc comments true of the code; nothing outside the allowed files changed (\`git -C ${REPO} status --short\`; the spec, the
journal, the decisions, the amendments, the prototype and the handoff files are the orchestrator's). End your summary with
"review findings fixed: n of 8; open: ...".` },
  { key: 'mutation', clone: `${SCR}/clones/c3`, effort: 'xhigh', prompt: `
YOUR TASK: MUTATION ON THE FINAL SUITE in the clone ${SCR}/clones/c3 (only it and ${MUT} may change; restore c3's Sources from
the repository after every mutant and at the end; diff -rq). Re-map ${MUT}/mutants2.py to the third build where its text
changed (same ids; say which), add mutants for D-U, ids M280 on (the zero τ part dropped, in each of rowAllowance, the one-pass
E′ and the running sums; applied for τ ≤ 0 or for |τ| below some value instead of τ = ±0), and run every mutant with
\`--filter PropagationTests\` (now PropagationTests, Defects, FixFindings, SecondFindings and Mutants) under \`timeout 300\`,
one build at a time, into ${MUT}/results4.tsv (${MUT}/run2.sh and apply2.py show how). Every mutant must be killed or argued
equivalent (check each argument: look for an input where the mutant differs); report every non-equivalent survivor as a
finding with a killing test (exact values from Python fractions, shown to fail on the mutant and pass on the build). Give
the final table and counts.` },
  { key: 'fuzz', clone: `${SCR}/clones/c1`, effort: 'high', prompt: `
YOUR TASK: FUZZ REGRESSION in the clone ${SCR}/clones/c1 (only it may change). Its FuzzAdmitted.swift is the second round's
harness: run it on the third build (release if debug is too slow: \`swift test -c release --filter FuzzAdmitted\`) for at
least 300,000 problems over its families, and add a family for D-U (τ = 0 and −0, rows with continuous coefficients near
1e308 whose Σ abs(a_ij) overflows, small bounds so that the products stay finite, admitted points from grids): 0 violations
of K, I and S expected; nothing crashes. FuzzAdmittedFindings.swift must pass.` },
  { key: 'suite', clone: `${SCR}/clones/c2`, effort: 'high', prompt: `
YOUR TASK: THE FULL SUITE, THEN A DIFFERENTIAL, in the clone ${SCR}/clones/c2 (only it may change). 1. The whole package:
\`swift test --skip-build --xunit-output ${SCR}/D3-suite/full.xml > ${SCR}/D3-suite/full.log 2>&1; echo "exit $?"\` (create the
folder; README.md must be in the clone): give the counts per target from the xml, every failure with its message, and the
skipped tests. 2. The differential: reuse ${SCR}/D-diff-c2 (gen2.py ... gen4.py, compare scripts, the Swift harness the
second round used; copy the harness into the clone's Tests and remove it at the end) with the prototype's rule="second" now
holding U, allowance="running", rounding="swift", activity="swift": at least 15,000 problems including τ = ±0 with
overflowing Σ abs(a_ij) and the families of the second round; every difference other than the E = +∞ / NaN split at
τ = −∞ or a NaN τ (outside the promise) is a finding.` },
]

phase('Verify')
const results = await pipeline(
  LINES,
  async (v) => {
    const r = await agent(`${CTX}${FIND_RULES}${v.prompt}\n${brief}`, { label: `verify:${v.key}`, phase: 'Verify', schema: FINDINGS, model: 'opus', effort: v.effort })
    return { key: v.key, clone: v.clone, report: r, findings: r ? r.findings : [] }
  },
  async (res) => {
    const blocking = (res.findings || []).filter((f) => f.severity === 'blocking')
    if (blocking.length === 0) return { ...res, refutations: [] }
    const runClone = res.clone || `${SCR}/clones/c1`
    const checks = await parallel([
      () => agent(`${CTX}
YOUR TASK: TRY TO REFUTE THESE FINDINGS BY RUNNING THEM. In the clone ${runClone} (only it may change; if another agent may be
using it, wait until \`pgrep -f "${runClone}"\` shows no swift process): put each reproducer in
Tests/ZTronLPCoreTests/Refute3_${res.key}.swift, check \`diff -rq ${REPO}/Sources ${runClone}/Sources\`, build, run
\`--filter Refute3_${res.key}\` with xml into ${SCR}/D3-refute/${res.key}/; refuted when the reproducer passes, does not compile,
tests something else, or asserts what the amended spec does not promise; default to refuted when unsure. Move your file to
${SCR}/D3-refute/${res.key}/ at the end. kind: code, rule, test, doc, not-a-defect.
THE FINDINGS:\n${JSON.stringify(blocking, null, 1)}`, { label: `refute:run:${res.key}`, phase: 'Refute', schema: REFUTE, model: 'opus', effort: 'high' }),
      ...blocking.map((f) => () => agent(`${CTX}
YOUR TASK: TRY TO REFUTE THIS FINDING ON ITS SCOPE. Read-only (the prototype may be run). Is it a defect under the amended
§8.2, rows and decisions D-A ... D-U? Refuted when the point is not admitted (recompute), the case is outside the promise,
or the spec does not require the expected value; when the prototype behaves as the code does, the kind is "rule" if the
promise is broken, else "not-a-defect". Default to refuted when unsure.
THE FINDING:\n${JSON.stringify(f, null, 1)}`, { label: `refute:scope:${res.key}:${f.id}`, phase: 'Refute', schema: REFUTE, model: 'opus', effort: 'high' })),
    ])
    return { ...res, refutations: checks }
  },
)
const all = results.filter(Boolean)
log(`verification: ${all.length} of 4 lines returned; ${all.flatMap((r) => (r.findings || []).filter((f) => f.severity === 'blocking')).length} blocking finding(s) before refutation`)
return { stoppedAt: null, amendHistory, proto, mutf, testHistory, author, prep, results: all }
