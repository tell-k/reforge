# About this repository

A provisioning tool for macOS, built on a Homebrew Brewfile and chezmoi. It keeps the setup of a Mac in this repository and builds it on any Mac. Moving to a new Mac is one use of it; rebuilding a Mac and keeping several Macs the same are others.
`README.md` explains the whole thing.

## How to do the work

When asked for one of the following, read the file and follow its steps.

| Request | File to read |
|---|---|
| Set up reforge for the first time ("set up reforge") | `.agents/skills/reforge-setup/SKILL.md` |
| Inspect this Mac and update the repository | `.agents/skills/reforge-capture/SKILL.md` |
| Apply the repository to a new Mac | `.agents/skills/reforge-apply/SKILL.md` |
| Check for differences between the Mac and the repository | `.agents/skills/reforge-check/SKILL.md` |
| Show the state of the setup as an HTML page | `.agents/skills/reforge-report/SKILL.md` |

The optional nightly job is managed with `./scripts/nightly.sh` (`enable HH:MM`, `disable`, `status`). Never turn it on without asking the user.

## Layout

- `scripts/`: the tools (`capture.sh`, `bootstrap.sh`, `verify.sh`, `unmanaged.sh`, `report.sh`, `nightly.sh`). Run them from anywhere; they work on the repository they are in. `scripts/report.lang/` holds the text of the report page, one file per language.
- `home/`: the chezmoi source (`.chezmoiroot` points here). Captured dotfiles and the `run_onchange_` scripts live here.
- `docs/img/`: the images in the READMEs. Don't edit the SVG files; change the script next to each one (`architecture.py`, `hero.py`) and run it.
- Top level: `Brewfile`, `ghq.dump`, `CAPTURE.md` (written by capture), `dotfiles.list`, `nightly.conf`.

## Rules

- Never put secrets (tokens, keys, passwords) in the repository, and never print their values in the conversation.
- Never commit or push the captured files (`Brewfile`, `ghq.dump`, `CAPTURE.md`, dotfiles) to a public repository. A fork of a public repository is public.
- Commit and push only when asked.
- Don't run commands that need sudo. Give them to the user to run.
- Shell scripts must work with the bash 3.2 that ships with macOS.
- Reply in the language the user writes in.
