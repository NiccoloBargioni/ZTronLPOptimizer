import sys
import xml.etree.ElementTree as ET

# usage: parse.py <xml> -> prints "tests=<n> failures=<k> failed=<name;name;...>"
path = sys.argv[1]
try:
    root = ET.parse(path).getroot()
except Exception as e:  # noqa: BLE001
    print(f"tests=? failures=? failed=NOXML({e.__class__.__name__})")
    raise SystemExit(0)
tests = 0
failed = []
for tc in root.iter("testcase"):
    tests += 1
    if tc.find("failure") is not None or tc.find("error") is not None:
        failed.append(tc.get("name"))
print(f"tests={tests} failures={len(failed)} failed={';'.join(failed)}")
