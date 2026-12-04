#!/usr/bin/env python3
"""Extracts the bundled Bible text from the public-domain eBible.org PDFs.

Usage:
    python3 scripts/build_bible_from_pdf.py [--only kjv web ...]

Requires PyMuPDF (`pip install pymupdf`). Reads bible_versions/public_domain/<version>.pdf and writes

    ScriptoriKit/Sources/ScriptoriKit/Resources/Bible/<VERSION>/<OSIS>.json
        {"id", "name", "chapters": [[verse text, ...], ...]}

The PDFs are typeset by Haiola/XeLaTeX, so the layout is regular enough to parse by font:

    8pt            running header ("Genesis 19:13", page number)
    17.9pt bold    chapter numeral (or book title)
    9pt regular    verse number
    12pt           verse text (italic = words supplied by the translators)
    superscript    footnote call marker
    other 9pt      footnote body

Footnote markers, footnotes, pilcrows, headings and Psalm superscriptions are dropped; everything
else is kept word-for-word. Run with --report to print structural checks only.
"""

import argparse
import collections
import json
import pathlib
import re
import sys

import pymupdf

ROOT = pathlib.Path(__file__).resolve().parent.parent
PDF_DIR = ROOT / "bible_versions" / "public_domain"
RESOURCES = ROOT / "ScriptoriKit" / "Sources" / "ScriptoriKit" / "Resources"

VERSIONS = {
    "kjv": "KJV",
    "asv_1901": "ASV",
    "web": "WEB",
    "ylt": "YLT",
}

BOOKS = json.load(open(RESOURCES / "Books.json"))["books"]
ORDER = [b["id"] for b in BOOKS]
NAMES = {b["id"]: b["name"] for b in BOOKS}
LOOKUP = {b["name"].lower(): b["id"] for b in BOOKS}
LOOKUP.update({"psalm": "PSA", "song of songs": "SNG", "canticles": "SNG", "revelation of john": "REV"})

VERSE_NUMBER = re.compile(r"^\d+(?:[-–]\d+)?$")
HEADER = re.compile(r"^(.*?)\s+\d+(?::\d+)?$")
REFERENCE = re.compile(r"\d+:\d+")


def is_verse_number(span):
    return (
        abs(span["size"] - 9.0) < 0.2
        and span["font"].startswith("NotoSerif-Regular")
        and not span["flags"] & 1
        and VERSE_NUMBER.match(span["text"].strip()) is not None
    )


def classify(line):
    """Returns 'header', 'chapter', 'booktitle', 'footnote', 'hebrew' or 'text'."""
    spans = line["spans"]
    if all(abs(s["size"] - 8.0) < 0.2 for s in spans):
        return "header"
    if any(abs(s["size"] - 17.9) < 0.2 for s in spans):
        text = "".join(s["text"] for s in spans).strip()
        return "chapter" if text.isdigit() else "booktitle"
    if any(s["font"].startswith("EzraSIL") and abs(s["size"] - 12.0) < 0.2 for s in spans):
        return "hebrew"
    if any(s["font"].endswith("ExtraBold") and abs(s["size"] - 9.0) < 0.2 and REFERENCE.search(s["text"]) for s in spans):
        return "footnote"
    if all(abs(s["size"] - 9.0) < 0.2 for s in spans) and not is_verse_number(spans[0]):
        return "footnote"
    if any(s["font"].endswith("ExtraBold") for s in spans):
        # Bold 12pt headings (e.g. "Commonly Called ...") never contain verse text.
        return "booktitle"
    return "text"


class Parser:
    def __init__(self):
        self.book = None  # OSIS
        self.chapter = 0
        self.verse = 0
        self.fresh = False  # a chapter numeral was just seen
        self.verses = collections.defaultdict(lambda: collections.defaultdict(dict))  # book -> chapter -> verse -> [lines]
        self.titles = collections.defaultdict(lambda: collections.defaultdict(list))  # book -> chapter -> [lines]
        self.numbers = collections.defaultdict(list)  # (book, chapter) -> verse numbers as seen
        self.unknown_headers = set()
        self.anomalies = []
        self.italic_only = collections.defaultdict(list)  # (book, chapter, verse) -> per-line flags

    def set_book(self, osis):
        self.book = osis
        self.chapter = 0
        self.verse = 0
        self.fresh = False

    def start_chapter(self, number):
        self.chapter = number
        self.verse = 0
        self.fresh = True

    def start_verse(self, token):
        number = int(re.split(r"[-–]", token.strip())[0])
        if number == 1 and not self.fresh:
            self.chapter += 1
        self.fresh = False
        if self.chapter == 0:
            self.chapter = 1
        expected = self.verse + 1
        if number != expected and number != 1:
            self.anomalies.append((self.book, self.chapter, self.verse, number))
        self.verse = number
        self.numbers[(self.book, self.chapter)].append(token.strip())
        self.verses[self.book][self.chapter].setdefault(number, [])

    def add_text(self, text, italic=False):
        if not text.strip():
            return
        if self.book is None:
            return
        if self.verse == 0:
            self.titles[self.book][self.chapter].append(text)
        else:
            self.verses[self.book][self.chapter][self.verse].append(text)
            self.italic_only[(self.book, self.chapter, self.verse)].append(italic)

    def feed_page(self, page):
        lines = [l for b in page.get_text("dict")["blocks"] for l in b.get("lines", [])]
        header_checked = False
        for line in lines:
            kind = classify(line)
            if kind == "header":
                if not header_checked:
                    header_checked = True
                    text = line["spans"][0]["text"].strip()
                    m = HEADER.match(text)
                    if not m:
                        # Front matter, glossaries and other back matter have no chapter:verse header.
                        self.set_book(None)
                    else:
                        name = m.group(1).lower()
                        osis = LOOKUP.get(name)
                        if osis is None:
                            # Deuterocanon (WEB) and other books outside the 66-book canon.
                            self.unknown_headers.add(m.group(1))
                            self.set_book(None)
                        elif osis != self.book:
                            self.set_book(osis)
                continue
            if self.book is None:
                continue
            if kind == "chapter":
                self.start_chapter(int("".join(s["text"] for s in line["spans"]).strip()))
                continue
            if kind in ("footnote", "hebrew"):
                continue
            if kind == "booktitle":
                continue
            pieces = []
            # Footnote calls are superscript; they sometimes carry the surrounding space, so keep that.
            spans = []
            for sp in line["spans"]:
                if sp["flags"] & 1:
                    if any(ch.isspace() for ch in sp["text"]):
                        spans.append(dict(sp, text=" "))
                else:
                    spans.append(sp)
            italic = (
                not any(is_verse_number(sp) for sp in spans)
                and all("Italic" in sp["font"] for sp in spans if sp["text"].strip())
            )
            for span in spans:
                if is_verse_number(span):
                    self.add_text("".join(pieces))
                    pieces = []
                    self.start_verse(span["text"])
                    continue
                pieces.append(span["text"])
            self.add_text("".join(pieces), italic=italic)


def clean_join(lines):
    out = ""
    for raw in lines:
        text = re.sub(r"([“‘’”])\xa0(?=[“‘’”])", r"\1", raw)
        text = text.replace("\xa0", " ").replace("¶", "")
        text = re.sub(r"[*†‡§]+", "", text)  # footnote call markers
        text = re.sub(r"\s+", " ", text)
        if not text.strip():
            continue
        if not out:
            out = text.strip()
            continue
        if out.endswith(("-", "—", "‑")):
            out += text.strip()
        else:
            out += " " + text.strip()
    out = re.sub(r"\s+", " ", out).strip()
    # Nested quote marks are typeset with a space between them; drop it.
    out = re.sub(r"([’”])\s+(?=[’”])", r"\1", out)
    out = re.sub(r"([“‘])\s+(?=[“‘])", r"\1", out)
    return out


def parse(pdf_path):
    doc = pymupdf.open(pdf_path)
    parser = Parser()
    for page in doc:
        parser.feed_page(page)
    return parser


def assemble(parser):
    books = {}
    for osis in ORDER:
        chapters = parser.verses.get(osis, {})
        result = []
        last_chapter = max(chapters) if chapters else None
        for number in sorted(chapters):
            verses = chapters[number]
            joined = {}
            for n in sorted(verses):
                lines = list(verses[n])
                if number == last_chapter and n == max(verses):
                    # Epistle subscriptions ("Written to the Hebrews from Italy...") trail the final
                    # verse as separate italic lines; they are not part of the verse.
                    flags = parser.italic_only[(osis, number, n)]
                    while lines and flags and flags[-1] and len(lines) > 1:
                        print(f"   dropped trailing italic line from {osis} {number}:{n}: {lines[-1].strip()[:70]}", file=sys.stderr)
                        lines.pop()
                        flags.pop()
                joined[n] = clean_join(lines)
            result.append(joined)
        books[osis] = result
    return books


def main():
    argp = argparse.ArgumentParser()
    argp.add_argument("--only", nargs="*", choices=VERSIONS.keys())
    argp.add_argument("--report", action="store_true")
    args = argp.parse_args()
    for key in args.only or VERSIONS:
        label = VERSIONS[key]
        parser = parse(PDF_DIR / f"{key}.pdf")
        books = assemble(parser)
        print(f"== {label}: unknown headers {sorted(parser.unknown_headers)}; anomalies {len(parser.anomalies)}", file=sys.stderr)
        for a in parser.anomalies[:15]:
            print("   anomaly", a, file=sys.stderr)
        out_dir = RESOURCES / "Bible" / label
        total = 0
        for osis, chapters in books.items():
            expected = next(b["chapterCount"] for b in BOOKS if b["id"] == osis)
            if len(chapters) != expected:
                print(f"   {osis}: {len(chapters)} chapters, expected {expected}", file=sys.stderr)
            payload = []
            for ch_index, verses in enumerate(chapters, start=1):
                numbers = sorted(verses)
                if numbers != list(range(1, len(numbers) + 1)):
                    print(f"   {osis} {ch_index}: non-contiguous verses {numbers[:5]}...{numbers[-3:]}", file=sys.stderr)
                payload.append([verses[n] for n in numbers])
                total += len(numbers)
            if not args.report:
                out_dir.mkdir(parents=True, exist_ok=True)
                with open(out_dir / f"{osis}.json", "w", encoding="utf-8") as f:
                    json.dump({"id": osis, "name": NAMES[osis], "chapters": payload}, f, ensure_ascii=False, separators=(",", ":"))
        print(f"   {label}: {total} verses", file=sys.stderr)


if __name__ == "__main__":
    main()
