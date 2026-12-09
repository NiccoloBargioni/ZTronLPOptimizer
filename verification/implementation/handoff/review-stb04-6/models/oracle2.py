import random, math, sys
sys.path.insert(0,'/private/tmp/claude-501/s/431498378189/scratchpad/rv')
from oracle import msum_swift, err_ulps
random.seed(int(sys.argv[1]))
worst=(0,)
def rnd():
    k=random.choice([1,1,2])
    v=0.0
    for _ in range(k):
        v+=random.choice([-1,1])*math.ldexp(1,random.randint(-110,2))
    if random.random()<0.3:
        v=random.choice([-1,1])*(math.ldexp(1,random.randint(-60,2))-math.ldexp(1,random.randint(-110,-50)))
    return v
for trial in range(400000):
    k=random.randint(2,8)
    terms=[rnd() for _ in range(k)]
    e=err_ulps(terms)
    if e[0]>worst[0]:
        worst=(e[0],terms,e[1],e[2],e[3])
print(worst)
