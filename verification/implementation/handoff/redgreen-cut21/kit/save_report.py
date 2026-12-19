#!/usr/bin/env python3
"""save_report.py <task output .jsonl> <report.md> "<header line>": the reviewer's final report,
taken from its transcript (the hand-back call's text, else the last assistant text), written
under the header. Prints sizes only."""
import json, sys
src, dst, header = sys.argv[1], sys.argv[2], sys.argv[3]
best = None
for line in open(src, errors='replace'):
    try: rec = json.loads(line)
    except Exception: continue
    msg = rec.get('message') or {}
    if msg.get('role') != 'assistant': continue
    content = msg.get('content')
    if isinstance(content, str):
        if content.strip(): best = ('text', content)
        continue
    for part in content or []:
        if part.get('type') == 'tool_use' and 'andback' in part.get('name', ''):
            inp = part.get('input') or {}
            text = max((v for v in inp.values() if isinstance(v, str)), key=len, default='')
            if text.strip(): best = ('handback', text)
        elif part.get('type') == 'text' and part.get('text', '').strip():
            if best is None or best[0] == 'text': best = ('text', part['text'])
assert best, 'no report found'
open(dst, 'w').write(header.rstrip() + '\n\n' + best[1].rstrip() + '\n')
print(best[0], len(best[1]), 'chars ->', dst, '| first line:', best[1].strip().splitlines()[0][:90])
