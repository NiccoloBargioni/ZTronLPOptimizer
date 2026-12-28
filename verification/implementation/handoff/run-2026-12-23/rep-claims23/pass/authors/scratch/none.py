# the programs without an optimum: final answers by family and size, and the places where the run without scaling claims
import glob,sys,collections,re
d=sys.argv[1]
rows=[l.rstrip('\n') for f in sorted(glob.glob(d+'/none-*.txt')) for l in open(f) if l.strip()]
print(len(rows),'solves')
tab=collections.Counter(); reach=collections.Counter(); claims=[]
for r in rows:
    a,b=r.split(' | ',1); p=a.split(); fam=p[3]; key=(fam,p[2],p[4][:28]); tab[key]+=1
    if b!='-':
        q=b.split(); kind=q[2]; reach[(fam,p[2],kind,'final '+p[4][:12])]+=1
        if kind in('claim','unproved'): claims.append((p[:5],b))
for k,v in sorted(tab.items()): print('  ',k,v)
print('places')
for k,v in sorted(reach.items()): print('  ',k,v)
flip=0
for p,b in claims:
    m=[x for x in b.split() if re.match(r'R\d=optimal:....?h|R\d=optimal:[-c][-n][-p]h',x)]
    if m and ' claim ' in ' '+b: 
        flip+=1; print('  PROVED BESIDE A CLAIM',' '.join(p),'|',[x for x in b.split() if x.startswith(('second','miss','proof','none-p','leaves','noise'))],m[0])
print('claims with a proved further run',flip,'of',sum(' claim ' in ' '+b for p,b in claims))
