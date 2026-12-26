# Builds the two files that are handed back from the pieces in probe/.
G="/private/tmp/claude-501/s/149215044765/scratchpad/spx01/review/group/"
P=G+"probe/"
def strip_imports(s):
    lines=s.split("\n")
    out=[l for l in lines if not (l.startswith("import ") or l.startswith("@testable import "))]
    return "\n".join(out).strip("\n")+"\n"
def upto(s,marker):
    i=s.index(marker)
    return s[:i].rstrip()+"\n"
head_simplex='''// Review of group SPX-01 (steps SPX-01.1 to SPX-01.7) and, in full, of its last step.
// Reviewer: Fable 5.2 (claude-fable-5-2), 2026-12-22. Report: `report.md` in the group folder
// of the review. Two suites: `ReviewSPX01GroupFindingTests` (one failing test a finding) and
// `ReviewSPX01GroupConfirmationTests` (green; each was red under a mutant of the review).
// Everything before the suites is what they run on: the seeded families, a count of the
// allocator's requests by the frame that made them, a candidate kernel that counts its scans,
// and runs that follow a run ended in the middle.

import Darwin
import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
import ZTronLPTestSupport

'''
fam=upto(strip_imports(open(P+"ReviewSPX01GroupFamilies.swift").read()),"/// Before against after: one line a run")
alloc=upto(strip_imports(open(P+"ReviewSPX01GroupAllocProbe.swift").read()),"@Suite(.serialized) struct ReviewSPX01GroupAllocProbe")
state=upto(strip_imports(open(P+"ReviewSPX01GroupStateBody.swift").read()),"@Suite(.serialized) struct ReviewSPX01GroupStateProbe")
suites=strip_imports(open(P+"ReviewSPX01GroupSuitesBody.swift").read())
old_c="""// The linear programs and the runs of the review of group SPX-01. This file uses nothing the
// group added, so that it compiles on the sources before the group as well: before against
// after is this file run in both trees."""
assert old_c in fam
fam=fam.replace(old_c,"""// MARK: - The linear programs and the runs
//
// Nothing down to the allocation count uses what the group added: the review ran these
// families and runs on the sources before the group as well, and the literals of the
// confirmation tests that say "before the group" come from there.""")
old_m="""// The models and the searches of the review of group SPX-01. Nothing the group added is used,
// so that the file compiles on the sources before the group: before against after is this
// file run in both trees."""
out=head_simplex+fam+"\n"+alloc+"\n"+state+"\n"+suites
open(G+"deliver/ReviewSPX01GroupTests.swift","w").write(out)
head_bb='''// Review of group SPX-01: the search. Reviewer: Fable 5.2 (claude-fable-5-2), 2026-12-22.
// Report: `report.md` in the group folder of the review. The models and the audited node
// engine first, then the suite `ReviewSPX01GroupSearchConfirmationTests` (green). The review
// found nothing of the group's in the search, so there is no suite of failing tests here.

import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

'''
models=upto(strip_imports(open(P+"ReviewSPX01GroupSearchModels.swift").read()),"/// Before against after: one line a search")
ss=strip_imports(open(P+"ReviewSPX01GroupSearchSuitesBody.swift").read())
assert old_m in models
models=models.replace(old_m,"""// MARK: - The models and the searches
//
// Nothing here uses what the group added: the review ran these models and searches on the
// sources before the group as well, and the literals of the tests come from there.""")
open(G+"deliver/ReviewSPX01GroupSearchTests.swift","w").write(head_bb+models+"\n"+ss)
print("assembled")
