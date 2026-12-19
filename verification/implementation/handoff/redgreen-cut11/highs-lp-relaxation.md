# What HiGHS does when it solves the LP again after cuts (read 2026-12-17)

Source: `highs/mip/HighsLpRelaxation.cpp` of ERGO-Code/HiGHS, branch master as served on the
day, read and paraphrased by a sub-agent; not run. About two thirds of the file came through
word for word; the rest as a summary made by the fetching tool. Each line says which.
<https://raw.githubusercontent.com/ERGO-Code/HiGHS/master/highs/mip/HighsLpRelaxation.cpp>

| Question | HiGHS | Seen |
|---|---|---|
| Where the next solve starts | `addCuts` calls `addRows` and sets no status itself (what `addRows` gives them is in another file); where rows are deleted the old basis is kept without them and set again; `removeWorkerSpecificRows` gives new rows the status basic | in the text |
| Cost perturbation of a re-solve | no option for it is set in the part that was read | in the text, incomplete |
| A re-solve at its iteration limit | solved again by an interior point method in a fresh solver, whose basis then starts the simplex; an error outside the root's retry | summary only |
| A simplex error | one more run with the dual simplex, or the basis saved before | summary only |
| A point feasible in the scaled LP and not in the LP as given | a status of its own (`kUnscaledPrimalFeasible`, `kUnscaledDualFeasible`, `kUnscaledInfeasible`) | summary only |
| A proof from the row duals that needs a bound that is missing (`computeDualProof`, the branch that is compiled) | **Corrected on a second reading of the function; the first line here said "returns false: there is no proof", which is one case of three.** A row dual whose side is missing is set to 0 before the reduced costs are computed, with no tolerance. A reduced cost up to `epsilon` is skipped with no look at the column's bounds (the body of `termIsZero` is elsewhere). One above it and up to `feastol` goes to the right-hand side with the column's global bound, and only where that bound is infinite is there no proof. The reader did not find the values of the two in the file; no tolerance is added at the end; the sums are `HighsCDouble` | in the text |
| The same in `storeDualInfProof`, `storeDualUBProof` | the same thresholds | in the text |

What this package took from it (2026-12-17, the repair of finding 1 of the review of CUT-11):
the row multipliers set to 0 first. For the columns HiGHS skips what is below `epsilon`; here the
term is charged against a box around the re-solve's point (§13.17, item 44 (a)).
