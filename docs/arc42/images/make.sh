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

# Adds "Erzeugt mit Archify" / "Made with Archify" to a picture, an animation or a page. Pages also get the
# legal notice of the website, like its other pages.
finish() {
    python3 - "$1" "$2" <<'PY'
import re, sys
path, lang = sys.argv[1:]
credit = {"de": "Erzeugt mit Archify", "en": "Made with Archify"}[lang]
text = open(path, encoding="utf-8").read()

def insert(before, new, last=True):
    global text
    at = text.rfind(before) if last else text.find(before)
    assert at >= 0, "no " + before
    text = text[:at] + new + text[at:]

style = "text-align:center;font:13px system-ui;color:#64748b"
notice = '<a href="../impressum.html" style="color:inherit">Impressum / legal notice</a>'
archify = f'<a href="https://github.com/tt-a1i/archify" style="color:inherit">{credit}</a>'
captions = '<g data-story-layer="captions">'
if path.endswith(".svg"):
    width, height = re.search(r'viewBox="0 0 ([\d.]+) ([\d.]+)"', text).groups()
    insert("</svg>", f'<text x="{float(width) - 40:g}" y="{float(height) - 16:g}" class="t-muted" font-size="12" text-anchor="end">{credit}</text>')
elif captions in text:
    insert(captions, f'<text x="930" y="546" fill="var(--story-muted)" font-size="12" text-anchor="end">{credit}</text>', last=False)
    insert("</main>", f'<p style="{style}">{notice}</p>')
else:
    insert("</body>", f'<p style="{style}">{archify} · {notice}</p>')
open(path, "w", encoding="utf-8").write(text)
PY
}

for lang in de en; do
    page=architecture.html
    [ "$lang" = de ] && page=architektur.html

    # Interactive page. The check of the source lines is part of `finalize`.
    node "$archify/bin/archify.mjs" finalize architecture "$images/architecture.$lang.json" "$out/$page" \
        --repo-root . --quality showcase --out-dir "$out/review-$lang"

    finish "$out/$page" "$lang"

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
    finish "$out/architecture.$lang.svg" "$lang"
    mv "$out/architecture.$lang.svg" "$images/"

    # Animation of the online game (section 6).
    page=online-game.html
    [ "$lang" = de ] && page=online-spiel.html
    node "$archify/bin/archify.mjs" story stage "$images/online-game.$lang.json" "$out/$page" --theme light
    finish "$out/$page" "$lang"
done
echo "Pages: $out/{architektur,architecture,online-spiel,online-game}.html"
