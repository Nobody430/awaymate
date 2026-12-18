#!/usr/bin/env python3
"""Refresh the TestFlight invitation and localized attributes with python3 l10n/apply.py from site/."""
import html
from html.parser import HTMLParser
import json
from pathlib import Path
import re
import sys

INVITATION = "https://testflight.apple.com/join/daXXhRkg"
page = Path("public/index.html")
src = page.read_text(encoding="utf-8")
tr = {lang: json.loads(Path(f"l10n/{lang}.json").read_text(encoding="utf-8")) for lang in ("fr", "it", "es")}


class Localize(HTMLParser):
    def __init__(self):
        super().__init__()
        self.changes = []
        self.missing = []
        self.lines = src.splitlines(keepends=True)

    def handle_starttag(self, tag, attrs):
        values = dict(attrs)
        if "data-de" not in values:
            return
        german = values["data-de"]
        if not german or not (values.get("data-en") or "").strip():
            self.missing.append(("de/en", german))
            return
        original = self.get_starttag_text()
        out = re.sub(r"""\s+data-(?:fr|it|es)=(?:"[^"]*"|'[^']*')""", "", original[:-1])
        if tag == "a" and "testflight" in values.get("class", "").split():
            out = re.sub(r' href="[^"]*"', f' href="{INVITATION}"', out)
        for lang, translations in tr.items():
            text = translations.get(german)
            if not text:
                self.missing.append((lang, german))
                continue
            out += f' data-{lang}="{html.escape(text, quote=True)}"'
        line, column = self.getpos()
        start = sum(map(len, self.lines[:line - 1])) + column
        self.changes.append((start, len(original), out + ">"))


parser = Localize()
parser.feed(src)
parser.close()
if parser.missing:
    for lang, german in parser.missing:
        print(f"MISSING {lang}: {str(german)[:70]}")
    sys.exit(1)
for start, size, replacement in reversed(parser.changes):
    src = src[:start] + replacement + src[start + size:]
page.write_text(src, encoding="utf-8")
print("texts:", len(parser.changes), "- every one in de, en, fr, it, es")
