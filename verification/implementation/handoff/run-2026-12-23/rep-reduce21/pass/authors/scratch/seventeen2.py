"""The models whose reduced problem had an exact optimum before and has another one (or none) now: beside the search's answers with the kit."""
import re,sys
S='/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-reduce21/'
sys.path.insert(0,S+'authors/scratch')
from fam import load
A=load(S+'logs/fam-after.log'); B=load(S+'logs/fam-fresh-after.log'); M=load(S+'logs/fam-before.log') if __import__('os').path.exists(S+'logs/fam-before.log') else {}
ex=open(S+'authors/scratch/exact.py').read().split("\nif __name__")[0]; ns={'__name__':'exact'}; exec(compile(ex,'e','exec'),ns)
mod={}
for l in open(S+'authors/scratch/probe/rows/changed2.txt',errors='replace'):
    if l.startswith('@@M '): mod[int(l.split('seed=',1)[1].split()[0])]=l
rows=[l for l in open(S+'logs/reduced-exact-2.txt') if ' before ' in l]
seen=set()
for l in rows:
    m=re.match(r"(\d+) (kit|fix) before \('(\w+)[^']*', ([^)]*)\) now \('(\w+)[^']*', ([^)]*)\)",l)
    if not m or m[3]=='infeasible': continue
    s=int(m[1]); r=(A if s in A else B)[s]
    if s in seen: 
        print('      ',s,m[2],'now',m[5],m[6]); continue
    seen.add(s); q=ns['parse'](mod[s]); t=ns['solve'](q,False); u=ns['solve'](q,True)
    print(s,m[2],'| reduced before',m[3],m[4],'| now',m[5],m[6],'| typed',t[0],None if t[1] is None else float(t[1]),'| stored',u[0],None if u[1] is None else float(u[1]),'| search .reduce now',r.get('son'),'default',r.get('soff'),'| before',M.get(s,{}).get('son') if M else '-')
print(len(seen),'models')
