#!/usr/bin/env python3
"""Coordinator helper. log.py done N "state" | start N | use "event" 5h week fable | note "text" """
import sys,re,time
p=__file__.rsplit('/',1)[0]+'/RUN-LOG.md'; s=open(p).read(); now=time.strftime('%Y-%m-%d %H:%M')
cmd=sys.argv[1]
if cmd in('done','start'):
    n=sys.argv[2]; st=('running since '+now[-5:]) if cmd=='start' else 'done '+now[-5:]+' ('+sys.argv[3]+')'
    s=re.sub(r'(?m)^(\| %s \| [^|]+\| [^|]+\|)[^\n]*$'%n, lambda m:m.group(1)+' '+st+' |', s, count=1)
elif cmd=='use':
    row='| %s | %s | %s | %s | %s |\n'%(now,*sys.argv[2:6])
    a=s.index('| When | Event'); e=s.index('\n\n',a); s=s[:e+1]+row+s[e+1:]
elif cmd=='note':
    s=s.rstrip('\n')+'\n- '+sys.argv[2]+'\n'
open(p,'w').write(s)
