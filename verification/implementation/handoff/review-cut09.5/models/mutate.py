import subprocess, sys, shutil, re, os
PKG="/private/tmp/claude-501/s/496794050816/scratchpad/pkgr95"
F=PKG+"/Sources/ZTronLPBranchAndBound/Cuts/KnapsackCoverCuts.swift"
OUT="/private/tmp/claude-501/s/496794050816/scratchpad/review/CUT-09.5/work/mut"
M=[
("M1_ge_minViolation","cut.violation(at: x) > minViolation,","cut.violation(at: x) >= minViolation,"),
("M2_violation_gt_0","cut.violation(at: x) > minViolation,","cut.violation(at: x) > 0,"),
("M3_lower_side_first","for upperSide in [true, false]","for upperSide in [false, true]"),
("M4_no_lower_side","for upperSide in [true, false]","for upperSide in [true]"),
("M5_skip_last_row","for i in 0..<lp.m {","for i in 0..<max(0, lp.m - 1) {"),
("M6_append_uncleaned","cuts.append(kept)","cuts.append(cut); _ = kept"),
("M7_clean_minEff_0","minEfficacy: minEfficacy, at: x","minEfficacy: 0, at: x"),
("M8_clean_without_bounds","at: x, lower: lower, upper: upper)","at: x)"),
("M9_ignore_node_bounds","lp: lp, bounds: bounds, integer: flags)","lp: lp, bounds: nil, integer: flags)"),
("M10_no_extension","extension: extended(k, cover: cover)),","extension: []),"),
("M11_grown_not_minimal","let cut = coverCut(k, cover: cover, extension: extended(k, cover: cover)),","let cut = coverCut(k, cover: grown, extension: extended(k, cover: grown)), cover.count >= 0,"),
("M12_reverse_order","        return cuts\n    }\n}","        return cuts.reversed()\n    }\n}"),
("M13_minViolation_1e-5","static let minViolation = BranchAndBoundConstants.coverMinViolation","static let minViolation = BranchAndBoundConstants.coverMinViolation * 10"),
("M14_flags_nil","lp: lp, bounds: bounds, integer: flags)","lp: lp, bounds: bounds, integer: nil)"),
("M15_continue_to_break_after_first_cut","                cuts.append(kept)\n            }","                cuts.append(kept)\n                break\n            }"),
]
orig=open(F).read()
for name,a,b in M: assert orig.count(a)==1,(name,orig.count(a))
if os.environ.get('DRY'): sys.exit(0)
sel=sys.argv[1:] 
for name,a,b in M:
    if sel and name not in sel: continue
    assert orig.count(a)==1,(name,orig.count(a))
    open(F,"w").write(orig.replace(a,b))
    try:
        r=subprocess.run(["swift","test","--filter","ZTronLPBranchAndBoundTests.CutTests"],cwd=PKG,capture_output=True,text=True,timeout=1500)
        log=r.stdout+r.stderr
    finally:
        open(F,"w").write(orig)
    open(f"{OUT}/{name}.log","w").write(log)
    keep=[l for l in log.splitlines() if re.match(r"^(✔ Test run|✘ Test run|✘ Test .*failed)",l) or ": error: " in l]
    print(name, "|", "; ".join(keep)[:1500], flush=True)
