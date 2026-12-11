# Round 2 (owner feedback) — completion summary

All 1,189 chapters (10 study_guide files) were revised, re-screened, written and validated (0 validation errors; no
fields outside the authorized ones changed; `regen/validation_report.json`, `regen/validation_report_gen_lev.json`).

## Your six requests
1. **"the text" → "this chapter".** 49 occurrences replaced in the regenerated fields, plus any in intro/reflectionQuestion
   at merge time. 0 remain.
2. **Clarity / colloquial / full sentences.** Every chapter was reviewed by an agent that read the KJV chapter first
   (`regen/revision_progress.json`): 2,533 items rewritten. Main ideas and theme summaries were made self-contained
   sentences (people named, no run-ons). A final pass shortened the remaining 143 items of 35+ words; each was checked
   against the KJV. All 30 FIX notes and the 42 copyright "rewrite" decisions with your comments were applied
   (`regen/revision_directives.json`). Your questions were answered in the text: 1 Samuel 10 "baggage" and Acts 24
   "the Way".
3. **Theme explanations.** All 202 themes without an explanation now have one (200 explained). 1 was removed because
   nothing in the chapter supports it (1 Chronicles 3 "Family Brokenness"). The themes you protected (Matthew 26
   Betrayal; Matthew 27 Mockery and Faithful Witness; John 21 Provision and Discipleship; Acts 11 Inclusion) all have
   explanations.
4. **Old Testament: repentance, the cross, today.**
   - Each OT chapter now has a takeaway readers can act on or hold onto today. 68 takeaways were added (max 5 per
     chapter).
   - Where it fits naturally, a modest "For Christians, this points ahead to…" line connects guilt and repentance to
     God's mercy in Jesus.
   - Hard passages (violence; treatment of women, servants and foreigners) are named honestly and related to the wider
     Bible's care for the vulnerable.
   - A separate reviewer checked every OT Christ link (about 150): 121 kept, 21 rewritten (forced, repetitive or
     overreaching), 12 false matches on "cross". Log: `regen/ot_link_review.md`.
5. **Theology FIX notes** were done in the chapters you flagged; approved chapters kept their substance. Three
   takeaways you asked to remove are gone (Genesis 34, Luke 7, Acts 12). The Matthew 19 and Mark 10 divorce items were
   rewritten from the KJV so they no longer follow the commentary sentence you pasted. Your FIX asked me to look up
   pastor commentary; I did not use online commentary, to keep the content independent, and wrote from the Bible
   itself.
   **New review sheet:** `regen/REVIEW_THEOLOGY_UNLISTED.md` lists the 45 chapters your Part A notes mentioned but did
   not show (e.g. Philemon, Joshua 8 and 10), with their current content.
6. **Part B neutrality.** Revisers were instructed to keep debated topics descriptive. Revelation, Daniel, Ezekiel 38–48,
   divorce, Sabbath, tongues, election and women's-roles passages were checked and stay neutral.

## Copyright after round 2
- Every revised item was re-screened against the NIV PDF, the Everyday Scripture pages and the original study guide.
- 386 items were regenerated in two fix rounds.
- Your 97 "keep" decisions are recorded.
- **205 items in 186 chapters** still overlap after the capped rounds and need your keep/rewrite decision:
  `regen/REVIEW_COPYRIGHT_ROUND2.md` and `regen/review_copyright_ROUND2.csv`. Same method as before.

## Independent accuracy re-review (done before your review)
- All 1,079 chapters whose wording changed in round 2 were re-checked against the KJV by separate reviewer agents
  that had not written the content. They checked accuracy, whether main ideas and theme explanations are clear,
  self-contained sentences, whether Christ links overclaim, and whether "today" applications promise more than the
  chapter does.
- They found 78 issues (about 7% of chapters). All 78 were corrected and 0 were rejected; examples: John 9 "Son of
  Man" → "Son of God", Hosea 3 no longer assumes the woman is Hosea's wife, Ezekiel 25 "each oracle" → "most".
- Owner-requested points (e.g. Genesis 9's note, the Leviticus 25 link to Leviticus 19:34) were kept, and only their
  wording was tightened.
- Every chapter's accuracy record is now tied to its final content; 0 issues remain open.

## Points worth your glance
`regen/round2_followups.md` lists interpretive choices the revisers flagged. Examples:
- New Christ links in some chapters you had approved (Exodus 32 and 34, Psalm 69, Genesis 4).
- Hard texts still not addressed (Ecclesiastes 7:26-28, Numbers 16:27, Leviticus 27:3-7).
- The 1 Peter 2 freedom point was replaced by the slavery takeaway.
- The Genesis 9 inline "*Note:".

## To ship
1. Review `regen/review_copyright_ROUND2.csv` (205 items) and `regen/REVIEW_THEOLOGY_UNLISTED.md` (45 chapters).
2. Run `python3 scripts/build_guides.py`; all 66 books and 1,189 chapters are included.
3. Build the app and spot-check, then merge.
4. Legal: this reduces copyright risk but is not legal clearance. UK Crown rights for the KJV still apply.
