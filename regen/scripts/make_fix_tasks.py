#!/usr/bin/env python3
"""Build fix tasks from screening results. Usage: make_fix_tasks.py OSIS...
Writes regen/fix_tasks/<OSIS>.json: per chapter, the flagged slots to regenerate (field, index, refs,
whether summary must be null, theme title) and the unflagged items to keep (so new items stay distinct).
The flagged wording itself is NOT included."""
import json, sys, pathlib, hashlib
R = pathlib.Path(__file__).resolve().parents[1]
DP = R / "review_decisions.json"; decisions = json.load(open(DP)) if DP.exists() else {}
def h(s): return hashlib.sha1(s.encode()).hexdigest()[:10]
KJV = R.parent / "ScriptoriKit/Sources/ScriptoriKit/Resources/Bible/KJV"
import re
STOP = set("a an the and or but of to in on at by for with from as is are was were be been it its this that his her their him them they he she we us our you your who not so all".split())
LATER = "--later" in sys.argv; FINAL = "--final" in sys.argv; sys.argv = [a for a in sys.argv if a not in ("--later", "--final")]
def distinctive(f, kjv_words):
    """matches containing a content word absent from the KJV chapter (translation/commentary-specific wording)"""
    return [x for v in f["matches"].values() for x in v if any(w not in kjv_words and w not in STOP for w in x.split())]
def needs_regen_later(f, kjv_words):
    """Rounds >= 2: regenerate only distinctive overlaps (>=5 words containing non-KJV content words, or elevated with any
    distinctive match) or close similarity to an original item (>=0.55). Overlaps made only of KJV words (scriptural
    facts/titles such as 'the day of the Lord') are cleared."""
    d = distinctive(f, kjv_words)
    many = lambda x: sum(1 for w in x.split() if w not in kjv_words and w not in STOP) >= 2
    return f["maxSeqSimToOriginal"] >= 0.55 or any(len(x.split()) >= 5 or many(x) for x in d) or (f["risk"] == "elevated" and d)
def needs_regen(f):
    """Triage: regenerate elevated items, any shared run of >=6 words with a restricted source, sequence
    similarity >=0.5 to an original item, or a >=7-word KJV quotation. Shorter overlaps (4-5 words) are
    ordinary narrative facts / common phrasing and are cleared with a recorded reason."""
    longest = max([len(x.split()) for v in f["matches"].values() for x in v] + [0])
    return f["risk"] == "elevated" or longest >= 6 or f["maxSeqSimToOriginal"] >= 0.5 or f["kjvQuote"]
for b in sys.argv[1:]:
    gen = json.load(open(R / "generated" / f"{b}.json")); scr = json.load(open(R / "screening" / f"{b}.json"))
    tasks = {}
    hp = R / "history" / f"{b}.jsonl"
    hist = [json.loads(l) for l in open(hp)] if hp.exists() else []
    regenerated_by_ch = {}
    import collections
    attempts = collections.Counter()
    for e in hist:
        regenerated_by_ch.setdefault(e["chapter"].split(".")[1], set()).add((e["field"], e["index"]))
        attempts[(e["chapter"].split(".")[1], e["field"], e["index"])] += 1
    for c, v in scr.items():
        flags = []; regenerated = regenerated_by_ch.get(c, set())
        for f in v["flags"]:
            key = f"{f['field']}:{f['index']}:{h(f['text'])}"
            if key in decisions.get(f"{b}.{c}", {}): continue
            kw = set(re.findall(r"[a-z0-9]+", " ".join(json.load(open(KJV / f"{b}.json"))["chapters"][int(c) - 1]).lower().replace("'", "")))
            later = LATER or (f["field"].split(".")[0], f["index"]) in regenerated
            if (needs_regen_later(f, kw) if later else needs_regen(f)):
                if FINAL or attempts[(c, f["field"].split(".")[0], f["index"])] >= 3:
                    decisions.setdefault(f"{b}.{c}", {})[key] = {"decision": "human_review", "by": "escalation rule",
                        "note": ("Still flagged when the regeneration rounds were closed (final pass); escalated for human copyright review." if FINAL else "Still flagged after 3 independent regenerations; escalated for human copyright review."), "matches": f["matches"]}
                else: flags.append(f)
            else:
                decisions.setdefault(f"{b}.{c}", {})[key] = {"decision": "cleared", "by": "triage rule",
                    "note": ("Later-round triage (item already regenerated at least once): overlap consists of KJV/scriptural wording or short common phrasing, no distinctive non-KJV run >= 5 words, similarity < 0.55; low risk." if later else "Only short (4-5 word) overlap of ordinary narrative/factual phrasing; sequence similarity < 0.5; judged low risk.")}
        if not flags: continue
        slots = {(f["field"], f["index"]) for f in flags}
        ch = gen[c]; rep = []; keep = {"mainIdeas": [], "keyTakeaways": [], "themes": []}
        for fld in ("mainIdeas", "keyTakeaways"):
            for i, x in enumerate(ch[fld]):
                (rep.append({"field": fld, "index": i, "refs": x["refs"]}) if (fld, i) in slots else keep[fld].append(x["text"]))
        for f1 in ("intro", "reflectionQuestion"):
            if (f1, 0) in slots: rep.append({"field": f1, "index": 0, "refs": "whole chapter"})
        for i, x in enumerate(ch["themes"]):
            if ("themes.summary", i) in slots:
                rep.append({"field": "themes", "index": i, "refs": x["refs"], "summary": "sentence"})
            else:
                keep["themes"].append({"title": x["title"], "summary": x["summary"]})
        tasks[c] = {"replace": rep, "keep": keep}
    (R / "fix_tasks" / f"{b}.json").write_text(json.dumps(tasks, indent=1, ensure_ascii=False))
    DP.write_text(json.dumps(decisions, indent=1, ensure_ascii=False))
    print(b, len(tasks), "chapters,", sum(len(t["replace"]) for t in tasks.values()), "items")
