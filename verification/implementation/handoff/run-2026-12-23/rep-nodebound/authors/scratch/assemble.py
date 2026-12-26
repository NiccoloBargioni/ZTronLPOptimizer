"""Puts head.swift.txt, tests.swift.txt and certificates.swift.txt together as the test file.
assemble.py <target> [temp]: with `temp` the wrapper has the watch the dump test uses."""
import sys
head, tests, cert = (open(n).read() for n in ('head.swift.txt', 'tests.swift.txt', 'certificates.swift.txt'))
cert = cert.replace('        FlaggedNode(', '        .init(').rstrip('\n')
out = head + tests.replace('@@CERTIFICATES@@', cert)
if len(sys.argv) > 2:
    out = out.replace('''    let inner: Simplex
    let record: NodeBoundRecord

    private func judge(_ end: String, _ bound''', '''    let inner: Simplex
    let record: NodeBoundRecord
    var watch: (@Sendable ([BoundChange], Basis, Double?, Int, NodeLPResult<Basis>, CompiledLP) -> Void)? = nil  // TEMP

    private func judge(_ end: String, _ bound''')
    out = out.replace('''        judge(result, "node", y:''', '''        watch?(changes, parent, cutoff, iterationLimit, result, w.lp)  // TEMP
        judge(result, "node", y:''')
    assert out.count('// TEMP') == 2
open(sys.argv[1], 'w').write(out)
