#!/usr/bin/env python3
"""Controversial-passages review (themes + keyTakeaways only). Usage:
  controversy.py scan OSIS first last     -> compact list of themes/takeaways for every chapter (+ screening hints)
  controversy.py show OSIS first [last]   -> full content incl. mainIdeas and prior owner directives
  controversy.py ref "Matthew 10:37-38"   -> print KJV verses (use to verify every cross-reference you cite)
  controversy.py save OSIS < {"audited": "first-last",
        "chapters": {"<ch>": {"kjvRead": true, "topics": [...], "set": [{"field":"keyTakeaways","index":i,"text":..,"refs":..}
                      | {"field":"themes","index":i,"title":..,"summary":..,"refs":..}], "addTakeaway": [{"text","refs"}],
                      "flag": "why this needs further scholarly/pastoral review (optional)", "note": "..."}}}
Every screening-candidate chapter inside "audited" must appear in "chapters" with kjvRead true (even if unchanged:
{"set": []}). Limits: takeaway <= 200 words; theme title 1-3 words; theme summary full sentence <= 90 words;
at most 5 takeaways. Every "Book ch:v" cross-reference in new text is checked against the KJV."""
import json, sys, pathlib, datetime, fcntl, re, glob
R = pathlib.Path(__file__).resolve().parents[1]; ROOT = R.parent
KJ = ROOT / "ScriptoriKit/Sources/ScriptoriKit/Resources/Bible/KJV"
NAMES = {}
for p in glob.glob(str(KJ / "*.json")):
    n = json.load(open(p))["name"]; NAMES[n.lower()] = pathlib.Path(p).stem
NAMES.update({"psalm": "PSA", "song of songs": "SNG", "revelations": "REV"})
_kjv = {}
def kjv(b):
    if b not in _kjv: _kjv[b] = json.load(open(KJ / f"{b}.json"))
    return _kjv[b]
RX = re.compile(r"\b((?:[1-3] )?[A-Z][a-z]+(?: of [A-Z][a-z]+)?) (\d+):(\d+)(?:[-–](\d+))?")
def check_refs(text):
    bad = []
    for m in RX.finditer(text):
        b = NAMES.get(m.group(1).lower())
        if not b: continue
        c, v1 = int(m.group(2)), int(m.group(3)); v2 = int(m.group(4) or v1)
        chs = kjv(b)["chapters"]
        if not (1 <= c <= len(chs) and 1 <= v1 <= v2 <= len(chs[c - 1])): bad.append(m.group(0))
    return bad
cmd = sys.argv[1]
if cmd == "ref":
    for m in RX.finditer(" ".join(sys.argv[2:])):
        b = NAMES.get(m.group(1).lower()); c, v1 = int(m.group(2)), int(m.group(3)); v2 = int(m.group(4) or v1)
        if not b: print("unknown book", m.group(1)); continue
        chs = kjv(b)["chapters"]
        if not (1 <= c <= len(chs) and 1 <= v1 <= v2 <= len(chs[c - 1])): print("NO SUCH VERSE", m.group(0)); continue
        for v in range(v1, v2 + 1): print(f"{m.group(1)} {c}:{v} {chs[c-1][v-1]}")
    sys.exit()
b = sys.argv[2]
_lock = open(R / "generated" / ".lock", "w"); fcntl.flock(_lock, fcntl.LOCK_EX)
gp = R / "generated" / f"{b}.json"; gen = json.load(open(gp))
cand = json.load(open(R / "controversy/candidates.json"))
pp = R / "controversy/progress.json"; prog = json.load(open(pp)) if pp.exists() else {}
dirs = json.load(open(R / "revision_directives.json"))
wc = lambda s: len(s.split())
if cmd in ("scan", "show"):
    a = int(sys.argv[3]); z = int(sys.argv[4]) if len(sys.argv) > 4 else a
    for c in range(a, z + 1):
        ch = gen.get(str(c))
        if not ch: continue
        k = f"{b}.{c}"; tag = f"  [SCREENING CANDIDATE: {', '.join(cand[k])}]" if k in cand else ""
        print(f"## {b} {c}{tag}" + ("  [ALREADY AUDITED]" if k in prog else ""))
        if cmd == "show":
            for i, x in enumerate(ch["mainIdeas"]): print(f"mainIdeas[{i}] (v{x['refs']}): {x['text']}")
        for i, x in enumerate(ch["keyTakeaways"]): print(f"keyTakeaways[{i}] (v{x['refs']}): {x['text']}")
        for i, x in enumerate(ch["themes"]): print(f"themes[{i}] (v{x['refs']}): {x['title']} — {x['summary']}")
        if cmd == "show":
            d = dirs.get(k, {})
            if d.get("approvedPartA"): print("OWNER (earlier): approved this chapter's substance in the theology review.")
            for x in d.get("fix", []): print("OWNER FIX (earlier, already applied — do not undo):", x)
        print()
    sys.exit()
pay = json.load(sys.stdin); errs = []
for _c, _op in pay.get("chapters", {}).items():
    for _s in _op.get("set", []) + _op.get("addTakeaway", []):
        if "refs" in _s and not isinstance(_s["refs"], str): errs.append(f"{_c}: refs must be a string of verse numbers in this chapter, e.g. \"4-6, 9\""); now = datetime.datetime.now(datetime.timezone.utc).isoformat(); H = []
a, z = map(int, pay["audited"].split("-")); chs = pay.get("chapters", {})
for c in range(a, z + 1):
    k = f"{b}.{c}"
    if str(c) in gen and k in cand and not chs.get(str(c), {}).get("kjvRead"): errs.append(f"{c}: screening candidate needs an explicit decision with kjvRead true")
for c, op in chs.items():
    ch = gen.get(str(c))
    if ch is None: errs.append(f"{c}: no such chapter"); continue
    if (op.get("set") or op.get("addTakeaway")) and not op.get("kjvRead"): errs.append(f"{c}: read the KJV chapter before editing"); continue
    for s in op.get("set", []):
        f, i = s.get("field"), s.get("index", -1)
        if f == "keyTakeaways":
            t = (s.get("text") or "").strip()
            if not 0 <= i < len(ch[f]) or not t or wc(t) > 200: errs.append(f"{c}: bad keyTakeaways[{i}] (missing or >200 words)"); continue
            bad = check_refs(t)
            if bad: errs.append(f"{c}: cross-reference(s) not in KJV: {bad}"); continue
            H.append({"chapter": k if False else f"{b}.{c}", "field": f, "index": i, "old": ch[f][i]})
            ch[f][i] = {"text": t, "refs": s.get("refs") or ch[f][i]["refs"]}
        elif f == "themes":
            if not 0 <= i < len(ch["themes"]): errs.append(f"{c}: bad theme index"); continue
            title = (s.get("title") or ch["themes"][i]["title"]).strip(); summ = (s.get("summary") or "").strip()
            if len(title.split()) > 3 or not summ.endswith((".", "!", "?", '"', "'")) or wc(summ) > 90: errs.append(f"{c}: theme {i} needs 1-3 word title and a full-sentence summary <= 90 words"); continue
            bad = check_refs(summ)
            if bad: errs.append(f"{c}: cross-reference(s) not in KJV: {bad}"); continue
            H.append({"chapter": f"{b}.{c}", "field": "themes", "index": i, "old": ch["themes"][i]})
            ch["themes"][i] = {"title": title, "summary": summ, "refs": s.get("refs") or ch["themes"][i]["refs"]}
        else: errs.append(f"{c}: only keyTakeaways and themes may change (got {f})")
    for x in op.get("addTakeaway", []):
        t = (x.get("text") or "").strip()
        if len(ch["keyTakeaways"]) >= 5 or not t or wc(t) > 200 or check_refs(t): errs.append(f"{c}: cannot add takeaway (max 5, <=200 words, valid refs)"); continue
        ch["keyTakeaways"].append({"text": t, "refs": x.get("refs", "")})
        H.append({"chapter": f"{b}.{c}", "field": "keyTakeaways", "index": len(ch["keyTakeaways"]) - 1, "old": None})
    titles = [t["title"].lower() for t in ch["themes"]]
    if len(set(titles)) != len(titles): errs.append(f"{c}: duplicate theme titles")
if errs: print("REJECTED (nothing saved):\n" + "\n".join(errs)); sys.exit(1)
mod = {}
for h in H: mod[h["chapter"]] = mod.get(h["chapter"], 0) + 1
for c in range(a, z + 1):
    if str(c) not in gen: continue
    k = f"{b}.{c}"; op = chs.get(str(c), {})
    prev = prog.get(k, {})
    prog[k] = {"at": now, "candidate": k in cand, "kjvRead": bool(op.get("kjvRead")) or prev.get("kjvRead", False),
               "topics": op.get("topics", prev.get("topics", [])), "itemsChanged": prev.get("itemsChanged", 0) + mod.get(k, 0),
               "flag": op.get("flag", prev.get("flag", "")), "note": op.get("note", prev.get("note", ""))}
with open(R / "history" / f"{b}.jsonl", "a") as fh:
    for h in H: fh.write(json.dumps({**h, "at": now, "reason": "controversy"}, ensure_ascii=False) + "\n")
gp.write_text(json.dumps(gen, indent=1, ensure_ascii=False)); pp.write_text(json.dumps(prog, indent=1, ensure_ascii=False))
print("saved; audited", z - a + 1, "chapters; items changed", len(H))
