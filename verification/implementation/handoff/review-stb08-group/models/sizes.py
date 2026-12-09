import zipfile, gzip, sys
z = zipfile.ZipFile(sys.argv[1])
names = {n.split('/')[-1]: n for n in z.namelist()}
for inst in sys.argv[2:]:
    data = gzip.decompress(z.read(names[inst + '.mps.gz'])).decode('latin-1').splitlines()
    sec = None; rows = 0; cols = set(); nnz = 0; marker = False
    for line in data:
        if not line or line.startswith('*'): continue
        if not line[0].isspace():
            sec = line.split()[0]; continue
        f = line.split()
        if sec == 'ROWS': rows += 1
        elif sec == 'COLUMNS':
            if 'MARKER' in line: continue
            cols.add(f[0]); nnz += (len(f) - 1) // 2
    print(inst, 'rows(incl obj)', rows, 'cols', len(cols), 'entries(incl obj)', nnz)
