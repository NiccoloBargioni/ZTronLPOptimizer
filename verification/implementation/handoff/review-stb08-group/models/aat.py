import zipfile, gzip, sys
z = zipfile.ZipFile(sys.argv[1])
names = {n.split('/')[-1]: n for n in z.namelist()}
inst = sys.argv[2]
data = gzip.decompress(z.read(names[inst + '.mps.gz'])).decode('latin-1').splitlines()
sec=None; obj=None; rowidx={}; cols={}
for line in data:
    if not line or line.startswith('*'): continue
    if not line[0].isspace(): sec=line.split()[0]; continue
    f=line.split()
    if sec=='ROWS':
        if f[0]=='N' and obj is None: obj=f[1]
        elif f[0]!='N': rowidx[f[1]]=len(rowidx)
    elif sec=='COLUMNS':
        if 'MARKER' in line: continue
        c=cols.setdefault(f[0],[])
        for k in range(1,len(f)-1,2):
            if f[k] in rowidx: c.append(rowidx[f[k]])
m=len(rowidx); pat=set()
dense=0
for c in cols.values():
    if len(c) > 0.3*m: dense+=1; continue
    for a in c:
        for b in c:
            if a>=b: pat.add((a,b))
for i in range(m): pat.add((i,i))
print(inst,'m',m,'n',len(cols),'dense cols',dense,'lower AAT nnz',len(pat),'fraction',len(pat)/(m*(m+1)/2))
