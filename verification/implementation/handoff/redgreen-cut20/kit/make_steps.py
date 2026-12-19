#!/usr/bin/env python3
"""Cuts the six steps of group CUT-20 from the blocks: for step k, kit/steps/20.k/final holds
every file the step writes as the step leaves it, and kit/steps/20.k/stub the files of its red
run (the step's functions as stubs, everything else as final). kit/base holds the files as
they were before the group. Usage: make_steps.py <checkout> (the baseline is read from it
the first time; afterwards from kit/base)."""
import os, shutil, sys

S = '/private/tmp/claude-501/s/600476338267/scratchpad'
KIT, BLOCKS, BASE = f'{S}/kit', f'{S}/kit/blocks', f'{S}/kit/base'
MIR = 'Sources/ZTronLPBranchAndBound/Cuts/MIRCuts.swift'
CONST = 'Sources/ZTronLPBranchAndBound/Constants.swift'
CUTS = 'Sources/ZTronLPBranchAndBound/Cuts/Cuts.swift'
CUT = 'Sources/ZTronLPBranchAndBound/Cuts/Cut.swift'
POOL = 'Sources/ZTronLPBranchAndBound/Cuts/CutPool.swift'
TESTS = 'Tests/ZTronLPBranchAndBoundTests/MIRCutTests.swift'
OPTIONS = 'Tests/ZTronLPBranchAndBoundTests/BranchAndBoundTests.swift'
FILES = [MIR, CONST, CUTS, CUT, POOL, TESTS, OPTIONS]

def read(path):
    with open(path, encoding='utf-8') as f: return f.read()
def write(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, 'w', encoding='utf-8') as f: f.write(text)
def block(name): return read(f'{BLOCKS}/{name}.swift')
def swap(text, old, new, count=1):
    assert text.count(old) == count, (old[:70], text.count(old))
    return text.replace(old, new)

if not os.path.isdir(BASE):
    for f in FILES:
        os.makedirs(os.path.dirname(f'{BASE}/{f}'), exist_ok=True)
        shutil.copyfile(f'{sys.argv[1]}/{f}', f'{BASE}/{f}')
base = {f: read(f'{BASE}/{f}') for f in FILES}

MIR_HEADER_OLD = """// Mixed-integer rounding cuts (specification v0.2 §6.10): the base inequality of a problem
// row and its bound substitution (CUT-19, §6.10 step 1). The rounding formula, the divisors
// and the cut itself are CUT-20; nothing here is a cut yet, chooses among cuts or is called
// from the search.
"""
MIR_HEADER_NEW = """// Mixed-integer rounding cuts (specification v0.2 §6.10): the base inequality of a problem
// row and its bound substitution (CUT-19, §6.10 step 1), and after them, each under its own
// mark, the pieces of §6.10 steps 2 to 5 as group CUT-20 builds them: the relaxation, the
// rounding for a divisor, the divisors, the best of them, the complementation the other way
// and the cut on the structural columns. Nothing here is called from the search: the
// aggregation of rows is CUT-21 and the separator of the cut loop CUT-22.
"""
TEST_HEADER_OLD = """// Mixed-integer rounding cuts (specification v0.2 §6.10), group CUT-19: the mixed enumeration
// oracle of the test support (`IntegerEnumeration.mixedOptimum`, `worstCutViolation`), the base
// inequalities of a row (`MIRCuts.mirBases`), its variable upper bounds and its bound
// substitution. Every expected number is worked in the comment of its test, in exact
// arithmetic; none is taken from the functions.
"""
TEST_HEADER_NEW = """// Mixed-integer rounding cuts (specification v0.2 §6.10). Group CUT-19: the mixed enumeration
// oracle of the test support (`IntegerEnumeration.mixedOptimum`, `worstCutViolation`), the base
// inequalities of a row (`MIRCuts.mirBases`), its variable upper bounds and its bound
// substitution. Group CUT-20, from its own marks on: the relaxation, the rounding for a
// divisor, the divisors, the best of them, the complementation the other way and the cut.
// Every expected number is worked in the comment of its test, in exact arithmetic; none is
// taken from the functions.
"""

def mir(k, stub):
    text = swap(base[MIR], MIR_HEADER_OLD, MIR_HEADER_NEW)
    for j in range(1, k + 1):
        text += block(f'stub{j}' if (stub and j == k) else f'src{j}')
    return text

def constants(k):
    text = base[CONST]
    anchor = "    static let mirVubTightness = 1e-6\n"
    added = ''.join(block(f'const{j}') for j in range(2, min(k, 5) + 1))
    return swap(text, anchor, anchor + added)

def tests(k):
    text = swap(base[TESTS], TEST_HEADER_OLD, TEST_HEADER_NEW)
    assert text.endswith("    }\n}\n")
    return text[:-2] + ''.join(block(f'test{j}') for j in range(1, k + 1)) + "}\n"

def cuts():
    t = base[CUTS]
    t = swap(t, """    /// Lifted knapsack cover cuts.
    case knapsackCover
}""", """    /// Lifted knapsack cover cuts.
    case knapsackCover
    /// Mixed-integer rounding cuts read from the rows of the problem (§6.10).
    case mir
}""")
    t = swap(t, """    /// Separate knapsack cover cuts.
    public var knapsackCover: Bool = true
""", """    /// Separate knapsack cover cuts.
    public var knapsackCover: Bool = true
    /// Separate mixed-integer rounding cuts (§6.10). Off by default: the default is decided by
    /// a measurement (gate G11). Until the cut loop separates them (CUT-22), nothing reads it.
    public var mir: Bool = false
""")
    t = swap(t, """        gomory: Bool = true, knapsackCover: Bool = true, maxRounds: Int = 10, maxCutsPerRound: Int = 100,
""", """        gomory: Bool = true, knapsackCover: Bool = true, mir: Bool = false, maxRounds: Int = 10, maxCutsPerRound: Int = 100,
""")
    t = swap(t, """        self.knapsackCover = knapsackCover
""", """        self.knapsackCover = knapsackCover
        self.mir = mir
""")
    t = swap(t, """    /// Both families on, at most 10 rounds of 100 cuts, efficacy at least 1e-5, parallelism at most
    /// 0.9, and no solve after the slack cuts have gone.
""", """    /// Gomory and cover cuts on and MIR cuts off, at most 10 rounds of 100 cuts, efficacy at least
    /// 1e-5, parallelism at most 0.9, and no solve after the slack cuts have gone.
""")
    t = swap(t, """    /// knapsackCover: false, maxRounds: 5) != .none`: ask `anyFamilyOn` whether cuts can run. A
    /// new `CutFamily` must be switched off in this declaration.
    public static let none = Cuts(gomory: false, knapsackCover: false)
""", """    /// knapsackCover: false, maxRounds: 5) != .none`: ask `anyFamilyOn` whether cuts can run. A
    /// new `CutFamily` must be switched off in this declaration.
    public static let none = Cuts(gomory: false, knapsackCover: false, mir: false)
""")
    t = swap(t, """        case .knapsackCover: return knapsackCover
        }
    }
""", """        case .knapsackCover: return knapsackCover
        case .mir: return mir
        }
    }
""")
    return t

def cut(stub):
    t = base[CUT]
    relaxed = ".gomory" if stub else ".gomory, .mir"
    left = ".knapsackCover, .mir" if stub else ".knapsackCover"
    t = swap(t, """        if cleaned.family == .gomory {
            cleaned.lower -= Cut.gomoryRelaxation * (1 + abs(cleaned.lower))
            guard cleaned.lower.isFinite else { return nil }        // |lower| at the top of the range
            cleaned.setEfficacy(at: x)
            guard cleaned.efficacy >= minEfficacy else { return nil }
        }
        return cleaned
""", f"""        // Exhaustive: a new family does not compile until it is said whether it is relaxed.
        switch cleaned.family {{
        case {relaxed}:
            cleaned.lower -= Cut.gomoryRelaxation * (1 + abs(cleaned.lower))
            guard cleaned.lower.isFinite else {{ return nil }}        // |lower| at the top of the range
            cleaned.setEfficacy(at: x)
            guard cleaned.efficacy >= minEfficacy else {{ return nil }}
        case {left}:
            break
        }}
        return cleaned
""")
    if stub: return t
    t = swap(t, """    /// **Part 3: relaxation by family.** A `.gomory` cut that passed gets
    /// `lower − gomoryRelaxation·(1 + |lower|)` as its right-hand side: a smaller `lower` with
""", """    /// **Part 3: relaxation by family.** A `.gomory` cut that passed, and a `.mir` cut as
    /// one (§6.10 step 5: its numbers are quotients and sums of the row's, rounded), gets
    /// `lower − gomoryRelaxation·(1 + |lower|)` as its right-hand side: a smaller `lower` with
""")
    t = swap(t, """    /// §6.7: after the checks, the right-hand side of a Gomory cut is lowered by this much
    /// times `1 + |lower|`. Its coefficients come out of a factorized basis with rounding
    /// errors of that relative order, so the computed inequality can sit that far inside the
    /// true one and cut off an integer point on its boundary.
""", """    /// §6.7: after the checks, the right-hand side of a Gomory cut is lowered by this much
    /// times `1 + |lower|`. Its coefficients come out of a factorized basis with rounding
    /// errors of that relative order, so the computed inequality can sit that far inside the
    /// true one and cut off an integer point on its boundary. A MIR cut is lowered by as
    /// much (§6.10 step 5): `MIRCuts` rounds each of its numbers to the safe side, and what
    /// this allows for is a point that the solver admits a little outside a row or a bound.
""")
    return t

def pool():
    return swap(base[POOL], """            case .knapsackCover: return 1
            }""", """            case .knapsackCover: return 1
            case .mir: return 2
            }""")

def options():
    t = base[OPTIONS]
    t = swap(t, """        #expect(cuts.gomory && cuts.knapsackCover)
        #expect(cuts.maxRounds == 10)""", """        #expect(cuts.gomory && cuts.knapsackCover && !cuts.mir)
        #expect(cuts.maxRounds == 10)""")
    t = swap(t, """        for family in CutFamily.allCases {
            #expect(!Cuts.none.isOn(family))
            #expect(Cuts.default.isOn(family))
        }""", """        for family in CutFamily.allCases {
            #expect(!Cuts.none.isOn(family))
            // MIR cuts are off until a measurement decides their default (CUT-20.6, gate G11).
            #expect(Cuts.default.isOn(family) == (family != .mir))
        }""")
    return t

shutil.rmtree(f'{KIT}/steps', ignore_errors=True)
for k in range(1, 7):
    final, stub = f'{KIT}/steps/20.{k}/final', f'{KIT}/steps/20.{k}/stub'
    write(f'{final}/{MIR}', mir(k, False))
    write(f'{stub}/{MIR}', mir(k, True))
    write(f'{final}/{TESTS}', tests(k))
    if 2 <= k <= 5: write(f'{final}/{CONST}', constants(k))
    if k == 6:
        write(f'{final}/{CUTS}', cuts())
        write(f'{final}/{CUT}', cut(False))
        write(f'{stub}/{CUT}', cut(True))
        write(f'{final}/{POOL}', pool())
        write(f'{final}/{OPTIONS}', options())
print('steps written')
