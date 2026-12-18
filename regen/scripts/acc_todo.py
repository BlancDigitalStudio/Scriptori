#!/usr/bin/env python3
"""Print chapters of OSIS needing accuracy review (never reviewed, or content changed since review)."""
import json, sys, pathlib, hashlib
R = pathlib.Path(__file__).resolve().parents[1]
for b in sys.argv[1:]:
    gen = json.load(open(R / "generated" / f"{b}.json")); ap = R / "accuracy" / f"{b}.json"
    acc = json.load(open(ap)) if ap.exists() else {}
    todo = []
    for c, ch in gen.items():
        hsh = hashlib.sha1(json.dumps([ch["mainIdeas"], ch["keyTakeaways"], ch["themes"]] + [ch[k] for k in ("intro", "reflectionQuestion", "feelingOptions") if k in ch], sort_keys=True).encode()).hexdigest()[:12]
        a = acc.get(c)
        if not a or (a.get("contentHash") != hsh and a["status"] == "ok"): todo.append(int(c))
    print(b, " ".join(map(str, sorted(todo))) or "none")
