#!/usr/bin/env python3
"""Build fix tasks from screening results. Usage: make_fix_tasks.py OSIS...
Writes regen/fix_tasks/<OSIS>.json: per chapter, the flagged slots to regenerate (field, index, refs,
whether summary must be null, theme title) and the unflagged items to keep (so new items stay distinct).
The flagged wording itself is NOT included."""
import json, sys, pathlib
R = pathlib.Path(__file__).resolve().parents[1]
for b in sys.argv[1:]:
    gen = json.load(open(R / "generated" / f"{b}.json")); scr = json.load(open(R / "screening" / f"{b}.json"))
    tasks = {}
    for c, v in scr.items():
        if not v["flags"]: continue
        slots = {(f["field"], f["index"]) for f in v["flags"]}
        ch = gen[c]; rep = []; keep = {"mainIdeas": [], "keyTakeaways": [], "themes": []}
        for fld in ("mainIdeas", "keyTakeaways"):
            for i, x in enumerate(ch[fld]):
                (rep.append({"field": fld, "index": i, "refs": x["refs"]}) if (fld, i) in slots else keep[fld].append(x["text"]))
        for i, x in enumerate(ch["themes"]):
            if ("themes.summary", i) in slots:
                rep.append({"field": "themes", "index": i, "refs": x["refs"], "summary": "sentence"})
            else:
                keep["themes"].append({"title": x["title"], "summary": x["summary"]})
        tasks[c] = {"replace": rep, "keep": keep}
    (R / "fix_tasks" / f"{b}.json").write_text(json.dumps(tasks, indent=1, ensure_ascii=False))
    print(b, len(tasks), "chapters,", sum(len(t["replace"]) for t in tasks.values()), "items")
