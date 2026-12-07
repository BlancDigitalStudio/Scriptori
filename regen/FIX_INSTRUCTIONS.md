# Regenerating flagged items (Phase 3 corrective action)

Some generated items were flagged by the similarity screen (they came too close to wording found in a
modern Bible translation, a third-party study page, or the old study guide). Regenerate each flagged slot
INDEPENDENTLY from the KJV. Follow every rule in regen/INSTRUCTIONS.md (read it first), plus:

- Task file: `regen/fix_tasks/<OSIS>.json` lists per chapter the slots to `replace` (field, index, refs)
  and the items to `keep`. Do NOT open regen/generated/, regen/screening/, regen/history/, study_guide/,
  or any other translation. You never see the flagged wording, by design.
- Read the KJV chapter: `python3 regen/scripts/kjv.py <OSIS> <ch>`.
- Write a new item for each slot covering the passage in `refs` (you may adjust refs), distinct from the
  `keep` items. For a `themes` slot give a new `title` (1-2 words, a concept, not duplicating kept titles;
  it may be the same concept if it is clearly the right one) and a `summary` sentence.
- Flags usually arise from re-translating a verse. So do NOT restate the verse's words in modern form.
  Explain the point, its significance or its consequence in your own explanatory phrasing; describe
  rather than paraphrase ("Paul reminds readers that..." / "The point is that...", varied). Avoid stock
  phrases familiar from modern Bibles and devotionals. Keep key nouns of the verse in theme summaries.
- Save: `python3 regen/scripts/replace_items.py <OSIS> <<'JSON'
{"3": [{"field": "keyTakeaways", "index": 2, "text": "...", "refs": "19-20"},
       {"field": "themes", "index": 1, "title": "Assurance", "summary": "...", "refs": "20"}]}
JSON`
- MANDATORY: read the KJV text of every chapter before writing its items. Print ONE chapter per call; if a
  long chapter is truncated, read it in parts, e.g. `python3 regen/scripts/kjv.py PSA 119 | sed -n 1,90p`.
  Never write from memory. If you cannot read the KJV text, stop and report it instead of writing items.
