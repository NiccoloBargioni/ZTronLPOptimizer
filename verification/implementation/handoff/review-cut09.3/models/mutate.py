import subprocess, sys, re, shutil, os
PKG = "/private/tmp/claude-501/s/496794050816/scratchpad/pkgr93"
SRC = PKG + "/Sources/ZTronLPBranchAndBound/Cuts/KnapsackCoverCuts.swift"
WORK = "/private/tmp/claude-501/s/496794050816/scratchpad/review/CUT-09.3/work"
ORIG = open(SRC).read()
MUT = [
 ("M1_ge_to_gt", "k.items[$0].weight >= heaviest }", "k.items[$0].weight > heaviest }"),
 ("M2_no_inCover", "{ !inCover[$0] && k.items[$0].weight", "{ k.items[$0].weight"),
 ("M3_init_zero", "var heaviest = -Double.infinity", "var heaviest = 0.0"),
 ("M4_max_to_min", "heaviest = max(heaviest, k.items[position].weight)", "heaviest = min(heaviest, k.items[position].weight)"),
 ("M5_max_arg_order", "heaviest = max(heaviest, k.items[position].weight)", "heaviest = max(k.items[position].weight, heaviest)"),
 ("M6_no_empty_guard", "guard !cover.isEmpty else { return [] }", ""),
 ("M7_scan_dropFirst", "return k.items.indices.filter", "return k.items.indices.dropFirst().filter"),
 ("M8_cover_dropLast", "for position in cover {\n            inCover", "for position in cover.dropLast() {\n            inCover"),
 ("M9_round_up", "k.items[$0].weight >= heaviest }", "k.items[$0].weight >= heaviest.nextUp }"),
 ("M10_round_down", "k.items[$0].weight >= heaviest }", "k.items[$0].weight >= heaviest.nextDown }"),
 ("M11_order_reversed", "return k.items.indices.filter { !inCover[$0] && k.items[$0].weight >= heaviest }", "return Array(k.items.indices.filter { !inCover[$0] && k.items[$0].weight >= heaviest }.reversed())"),
 ("M12_last_not_max", "heaviest = max(heaviest, k.items[position].weight)", "heaviest = k.items[position].weight"),
 ("M13_nan_propagating_max", "heaviest = max(heaviest, k.items[position].weight)", "heaviest = Double.maximum(heaviest, k.items[position].weight)"),
 ("M14_not_less", "k.items[$0].weight >= heaviest }", "!(k.items[$0].weight < heaviest) }"),
 ("M15_scan_dropLast", "return k.items.indices.filter", "return k.items.indices.dropLast().filter"),
 ("M16_inCover_unmarked_first", "for position in cover {\n            inCover[position] = true", "for (i, position) in cover.enumerated() {\n            if i > 0 { inCover[position] = true }"),
]
which = sys.argv[1:] or [m[0] for m in MUT]
try:
    for name, a, b in MUT:
        if name not in which: continue
        assert ORIG.count(a) == 1, name
        open(SRC, "w").write(ORIG.replace(a, b))
        log = f"{WORK}/mut_{name}.log"
        r = subprocess.run(f"cd {PKG} && (swift build --build-tests > {log}.build 2>&1 || swift build --build-tests > {log}.build 2>&1) && swift test --skip-build --filter 'ZTronLPBranchAndBoundTests.CutTests' > {log} 2>&1", shell=True)
        out = open(log).read() if os.path.exists(log) else ""
        b_out = open(log + ".build").read()
        if ": error: " in b_out:
            print(name, "BUILD ERROR", [l for l in b_out.splitlines() if ": error: " in l][:2]); continue
        fails = sorted(set(re.findall(r"^✘ Test (\w+)\(\) failed", out, re.M)))
        run = [l for l in out.splitlines() if re.match(r"^(✔|✘) Test run", l)]
        print(name, "FAILS:" if fails else "SURVIVES", fails, run, flush=True)
finally:
    open(SRC, "w").write(ORIG)
