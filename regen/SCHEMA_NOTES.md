# Schema observations (not changed)

- `keyTakeaways` is a list of plain strings in every chapter (no title/sentence objects), so no titles were generated for takeaways.
- `themes` is a list of single-key objects `{"Title": "summary" | null}`. 202 themes across the files have a `null` summary in the original data; this pattern was preserved exactly (new title, summary stays `null`).
- `mainIdeas` always has 3 items; `themes` always 3; `keyTakeaways` has 3, 4 or 5.
- Genesis, Exodus and Leviticus are absent from every study_guide JSON file (the zip also contains Everyday Scripture pages for them but no JSON).
- `scripts/build_guides.py` derives app resources from these files; it was not run (outside scope).
