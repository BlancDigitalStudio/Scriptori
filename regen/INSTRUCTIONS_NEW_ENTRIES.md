# Extra fields for NEW chapter entries (Genesis, Exodus, Leviticus)

These chapters have no existing study-guide entry, so besides mainIdeas, keyTakeaways and themes you also
write three more fields per chapter. All rules in regen/INSTRUCTIONS.md apply (KJV only, original modern
wording, no modern-translation phrasing, no quotations, accurate, non-denominational, compassionate).

- `intro` (string): ONE sentence, about 14-26 words, that sets up the chapter for a newcomer — who/what
  happens and why it matters. Not a duplicate of any main idea. No verse quotation.
- `reflectionQuestion` (string): ONE gentle, open personal question (about 8-20 words) that grows out of
  this chapter's message and invites honest reflection or prayer. Don't presume the reader's situation,
  faith level or sin; no yes/no question; no guilt-tripping.
- `feelingOptions` (list of exactly 4 strings): four different single-word emotions (capitalized adjectives
  such as Reflective, Hopeful, Uneasy, Grateful, Humbled, Awed, Grieving, Curious, Reassured, Convicted,
  Challenged, Weary, Comforted, Sobered) that a reader might honestly feel after this chapter. Include a
  realistic mix; for heavy chapters include at least one difficult feeling.

Save them in the same JSON object as the other fields, e.g.
{"1": {"genre": "...", "notes": "", "intro": "...", "reflectionQuestion": "...?",
       "feelingOptions": ["Awed", "Curious", "Grateful", "Reflective"],
       "mainIdeas": [...], "keyTakeaways": [...], "themes": [...]}}
For these books the spec requires every theme to have a `summary` sentence (no nulls).
