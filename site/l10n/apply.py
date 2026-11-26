#!/usr/bin/env python3
"""Writes the French, Italian and Spanish texts into public/index.html.

The page carries German and English in data-de / data-en. This script adds data-fr, data-it and data-es from
l10n/<lang>.json (German text -> translation). Run it from the site folder after changing a text:
    python3 l10n/apply.py
It fails when a text has no translation, so nothing is published half translated."""
import html, json, re, sys

page = "public/index.html"
src = open(page, encoding="utf-8").read()
tr = {lang: json.load(open(f"l10n/{lang}.json", encoding="utf-8")) for lang in ("fr", "it", "es")}
src = re.sub(r'\s+data-(?:fr|it|es)="[^"]*"', "", src)          # start from a clean page
missing = []

def add(match):
    german = html.unescape(match.group(1))
    out = match.group(0)
    for lang in ("fr", "it", "es"):
        text = tr[lang].get(german)
        if not text:
            missing.append((lang, german))
            continue
        out += f' data-{lang}="{html.escape(text, quote=True)}"'
    return out

src = re.sub(r'data-de="([^"]*)"\s+data-en="[^"]*"', add, src)
if missing:
    for lang, german in missing:
        print(f"MISSING {lang}: {german[:70]}")
    sys.exit(1)
open(page, "w", encoding="utf-8").write(src)
print("texts:", len(re.findall(r"data-de=", src)), "- every one in de, en, fr, it, es")
