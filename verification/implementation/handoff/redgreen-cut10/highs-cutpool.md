# What the cut pool of HiGHS does (read 2026-12-17)

Source: `highs/mip/HighsCutPool.cpp` of ERGO-Code/HiGHS, branch master as served on the day
(no commit or release number is visible in the file), read and paraphrased by a sub-agent; not
run. <https://raw.githubusercontent.com/ERGO-Code/HiGHS/master/highs/mip/HighsCutPool.cpp>

| Question | HiGHS | This package (§6.7, rows CUT-10.1 to 10.4) |
|---|---|---|
| Which of two duplicates stays | the stored one; `addCut` returns −1 and changes nothing | the stored one (row CUT-10.1) |
| What a duplicate is (`isDuplicate`) | same columns and cosine ≥ 1 − 1e-6, so a multiple is one too; found only where a hash of the scaled coefficients agrees; **the right-hand side is not compared** | same columns, coefficients and right-hand side equal to 1e-9 relative |
| Order | violation / (number of active nonzeros × norm over them), ties by a hash of the position | efficacy, ties by family, columns, right-hand side, coefficients |
| Parallelism | signed cosine with every cut already chosen; skipped above **0.1** | signed cosine with every cut already chosen; skipped above **0.9** (`Cuts.maxParallelism`) |
| How many | no fixed number; a score threshold that adapts | at most 100 (`Cuts.maxCutsPerRound`) |

The hash means HiGHS's pool can let near duplicates through (an inference of the reader from
the code).
