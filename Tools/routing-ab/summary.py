"""Accuracy, escalation rate and cost per explanation for each routing config."""
import json, os, sys
SONNET = "anthropic/claude-sonnet-5.5"
work = sys.argv[1]
print("| config | items | keyed parts right | Sonnet first | escalated | total $ | $/explanation |")
print("|---|---|---|---|---|---|---|")
for config in ("current", "cheapFirst"):
    path = os.path.join(work, config, "out", "solutions.json")
    if not os.path.exists(path):
        print(f"| {config} | no output | | | | | |"); continue
    records = json.load(open(path))
    n = len(records)
    right = total = 0
    for r in records:
        for part in (r.get("keyResult") or "").split(", "):
            if part: total += 1; right += part.endswith("yes")
    first_sonnet = sum(1 for r in records if r.get("firstModel") == SONNET)
    cheap = [r for r in records if r.get("firstModel") and r.get("firstModel") != SONNET]
    escalated = sum(1 for r in cheap if r.get("strongerModel"))
    cost = sum(r.get("cost", 0) for r in records)
    print(f"| {config} | {n} | {right}/{total} ({100*right/max(total,1):.0f}%) | {first_sonnet}/{n} "
          f"| {escalated}/{len(cheap)} ({100*escalated/max(len(cheap),1):.0f}%) | {cost:.4f} | {cost/max(n,1):.4f} |")
print()
print("Per item (config, paper, label, first model, escalated, key, $):")
for config in ("current", "cheapFirst"):
    path = os.path.join(work, config, "out", "solutions.json")
    if not os.path.exists(path): continue
    for r in json.load(open(path)):
        print(f"- {config} {r['pdf']} {r['label']}: {r.get('firstModel','-')} "
              f"esc={'yes' if r.get('strongerModel') and r.get('firstModel') != SONNET else 'no'} "
              f"key={r.get('keyResult') or '-'} ${r.get('cost',0):.4f}{' ERROR '+r['error'] if r.get('error') else ''}")
