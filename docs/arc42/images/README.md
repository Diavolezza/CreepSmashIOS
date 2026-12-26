# Overview picture

`architecture.de.svg` and `architecture.en.svg` and the interactive pages
([German](https://diavolezza.github.io/creepsmash/architektur.html),
[English](https://diavolezza.github.io/creepsmash/architecture.html)) are generated from the `.json` files here with
[Archify](https://github.com/tt-a1i/archify) 3.4. Do not edit the SVG files or the pages.

## Checking the picture

After larger changes to the app, compare it with section 5: new, removed or renamed building blocks, new
connections, new external services. Small changes inside a building block do not matter.

## Making it again

1. Change `architecture.de.json` and `architecture.en.json` alike. Each building block names its source
   lines.
2. Set `meta.repository.revision` in both files to the current commit and correct the source lines.
3. Run the script. It needs Archify in `~/.claude/skills/archify` (or its folder in `ARCHIFY`) and Chrome. It
   checks that the source lines exist, writes both SVG files here and the interactive pages to
   `build/architecture/`.

```bash
docs/arc42/images/make.sh
```

4. Copy `architektur.html` and `architecture.html` from `build/architecture/` to `creepsmash/` in the
   repository [Diavolezza.github.io](https://github.com/Diavolezza/Diavolezza.github.io), commit and push.
   The picture in the docs links to these pages.

Or ask Claude Code: "Update the overview picture as in docs/arc42/images/README.md."
