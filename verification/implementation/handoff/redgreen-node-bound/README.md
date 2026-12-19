# The bound of a node (2026-12-17)

§4.4 "The bound of a node", §13.17 item 45, row STB-03.5. Nothing here is compiled by the package.

| File | What it holds |
|---|---|
| `lean-NodeReach-compile.txt` | the compile of `verification/lean/NodeReach.lean` with the 4.36.0 binary, exit 0 |
| `mutants.txt`, `mutants.sh.txt` | `NodeBoundReachTests` against the code before (N0) and 12 mutants; N9 and N11 passed the first version of the tests, which was then extended, and are listed from the second run |
| `searches.txt` | 62 searches on MIPLIB 3 and 2017, before and after |
| `wide-scale.txt` | nodes, probes and whole searches of wide scale, before and after; the rules that were compared |
| `rules-on-miplib.txt` | the four rules on MIPLIB; made while the machine was busy, so cap6000 and dcmulti stop at the time limit: `searches.txt` has them with a node limit |
| `probes.swift.txt` | the sources of the measurements; ZZT, ZZM and ZZW need an experiment copy with a switch for the rule, which was not kept |
| `whole-suite.log`, `release.log`, `strict.log` | the checks |
