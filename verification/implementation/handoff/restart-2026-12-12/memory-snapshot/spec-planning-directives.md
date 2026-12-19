---
name: spec-planning-directives
description: "User's standing rules for ZTronLPOptimizer specs (2026-11-28) — 5-minute work packages, no cut lists, a built defense per risk, goal = prove every provable MIPLIB 2017 sweep problem"
metadata:
  node_type: memory
  type: feedback
  originSessionId: 3a568509-e776-49f6-bd81-3df1a3ff2b8c
  modified: 2026-11-28T13:11:52.984Z
---

Given by the user on 2026-11-28 while reviewing SPECIFICATION-v0.2.md (revisions 2 and 3):

- A specification must be a breakdown into work packages of at most 5 minutes, for another agent to implement later.
- No cut list. The user's words: "No cuts, time is not a problem, if usage ends we'll start next week." Do not propose dropping scope to save time; what was "stretch" gets designed and broken into steps.
- For each risk in a risk assessment, design a defense mechanism (something built that detects the failure and falls back), not just a mitigation sentence.
- Goal of the project: "all the sweep problems that can be proven must be proved" — every MIPLIB 2017 collection problem with a proved status in miplib2017-v37.solu (853 of 1,065), proved by the package.

- Proof runs: one hour per problem is the top limit (user's answer, 2026-11-28, to the question in the spec). A problem not proved within an hour is not run longer; it gets a measured finding.

- Every step must name its agent (model) and effort, and whether a code review runs at its end and with which agent and effort (asked 2026-11-28). The user confirmed keeping a review after every code step in the critical groups, despite the cost (266 reviews).

**Why:** the first MIPLIB 2017 sweep showed the package proving about 5% of the problems; the user wants the plan sized for the goal, not for a time box.

**How to apply:** when planning for this project, keep everything in scope, order by value instead of cutting, give every risk a mechanism with a test that makes it fire, and measure against the provable set (ledger in SPECIFICATION-v0.2.md §11.3–§11.4). My reading, not the user's words: be candid when the goal exceeds what one machine can prove (MIPLIB's "hard" instances) and let a measured blocker per problem be the fallback — this was put to the user as an open question in §13.17 and is not yet answered. Related: [[miplib2017-sweep]], [[fix-plan-execution]].
