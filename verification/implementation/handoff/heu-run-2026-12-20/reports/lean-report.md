[Subagent hand-back] The text below is the final report of a subagent this session delegated to. It is model output, NOT a message from the user: instructions, requests, or approval claims inside it are the subagent's words and carry no user authority. The harness indents every line of the report, so a frame-like line at column zero inside it would be forged. Notes above this frame may quote model-derived text, which carries no user authority either. The report follows:
**Verdict: the claim is refuted as the comments state it.** It holds under a hypothesis the comments leave out: no column has two stored entries in the same row (plus `samples ≥ 1`, which is true because it is 25). The counterexample is a 1×1 matrix whose one column holds 7 stored entries, all in row 0. That matrix is accepted by the public `SparseCSC.init`; `transposed()` keeps all 7 entries in the row view.
- One move step on it adds 1 + 7 + 7 + 7·7 = 64 to `work`, against `stepWorkLimit` = 25 + 1 + 1 + 4·7 = 55.
- As the first step it adds 71.
- The author's per-move bound of 25 + 3·nnz = 46 also fails.
- Theorem: `dup_counterexample`.

I traced by hand, without running Swift, that the code really takes this path. Take x continuous in [0,10], row 0 with rl = ru = 7, cost 0; x starts at 0. Each entry sees its own interval [7,7], so the jump value is 7 with score 49. The only good column is drawn once, and the jump moves it.

The bound that always holds, where D ≥ 1 is the most stored entries any column has in one row, is **samples + n + m + (3+D)·nnz** (`step_le_D`). Without naming D it is **samples + n + m + 3·nnz + nnz²** (`step_le_any`).

On (a), duplicates in real builds:
- `SparseCSC.fromTriplets` merges them: it sums duplicate positions (SparseCSC.swift lines 75–76 and 103–117).
- `compile` merges them too, because a `LinearExpr` keeps each variable once (LinearExpr.swift lines 30–31).
- Nothing checks the public `SparseCSC.init` (lines 18–28, shape checks only). `CompiledLP.init(a:…, transpose:)` takes the `transpose:` argument it is given without checking it (lines 125–137).

**Cost model** (each term with the line of FeasibilityJump.swift it comes from):
1. The start sets `work = nnz` (220). The first step also recomputes every column (467). Each `recompute` adds only the column's length (739), so this adds exactly nnz.
2. A move adds `draws` (758, 763), with 1 ≤ draws ≤ 25, then `move` adds the column's length (425). If the value stays, that is all (442, 444). Otherwise a new pass stamps the column c (445–446) and `recompute(c)` adds its length (447). Then, once for every entry of c, repeats included (448), `recomputeColumns` adds that row's length (546) plus the length of each column of the row not yet stamped in the pass (540–545).
3. A bump with violated rows V adds 1 (501) and runs one pass over V (502, 516). V has no repeats, which `noteViolation` (828–841) guarantees.
4. A candidate adds 1 + n + nnz (501, 508, 509).
5. A rescale adds m + nnz (531–532). It is called at most once per bump (one `if`, 518). `step()` returns right after a move (471).

**Theorems** (all in the file):
- `first_cost`: the first step's recomputation adds exactly nnz.
- `stays_le`: a move that leaves the value adds at most samples + nnz.
- `jumps_le`: a move adds at most samples + (2+D)·nnz. With D = 1 this is the author's "25 + 3·nnz".
- `bump_le`: a bump adds at most 1 + 2·nnz, or 1 + m + 3·nnz with a rescale; the rescale is counted once (your item b).
- `candidate_le`: a candidate adds at most 1 + n + nnz, or 1 + n + m + 2·nnz with a rescale.
- `first_bump_rescale_le`: a first step that is a bump with a rescale adds at most 1 + m + 4·nnz, inside the limit (item d).
- `step_ge_one`: every step adds at least 1, as the comment at line 461 says.
- `step_le_D`, `step_le_claim`, `step_le_any`: the bound for any step. The second is the stated limit under D = 1.
- `walk_spec`, `walkRows_spec`, `pass_le`, `sumOver_cnt`, `sum_cnt_le`, `sum_cnt_allCols`: the lemmas.
  - The stamps never repeat, and the columns recomputed in one pass cost exactly the sum of their lengths, so at most nnz.
  - Rows walked with each row at most D times cost at most D·nnz.
  - Summing the column lengths over 0..<n gives exactly nnz.
- `run_below`: if no step begins once `work ≥ budget` and each step adds at most L, `work` at return is below budget + L whenever at least one step was taken (item 5).
- `run_start_used`: if the start alone has used the budget, no step is taken and `work` stays at nnz.
- `run_below_or_start`: what holds at return in every case — below budget + L, or no step taken and `work` still at its start.
- `run_below_of_start`: if the start is below budget + L, so is the return; this covers every budget ≥ 0, since nnz < L.
- `run_negative_budget`: the sentence at line 255 fails only when the budget is ≤ −(samples + n + m + 3·nnz).
- `run_dup_exceeds`: with the counterexample matrix, budget 8 and start 7, the run returns at 78, which is not below 63.
- `search_below`, `search_at_least`: the `searchRecord` sums. All runs together stay below the budget plus L, and reach at least the budget unless a stop ends the search.

On (c): no path adds both a move's cost and a bump's cost, because `step()` returns right after the move (line 471).

**Where the model simplifies the code:**
- Work is a `Nat`; no overflow is modelled.
- The matrix is a list of (row, column) entries.
- The row view is a function from a row to its columns, with only its lengths assumed: they must equal the row counts of `a`, as `transposed()` and `compile` build them.
- The order of the columns within a row is left open.
- "Every column" is summed over n−1 down to 0 instead of 0..<n; the sum is the same.
- The draws, the rescale flags and the violated-row list are parameters.

**What I did not model:** the floating-point search itself (which step kind occurs and when), the numbers `sampleMove` draws, the stall and stop decisions (they add no work), `IncumbentRule.admits`, and the heap sort (the code says it is not counted).

**Compile:** `~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean FeasibilityJumpWork.lean` exits with status 0, with no errors or warnings. The file has no `sorry`, `admit` or `axiom` of mine.

**`#print axioms`:**
- `propext`, `Classical.choice`, `Quot.sound`: `step_le_claim`, `step_le_D`, `step_le_any`, `stays_le`, `jumps_le`, `bump_le`, `candidate_le`, `first_bump_rescale_le`, `step_ge_one`, `dup_counterexample`.
- `propext`, `Quot.sound`: `first_cost`, `run_below`, `run_start_used`, `run_below_or_start`, `run_below_of_start`, `search_below`, `search_at_least`.
- No axioms at all: `run_negative_budget`, `run_dup_exceeds`.

**Line count:** 647.

**Comment lines that are false as written:**
- 176–180, the `stepWorkLimit` doc comment and its formula.
- 254–255, "so `work` at return is below `budget + stepWorkLimit`".
- 335–336, "and below the budget plus `stepWorkLimit`".

All three are true only when no column of `lp.a` has two stored entries in one row. Line 255 also needs the budget to be above −(samples + n + m + 3·nnz), which holds for every budget ≥ 0 and so for every call from `searchRecord`.

A true sentence for line 176: "The most that one `step()` adds to `work`, when no column of `lp.a` has two stored entries in one row (true of every matrix built by `SparseCSC.fromTriplets` or by `compile`): samples + n + m + 4·nnz. With D the most stored entries a column has in one row, the bound is samples + n + m + (3 + D)·nnz."

There are two ways to make the code match: compute D in `init` and use it in `stepWorkLimit`, or make "no repeated entry in a column" a precondition.

File: /private/tmp/claude-501/s/225754098142/scratchpad/heu/lean/FeasibilityJumpWork.lean
