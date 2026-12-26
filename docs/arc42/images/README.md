# Overview picture

`architecture.de.svg` and `architecture.en.svg` are generated from the `.json` file next to them with
[Archify](https://github.com/tt-a1i/archify) 3.4. Do not edit the SVG files.

## Checking the picture

After larger changes to the app, compare it with section 5: new, removed or renamed building blocks, new
connections, new external services. Small changes inside a building block do not matter.

## Making it again

1. Change `architecture.de.json` and `architecture.en.json` alike. Each building block names its source
   lines.
2. Set `meta.repository.revision` in both files to the current commit and correct the source lines.
3. Run Archify from the root of this repository, for each language (`de`, `en`). `<archify>` is the folder of
   the skill, for example `~/.claude/skills/archify`. Chrome is needed. The first command also checks that the
   source lines exist.

```bash
node <archify>/bin/archify.mjs finalize architecture docs/arc42/images/architecture.de.json build/architecture.de.html --repo-root . --quality showcase
```

```bash
rm docs/arc42/images/architecture.de.svg
```

```bash
node <archify>/bin/export-svg.mjs build/architecture.de.html docs/arc42/images/architecture.de.svg auto
```

Or ask Claude Code: "Update the overview picture as in docs/arc42/images/README.md."
