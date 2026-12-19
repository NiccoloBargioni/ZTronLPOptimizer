import re,glob
lean={}
for f in glob.glob('lean/*.lean'):
    for m in re.finditer(r'^\s*(?:@\[[^\]]*\]\s*)?(?:private\s+|protected\s+|noncomputable\s+)*(theorem|lemma|def|abbrev|structure|inductive|instance|example)\s+([A-Za-z_][\w.\']*)',open(f).read(),re.M):
        lean.setdefault(m.group(2),[]).append(f.split('/')[-1])
names=set(); cites=[]
for f in ['new/Tableau.swift','new/GomoryCuts.swift','new/Constants.swift']:
    for i,l in enumerate(open(f),1):
        if '//' not in l: continue
        for m in re.finditer(r'`([A-Za-z][A-Za-z0-9_\']*)`',l):
            n=m.group(1)
            if '_' in n or n in lean:
                cites.append((f,i,n)); names.add(n)
print(len(names),'distinct cited names with _ or known;', len(cites),'citations')
missing=[(f,i,n) for f,i,n in cites if n not in lean and n.split('.')[-1] not in lean]
for x in missing: print('MISSING',x)
# also names that look like Lean but defined only as a def (not theorem)
found=sorted({n for f,i,n in cites if n in lean})
print(len(found),'cited names found in lean/')
from collections import Counter
print(Counter(lean[n][0] for n in found))
# names found but not theorem (e.g. def)
import re
print(' '.join(f"{n}[{lean[n][0].replace('.lean','')}]" for n in found))
u=[n for n in found if '_' in n]
print('underscore names found:',len(u),' others:',[n for n in found if '_' not in n])
