# Round 3 report: controversial and emotionally hard passages

## What was asked
Review every theme and key takeaway in all 1,189 chapters for controversial, morally difficult or easily misused passages in both Testaments. Rework the ones that needed it to the owner's framework: context, honest tension, interpretation, a specific scriptural connection, and a reasoned application today, readable in under a minute. Modify only content that needed it.

## Numbers
- Chapters audited: 1189 of 1,189 (every chapter in all 66 books).
- Screening candidates (keyword screen of the KJV plus a hand-picked list): 470. Every candidate had its full KJV chapter read and an explicit decision recorded. Reviewers also scanned the themes and takeaways of every other chapter in their range, and read the KJV of 527 chapters in all.
- Chapters modified: 409 (the rest already met the standard).
- Items changed: 505 distinct themes and takeaways, of which 18 were theme summaries and 22 were newly added takeaways (where a chapter had none on its hard element and had room).
- Owner request: the Jonah 4 takeaway on Jonah wishing to die (with a crisis-line pointer) was removed.
- Only `themes` and `keyTakeaways` were changed by this review. Main ideas changed only where the independent accuracy check found an error. Validation: 1189 chapters, 0 errors, nothing changed outside the authorized fields.

## Topics addressed (chapters per topic; one chapter can cover several)
- Slavery and servitude: 61
- Women, gender and women's roles: 82
- Marriage, divorce and submission: 45
- Sexual violence and abuse: 46
- Sexual ethics and sexuality: 63
- War, conquest and destruction of populations: 116
- Ethnic, racial and national prejudice; foreigners: 84
- Collective and generational punishment: 59
- Divine judgment and hell: 183
- Authority, government and leaders: 31
- Family cost of discipleship: 15
- Wealth and poverty: 58
- Religious exclusivity: 22
- Church discipline: 8
- Predestination, election and hardening: 39
- Forgiveness after harm: 15
- Harsh laws and capital punishment: 23
- Imprecatory prayers and revenge: 28
- Disability, illness and purity: 22
- Suffering and God's hiddenness: 34
- Child sacrifice and violence against children: 29

## How the work was checked
1. **Writing:** 24 reviewer agents (plus a follow-up pass on Matthew 21 and Proverbs 21, 25, 27, 29) worked from the KJV only, using `regen/CONTROVERSY_INSTRUCTIONS.md`, which includes the owner's framework and examples. Every cited cross-reference was checked against the KJV by the save tool and the `ref` helper; references to non-existent verses were rejected automatically. Takeaways were capped at 200 words.
2. **Copyright screening:** every changed item was re-screened against the NIV, the Everyday Scripture pages and the old study guide. 95 items were flagged at first; three rewrite rounds (agents were not shown the matched text) cleared all but 2, which went to human review. Separately, the pipeline's attempt cap moved items in 25 chapters to human review (see below).
3. **Independent accuracy review:** all 409 changed chapters were re-read against the KJV by reviewers who had not written the content, with every cross-reference checked. They found 141 issues: softened accounts of what God or people do, inferences stated as fact, disputed views stated as settled, near-duplicate takeaways, a few miscounts and misattributed verses. 140 were corrected (1 complaint rejected with a reason: Acts 7:58 does place the witnesses' clothes at Saul's feet). Items reworded after that review were reviewed again. Open accuracy issues: 0.

## Needs your review
1. **Two passages flagged for scholarly or pastoral review** (see the top of `regen/CONTROVERSY_CHANGES.md`):
   - **Numbers 31:** the killing of the Midianite boys and women. The takeaway notes that God commands the war (vv1-2) but the order about the captives comes from Moses (vv15-18), and that the text is silent on what became of the girls.
   - **Nahum 3:** God speaking sexual-shaming imagery against Nineveh pictured as a woman (vv5-6).
2. **Copyright:** 43 items in 42 chapters still overlap a restricted source after the capped rewrite rounds: `regen/review_copyright_ROUND3.csv` (keep or rewrite, same as before; `REVIEW_COPYRIGHT_ROUND3.md` is the readable version). This includes items from this review, a few of your round-2 "rewrite" items whose new wording (some using the KJV phrasing you suggested) was flagged again, and 2 round-2 items whose text changed before your decision could apply (Matthew 19 theme 1, Numbers 15 takeaway 4).
3. **Optional:** `regen/CONTROVERSY_CHANGES.md` lists every changed item as it now reads.
4. **Round-2 copyright decisions (applied):** your 182 keeps were recorded (180 applied; 2 items had changed since the sheet and are back on the round-3 sheet), and your 23 rewrites were made following your comments, then re-screened and independently checked against the KJV (5 small accuracy fixes followed). For Jonah 2, your suggested wording came from Everyday Scripture, so the idea was written fresh around the KJV's "Salvation is of the LORD".
5. **Still pending:** your FIX notes in `regen/REVIEW_THEOLOGY_UNLISTED.md` have not been pushed to the branch. If you filled them in, push them and they will be applied.

## Limits
- The audit of non-candidate chapters relied on reviewers scanning their themes and takeaways; the KJV text was read for candidates and for any chapter edited, not for every chapter.
- Topic labels were written freely by reviewers; the counts above group them by keyword and are approximate.
- A few takeaways include modest historical background from general knowledge (for example, ancient household and slavery structures), labelled as background rather than as the text's own claim.
- This is not legal clearance, and similarity screening cannot prove the absence of infringement. The UK Crown rights on the KJV still need a lawyer's review before commercial release.
