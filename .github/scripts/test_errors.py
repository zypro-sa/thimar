"""يحوّل نتائج flutter test --machine إلى تعليقات ::error تظهر في ملخص الفحص."""
import json, sys

names, errors = {}, {}
for line in open(sys.argv[1], encoding='utf-8', errors='replace'):
    line = line.strip()
    if not line.startswith('{'):
        continue
    try:
        e = json.loads(line)
    except ValueError:
        continue
    if e.get('type') == 'testStart':
        names[e['test']['id']] = e['test']['name']
    elif e.get('type') == 'error':
        errors.setdefault(e['testID'], []).append(e.get('error', ''))
for tid, errs in errors.items():
    msg = ' | '.join(x.replace('\n', ' ')[:600] for x in errs)[:1500].replace('%', '%25')
    print(f"::error title={names.get(tid, tid)[:120].replace(',', ' ').replace(':', ' ')}::{msg}")
