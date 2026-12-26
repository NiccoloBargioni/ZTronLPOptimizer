import sys, shutil
# usage: mutate.py apply|restore NAME
M = {
 "MA": ("Sources/ZTronLPCore/Model/PresolveWorkspace.swift",
        "            if let reason = boundTightening() { return .infeasible(reason) }\n",
        "", "            redundantRows()\n",
        "            redundantRows()\n            if let reason = boundTightening() { return .infeasible(reason) }\n"),
 "MC": ("Sources/ZTronLPCore/Model/PresolveRules+MILP.swift",
        "                if columnActive[j] && xl[j] > xu[j] { continue rows }\n", "                _ = j\n", None, None),
 "ME": ("Sources/ZTronLPCore/Model/PresolveRules+MILP.swift",
        "        guard !removing, rules.contains(.redundantRows) else { return }\n        for i in 0..<lp.m where rowActive[i] && rowCount[i] >= 2 {",
        "        guard !removing, rules.contains(.redundantRows) else { return }\n        for i in 0..<lp.m where rowActive[i] && rowCount[i] >= 1 {", None, None),
 "MF": ("Sources/ZTronLPCore/Model/PresolveRules+MILP.swift",
        "                if isInteger[j] && value != value.rounded() { continue }\n", "", None, None),
}
op, name = sys.argv[1], sys.argv[2]
path, old, new, old2, new2 = M[name]
backup = "../mutants/" + name + ".orig"
if op == "apply":
    shutil.copyfile(path, backup)
    s = open(path).read()
    assert s.count(old) == 1, "site 1"
    s = s.replace(old, new)
    if old2 is not None:
        assert s.count(old2) == 1, "site 2"
        s = s.replace(old2, new2)
    open(path, "w").write(s)
    print("applied", name)
else:
    shutil.copyfile(backup, path)
    print("restored", name)
