# Second set of switchable mutants (on top of apply_mutants.py): upper wins, the magnitudes of sigma and rho.
base = "/private/tmp/claude-501/s/917492272677/scratchpad/review-pre08/pkg/Sources/ZTronLPCore/"
F = base + "Model/PresolveRules+ForcingRows.swift"
M = 'Pre08Mutant.name'
t = open(F).read()
edits = [
 ('        if upperCandidate && (', f'        if {M} == "M26", lowerCandidate, ru[row] >= most - tolerance, isRounding(lowerMiss - activity.maxFiniteLow[row], row: row, atMinimum: false) {{ return .lower }}\n        if upperCandidate && ('),
 ('            Self.forcingSlackRatio * Swift.max(Swift.abs(rowBound), contributions),',
  f'            Self.forcingSlackRatio * ({M} == "M29a" ? contributions : ({M} == "M29b" ? Swift.abs(rowBound) : Swift.max(Swift.abs(rowBound), contributions))),'),
 ('            smallest = Swift.min(smallest, Swift.abs(a) * Swift.max(1.0, Swift.abs(bound)))',
  f'            smallest = Swift.min(smallest, Swift.abs(a) * ({M} == "M30a" ? 1.0 : ({M} == "M30b" ? Swift.abs(bound) : Swift.max(1.0, Swift.abs(bound)))))'),
]
for old, new in edits:
    assert t.count(old) == 1, old
    t = t.replace(old, new)
open(F, "w").write(t)
print("applied", len(edits))
