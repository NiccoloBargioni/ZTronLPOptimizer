# Author of PRE-17.1 (Fable 5.2, high): what it reported

Moved the P7 line of `runPasses(stop:)` from after P1's test to after `emptyColumns()`,
before P8. New test `theRulesRunInTheOrderOfTheSpecification` (two rows of one column: the
singleton-row rule takes them, P7 does not fire; red on the old order). Two count pins of
the planted duplicate rows brought up to date: with the default rules 587 of 600 planted
rows leave by a merge (601 merges before the move), 13 by another rule first.

The session's note: in the model of `PRE16NoteTests.thePointOutsideItsBoundsByRuleSet` two
rows of one column come to be within a pass, and P7, at the end of that pass, meets them
before the singleton-row rule of the next: x = (0, 1, 0, 0) with P7, x1 = 1 + 1e-8 without.
Both within 1e-8. Whether P7 should leave rows of one column to the singleton-row rule is
open, not built.
