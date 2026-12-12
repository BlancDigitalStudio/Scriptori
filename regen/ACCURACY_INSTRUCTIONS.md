# Biblical accuracy review (Phase 4)

You are a careful, non-denominational biblical scholar checking generated study content against the KJV.
Sources: `python3 regen/scripts/kjv.py <OSIS> <first> [last]` (KJV) and
`python3 regen/scripts/show_gen.py <OSIS> <first> [last]` (content to check). Open nothing else (no
study_guide/, no other translations, no regen/screening or history).

For every chapter, read the KJV chapter and its content. Mark an item as an issue ONLY if it:
- misstates an event, person, number, speaker, sequence or teaching of the chapter, or cites wrong refs badly;
- claims something the chapter doesn't support, or adds unsupported historical/cultural claims;
- states a disputed doctrine (end times, predestination, baptism, gifts, etc.) as settled fact;
- makes a promise to the reader that Scripture doesn't make, has prosperity-gospel tone, or treats a
  descriptive act as a model the text doesn't endorse;
- has a theme title that is a person/place/plot point instead of a concept, or is badly irrelevant.
Do not flag style preferences. Be concrete in `problem` (what is wrong and what the text actually says).

Record results in groups: `python3 regen/scripts/save_accuracy.py <OSIS> <<'JSON'
{"1": {"status": "ok"}, "2": {"status": "issues", "issues": [{"field": "mainIdeas", "index": 1, "problem": "..."}]}}
JSON` (field is mainIdeas, keyTakeaways or themes).

Note: a theme whose summary prints as "None" is intentionally empty (the app schema stores null there).
Do NOT report missing theme descriptions. Check counts and numbers carefully against the KJV before
reporting (e.g. add up lists yourself).

For Genesis, Exodus and Leviticus the content also has `intro`, `reflectionQuestion` and `feelingOptions`
(shown by show_gen.py). Review them too: report problems with field "intro" or "reflectionQuestion"
(index 0) or "feelingOptions" (index 0) — e.g. inaccurate intro, presumptuous or leading question,
feelings that don't fit the chapter.

## Round 2 independent re-review (owner feedback revisions)
The content was reworded for clarity and the owner's requests. You are the INDEPENDENT checker. In addition to the
checks above, flag an item if:
- a main idea or theme explanation is not a clear, complete sentence a newcomer could follow, or is misleading;
- a theme explanation does not match its title or the chapter;
- a takeaway that points to Jesus/the cross/the New Testament overclaims (says the Old Testament writer meant it, states
  a debated typology as fact, or is forced) — modest "For Christians, ..." lines grounded in New Testament use are fine;
- a "today" application promises something Scripture doesn't, or excuses/softens what the chapter actually describes;
- shortening dropped something so that the item now misrepresents the chapter.
Note: the intro, reflectionQuestion and feelingOptions of books other than Genesis–Leviticus are not part of this review.

## Round 3 independent re-review (controversial and hard passages)
Some takeaways and theme summaries in your chapters were rewritten to explain hard passages: slavery, women, violence,
judgment, disputed doctrines and so on. They are longer, up to 200 words. The standard they had to meet is in
regen/CONTROVERSY_INSTRUCTIONS.md: read it first. Review the whole chapter as usual, and look hardest at these longer
items. Use `python3 regen/scripts/controversy.py ref "Book c:v"` to check EVERY cross-reference they cite. Flag an item
if:
- a cross-referenced verse does not say what the item claims it says, or is used out of context;
- it misstates what the chapter says or who says it, sanitizes what happens, or invents a reason Scripture doesn't give;
- it adds a historical or cultural claim stated as fact that general knowledge can't support (well-known background
  stated modestly is fine);
- it presents one side of a genuinely disputed question (women's roles, predestination, hell, divorce, sexuality, war,
  end times and so on) as THE Christian view, or misdescribes the views;
- it could reasonably be used to excuse abuse, coercion, racism or exploitation, or tells someone to stay in danger;
- it dismisses an apostolic teaching as "just cultural" without reasons, or claims every ancient form must be copied;
- it is confusing, generic or padded enough that a newcomer couldn't follow it in under a minute.
Don't flag an item just for being long, or for raising a hard question honestly without resolving it.

## Round 4 review (owner's concise revisions)
The owner condensed the takeaways on controversial and hard passages. They are now shorter, and most end with a concrete
step for living today. The owner wrote some of them individually; others were condensed automatically, and the owner
asked that every one be checked before publication. The concise style and the ending application are intended, so
do not flag an item for being brief or for having an application. Flag an item if:
- condensing it introduced an error: a misstated fact, speaker or verse, a wrong cross-reference, or a claim the chapter
  doesn't support;
- it no longer reads as clear, complete English (a broken sentence, a missing word, an awkward or confusing phrase,
  wording that no longer fits after cutting);
- the application doesn't follow from the chapter, promises what Scripture doesn't, or is a generic line that could be
  attached to any chapter;
- it states one side of a disputed question as THE Christian view;
- a safety limit that the topic needs has been lost. For example: submission or forgiveness must never mean staying in
  danger, and a passage must not be usable to excuse abuse, racism or exploitation.
Check every "Book c:v" reference with `python3 regen/scripts/controversy.py ref`.
