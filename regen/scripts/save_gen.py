#!/usr/bin/env python3
"""Save generated chapters. Usage: python3 regen/scripts/save_gen.py <OSIS> < chapters.json
stdin: {"<chapter number>": {"mainIdeas":[{"text","refs"}], "keyTakeaways":[{"text","refs"}],
        "themes":[{"title","summary"(str|null),"refs"}], "genre": str, "notes": str}}
Validates against regen/specs/<OSIS>.json (counts, null pattern) and merges into regen/generated/<OSIS>.json."""
import json, sys, pathlib, re
R = pathlib.Path(__file__).resolve().parents[1]
b = sys.argv[1]
import fcntl; _lock = open(R / "generated" / ".lock", "w"); fcntl.flock(_lock, fcntl.LOCK_EX)
spec = json.load(open(R / "specs" / f"{b}.json"))
new = json.load(sys.stdin)
out_p = R / "generated" / f"{b}.json"
out = json.load(open(out_p)) if out_p.exists() else {}
errs = []
def wc(s): return len(re.findall(r"\S+", s))
for c, ch in new.items():
    s = spec.get(str(c))
    if not s: errs.append(f"{c}: not in spec"); continue
    for f in ("mainIdeas", "keyTakeaways", "themes"):
        if not isinstance(ch.get(f), list): errs.append(f"{c}: {f} missing")
    if errs: continue
    if len(ch["mainIdeas"]) != s["mainIdeas"]: errs.append(f"{c}: mainIdeas need {s['mainIdeas']}")
    if len(ch["keyTakeaways"]) != s["keyTakeaways"]: errs.append(f"{c}: keyTakeaways need {s['keyTakeaways']}")
    if len(ch["themes"]) != len(s["themeSummary"]): errs.append(f"{c}: themes need {len(s['themeSummary'])}")
    for f in ("mainIdeas", "keyTakeaways"):
        for it in ch[f]:
            if not it.get("text", "").strip() or not str(it.get("refs", "")).strip(): errs.append(f"{c}: {f} item missing text/refs")
    for i, t in enumerate(ch["themes"]):
        want_null = i < len(s["themeSummary"]) and s["themeSummary"][i] == "null"
        if not t.get("title", "").strip() or wc(t["title"]) > 3: errs.append(f"{c}: theme {i+1} title bad")
        if want_null and t.get("summary") is not None: errs.append(f"{c}: theme {i+1} summary must be null")
        if not want_null and not (t.get("summary") or "").strip(): errs.append(f"{c}: theme {i+1} summary required")
    if s.get("newEntry"):
        it = ch.get("intro", ""); rq = ch.get("reflectionQuestion", ""); fo = ch.get("feelingOptions")
        if not isinstance(it, str) or not 10 <= wc(it) <= 32: errs.append(f"{c}: intro must be one sentence of ~14-26 words")
        if not isinstance(rq, str) or not rq.strip().endswith("?") or not 6 <= wc(rq) <= 26: errs.append(f"{c}: reflectionQuestion must be one question of ~8-20 words")
        if not (isinstance(fo, list) and len(fo) == 4 and len(set(fo)) == 4 and all(isinstance(x, str) and re.fullmatch(r"[A-Z][a-z]+", x) for x in fo)):
            errs.append(f"{c}: feelingOptions must be 4 distinct single capitalized words")
    titles = [t["title"].lower() for t in ch["themes"]]
    if len(set(titles)) != len(titles): errs.append(f"{c}: duplicate theme titles")
if errs:
    print("REJECTED:\n" + "\n".join(errs)); sys.exit(1)
out.update({str(k): v for k, v in new.items()})
out = dict(sorted(out.items(), key=lambda kv: int(kv[0])))
out_p.write_text(json.dumps(out, indent=1, ensure_ascii=False))
print(f"saved {len(new)} chapters; {b} now has {len(out)}/{len(spec)}")
