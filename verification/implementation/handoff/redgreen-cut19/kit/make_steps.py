#!/usr/bin/env python3
"""Cuts the final files of group CUT-19 (in the scratch copy) into the versions of each step,
`steps/19.k/final/<path>`, and for each step a stub of its new function, `steps/19.k/stub/<path>`,
for the red run. Run with python3 -I."""
import os, sys
S = os.path.dirname(os.path.abspath(__file__))
PKG = os.path.join(S, "final")  # the final files of the group, the source of every step's cut
E = "Sources/ZTronLPTestSupport/Enumeration.swift"
M = "Sources/ZTronLPBranchAndBound/Cuts/MIRCuts.swift"
C = "Sources/ZTronLPBranchAndBound/Constants.swift"
T = "Tests/ZTronLPBranchAndBoundTests/MIRCutTests.swift"
read = lambda p: open(os.path.join(PKG, p)).read()

def cut(text, start, end, keep_end=True):
    """text without the part from the unique `start` up to the unique `end` (kept or not)."""
    assert text.count(start) == 1, start
    a = text.index(start)
    b = text.index(end, a)
    assert text.count(end, a) >= 1, end
    return text[:a] + (text[b:] if keep_end else text[b + len(end):])

def body(text, signature_tail, replacement):
    """Replaces the body of the function whose signature ends with the unique `signature_tail`
    (up to and with its opening brace) by `replacement`; the body ends at the first line that is
    `    }` after it."""
    assert text.count(signature_tail) == 1, signature_tail
    a = text.index(signature_tail) + len(signature_tail)
    b = text.index("\n    }\n", a)
    return text[:a] + "\n" + replacement + text[b:]

e, m, c, t = read(E), read(M), read(C), read(T)

def tests_until(k):
    """The test file with the sections of the steps after 19.k removed."""
    if k == 6: return t
    marker = f"    // MARK: CUT-19.{k + 1}:"
    assert t.count(marker) == 1
    return t[:t.index(marker)].rstrip("\n") + "\n}\n"

# --- Enumeration.swift
e1 = cut(e, "    /// How far the cut `Σ_t coefficients[t]", "\n}\n")
e1 = e1[: -len("\n}\n")].rstrip() + "\n}\n"
assert e1.count("worstCutViolation") == 0 and e1.count("mixedOptimum<") == 1
e1_stub = body(e1, ") async rethrows -> (objective: Double, point: [Double])? {", "        return nil")
e2 = e
e2_stub = body(e2, ") async rethrows -> Double? {", "        return nil")

# --- MIRCuts.swift
m5 = cut(m, "/// A base inequality after bound substitution (§6.10 step 1), as", "/// From a problem row to its base")
m5 = cut(m5, "    // MARK: CUT-19.6: the integer columns", "}\n").rstrip() + "\n}\n" if False else m5
a = m5.index("    // MARK: CUT-19.6: the integer columns")
m5 = m5[:a].rstrip("\n") + "\n}\n"
m4 = cut(m5, "/// A base inequality whose continuous columns are replaced", "/// From a problem row to its base")
m4 = cut(m4, "    /// How near to its variable upper bound a continuous column must be", "    // MARK: CUT-19.3:")
a = m4.index("    // MARK: CUT-19.5: the continuous columns")
m4 = m4[:a].rstrip("\n") + "\n}\n"
a = m4.index("    // MARK: CUT-19.4: variable upper bounds")
m3 = m4[:a].rstrip("\n") + "\n}\n"
for text, names in [(m3, ["mirBases"]), (m4, ["mirBases", "variableUpperBounds"]),
                    (m5, ["mirBases", "variableUpperBounds", "substituteContinuous", "vubTightness"])]:
    for name in ["mirBases", "variableUpperBounds", "substituteContinuous", "substituteIntegers", "static let vubTightness", "struct SubstitutedRow", "struct ContinuousSubstitution"]:
        pass
assert "struct SubstitutedRow" not in m5 and "static func substituteIntegers" not in m5 and "static func substituteContinuous" in m5
assert "struct ContinuousSubstitution" not in m4 and "static func substituteContinuous" not in m4 and "static func variableUpperBounds" in m4 and "vubTightness =" not in m4
assert "static func variableUpperBounds" not in m3 and "static func mirBases" in m3
m6 = m
m3_stub = body(m3, "static func mirBases(row i: Int, lp: CompiledLP) -> [MIRBase] {", "        return []")
m4_stub = body(m4, "static func variableUpperBounds(of lp: CompiledLP) -> [Int32: (binary: Int32, bound: Double)] {", "        return [:]")
m5_stub = body(m5, "    ) -> ContinuousSubstitution? {", "        return nil")
m6_stub = body(m6, "static func substituteIntegers(_ row: ContinuousSubstitution, x: [Double], lp: CompiledLP) -> SubstitutedRow? {", "        return nil")

steps = {
    1: ({E: e1, T: tests_until(1)}, {E: e1_stub}),
    2: ({E: e2, T: tests_until(2)}, {E: e2_stub}),
    3: ({M: m3, T: tests_until(3)}, {M: m3_stub}),
    4: ({M: m4, T: tests_until(4)}, {M: m4_stub}),
    5: ({M: m5, C: c, T: tests_until(5)}, {M: m5_stub}),
    6: ({M: m6, T: tests_until(6)}, {M: m6_stub}),
}
for k, (final, stub) in steps.items():
    for kind, files in (("final", final), ("stub", stub)):
        for path, text in files.items():
            out = os.path.join(S, "steps", f"19.{k}", kind, path)
            os.makedirs(os.path.dirname(out), exist_ok=True)
            open(out, "w").write(text)
    print(f"19.{k}: final {sorted(final)}; stub {sorted(stub)}")
assert steps[6][0][M] == m and steps[2][0][E] == e and steps[6][0][T] == t
