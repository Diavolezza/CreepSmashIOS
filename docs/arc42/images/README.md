# Overview picture and animation

The overview picture in section 5.4 (`architecture.de.svg`, `architecture.en.svg`) and its interactive pages
([German](https://diavolezza.github.io/creepsmash/architektur.html),
[English](https://diavolezza.github.io/creepsmash/architecture.html)) are generated from the `.json` files here with
[Archify](https://github.com/tt-a1i/archify) 3.4. Do not edit the SVG files or the pages.

The animation of the online game in section 6 ([German](https://diavolezza.github.io/creepsmash/online-spiel.html),
[English](https://diavolezza.github.io/creepsmash/online-game.html)) is generated from `online-game.de.json` and
`online-game.en.json`. The page can export it as a video.

## Checking the picture and the animation

After larger changes to the app, compare the picture with sections 5.1 to 5.3: new, removed or renamed building blocks, new
connections, new external services. Small changes inside a building block do not affect the picture.

After changes to lockstep or the host handover, compare the animation with sections 6.3 and 6.5.

## Generating them again

1. Change the German and the English `.json` file alike. In the overview picture each building block names
   its source lines.
2. Set `meta.repository.revision` in both `architecture` files to the current commit and correct the source lines.
3. Run the script. It needs Archify in `~/.claude/skills/archify` (or its folder in `ARCHIFY`) and Chrome. It
   checks that the source lines exist, writes both SVG files here and the interactive pages to
   `build/architecture/`.

```bash
docs/arc42/images/make.sh
```

4. Copy `architektur.html`, `architecture.html`, `online-spiel.html` and `online-game.html` from
   `build/architecture/` to `creepsmash/` in the repository
   [Diavolezza.github.io](https://github.com/Diavolezza/Diavolezza.github.io), commit and push.
   The docs link to these pages.

Or ask Claude Code: "Update the overview picture and the animation as in docs/arc42/images/README.md."
