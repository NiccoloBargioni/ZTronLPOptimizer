# PRE-10.1 — `isSlackSingleton(column:)`

## Built
- New file `Sources/ZTronLPCore/Model/PresolveRules+SlackColumns.swift` (an `extension PresolveWorkspace`, internal):
  `slackEntry(column:) -> (row: Int, coefficient: Double)?` (the test, and the entry the rule of PRE-10.2 needs) and
  `isSlackSingleton(column:)` (`slackEntry != nil`). The header states what a slack is and cites the proof's T7
  (`integer_slack_counterexample`, `continuous_slack_mfeasible`, `continuous_slack_optimal_extends`).
- No other source file is touched. No constant, no tolerance.

## Decisions (the row leaves them open)
- The entry counted is in an *active* row; an entry in a removed row is no entry.
- A stored zero is not counted, in whatever row it is; a column whose only active entries are stored zeros is not a slack.
- The one entry must be finite: a NaN or infinite entry counts as an entry (it is not 0) and makes the column no slack.
- Cost: the working cost `c[j] == 0`; −0.0 passes, NaN does not.
- A column that is not active is no slack. An integer column is no slack.
- The column's bounds are no part of the test: a slack with equal bounds (a fixed slack) is a slack.
- `slackEntry` is one function more than the row names: the rule needs the row and the coefficient, and one test
  for both keeps them from disagreeing.

## Tests (in the section "Slack column singletons (PRE-10)" at the end of `PresolveTests.swift`)
- `slackSingletonsAreRecognised` (the row's): a hand matrix of 3 rows and 8 columns (a slack; an integer column;
  a column with cost; a column in two rows; a column with one entry, a stored zero and cost −0.0; a stored zero
  alone; a NaN cost; a fixed slack); the row and coefficient returned; a removed row (the two-row column becomes a
  slack, the column left with its stored zero is none); the working costs are the ones read; a deactivated column;
  an entry that is ±∞ or NaN; and every planted `.slack` column of the 100 instances (true, row = the planted row,
  coefficient −1).
- Helpers added for the group: `onlySlackColumns`, `withSlackColumns`, `allAndSlackColumns`, `slackWorkspace`,
  `slackInstance`.

## Red and green
- `red.log`: with a stub that returns `nil`, `slackSingletonsAreRecognised` fails (805 issues), 116 tests.
- `green.log`: `swift test --filter ZTronLPCoreTests.PresolveTests`: 116 tests passed.

## Found
Nothing outside the step.
