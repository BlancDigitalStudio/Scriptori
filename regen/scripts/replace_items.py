#!/usr/bin/env python3
"""Save regenerated replacements. Usage: replace_items.py OSIS < {"<ch>": [{"field","index","text"|("title","summary"),"refs"}]}
Only slots listed in regen/fix_tasks/<OSIS>.json are accepted. Old items are archived in regen/history/<OSIS>.jsonl."""
import json, sys, pathlib, re, datetime
R = pathlib.Path(__file__).resolve().parents[1]; b = sys.argv[1]
import fcntl; _lock = open(R / "generated" / ".lock", "w"); fcntl.flock(_lock, fcntl.LOCK_EX)
gp = R / "generated" / f"{b}.json"; gen = json.load(open(gp))
tasks = json.load(open(R / "fix_tasks" / f"{b}.json")); new = json.load(sys.stdin); errs = []
for c, items in new.items():
    allowed = {(r["field"], r["index"]) for r in tasks.get(str(c), {}).get("replace", [])}
    for it in items:
        k = (it.get("field"), it.get("index"))
        if k not in allowed: errs.append(f"{c}: slot {k} not in fix task"); continue
        if k[0] == "themes":
            t = it.get("title", "").strip()
            if not t or len(t.split()) > 3 or not (it.get("summary") or "").strip(): errs.append(f"{c}: theme needs title+summary")
            others = [x["title"].lower() for j, x in enumerate(gen[str(c)]["themes"]) if j != k[1]]
            if t.lower() in others: errs.append(f"{c}: duplicate theme title {t}")
        elif not it.get("text", "").strip(): errs.append(f"{c}: empty text")
        if not str(it.get("refs", "")).strip(): errs.append(f"{c}: refs missing")
if errs: print("REJECTED:\n" + "\n".join(errs)); sys.exit(1)
with open(R / "history" / f"{b}.jsonl", "a") as h:
    for c, items in new.items():
        for it in items:
            f, i = it["field"], it["index"]
            if f in ("intro", "reflectionQuestion"):
                old = gen[str(c)][f]; gen[str(c)][f] = it["text"]
                h.write(json.dumps({"chapter": f"{b}.{c}", "field": f, "index": 0, "old": old, "at": datetime.datetime.now(datetime.timezone.utc).isoformat()}, ensure_ascii=False) + "\n")
                continue
            old = gen[str(c)][f][i]
            h.write(json.dumps({"chapter": f"{b}.{c}", "field": f, "index": i, "old": old,
                                "at": datetime.datetime.now(datetime.timezone.utc).isoformat()}, ensure_ascii=False) + "\n")
            gen[str(c)][f][i] = ({"title": it["title"], "summary": it["summary"], "refs": it["refs"]} if f == "themes"
                                  else {"text": it["text"], "refs": it["refs"]})
gp.write_text(json.dumps(gen, indent=1, ensure_ascii=False)); print("replaced", sum(len(v) for v in new.values()), "items")
