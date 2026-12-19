import sys,glob
base=[l.rstrip('\n') for l in open('out_base.txt')]
for fn in sorted(glob.glob('out_M*.txt')):
    m=[l.rstrip('\n') for l in open(fn)]
    d=[(a,b) for a,b in zip(base,m) if a!=b]
    print(fn, 'lines differing from baseline:', len(d), d[:1])
