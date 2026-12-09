# The model of the known finding (review of STB-04.7, finding 1; the engine test
# afterThePassEveryBasicValueIsWithinTheToleranceOfItsBounds), redone in a Python model of the
# solve (LU with partial pivoting in doubles, not the engine's factorization) to see the size
# of the move the loop makes and what a warning measured before the loop would say.
import importlib.util, math, pathlib
from fractions import Fraction as F
spec = importlib.util.spec_from_file_location("m", pathlib.Path(__file__).with_name("correction_model.py"))
import io, contextlib
m = importlib.util.module_from_spec(spec)
with contextlib.redirect_stdout(io.StringIO()): spec.loader.exec_module(m)

A = [[1.3113825612459489, 0.7653535352582266], [1.3162673499331454, 0.7682044123410995]]
b = [4.153472193008351, 4.16894352454849]          # both rows are equations: logicals fixed at b
computed = m.lu_solve(A, b)                        # computePrimals: B x_B = -N x_N = b
x = computed[:]; s = b[:]
calls = m.refine_residual(A, x, s, [0, 1])
det = F(A[0][0]) * F(A[1][1]) - F(A[0][1]) * F(A[1][0])
exact = [(F(b[0]) * F(A[1][1]) - F(A[0][1]) * F(b[1])) / det, (F(A[0][0]) * F(b[1]) - F(A[1][0]) * F(b[0])) / det]
print("computed vertex :", computed)
print("after the loop  :", x, " calls returned", calls)
print("exact vertex    :", [float(v) for v in exact])
print("move of column 2:", x[1] - computed[1], "; distance of the refined value from the exact one:", float(F(x[1]) - exact[1]))
# a lower (or upper) bound 5e-9 inside the computed value, on the side the loop moves away from
gap = 5e-9
bound = computed[1] + gap if x[1] < computed[1] else computed[1] - gap
before = abs(bound - computed[1]); after = abs(bound - x[1])
print("bound", bound, ": excess before the loop", before, "(what a warning measured before the loop names); after the loop", after)
