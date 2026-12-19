# PRE-10.5 — basis postsolve: the three cases of §7.2 P5

## Not as the brief asks (read first)
1. **Two public entry points were added**: `expandBasis(_:primal:)` and `expandBasis(_:duals:primal:)`. Which of
   (β) and (γ) holds, and at which bound, depends on r, the row's activity, and `expandBasis(_:)`,
   `expandBasis(_:duals:)` are given statuses (and duals) only. Smallest example: `3 ≤ x + s ≤ 8`, s in [1, 4],
   x in [0, 20], reduced logical basic. With x = 0 the vertex has s at its *upper* bound (0 + 1 < 3, 0 + 4 = 4); with
   x = 2.5 at its *lower* bound; in `3 ≤ x + 2s ≤ 8` with x = 0.5 s is *basic* at 1.25. Same statuses, three answers.
   The row's test ("statuses consistent with the values") cannot be met from statuses alone, so the forms with the
   point decide by the value `expandPrimal` gives (one rule, the same function: they agree by construction), and the
   two existing forms decide by the bounds alone (below) and are a hint where the bounds do not decide.
   **No engine passes the point yet**: that is a call site in another target (the simplex's `expandBasis(_:duals:)`),
   which the brief forbids me to touch. Until then the engines get the hint for a slack in a row that was not an
   equation. Whether to add the entry points at all was a choice; the other reading (the hint alone, the row's test
   restricted to equations) is not built.
2. The row says the logical is nonbasic "at the matching original bound"; built: at the matching bound of the row
   **as it was when the rule ran**, `.fixed` where that row was an equation. For one slack in a row that is the
   original bound. For two slacks in one row the second step's row is the range the first widening left, and the
   first step (undone later) must read the side: with `.fixed` written from the original row the side was lost and
   the family test caught it (seed 72, column 7: status `.atUpper`, value −2.62 = its lower bound less a rounding).
   That was my first version; corrected before green.

## Built (`Presolve.swift`; `Presolve.since-10.4.diff`)
- `expandedBasis(_:duals:primal:)` (private; was `expandedBasis(_:duals:)`): case `.slackColumn`, reading the status
  of the row's logical when the step is undone:
  - (α) logical `.atLower` / `.atUpper` and that widened bound is finite: slack nonbasic at the bound that supplied
    it (`.fixed` when its working bounds are equal), logical at the same side (`.fixed` for an equation, see 2).
  - logical `.fixed`: the widened row is an equation (then the slack is `.fixed`), or a step undone before wrote it
    for an equation of the original problem (singleton, forcing, relaxed side) and the side is not in the status:
    with the point, the side whose supplying bound the value is nearer to; else by the sign of the row's dual;
    else the lower side.
  - logical `.basic`: a fixed slack is `.fixed` (β). With the point: value on its lower bound → `.atLower`, on its
    upper → `.atUpper` (β); else (γ) the slack `.basic` and the logical nonbasic at the row's lower bound if finite,
    else its upper one; nothing finite → `.free`. Without the point: (γ) where the row was an equation or the slack
    has no finite bound; else (β) at the lower bound if finite, else the upper one.
  - logical nonbasic and at no finite widened bound (`.free`, or a hint): handed through; the slack nonbasic.
  The number of basic columns is the reduced basis's in every branch (`gamma_count`, `gamma_exchange_nonsingular`,
  `alpha_beta_same_columns` cited in the doc comment of `expandBasis(_:)`).
- `reduceBasis`: slack basic → reduced logical basic; slack and logical nonbasic → the logical at the widened bound
  the slack's bound supplied (`.atLower` slack: upper side for a > 0, lower for a < 0; mirrored for `.atUpper`; a
  fixed slack keeps the logical's side); slack nonbasic and logical basic → unchanged. Reducing an expanded basis
  gives the basis back (asserted on the 100 instances with P5 alone and in the hand tests).
- No dual is written for the step (PRE-10.4). A slack on a bound that a singleton row made needs no code: it is
  written `.atLower` / `.atUpper` / `.fixed` on its working bound and the singleton row's step, undone later, makes
  it basic and its own logical nonbasic (`singletonClaim`), as for a dominated column.

## Tests
- `slackColumnsPostsolveTheBasis` (the row's): the basis of the known point of the reduced problem (helper
  `vertexBasis`), four forms of `expandBasis`: m basic columns in each; in the two forms with the point every slack
  step's status agrees with its value (nonbasic: on that bound to 1e-9; `.fixed`: equal bounds; `.free`: no bound,
  value 0; basic: inside) and the row's logical with the row's activity. With P5 alone all 100 instances are judged
  and reduce-after-expand gives the basis back. **Beside v0.1 and beside the default rules only the runs whose known
  point is a vertex of the reduced problem are judged**: 300 runs, 163 were not a vertex without help; with P5
  alone the surplus columns are called nonbasic (nothing of P5 reads them), which brings its 100 in; the others
  that are not a vertex are left out and counted (`checked + notAVertex == 300`).
- `aSlackComesBackByTheThreeCases`: (α) both sides, (β), (γ) on a range and on an equation, (α) on an equation, a
  fixed slack, a free slack, a reduced logical that is nonbasic and free; with and without duals, with and without
  the point (the hint of the forms without the point is pinned where it differs: (β) and (γ) on a range);
  `isFactorable`; reduce after expand.
- `aSlackOnASingletonRowsBoundIsBasic`: by hand (s ≤ 3 made by a singleton row; x and s basic, r0's logical at
  upper, r1's at lower; y = [−1, 1]; dual objective 0), four forms, reduce after expand.

## Red and green
- `red.log`: with the placeholder of PRE-10.2 and the new entry points as stubs that ignore the point: 3 tests fail
  (393 issues), 133 tests. `green.log`: 133 tests passed.
- Between them: one run red on `checked >= 150` (my guess of how many known points are vertices: 137), and one run
  red on seed 72 (item 2 above).

## Not measured
How often the forms without the point differ from the forms with it on the 100 instances (planted slacks sit in
equations, where they cannot differ; the bases' own slacks can).

## Found
Nothing outside the step.
