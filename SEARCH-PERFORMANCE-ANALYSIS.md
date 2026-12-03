# Search-engine performance: current tree vs HEAD 3130157

Date: 2026-11-26. Scope: `BranchAndBound()` (primal node engine), `BranchAndBound(engine: Simplex(.dual))`,
`CPSAT()`, and why the MIPLIB 2017 sweep shows them slower on the current (uncommitted) tree than on HEAD.

## Conclusion

1. **Most of the sweep's slowdown is run-to-run noise, not a regression.** The sweep runs with 2 threads.
   Parallel branch-and-bound and parallel CP-SAT are non-deterministic (README risk 8), so each run explores
   a different tree. Repeated runs of the same tree vary as much as the two trees differ from each other.
2. **The real regression is 2–6% per node.** With one worker in the sweep's own search mode, both trees explore
   *identical* trees, and the current tree takes 2–6% longer per node.
3. **Most of that 2–6% is `IncumbentRule.admits`.** It costs about 4× as much as the check it replaced, HEAD's
   `TreeSearch.isFeasible`. The rounding heuristic calls it at every node.
4. **The other new per-node safeguards add no measurable cost:** infeasibility certification with a second
   opinion, the refinement fallback, the dual-stall perturbation and the crossed-bound test. Their counters show
   they never fire, or always pass, on these instances.
5. **Deterministic mode (`deterministic: true`) changed behaviour separately.** The sweep does not use it, but
   the change is real. Strong-branching probes now run on private engines, which changes the search path, and a
   pre-existing O(open-list) scan makes larger trees disproportionately expensive in this mode.

## What the sweep showed

The sweep summed times over instances where both trees reached optimality (status at 14:19, 53 current / 51
HEAD jobs done):

| Strategy | Runs | Current | HEAD |
|---|---|---|---|
| B&B primal | 13 | 131 s | 116 s |
| B&B dual | 13 | 121 s | 93 s |
| CPSAT | 5 | 19 s | 9 s |

These are the largest per-instance ratios (current / HEAD):

| Instance | Strategy | Ratio |
|---|---|---|
| blend2 | B&B primal | 1.83 (7.11 vs 3.88 s) |
| pk1 | B&B primal | 1.14 |
| pk1 | B&B dual | 1.46 (45.89 vs 31.53 s) |
| markshare_4_0 | B&B primal | 1.12 |
| markshare_4_0 | B&B dual | 1.34 |
| markshare_4_0 | Automatic | 1.53 |
| gt2 | CPSAT | 2.45 (17.39 vs 7.10 s) |
| gt2 | B&B dual | 0.11 (current much faster) |

Caveats about these numbers:
- The sweep runs 4 jobs in parallel on an 8-core machine.
- The current-tree run and the HEAD run of an instance happen at different moments, under different load.
- Each run is one sample of a non-deterministic search.

## Method

I built three probe executables in the scratchpad, each reading the MPS file once and printing counters:
- one against the current tree;
- one against HEAD (`git archive 3130157`);
- one against an instrumented copy of the current tree.

Both trees always ran **at the same time**, so they shared the same machine load. The MIPLIB sweep was running
too, so absolute times are inflated; the comparisons between the trees are still fair.

The probes measured:
- **Deterministic mode** (`deterministic: true`, 1 worker): node count, LP iterations, µs/node, and CP-SAT
  conflicts.
- **Single-worker default mode** (`deterministic: false`, `threads = 1`): the sweep's own best-bound-with-plunging
  search, without the scheduling noise of 2 workers.
- **Two-thread default mode:** the sweep's configuration, repeated 3 times per tree.
- **`sample` profiles** of both trees running the same configuration.
- **Counters** added to a scratch copy of the current tree. They count how many points the incumbent rule
  admits and refuses, and whether HEAD's old test would have admitted each refused point. They also count
  infeasible node LPs, second-opinion re-solves, refinement fallbacks, dual-stall perturbations and crossed
  bounds.

## Evidence

### 1. Two-thread runs vary as much as the trees differ

pk1, sweep configuration (2 threads, 90 s limit), 3 runs per tree, side by side:

| pk1, 2 threads | Current | HEAD |
|---|---|---|
| B&B primal | 59.6 / 71.7 / 83.5 s | 77.1 / 67.1 / 53.9 s |
| B&B dual | 67.2 / 44.9 / 46.2 s | 55.9 / 60.9 / 32.8 s |

Node counts range from 355k to 548k across runs, and the two trees' ranges overlap heavily. The sweep's 1.14×
and 1.46× on pk1 fall inside this spread.

The other large ratios also disappear once the noise is removed:
- **blend2:** in deterministic mode the current tree processes *fewer* nodes and is faster (2,326 vs 2,506
  nodes and 10.2 vs 11.7 s primal; 1,560 vs 1,581 nodes and 5.2 vs 5.9 s dual).
- **gt2 under CP-SAT:** in deterministic mode (one worker, fixed seed) both trees stop at the same incumbent,
  68479, at the 90 s limit. The current tree gets through *more* conflicts in that time (564,207 vs 519,925),
  so its per-conflict cost is lower. The sweep's 2.45× is parallel-portfolio luck.

### 2. One worker in default mode: identical trees, 2–6% more per node

| Instance (1 worker, default mode) | Nodes, both trees | Time current vs HEAD | µs/node current vs HEAD |
|---|---|---|---|
| markshare_4_0, primal | 2,043,688 | 65.0 vs 63.3 s | 31 vs 30 |
| markshare_4_0, dual | 3,409,144 | 83.7 vs 80.8 s | 24 vs 23 |
| mas76, primal | 593,822 | 77.3 vs 74.3 s | 130 vs 125 |
| mas76, dual | 592,546 | 55.0 vs 51.8 s | 92 vs 87 |
| gt2, primal | 309 | 0.05 vs 0.05 s | 148 vs 151 |
| gt2, dual | 134 | 0.03 vs 0.03 s | 212 vs 233 |
| pk1, primal (time limit) | 300,268 vs 308,564 | 90 s | 300 vs 292 |

The trees are the same. LP iteration counts differ slightly only because the current tree reports the actual
iterations of strong-branching probes (`countedProbe`), where HEAD reported an estimate of
`candidates × 2 × limit / 4`. That is a reporting change, not a change in work.

### 3. Where the per-node time goes: `IncumbentRule.admits`

This is a self-time profile of mas76 with the dual node engine, one worker, 20 s, both trees running together.
It shows the top 40 frames, excluding idle threads:

| Frame | Current | HEAD |
|---|---|---|
| `IncumbentRule.admits` | **1,117** | — |
| `TreeSearch.isFeasible` + `SparseCSC.multiply` (HEAD's check) | — | 89 + 176 = 265 |
| `SimplexEngine.runDual` | 964 | 838 |
| `SimplexEngine.computeRowProduct` | 1,033 | 1,031 |
| `SimplexEngine.priceStructurals` | 814 | 844 |

`admits` takes about 11% of the current tree's samples. HEAD's equivalent took about 2.7%. The callers are the
rounding heuristic and the dives, which test a candidate point at every node. Almost every test fails: on pk1 the
counters recorded 92,787 refused heuristic points in 61k nodes.

Why the new check costs more per call:
- it allocates three arrays of length m (`activity`, `magnitude`, `largest`);
- it recomputes each row's largest coefficient on every call, although that value is fixed for the model;
- it adds up |aᵢⱼ·xⱼ| for every row, although only a row near its bound needs it;
- it never stops early on the row pass, even when the first row already fails.

A cheaper implementation can give the same answers:
- compute each row's unit once per search;
- do one activity pass;
- compute magnitudes only for rows outside the plain tolerance;
- return on the first row that fails.

This has not been implemented or measured.

### 4. The new safeguards do not fire

Counters from the instrumented current tree, 30 s each:

| Counter | gt2, dual, deterministic | pk1, primal, deterministic |
|---|---|---|
| Node LPs ending `infeasible` | 16,180 | — |
| …of which uncertified, so the other method re-solves | 0 | 0 |
| Refinement fallback (`standOnUpdatedAnswer`) | 0 | 0 |
| Dual-stall cost perturbation | 0 | 0 |
| Crossed true bound | 0 | 0 |
| Rounded LP point admitted / refused | 1 / 0 | 8 / 0 |
| Heuristic point admitted | 1,054 | 0 |
| Heuristic point refused, and HEAD's test would have admitted it | 0 | 0 |
| Heuristic point refused by both rules | 70,187 | 92,787 |

So the stricter incumbent rule changes no decision on these instances; it only costs time. The
infeasibility-certificate check (`CompiledLP.farkasCheck`, O(nnz) per infeasible node) is too cheap to show in the
profile.

### 5. Deterministic mode

| Deterministic, 90 s limit | Current | HEAD |
|---|---|---|
| gt2, dual | time limit, incumbent 25199, 99,612 nodes, 903 µs/node | optimal 21166, 28,331 nodes, 6.1 s, 216 µs/node |
| gt2, primal | optimal, 10,103 nodes, 2.6 s | optimal, 10,140 nodes, 2.4 s |
| pk1, primal | time limit at 14, 175,997 nodes, 511 µs/node | optimal 11, 224,460 nodes, 67 s, 299 µs/node |
| pk1, dual | time limit at 11, 210,376 nodes, 427 µs/node | time limit at 11, 248,746 nodes, 361 µs/node |
| mas76, dual | optimal, 384,594 nodes, 231 µs/node | optimal, 384,594 nodes, 226 µs/node |

There are two causes:
- **Different search path.** In deterministic mode, a node with four or more branching candidates now has its
  probes run on private engines, each from a fresh factorization of the parent basis, whatever the thread budget
  grants (`TreeSearch.runProbes`, rule C9). HEAD ran them on the worker's own engine when no thread was free. The
  worker's basis after probing, the warm starts and the pseudocosts all differ. On gt2-dual the current tree's
  path finds good incumbents later.
- **Per-node cost grows with the open list.** Deterministic mode searches depth-first. In that mode
  `SearchTree.bestOpenBound()` is `open.unordered.lazy.map(\.node.bound).min()`, a linear scan that is also
  unspecialized, so it spends time in Swift's generic-metadata runtime. It runs twice per node, in `checkGap`
  and `progressEvents`, through `provenBound`. In the current tree's gt2-dual profile it is **85%** of all
  samples. On pk1 it is larger than the time spent in node LPs on both trees. This code is the same in HEAD; it
  only costs more when the open list grows. With best-bound selection, the sweep's mode, the call is O(1).

### 6. Changes reviewed that do not explain the slowdown

- **`objectiveStep` lattice tolerance** (1e-9 relative → 8 ulp): gives the same step on all instances tested
  (gt2 1, blend2 1e-6, pk1/mas76/markshare 0), so the cutoff is unchanged.
- **Slack-cutoff `pruned` bookkeeping and the gap test `bound >= cutoff`:** the node counts in default mode are
  identical, so this does not enlarge the tree there.
- **Ordered event delivery** (`SearchTree.report` / `deliver`): not visible in the profiles.
- **CP-SAT** (bounds read with `scaledFloor`/`scaledInteger`, the gap rule without the absolute term, the
  propagation stride of 10,000): on gt2 in deterministic mode the current tree is faster per conflict.
- **Simplex** (presolve and scaling stop checks, unscaled re-check of `.optimal`): these act on whole solves;
  node LPs run through `SimplexEngine.run` and are not affected.

## Summary

| Symptom in the sweep | Cause |
|---|---|
| B&B primal/dual summed 13–30% slower | Mostly noise from non-deterministic 2-thread search; a real 2–6% per node from `IncumbentRule.admits` |
| CPSAT on gt2 2.45× slower | Noise from the parallel portfolio; deterministic CP-SAT is faster on the current tree |
| blend2 1.83× slower | Noise; deterministic B&B is faster on the current tree |
| (not in sweep) deterministic B&B much slower on gt2-dual and pk1 | Probes now run on private engines, which changes the search path; the O(open) `bestOpenBound` scan in depth-first mode grows with the larger tree |

## Not verified

- No fix was made or measured; whether a cheaper `admits` closes the whole 2–6% is untested.
- Only five instances were profiled or counted (pk1, markshare_4_0, blend2, mas76, gt2).
- Absolute times are inflated by the concurrent MIPLIB sweep; the trees were compared only side by side.

## Artifacts

All in the scratchpad directory
`/private/tmp/claude-501/-Users-admin--claude-spares-spare-pQijBB/ccd3bac0-c2d0-43c1-8122-14ad5ace4e6e/scratchpad/`:
- `work/cur`, `work/head`, `work/instr`: probe packages (current, HEAD, instrumented current);
- `instr/src`: the instrumented copy of the current tree;
- `w-*.txt`: deterministic runs; `n-*.txt`: single-worker default-mode runs;
- `sample-*.txt`, `s2-*.txt`: `sample` profiles.

The scratchpad may be cleared on reboot.
