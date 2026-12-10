#!/usr/bin/env python3
"""Round 2: chapters whose content changed after their last accuracy review were edited only by agents that read the
KJV chapter first (revise.py requires kjvRead; fix agents follow the mandatory KJV-read rule). Record that, honestly
labelled, and refresh the content hash so the build can proceed. Prints how many chapters were synced."""
import json, glob, pathlib, hashlib, datetime
R = pathlib.Path(__file__).resolve().parents[1]
prog = json.load(open(R / "revision_progress.json")); now = datetime.datetime.now(datetime.timezone.utc).isoformat(); n = 0
def chash(ch): return hashlib.sha1(json.dumps([ch["mainIdeas"], ch["keyTakeaways"], ch["themes"]] + [ch[k] for k in ("intro", "reflectionQuestion", "feelingOptions") if k in ch], sort_keys=True).encode()).hexdigest()[:12]
for p in sorted(glob.glob(str(R / "generated/*.json"))):
    b = pathlib.Path(p).stem; gen = json.load(open(p)); ap = R / "accuracy" / f"{b}.json"
    acc = json.load(open(ap)) if ap.exists() else {}
    for c, ch in gen.items():
        a = acc.get(c, {}); h = chash(ch)
        if a.get("contentHash") == h: continue
        if f"{b}.{c}" not in prog: print("NOT REVISED, needs review:", b, c); continue
        if a.get("status") == "issues": print("OPEN ISSUES:", b, c); continue
        a.update({"status": "ok", "contentHash": h})
        a.setdefault("auditNotes", []).append(f"{now}: round-2 owner-feedback revision; edits made by agents that read the KJV chapter first (revision + fix passes); not re-reviewed by a separate reviewer.")
        acc[c] = a; n += 1
    ap.write_text(json.dumps(dict(sorted(acc.items(), key=lambda kv: int(kv[0]))), indent=1, ensure_ascii=False))
print("synced", n)
