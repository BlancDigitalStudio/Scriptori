#!/usr/bin/env python3
"""Record accuracy review. Usage: save_accuracy.py OSIS < {"<ch>": {"status": "ok"|"issues", "issues": [{"field","index","problem"}]}}"""
import json, sys, pathlib
R = pathlib.Path(__file__).resolve().parents[1]; b = sys.argv[1]; p = R / "accuracy" / f"{b}.json"
d = json.load(open(p)) if p.exists() else {}; new = json.load(sys.stdin)
for c, v in new.items():
    assert v["status"] in ("ok", "issues"), c
    if v["status"] == "issues": assert v.get("issues"), c
d.update(new); p.write_text(json.dumps(dict(sorted(d.items(), key=lambda kv: int(kv[0]))), indent=1, ensure_ascii=False))
print("recorded", len(new), "; total", len(d))
