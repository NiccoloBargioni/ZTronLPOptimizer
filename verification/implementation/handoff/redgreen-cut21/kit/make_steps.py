#!/usr/bin/env python3
"""Cuts the six steps of group CUT-21 from the blocks: for step k, kit/steps/21.k/final holds
every file the step writes as the step leaves it, and kit/steps/21.k/stub the files of its red
run (the step's functions as stubs, everything else as final; for step 6, which writes a test
alone, step 4's aggregate without the row's right-hand side). kit/base holds the files as
they were before the group. Usage: make_steps.py <checkout> (the baseline is read from it
the first time; afterwards from kit/base)."""
import os, shutil, sys

S = '/private/tmp/claude-501/s/522799068946/scratchpad'
KIT, BLOCKS, BASE = f'{S}/kit', f'{S}/kit/blocks', f'{S}/kit/base'
MIR = 'Sources/ZTronLPBranchAndBound/Cuts/MIRCuts.swift'
CONST = 'Sources/ZTronLPBranchAndBound/Constants.swift'
TESTS = 'Tests/ZTronLPBranchAndBoundTests/MIRCutTests.swift'
FILES = [MIR, CONST, TESTS]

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

MIR_HEADER_OLD = """// and the cut on the structural columns. Nothing here is called from the search: the
// aggregation of rows is CUT-21 and the separator of the cut loop CUT-22.
"""
MIR_HEADER_NEW = """// and the cut on the structural columns; and after those the aggregation of rows as group
// CUT-21 builds it (§6.10, "Aggregation"): the rows to start from, the column to cancel, the
// row that cancels it, the aggregate and the cuts of an aggregation. Nothing here is called
// from the search: the separator of the cut loop is CUT-22.
"""
TEST_HEADER_OLD = """// divisor, the divisors, the best of them, the complementation the other way and the cut.
"""
TEST_HEADER_NEW = """// divisor, the divisors, the best of them, the complementation the other way and the cut.
// Group CUT-21, from its own marks on: the aggregation of rows.
"""
CONST_ANCHOR = "    static let mirComplementationGain = 1e-9\n"
CONSTS = {1: 'const1', 2: 'const2', 5: 'const5'}

# Step 6 writes a test alone. Its red run is against an aggregate that forgets the row's
# right-hand side (one line of step 4's function left out), which is not valid.
MUTANT_OLD = "        Tableau.addProduct(multiplier, side.rhs, high: &high, low: &low, error: &error)\n"
def mir(k, stub):
    text = swap(base[MIR], MIR_HEADER_OLD, MIR_HEADER_NEW)
    for j in range(1, min(k, 5) + 1):
        text += block(f'stub{j}' if (stub and j == k) else f'src{j}')
    if stub and k == 6: text = swap(text, MUTANT_OLD, "")
    return text

def constants(k):
    added = ''.join(block(CONSTS[j]) for j in sorted(CONSTS) if j <= k)
    return swap(base[CONST], CONST_ANCHOR, CONST_ANCHOR + added)

def tests(k):
    text = swap(base[TESTS], TEST_HEADER_OLD, TEST_HEADER_NEW)
    assert text.endswith("    }\n}\n")
    return text[:-2] + ''.join(block(f'test{j}') for j in range(1, k + 1)) + "}\n"

shutil.rmtree(f'{KIT}/steps', ignore_errors=True)
for k in range(1, 7):
    final, stub = f'{KIT}/steps/21.{k}/final', f'{KIT}/steps/21.{k}/stub'
    write(f'{final}/{TESTS}', tests(k))
    if k <= 5: write(f'{final}/{MIR}', mir(k, False))
    write(f'{stub}/{MIR}', mir(k, True))
    if k in CONSTS: write(f'{final}/{CONST}', constants(k))
print('steps written')
