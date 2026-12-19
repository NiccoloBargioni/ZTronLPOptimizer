import re, sys
# Names of the tests that are red in a `swift test` log: every test with a line "recorded an
# issue" that is not a known issue, or a line "failed after". Parallel output can garble
# either line, so the two are joined; the name is searched anywhere in a line.
names = set()
for line in open(sys.argv[1], errors='replace'):
    for m in re.finditer(r'✘ Test (\w+\([^)]*\)) recorded an issue', line): names.add(m.group(1))
    for m in re.finditer(r'✘ Test (\w+\([^)]*\)) failed after', line): names.add(m.group(1))
for n in sorted(names): print(n)
