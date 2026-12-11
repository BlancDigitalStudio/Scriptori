#!/usr/bin/env python3
"""Record accuracy review. Usage: save_accuracy.py OSIS < {"<ch>": {"status": "ok"|"issues", "issues": [{"field","index","problem"}]}}"""
import json, sys, pathlib
R = pathlib.Path(__file__).resolve().parents[1]; b = sys.argv[1]; p = R / "accuracy" / f"{b}.json"
d = json.load(open(p)) if p.exists() else {}; new = json.load(sys.stdin)
for c, v in new.items():
    assert v["status"] in ("ok", "issues"), c
    if v["status"] == "issues": assert v.get("issues"), c
import hashlib
gen = json.load(open(R / "generated" / f"{b}.json"))
for c, v in new.items():
    ch = gen[str(c)]
    v["contentHash"] = hashlib.sha1(json.dumps([ch["mainIdeas"], ch["keyTakeaways"], ch["themes"]] + [ch[k] for k in ("intro", "reflectionQuestion", "feelingOptions") if k in ch], sort_keys=True).encode()).hexdigest()[:12]
for c, v in new.items():
    old = d.get(str(c), {})
    for k in ("auditNotes", "resolutions"):
        if k in old: v[k] = old[k]
    if old.get("round2IndependentReview") == "pending": v["round2IndependentReview"] = "done"
d.update(new); p.write_text(json.dumps(dict(sorted(d.items(), key=lambda kv: int(kv[0]))), indent=1, ensure_ascii=False))
print("recorded", len(new), "; total", len(d))
