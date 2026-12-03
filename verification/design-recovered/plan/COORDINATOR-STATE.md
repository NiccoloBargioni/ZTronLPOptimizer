# Coordinator state (working notes; not a deliverable)

Task (user, 2026-11-22): for each finding of VERIFICATION-FINDINGS.md design a fix, a test that
proves it, a proof of no new defects; write ONE .md walking through the fixes as work packages of
at most 5 minutes; do NOT implement in the repo; another agent implements later.

Deliverable: `/Users/admin/Documents/ZTronLPOptimizer/VERIFICATION-FIXES.md` (not committed).
Nothing else changes in the repo. Scratch: `$SP` =
`/private/tmp/claude-501/-Users-admin--claude-spares-spare-MLHkY0/86d7a3ac-5b6c-42ff-878f-01dfa91cbec8/scratchpad`.

- `$SP/plan/BRIEF.md`: shared brief. `$SP/plan/plancheck.py`: validates + dry-runs packages.
- `$SP/plan/<AGENT>/<ISSUE>.md` + `SUMMARY.md`: agent outputs. `$SP/proto/<AGENT>`: their clones.
- `$SP/clone/repo`: my clone for the merged dry-run (pristine + built at 3130157).

Agents (SendMessage ids), launched 18:0x:
CM abd6f1d8e4679bbab · IO ad9158bfeddc1b1ec · SXA a321cc07e2a418abe · SXB afdae357bbd77f1c9 ·
IPA acdcfd7a6a1f70a96 · IPB a4d7714786661ea87 · BBA ac2398e9f8e59b8f5 · BBB a6aeb78a09b544e23 ·
CPA aba711583d7e28466 · CPB a1bcab904fc1725c7 · RTA aef46cf83fc1283f9 · RTB a856e4425d740a71f ·
PI a9aff23e94ecf7533

Issue map (110 findings -> 75 issues):
CM-01 B1-01 | CM-02 A1-02 A3-07 B3-05 | CM-03 A1-03 B1-10 | CM-04 A1-04 B1-08 | CM-05 A1-05 B1-07
IO-01 A1-01 B1-04 | IO-02 A1-10 B1-05 | IO-03 B1-06 | IO-04 A1-06 B1-09 | IO-05 A1-07 | IO-06 A1-08
SX-01 A2-01 B1-03 | SX-02 A2-02 B2-02 | SX-03 B2-03 | SX-04 A1-09 | SX-05 A2-07(refuted)
SX-06 B2-01 | SX-07 A2-03 | SX-08 B1-02 | SX-09 A2-04 | SX-10 A2-06 B2-04
IP-01 A3-01 B3-01 | IP-02 A3-02 | IP-03 A3-03 | IP-04 B3-03 | IP-05 B3-04
IP-06 B3-02 | IP-07 A3-05 | IP-08 A3-06 | IP-09 A3-04 B3-06 | IP-10 A3-09 B3-07 | IP-11 A3-08
BB-01 A4-01 B4-01 | BB-02 B4-02 | BB-03 A4-02 B4-04 | BB-04 A4-03 | BB-05 A4-04 B4-03 | BB-06 A4-05 A6-01 | BB-07 B4-05
BB-08 A4-08 A6-07 A7-01 | BB-09 A4-06 B4-06 | BB-10 A4-07 B4-09 | BB-11 A4-09 | BB-12 B4-07 | BB-13 B4-08 | BB-14 A4-10(info)
CP-01 A5-01 B5-01 | CP-02 A5-02 B5-02 | CP-03 A5-03 | CP-04 B5-05
CP-05 B5-03 | CP-06 B5-04 | CP-07 A5-04 | CP-08 A5-05 | CP-09 B5-06
RT-01 A6-02 B6-02 | RT-02 A6-03 B6-01 | RT-03 A6-08
RT-04 A6-04 B6-06 | RT-05 A6-05 B6-03 | RT-06 A6-06 | RT-07 B6-04 | RT-08 B6-05 | RT-09 A6-09
PI-01 A7-04 B7-01 | PI-02 A2-05 A3-10 A7-02 B7-03 | PI-03 A7-03 B7-02 | PI-04 A7-05 | PI-05 A7-06 |
PI-06 A7-07 B7-05 B7-07 | PI-07 B7-04 | PI-08 B7-06 | PI-09 A7-08(info) | PI-10 A7-09(info) | PI-11 B7-08(info)

Global order of tracks: CM, IO, SXA, SXB, IPA, IPB, BBA, BBB, CPA, CPB, RTA, RTB, PI.

Pipeline after agents report:
1. Per agent: read SUMMARY.md; run plancheck plain + --compare; review critical/high designs
   against the source myself; send objections back with SendMessage.
2. Merge: plancheck over all sections in global order (cross-track FIND conflicts show here),
   `--write-into $SP/clone/repo` (reset first), build -warnings-as-errors, lint, full debug suite
   with ZTRONLP_CORPORA=/Users/admin/Documents/ZTronLPOptimizer/.corpora. Also pin state:
   `--kinds pin` on pristine, full suite, known issues == pins.
3. Assemble VERIFICATION-FIXES.md (front matter, overview, decisions, sections, package index,
   traceability); run plancheck on the final file itself.
4. Wrap up: report honestly what was validated (scratch dry-run) and what was not (release
   corpus, TSAN, benchmarks) unless run. Offer plancheck script; do not commit.

Format decisions: packages "**XX-NN.K — title** · kind · N min · needs …"; pin -> fix pattern
with `withKnownIssue`; kinds pin/fix/test/docs/script/gate; style mirrors SPECIFICATION-v0.2 §8.
User's spec defines a work package as agentic tool time (§2.4, 30 min there; 5 min here).
