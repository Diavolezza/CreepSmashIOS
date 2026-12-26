#!/bin/bash
# Makes the overview picture (SVG, here), its interactive page and the animation of the online game (HTML,
# in build/) in both languages.
# Needs Archify 3.4 (ARCHIFY, default ~/.claude/skills/archify) and Chrome.
set -euo pipefail
cd "$(dirname "$0")/../../.."
archify="${ARCHIFY:-$HOME/.claude/skills/archify}"
images=docs/arc42/images
out=build/architecture
rm -rf "$out"          # Archify does not overwrite the reports of an earlier run
mkdir -p "$out"

# The legal notice of the website, like on its other pages: legal_notice <page> <end tag it goes before>
legal_notice() {
    python3 - "$1" "$2" <<'PY'
import sys
path, tag = sys.argv[1:]
page = open(path, encoding="utf-8").read()
head, end, tail = page.rpartition(tag)
assert end, "no " + tag
link = '<p style="text-align:center;font:13px system-ui"><a href="../impressum.html" style="color:#64748b">Impressum / legal notice</a></p>'
open(path, "w", encoding="utf-8").write(head + link + end + tail)
PY
}

for lang in de en; do
    page=architecture.html
    [ "$lang" = de ] && page=architektur.html

    # Interactive page. The check of the source lines is part of `finalize`.
    node "$archify/bin/archify.mjs" finalize architecture "$images/architecture.$lang.json" "$out/$page" \
        --repo-root . --quality showcase --out-dir "$out/review-$lang"

    legal_notice "$out/$page" "</body>"

    # Picture: without the explanations, which Archify would print below it as a numbered list.
    python3 - "$images/architecture.$lang.json" "$out/plain.$lang.json" <<'PY'
import json, sys
diagram = json.load(open(sys.argv[1]))
diagram.pop("cards", None)
diagram["meta"]["output"] = "plain.html"
for part in diagram["components"] + diagram["connections"]:
    part.pop("detail", None)
json.dump(diagram, open(sys.argv[2], "w"), ensure_ascii=False)
PY
    node "$archify/bin/archify.mjs" finalize architecture "$out/plain.$lang.json" "$out/plain.$lang.html" \
        --repo-root . --quality showcase --out-dir "$out/review-plain-$lang"
    rm -f "$out/architecture.$lang.svg"
    node "$archify/bin/export-svg.mjs" "$out/plain.$lang.html" "$out/architecture.$lang.svg" auto
    mv "$out/architecture.$lang.svg" "$images/"

    # Animation of the online game (section 6).
    page=online-game.html
    [ "$lang" = de ] && page=online-spiel.html
    node "$archify/bin/archify.mjs" story stage "$images/online-game.$lang.json" "$out/$page" --theme light
    legal_notice "$out/$page" "</main>"
done
echo "Pages: $out/{architektur,architecture,online-spiel,online-game}.html"
