"""يحوّل نتائج flutter test --machine إلى تعليقات ::error تظهر في ملخص الفحص."""
import json, sys

names, errors, prints = {}, {}, {}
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
    elif e.get('type') == 'print':
        prints.setdefault(e['testID'], []).append(e.get('message', ''))
for tid, errs in errors.items():
    detail = ' '.join(prints.get(tid, []))
    # أهم جزء من سجل الاستثناء: من سطر الخطأ
    for key in ('EXCEPTION CAUGHT', 'The following'):
        i = detail.find(key)
        if i >= 0:
            detail = detail[i:]
            break
    msg = (detail.replace('\n', ' ')[:1800] + ' || ' + ' | '.join(x.replace('\n', ' ')[:300] for x in errs))[:2500].replace('%', '%25')
    print(f"::error title={names.get(tid, tid)[:120].replace(',', ' ').replace(':', ' ')}::{msg}")
