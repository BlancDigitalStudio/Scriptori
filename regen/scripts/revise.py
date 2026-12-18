#!/usr/bin/env python3
"""Revision pass (owner feedback round). Usage:
  revise.py show OSIS first [last]   -> current content with indices + owner directives for those chapters
  revise.py save OSIS < {"<ch>": {"set": [{"field","index","text"|("title","summary"),"refs"}],
                                   "removeTheme": [index...], "addTakeaway": [{"text","refs"}],
                                   "kjvRead": true, "note": "..."}}
Every chapter you review must be saved (even with no changes: {"<ch>": {"set": [], "kjvRead": true}}) so it is
marked revised. Rules enforced: theme removal only for themes whose summary is null and not owner-protected;
at most 5 takeaways; theme summaries must be sentences; themes keep 1-3 word titles; intro/reflectionQuestion
only exist for GEN/EXO/LEV. Old items are archived in regen/history/<OSIS>.jsonl (reason "revision")."""
import json, sys, pathlib, hashlib, datetime, fcntl, re
R = pathlib.Path(__file__).resolve().parents[1]
cmd, b = sys.argv[1], sys.argv[2]
_lock = open(R / "generated" / ".lock", "w"); fcntl.flock(_lock, fcntl.LOCK_EX)
gp = R / "generated" / f"{b}.json"; gen = json.load(open(gp))
dirs = json.load(open(R / "revision_directives.json"))
rp = R / "revision_progress.json"; prog = json.load(open(rp)) if rp.exists() else {}
def wc(s): return len(s.split())
if cmd == "show":
    a = int(sys.argv[3]); z = int(sys.argv[4]) if len(sys.argv) > 4 else a
    for c in range(a, z + 1):
        ch = gen.get(str(c)); 
        if not ch: continue
        print(f"## {b} {c}" + ("   [ALREADY REVISED]" if f"{b}.{c}" in prog else ""))
        for f in ("intro", "reflectionQuestion"):
            if f in ch: print(f"{f}: {ch[f]}")
        for f in ("mainIdeas", "keyTakeaways"):
            for i, x in enumerate(ch[f]): print(f"{f}[{i}] (v{x['refs']}): {x['text']}")
        for i, x in enumerate(ch["themes"]): print(f"themes[{i}] (v{x['refs']}): {x['title']} — {x['summary'] if x['summary'] else '<<NO EXPLANATION: write one or remove>>'}")
        d = dirs.get(f"{b}.{c}")
        if d:
            if d.get("approvedPartA"): print("OWNER: approved this chapter in the theology review (keep substance; only global edits).")
            for x in d.get("fix", []): print("OWNER FIX:", x)
            for x in d.get("copyright", []):
                if "ownerComment" in x: print(f"OWNER COPYRIGHT REWRITE {x['field']}[{x['index']}] (matched {x['matched']}): {x['ownerComment'] or 'rewrite in fresh words'}")
                else: print(f"OWNER QUESTION on {x['field']}[{x['index']}]: {x['keepButNote']}")
            for t in d.get("keepThemes", []): print(f"OWNER: keep theme '{t}' (must get an explanation)")
        print()
    sys.exit()
new = json.load(sys.stdin); errs = []; now = datetime.datetime.now(datetime.timezone.utc).isoformat()
H = []
for c, op in new.items():
    ch = gen.get(str(c))
    if ch is None: errs.append(f"{c}: no such chapter"); continue
    if not op.get("kjvRead"): errs.append(f"{c}: kjvRead must be true (read the KJV chapter first)"); continue
    keep = set(dirs.get(f"{b}.{c}", {}).get("keepThemes", []))
    for s in op.get("set", []):
        f, i = s.get("field"), s.get("index", 0)
        if f in ("intro", "reflectionQuestion"):
            if f not in ch: errs.append(f"{c}: {f} does not exist for this book"); continue
            t = s.get("text", "").strip()
            if not t or (f == "reflectionQuestion" and not t.endswith("?")): errs.append(f"{c}: bad {f}"); continue
            H.append(json.dumps({"chapter": f"{b}.{c}", "field": f, "index": 0, "old": ch[f], "at": now, "reason": "revision"}, ensure_ascii=False) + "\n"); ch[f] = t
        elif f in ("mainIdeas", "keyTakeaways"):
            if not 0 <= i < len(ch[f]) or not s.get("text", "").strip(): errs.append(f"{c}: bad {f}[{i}]"); continue
            H.append(json.dumps({"chapter": f"{b}.{c}", "field": f, "index": i, "old": ch[f][i], "at": now, "reason": "revision"}, ensure_ascii=False) + "\n")
            ch[f][i] = {"text": s["text"].strip(), "refs": s.get("refs") or ch[f][i]["refs"]}
        elif f == "themes":
            if not 0 <= i < len(ch["themes"]): errs.append(f"{c}: bad theme index"); continue
            title = (s.get("title") or ch["themes"][i]["title"]).strip(); summ = (s.get("summary") or "").strip()
            if len(title.split()) > 3 or not summ or not summ.endswith((".", "!", "?", '"', "'")): errs.append(f"{c}: theme {i} needs 1-3 word title and a full-sentence summary"); continue
            H.append(json.dumps({"chapter": f"{b}.{c}", "field": "themes", "index": i, "old": ch["themes"][i], "at": now, "reason": "revision"}, ensure_ascii=False) + "\n")
            ch["themes"][i] = {"title": title, "summary": summ, "refs": s.get("refs") or ch["themes"][i]["refs"]}
        else: errs.append(f"{c}: unknown field {f}")
    for i in sorted(op.get("removeTheme", []), reverse=True):
        t = ch["themes"][i] if 0 <= i < len(ch["themes"]) else None
        if not t or t["summary"] is not None or t["title"] in keep or len(ch["themes"]) <= 1: errs.append(f"{c}: theme {i} cannot be removed"); continue
        H.append(json.dumps({"chapter": f"{b}.{c}", "field": "themes", "index": i, "old": t, "at": now, "reason": "revision-removed"}, ensure_ascii=False) + "\n")
        ch["themes"].pop(i)
    for i in sorted(op.get("removeTakeaway", []), reverse=True):
        fixes = " ".join(dirs.get(f"{b}.{c}", {}).get("fix", [])).lower()
        if "remove" not in fixes or not 0 <= i < len(ch["keyTakeaways"]) or len(ch["keyTakeaways"]) <= 3:
            errs.append(f"{c}: takeaway {i} can only be removed when an OWNER FIX asks for removal (and at least 3 remain)"); continue
        H.append(json.dumps({"chapter": f"{b}.{c}", "field": "keyTakeaways", "index": i, "old": ch["keyTakeaways"][i], "at": now, "reason": "revision-removed"}, ensure_ascii=False) + "\n")
        ch["keyTakeaways"].pop(i)
    for a in op.get("addTakeaway", []):
        if len(ch["keyTakeaways"]) >= 5 or not a.get("text", "").strip(): errs.append(f"{c}: cannot add takeaway"); continue
        ch["keyTakeaways"].append({"text": a["text"].strip(), "refs": a.get("refs", "")})
        H.append(json.dumps({"chapter": f"{b}.{c}", "field": "keyTakeaways", "index": len(ch["keyTakeaways"]) - 1, "old": None, "at": now, "reason": "revision-added"}, ensure_ascii=False) + "\n")
    if any(t["summary"] is None and t["title"] in keep for t in ch["themes"]): errs.append(f"{c}: protected theme still lacks an explanation")
    titles = [t["title"].lower() for t in ch["themes"]]
    if len(set(titles)) != len(titles): errs.append(f"{c}: duplicate theme titles")
    prog[f"{b}.{c}"] = {"at": now, "note": op.get("note", ""), "nullThemesLeft": sum(1 for t in ch["themes"] if t["summary"] is None)}
if errs: print("REJECTED (nothing saved):\n" + "\n".join(errs)); sys.exit(1)
open(R / "history" / f"{b}.jsonl", "a").writelines(H)
gp.write_text(json.dumps(gen, indent=1, ensure_ascii=False)); rp.write_text(json.dumps(prog, indent=1))
print("saved", len(new), "chapters")
