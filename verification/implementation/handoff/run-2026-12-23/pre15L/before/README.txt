Lists of before for the PRE-15 measurement (lane-L.sh), made 2026-12-25 after the UNB-01 repair went into the checkout
(02:59 UTC, §13.17 item 105). Red test names by target, one name a line.
- Simplex, Core, InteriorPoint, CPSAT, Conditioning, Numerics: handoff/run-2026-12-23/pre15c/lists (the checkout of
  00:19 UTC; the UNB-01 kit touches no file of these targets or of what they build on).
- bb1, bb2, bb4, bb6, Optimizer, pins, Liveness, TestSupport, Integration: the first proof run of the UNB-01 kit in
  the pass's lane (unb/lane/whole-*-names.txt, prove-unb.sh; the kit applied differs from that run's only in test
  files of parts 3 and 5).
- bb3: the third proof run (k3-whole-bb3), bb5: the second (k2-whole-bb5), both with the test files as applied.
Taken out, because they were red only by older files of that lane and are green in the checkout (apply-unb.out):
theReadmeNamesTheFinalCheckAmongTheNumericalFailures (bb4), theRowsOfTheSpecificationSayWhatTheRepairBuilt and
theTheoremsTheCommentsOfCleanedNameExist (bb5), aListOfFamiliesIsEchoed, cliqueIsANameOfTheList and
eachNameTurnsOnItsOwnFamily (Integration); and noDocumentSaysThatTheSearchDoesNotDecide (bb5), green since the README's
sentence was corrected with item 105.
