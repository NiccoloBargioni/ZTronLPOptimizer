"""STB-04.8: the stub for the red run, and its removal. The step changes no source file: the
stub is one line in `InteriorPoint.runCrossover` that makes the crossover's engine skip its
refinement pass, the state the row guards against ("call the engine's pass if the crossover
path leaves it out").

usage: python3 -I stb04.8-edit.py <package root> check | stub | final
"""
import pathlib, sys

root = pathlib.Path(sys.argv[1])
mode = sys.argv[2]
path = root / "Sources/ZTronLPInteriorPoint/InteriorPoint.swift"
ANCHOR = "        var engine = strategy.engine(on: scaled, given: reduced, context: context, sink: sink)\n"
STUB = ANCHOR + "        engine.faults.skipRefinement = true  // STB-04.8 stub: the crossover leaves the pass out\n"

text = path.read_text()
if mode == "check":
    sys.exit(f"anchor found {text.count(ANCHOR)} time(s), stub present: {STUB in text}; nothing written")
if mode == "stub":
    if text.count(ANCHOR) != 1 or STUB in text:
        sys.exit("anchor not found once, or the stub is already there; nothing written")
    path.write_text(text.replace(ANCHOR, STUB))
    print("stub in")
elif mode == "final":
    if text.count(STUB) != 1:
        sys.exit("the stub is not there once; nothing written")
    path.write_text(text.replace(STUB, ANCHOR))
    print("stub out")
