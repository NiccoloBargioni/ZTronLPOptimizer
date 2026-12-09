import zipfile, gzip, sys
z = zipfile.ZipFile(sys.argv[1]); names = {n.split('/')[-1]: n for n in z.namelist()}
data = gzip.decompress(z.read(names[sys.argv[2]+'.mps.gz'])).decode('latin-1').splitlines()
sec=None; vals=[]; rhs=[]; bnd=[]
for line in data:
    if not line or line.startswith('*'): continue
    if not line[0].isspace(): sec=line.split()[0]; continue
    f=line.split()
    if sec=='COLUMNS' and 'MARKER' not in line:
        for k in range(2,len(f),2): vals.append(abs(float(f[k])))
    elif sec=='RHS':
        for k in range(2,len(f),2): rhs.append(abs(float(f[k])))
    elif sec=='BOUNDS' and len(f)>=4: bnd.append(abs(float(f[3])))
nz=[v for v in vals if v>0]
print('coef min',min(nz),'max',max(nz)); print('rhs max',max(rhs) if rhs else None); print('bound max',max(bnd) if bnd else None, 'count',len(bnd))
