import sys; sys.path.insert(0, '/private/tmp/claude-501/s/149215044765/scratchpad/rep-pre18/authors/scratch')
from exact import solve, Q
I=None; q=lambda v:[None if x is None else Q(x) for x in v]
print(solve([q([1,1]),q([1,2])],q([3,I]),q([I,1]),q([0,0]),q([0,0]),q([I,I])), 'expect no point')
print(solve([q([1,1])],q([2]),q([I]),q([3,1]),q([0,0]),q([I,I])), 'expect optimal 2')
print(solve([q([1,-1])],q([I]),q([5]),q([-1,0]),q([0,0]),q([I,I])), 'expect unbounded')
print(solve([q([1,1]),q([1,-1])],q([4,0]),q([4,0]),q([1,2]),q([I,I]),q([I,I])), 'expect optimal 6')
print(solve([q([1,1])],q([-10]),q([10]),q([1,1]),q([-3,I]),q([2,4])), 'expect optimal -10')
