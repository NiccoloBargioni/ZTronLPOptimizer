# Independent Swift scanner: nested block comments, line comments, strings (raw, multiline,
# interpolation recursed as code). Prints file\tliteral\tline for negative-exponent decimal floats.
import sys, os, re
LIT = re.compile(r'[0-9][0-9_]*(\.[0-9][0-9_]*)?[eE]-[0-9][0-9_]*')
def scan(src):
    out=[]; i=0; n=len(src); line=1
    def code(i, stop_paren=False):
        nonlocal line
        depth=0
        while i<n:
            c=src[i]
            if c=='\n': line+=1; i+=1; continue
            if src.startswith('//',i):
                while i<n and src[i]!='\n': i+=1
                continue
            if src.startswith('/*',i):
                d=0
                while i<n:
                    if src.startswith('/*',i): d+=1; i+=2; continue
                    if src.startswith('*/',i): d-=1; i+=2
                    else:
                        if src[i]=='\n': line+=1
                        i+=1; continue
                    if d==0: break
                continue
            m=re.match(r'(#*)("""|")',src[i:])
            if m and (c=='"' or c=='#'):
                i=string(i+len(m.group(0)), len(m.group(1)), m.group(2)=='"""'); continue
            if stop_paren:
                if c=='(': depth+=1
                elif c==')':
                    if depth==0: return i+1
                    depth-=1
            if c.isdigit() and (i==0 or not (src[i-1].isalnum() or src[i-1] in '_')) and not src[max(0,i-2):i].lower().endswith('0x') :
                # skip hex
                m2=re.match(r'0[xX][0-9a-fA-F_.pP+-]*',src[i:])
                if m2 and len(m2.group(0))>1: i+=len(m2.group(0)); continue
                if i>0 and src[i-1]=='.' and not src[max(0,i-3):i]=='...' and not src[max(0,i-3):i].endswith('..') :
                    # member like .0 ; skip digits
                    while i<n and (src[i].isalnum() or src[i]=='_'): i+=1
                    continue
                m3=re.match(r'[0-9][0-9_]*(\.[0-9][0-9_]*)?([eE][+-]?[0-9][0-9_]*)?',src[i:])
                tok=m3.group(0)
                if LIT.fullmatch(tok): out.append((tok,line))
                i+=len(tok); continue
            if c.isalpha() or c=='_':
                while i<n and (src[i].isalnum() or src[i]=='_'): i+=1
                continue
            i+=1
        return i
    def string(i, hashes, multi):
        nonlocal line
        close=('"""' if multi else '"')+'#'*hashes
        esc='\\'+'#'*hashes
        while i<n:
            if src.startswith(close,i): return i+len(close)
            if src.startswith(esc,i):
                j=i+len(esc)
                if j<n and src[j]=='(':
                    i=code(j+1, True); continue
                i=j+1; continue
            if src[i]=='\n': line+=1
            i+=1
        return i
    code(0)
    return out
root=sys.argv[1]
res=[]
for d,_,fs in os.walk(os.path.join(root,'Sources')):
    for f in fs:
        if f.endswith('.swift') and f!='Constants.swift':
            p=os.path.join(d,f); rel=os.path.relpath(p,root)
            for tok,l in scan(open(p,encoding='utf-8').read()): res.append((rel,tok,l))
for r in sorted(res): print('%s\t%s\t%d'%r)
