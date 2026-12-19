import sys, subprocess, shutil, os
root = '/private/tmp/claude-501/s/917492272677/scratchpad/review-pre09'
pkg = root + '/pkg'
D = 'Sources/ZTronLPCore/Model/PresolveRules+DominatedColumns.swift'
P = 'Sources/ZTronLPCore/Model/Presolve.swift'
W = 'Sources/ZTronLPCore/Model/PresolveWorkspace.swift'
M = {
 'M51-P4-before-singleton-rows': (W, "            singletonRows()\n            if let reason = dominatedColumns() { return .infeasible(reason) }\n", "            if let reason = dominatedColumns() { return .infeasible(reason) }\n            singletonRows()\n"),
 'M1-no-changed-after-normalize': (D, "            if before != (xl[j], xu[j]) { changed = true }\n", "            // MUTANT M1\n"),
 'M7-direction-swapped': (D, "unboundedDirection = fallsForever ? -1 : 1", "unboundedDirection = fallsForever ? 1 : -1"),
 'M6-costless-falls-forever': (D, "let fallsForever = mayFall && cost > 0 &&", "let fallsForever = mayFall && cost >= 0 &&"),
 'M36-costless-rises-forever': (D, "let risesForever = mayRise && cost < 0 &&", "let risesForever = mayRise && cost <= 0 &&"),
 'M33-never-fixed-status': (P, "                if original.xl[column] == original.xu[column] {\n                    status[column] = .fixed", "                if false {\n                    status[column] = .fixed"),
}
names = sys.argv[1:] or list(M)
filt = sys.argv[0]
for name in names:
    f, old, new = M[name]
    path = os.path.join(pkg, f)
    orig = open(path).read()
    assert orig.count(old) == 1, name
    open(path, 'w').write(orig.replace(old, new))
    d = subprocess.run(['diff', '-u', os.path.join(root, 'mutants', 'orig-' + os.path.basename(f).replace('PresolveRules+', '')), path], capture_output=True, text=True).stdout
    open(os.path.join(root, 'mutants', name + '.diff'), 'w').write(d)
    b = subprocess.run(['swift', 'build', '--build-tests'], cwd=pkg, capture_output=True, text=True)
    t = subprocess.run(['swift', 'test', '--skip-build', '--filter', os.environ.get('FILTER', 'ZTronLPCoreTests.Presolve|UnboundedObjectiveTests')], cwd=pkg, capture_output=True, text=True)
    out = b.stdout[-300:] + t.stdout + t.stderr
    open(os.path.join(root, 'logs', name + '.txt'), 'w').write(out)
    failed = sorted({l.split('Test ')[1].split('(')[0] for l in out.splitlines() if l.startswith('✘ Test ') and ' failed after' in l})
    print(name, 'build ok' if b.returncode == 0 else 'BUILD FAILED', 'failed:', failed)
    open(path, 'w').write(orig)
