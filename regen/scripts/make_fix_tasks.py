#!/usr/bin/env python3
"""Build fix tasks from screening results. Usage: make_fix_tasks.py OSIS...
Writes regen/fix_tasks/<OSIS>.json: per chapter, the flagged slots to regenerate (field, index, refs,
whether summary must be null, theme title) and the unflagged items to keep (so new items stay distinct).
The flagged wording itself is NOT included."""
import json, sys, pathlib, hashlib
R = pathlib.Path(__file__).resolve().parents[1]
DP = R / "review_decisions.json"; decisions = json.load(open(DP)) if DP.exists() else {}
def h(s): return hashlib.sha1(s.encode()).hexdigest()[:10]
def needs_regen(f):
    """Triage: regenerate elevated items, any shared run of >=6 words with a restricted source, sequence
    similarity >=0.5 to an original item, or a >=7-word KJV quotation. Shorter overlaps (4-5 words) are
    ordinary narrative facts / common phrasing and are cleared with a recorded reason."""
    longest = max([len(x.split()) for v in f["matches"].values() for x in v] + [0])
    return f["risk"] == "elevated" or longest >= 6 or f["maxSeqSimToOriginal"] >= 0.5 or f["kjvQuote"]
for b in sys.argv[1:]:
    gen = json.load(open(R / "generated" / f"{b}.json")); scr = json.load(open(R / "screening" / f"{b}.json"))
    tasks = {}
    for c, v in scr.items():
        flags = []
        for f in v["flags"]:
            key = f"{f['field']}:{f['index']}:{h(f['text'])}"
            if key in decisions.get(f"{b}.{c}", {}): continue
            if needs_regen(f): flags.append(f)
            else:
                decisions.setdefault(f"{b}.{c}", {})[key] = {"decision": "cleared", "by": "triage rule",
                    "note": "Only short (4-5 word) overlap of ordinary narrative/factual phrasing; sequence similarity < 0.5; judged low risk."}
        if not flags: continue
        slots = {(f["field"], f["index"]) for f in flags}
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
    DP.write_text(json.dumps(decisions, indent=1, ensure_ascii=False))
    print(b, len(tasks), "chapters,", sum(len(t["replace"]) for t in tasks.values()), "items")
