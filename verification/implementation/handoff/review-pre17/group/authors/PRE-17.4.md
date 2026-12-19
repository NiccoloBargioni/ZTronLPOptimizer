# Author of PRE-17.4 (Fable 5.2, high): what it reported

Read every `record(…)` call of P2 to P8 and `Statistics.count`. Rows and columns removed were
complete already (the switch in `count` has no default: a relaxed row side removes nothing;
a merged column is one column; a free column singleton a row and a column; a forcing row
the row and every column it fixed; P8's domination one column under `.duplicateColumns`).

One thing was not counted: rule P7 tightens the kept row's ends and said nothing. Built: a
new public field `Statistics.rowBoundsTightened`, read in `count` from the step
`.duplicateRow(…, lowerFromRemoved, upperFromRemoved)`, one per flag. P8's merge is left
uncounted on purpose (the kept column gets the range of another variable, z = x_j + λ·x_k).

Test `statisticsCountThePlants`, the 50 instances of step 3, default rules, 20 passes:
`rowsRemoved == m − rowOrigin.count`, `columnsRemoved == n − columnOrigin.count`, per
instance; `rowsRemoved ≥` the planted rows and `columnsRemoved ≥` the planted columns of
every kind but `boundedSingleton`, per instance; over the 50, `fired > 0` for each kind's
rule. Not seen red.

Measured over the 50: P2 fired 143, P3 115, P4 177 (49 instances), P5 111, P6 231, P7 85
(49 instances), P8 213; rows removed 645 (planted 300), columns removed 1093 (planted to
leave 605), column bounds tightened 90, row ends tightened by P7 7.

The author's doubts and what it did not do:
- **Two planted duplicate columns stay**: seed 10, column 43 (`duplicateDominated`); seed
  19, column 38 (`duplicateProportional`). Not the cap of step 2 (a second run on the
  reduced problem fires nothing). Why they stay is not determined.
- `columnsRemoved ≥ planted` per instance is loose: base columns leave too (1093 against
  605), so it would not notice a planted column that stays.
- `fired` per kind's rule is asserted over the 50, not per instance: one instance carries a
  duplicate row where P7 did not fire, one a dominated column where P4 did not fire.
- The count of P7's ends is the step's flags; the finding test
  `theFlagOfAMovedEndIsWhatItsCommentSays` (red, open) disputes one of those flags, and
  the count inherits it.
- Where `impliedFreePromisesHold()` fails, `Presolve.run` replaces the workspace and the
  statistics are the second workspace's alone (read, not measured).
- A verdict ("infeasible") is not a firing, for every rule.
- Not read: two v0.1 `setBounds` calls outside P2 to P8 (`PresolveWorkspace.swift`, near
  lines 551 and 820), for whether they count their tightening. Mode `.boundsOnly` and the
  new field's public surface are not tested.

Second round (asked by the session): a test of the new count on small models,
`rowEndsTightenedByAMergeAreCounted`, and the doc comments.
