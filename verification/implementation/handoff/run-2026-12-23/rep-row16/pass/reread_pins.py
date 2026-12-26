# Re-reads the fingerprints that hold the reduced problem of mode `.reduceMILP` (the numbers of the
# run of build 5, S/logs/whole/whole-Core.log), the old value kept in a comment, as the repairs
# before this one did. Changes literals and comments only.
import io
T='/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg/Tests/ZTronLPCoreTests/'
B='/private/tmp/claude-501/s/149215044765/scratchpad/rep-row16/base/Tests/ZTronLPCoreTests/'
def g(n): return '_'.join(reversed([str(n)[::-1][i:i+3][::-1] for i in range(0,len(str(n)),3)]))
why='''        // Repair of 2026-12-25 (§13.17 item 100 (g), `aReducedSearchHasNoValueThatNoPointHas`): in
        // mode `.reduceMILP` the reduced problem has the ends of its continuous columns as they
        // were computed, where they are known well enough (`handedOnEnd(column:atUpper:)`), and
        // no longer moved outward.%s
        // Before it the fingerprint was %s.
'''
def edit(name, changes):
    s=io.open(B+name,encoding='utf-8').read()
    for line_start, old, new, extra in changes:
        o=line_start+' == '+old
        assert s.count(o)==1,(name,o,s.count(o))
        i=s.index(o); at=s.rfind('\n',0,i)+1
        s=s[:at]+(why%(extra,old))+s[at:i]+line_start+' == '+g(new)+s[i+len(o):]
    io.open(T+name,'w',encoding='utf-8').write(s)
same_rule=''' The rule fires as often as before, and the two readings
        // of rule P8 differ on as many %s.'''
edit('PresolveMILPTests.swift',[('#expect(hash','14_298_396_319_440_483_243',1872376764310312957,'')])
edit('ProbingTests.swift',[('#expect(hash','6_100_282_471_823_076_657',15309957819030651793,'')])
edit('CliqueTableTests.swift',[('#expect(hash','6_168_282_622_775_290_378',15140982731647966694,'')])
def pair(old,new,oldInside,newInside,what):
    global text
    a='        #expect(hash == '+old+', "the fingerprint with the rule is \\(hash)")\n'
    b='        #expect(hashInsideRange == '+oldInside+', "behind the reading of before it is \\(hashInsideRange)")\n'
    assert text.count(a+b)==1,(old,text.count(a+b))
    note=why%(same_rule%what,old)
    note=note.replace('// Before it the fingerprint was '+old+'.','// Before it the fingerprints were '+old+' and '+oldInside+'.')
    text=text.replace(a+b,note+a.replace(old,g(new))+b.replace(oldInside,g(newInside)))
edit('PresolveMILPTests+Doubleton.swift',[('#expect(hash','1_941_551_225_119_268_422',3632339522255764268,'')])
text=io.open(T+'PresolveMILPTests+Doubleton.swift',encoding='utf-8').read()
pair('9_855_838_984_288_743_104',12041487053824390094,'16_050_820_296_474_285_822',5725806287567443230,'runs')
pair('10_438_927_013_596_968_295',4296720008025087306,'7_017_165_282_659_490_155',17782591771409109908,'lines')
io.open(T+'PresolveMILPTests+Doubleton.swift','w',encoding='utf-8').write(text)
