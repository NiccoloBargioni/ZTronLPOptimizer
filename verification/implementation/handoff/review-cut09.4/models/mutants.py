import subprocess, sys, re, shutil
PKG = "/private/tmp/claude-501/s/496794050816/scratchpad/pkgr94"
SRC = PKG + "/Sources/ZTronLPBranchAndBound/Cuts/KnapsackCoverCuts.swift"
W = "/private/tmp/claude-501/s/496794050816/scratchpad/review/CUT-09.4/work"
orig = open(SRC).read()
start = orig.index("static func coverCut(")
M = [
 ("M1 weight>=0 -> >0", "{ $0.weight >= 0 }", "{ $0.weight > 0 }"),
 ("M2 no weight guard", "guard k.items.allSatisfy({ $0.weight >= 0 }) else { return nil }", ""),
 ("M3 NaN passes weight guard", "{ $0.weight >= 0 }", "{ !($0.weight < 0) }"),
 ("M4 cover test >= ", "guard weight > k.capacity else", "guard weight >= k.capacity else"),
 ("M5 sum to nearest", "weight = sumDownward(weight, k.items[position].weight)", "weight = weight + k.items[position].weight"),
 ("M6 sum upward", "weight = sumDownward(weight, k.items[position].weight)", "weight = Tableau.sumUpward(weight, k.items[position].weight)"),
 ("M7 ext >= -> >", "k.items[position].weight >= heaviest", "k.items[position].weight > heaviest"),
 ("M8 heaviest min", "heaviest = max(heaviest, k.items[position].weight)", "heaviest = heaviest == 0 ? k.items[position].weight : min(heaviest, k.items[position].weight)"),
 ("M9 heaviest init -inf", "var (weight, heaviest) = (0.0, 0.0)", "var (weight, heaviest) = (0.0, -Double.infinity)"),
 ("M10 no dup check in cover", "guard position >= 0, position < k.items.count, !seen[position] else { return nil }\n            seen[position] = true\n            weight", "guard position >= 0, position < k.items.count else { return nil }\n            seen[position] = true\n            weight"),
 ("M11 ext does not mark seen", "            seen[position] = true\n        }\n        var columns", "        }\n        var columns"),
 ("M12 rhs + complemented", "cover.count - 1 - complemented", "cover.count - 1 + complemented"),
 ("M13 count complemented over cover only", "if item.complemented { complemented += 1 }", "if item.complemented && cover.contains(position) { complemented += 1 }"),
 ("M14 coefficient sign swapped", "item.complemented ? -1 : 1", "item.complemented ? 1 : -1"),
 ("M15 sum ascending weight order", "for position in cover {\n            guard", "for position in cover.sorted(by: { (k.items.indices.contains($0) ? k.items[$0].weight : 0) < (k.items.indices.contains($1) ? k.items[$1].weight : 0) }) {\n            guard"),
 ("M16 rhs size(E)", "Double(cover.count - 1 - complemented)", "Double(cover.count + added.count - 1 - complemented)"),
 ("M17 weight check only on E", "guard k.items.allSatisfy({ $0.weight >= 0 }) else { return nil }", "guard (cover + added).allSatisfy({ !k.items.indices.contains($0) || !k.items[$0].weight.isNaN }), k.items.indices.allSatisfy({ cover.contains($0) || added.contains($0) || k.items[$0].weight >= 0 }) else { return nil }"),
 ("M18 ext check against cover's lightest+eps none: skip ext weight check", "guard k.items[position].weight >= heaviest else { return nil }\n", ""),
]
which = sys.argv[1:] or [m[0].split()[0] for m in M]
for name, a, b in M:
    if name.split()[0] not in which: continue
    body = orig[start:]
    assert body.count(a) >= 1, name
    src = orig[:start] + body.replace(a, b, 1)
    open(SRC, "w").write(src)
    try:
        lp = W + "/mut-" + name.split()[0] + ".log"
        r = subprocess.run("swift test --filter 'ZTronLPBranchAndBoundTests.CutTests' > " + lp + " 2>&1", shell=True, cwd=PKG, timeout=1500)
        log = open(lp).read() + "\nrc=%d" % r.returncode
        fails = sorted(set(re.findall(r"^✘ Test (\w+)\(\) .*failed", log, re.M)))
        summary = [l for l in log.splitlines() if re.match(r"^(✔|✘) Test run|.*: error: ", l)]
        crash = "signal" in log or "Fatal error" in log
        print(name, "| fails:", fails or ("CRASH" if crash else "survives"), "|", summary[-1:] , flush=True)
    finally:
        open(SRC, "w").write(orig)
