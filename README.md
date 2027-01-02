# reforge

![reforge: a mold with the name and a figure, full of molten iron](docs/img/hero.svg)

English | [日本語](README.ja.md)

A provisioning tool for macOS. It keeps the setup of your Mac in a repository — what is installed, your config files, your repositories, and the steps to set things up — and builds that setup on any Mac. It inspects the Mac you use now, writes out a [Homebrew](https://brew.sh) Brewfile and a [chezmoi](https://www.chezmoi.io/) source directory, and applies them wherever you need them.

What people use it for:

- **Moving to a new Mac**: capture the old one, apply on the new one
- **Rebuilding**: get the same setup back after a clean install or a repair
- **Keeping several Macs the same**: a work Mac and a personal Mac, for example
- **Knowing what is on your Mac**: a reviewable record of the setup, and a check that reports drift

You don't need a dotfiles repository. If you don't have one, your config files are stored directly in this repository.

It is made to be driven by a coding agent (Claude Code, Codex CLI, GitHub Copilot CLI, Antigravity CLI, Kiro CLI): ask the agent to set it up, and the bundled skills do the rest. You can also run every step by hand.

## How it works

![How reforge works. The numbers show the order of the flow](docs/img/architecture.svg)

The numbers show the order of the flow.

| No. | Flow | What happens |
|---|---|---|
| 1 | You → AI agent | You ask the agent to "set up reforge". The `reforge-setup` skill starts |
| 2 | AI agent → capture | The agent runs `scripts/capture.sh`. By hand: `make capture` |
| 3 | The Mac → capture | capture inspects what Homebrew installed, the apps, the config files in `dotfiles.list` and your repositories |
| 4 | capture → your repository | It writes `Brewfile`, `home/`, `ghq.dump` and `CAPTURE.md`. After you review them, they are committed and pushed to your private repository |
| 5 | Your repository → the Mac to provision | You clone the repository on the Mac to provision |
| 6 | AI agent, or you → bootstrap | `scripts/bootstrap.sh` installs Homebrew and chezmoi and registers the repository as the chezmoi source |
| 7 | bootstrap → apply | `make apply` installs the software, places the config files and clones the repositories |
| 8 | apply → verify | `scripts/verify.sh` checks the Mac against the repository and reports what differs |

The dashed line is the optional nightly job: launchd runs the Homebrew upgrade and the same check every night. It is off by default.

The Mac you use now and the Mac to provision can be the same Mac, for example after a clean install.

## Requirements

- macOS
- Homebrew (`bootstrap.sh` installs it on the new Mac)
- A **private** repository of your own, created from this template with "Use this template"

The Brewfile and the repository list contain the names of the software you use and of your private repositories. Don't push them to a public repository.

> [!WARNING]
> Don't fork this repository to use it. A fork of a public repository is public, and so is anything you push to it. Create your copy with "Use this template" and make it private, as described below.

## Quick start with an AI agent

Create a private repository from this template, open your coding agent in it, and ask it to set up reforge.

```bash
gh repo create reforge-private --private --template tell-k/reforge --clone
cd reforge-private
claude        # or codex, copilot, and so on
```

```
> Set up reforge
```

The `reforge-setup` skill takes it from there. It checks that the repository is private, inspects the Mac, reviews the result with you, commits and pushes when you agree, and then proposes what to do next. On a new Mac, clone your private repository and ask the same thing: it applies your setup instead.

## Skills for AI agents

The scripts in this repository (`capture.sh` and the others, described under "Usage by hand") only do what can be done mechanically. Questions like "is this cask really the same app?", "which language version manager do I use?" or "how do I carry over my own background jobs?" need judgment, so the steps for them are provided as skills for coding agents.

| Skill | What it does | Example request |
|---|---|---|
| `reforge-setup` | First-time setup: makes the repository private, then captures (or applies, on a new Mac), and proposes next steps | "Set up reforge" |
| `reforge-capture` | Inspects the Mac and updates the repository. Also looks at what `capture.sh` doesn't, and writes the scripts you need | "Inspect this Mac and record its setup" |
| `reforge-apply` | Applies the repository on a new Mac and investigates failures | "Set up this Mac" |
| `reforge-check` | Reports the differences between the Mac and the repository. Changes nothing | "Check for drift" |
| `reforge-report` | Opens an HTML page that shows which checks pass and what differs. Changes nothing | "Show me the status" |

The skills live in `.agents/skills/`. They are written in English, and tell the agent to reply in the language you write in.

| Tool | Where it reads skills from |
|---|---|
| Codex CLI, GitHub Copilot CLI, Antigravity CLI, Kiro CLI | `.agents/skills/` |
| Claude Code | `.claude/skills/` (a symlink to `.agents/skills/`) |
| Tools without skill support | `AGENTS.md`, which points to the same steps |

## Usage by hand

If you use a coding agent, you don't need this section: the skills above do all of it. These are the same steps, done by hand.

### 0. Create your own repository

On GitHub, press **Use this template** → **Create a new repository** at the top of [this repository's page](https://github.com/tell-k/reforge), choose **Private**, and clone the repository you created.

```bash
git clone <URL of your private repository> ~/reforge
cd ~/reforge
```

Or do the same from the command line with the [GitHub CLI](https://cli.github.com/):

```bash
gh repo create reforge-private --private --template tell-k/reforge --clone
cd reforge-private
```

### 1. Capture the Mac you use now

This records the setup in the repository. Run it again whenever the Mac changes.

```bash
make capture
```

This writes the files below. It doesn't change the Mac, except that it runs `brew install chezmoi` when chezmoi is missing.

| File | Contents |
|---|---|
| `Brewfile` | The first time: everything installed with Homebrew (formulae, casks, App Store apps, VS Code extensions and so on). Apps you installed by hand that have a cask of the same name are appended as comments |
| `home/dot_*` etc. | The config files listed in `dotfiles.list` that exist on this Mac |
| `ghq.dump` | The first time: URLs of the repositories managed by [ghq](https://github.com/x-motemen/ghq), if you use it |
| `CAPTURE.md` | A summary of what was found: apps installed by hand, dotfiles that were skipped, and where lines that look like secrets are |

Read `CAPTURE.md`, check the result with `git diff`, then commit and push. You can run it as many times as you like.

Once the `Brewfile` and `ghq.dump` exist, they are yours: edit them, reorder them, add comments. Later captures keep them as they are and only report what differs.

- **Installed but not in the `Brewfile`**: appended at the end as comments. Remove the `#` from the lines you want to keep. Leave the others commented, and capture won't add them again.
- **In the `Brewfile` but not installed**: listed in `CAPTURE.md`. No line is removed.
- **Cloned but not in `ghq.dump`**: listed in `CAPTURE.md`. Add the ones you want on every Mac.

To throw away your edits and write both files again from the Mac, run `./scripts/capture.sh --reset`.

### 2. Apply on a Mac

Do this on the Mac you want to provision: a new Mac, a Mac after a clean install, or a second Mac you want to keep the same.

```bash
git clone <URL of your private repository> ~/reforge
cd ~/reforge
make bootstrap   # install Homebrew and chezmoi, and register this repository
make diff        # see what will change
make apply       # apply
make verify      # check that everything is in place
```

`make apply` runs in this order:

1. `brew bundle` installs what the Brewfile lists
2. Config files are placed in your home directory
3. `ghq import` clones your repositories

## What is not in the repository

`make verify` finds what is in the repository but not on the Mac. For the other direction:

```bash
make unmanaged
```

`scripts/unmanaged.sh` lists the packages, the apps and the settings (`~/.*`, `~/.config`, `~/Library/LaunchAgents`) that the repository doesn't hold. It reads names only, not the contents of files, and changes nothing. To stop a package or a cask from being listed, add its line to the `Brewfile`; a commented line is enough.

The nightly job runs it with `--record`: what is new since the last time is recorded in `~/.local/state/reforge/unmanaged.tsv` (kept per Mac, not in the repository) and shown in a macOS notification, once per item. The first run only records.

## Status report

```bash
make report
```

`scripts/report.sh` writes a one-off HTML page and opens it in the browser. The page shows whether `verify` passes, which of its checks fail and why (what is not installed, which config files differ, which repositories are not cloned), what is on the Mac but not in the repository, the state of the nightly job and the result of `chezmoi doctor`. It takes up to a minute and changes nothing.

The page is written to a temporary directory, not to the repository. It lists the names of your software and repositories, so don't publish it.

The page is in English. `./scripts/report.sh --lang ja` writes it in Japanese. When you ask an agent for the report, the `reforge-report` skill writes it in the language you are talking to the agent in. The text is in `scripts/report.lang/<code>.txt`; for a language that has no file yet, the agent copies `en.txt` and translates it.

## Nightly job (optional)

reforge can keep the Mac up to date and check it every night. It is off by default. `reforge-setup` asks whether you want it and at what time; you can also turn it on yourself.

```bash
./scripts/nightly.sh enable 04:00               # every night at 04:00: upgrade Homebrew packages, then check
./scripts/nightly.sh enable 04:00 --no-upgrade  # check only
./scripts/nightly.sh status
./scripts/nightly.sh disable
```

Each night the job runs `brew update`, `brew upgrade --formula` and `brew cleanup` (unless `--no-upgrade`), then `chezmoi doctor`, `./scripts/verify.sh` and `./scripts/unmanaged.sh --record`. The output goes to `~/Library/Logs/reforge-nightly.log`, and a macOS notification appears when a check fails or when something new is not in the repository. The Mac has to be awake at that time.

The settings are stored in `nightly.conf`. Commit it, and `make apply` registers the same job on every Mac you provision from the repository.

The job uses the `PATH` of the terminal in which it was registered. If the nightly check can't find a command that is installed (after you switch to another Node version with nvm, for example, or on a new Mac whose shell configuration was not loaded yet), run `./scripts/nightly.sh sync` in a new terminal.

## What is not carried over

`capture.sh` doesn't look at the following. Ask `reforge-capture`, or add a script by hand.

- Secrets: SSH keys, tokens, `.env` files and other credentials. Move them some other, safe way
- Data inside apps, and sign-in state
- Anything installed with a language version manager (mise, rbenv, nvm and so on)
- macOS settings (Dock, keyboard, Finder and so on)
- Your own background jobs in `~/Library/LaunchAgents`
- Apps in `/Applications` for which no cask was found (listed in `CAPTURE.md`)

## Customizing

### Capture more config files

Add paths relative to your home directory to `dotfiles.list`, then run `make capture` again.

### Add a step

The Brewfile covers what Homebrew installs, and the dotfiles cover config files. Everything else that has to *happen* on the new Mac is a script. Add one when you want the new Mac to:

- have the same language versions (mise, rbenv, nvm and so on)
- have the same globally installed commands (`npm -g`, `pipx`, `cargo install` and so on)
- have the same macOS settings (Dock, key repeat, Finder: `defaults write`)
- run the same background jobs (your own entries in `~/Library/LaunchAgents`)
- clone and apply your dotfiles repository
- have a service configured (nginx, dnsmasq and so on)

#### Ask the agent

Say what you want carried over. The `reforge-capture` skill reads the current state of this Mac, writes the script, and shows you what it will run.

```
> Carry over my Node and Ruby versions to the new Mac
> Make the new Mac have the same Dock and key repeat settings as this one
> Install the same global npm packages on the new Mac
> Register my launchd jobs on the new Mac as well
> Clone my dotfiles repository and run its setup on the new Mac
```

If you aren't sure what is worth carrying over, ask "what else should I carry over to the new Mac?" and the agent lists what it finds.

#### Write it by hand

Scripts are chezmoi `run_onchange_` scripts in the `home/` directory. `make apply` runs a script the first time, and again only when its contents have changed.

```
home/run_onchange_before_NN-<name>.sh.tmpl   runs before config files are placed
home/run_onchange_after_NN-<name>.sh.tmpl    runs after config files are placed
```

| Use | When the step | Examples |
|---|---|---|
| `before_` | installs something, or must be done before the config files arrive | install language versions, install global packages |
| `after_` | needs the config files to be in place | load a launchd job whose plist is in the repository, apply `defaults`, clone repositories that need your git config |

- `NN` sets the order within `before_` and within `after_`. `before_01` is `brew bundle`, so anything that needs a Homebrew package is `before_02` or later.
- Write the script so that running it twice gives the same result. It runs again whenever you edit it.
- To re-run a script when another file changes, embed that file's hash in a comment, as the existing scripts do.

```bash
{{ $root := dir .chezmoi.sourceDir -}}
# Brewfile hash: {{ include (joinPath $root "Brewfile") | sha256sum }}
```

`$root` is the top of the repository. Files in `home/` can be included by their name alone.

Check what will run with `make diff` before `make apply`.

## Files

```
README.md, README.ja.md, LICENSE, AGENTS.md, Makefile

Brewfile         what Homebrew installs                        written by the first capture, then yours to edit
ghq.dump         your repositories                             written by the first capture, then yours to edit
CAPTURE.md       summary of the last capture                   written by capture
dotfiles.list    the config files to capture                   edit this
nightly.conf     settings of the optional nightly job          change with scripts/nightly.sh

scripts/         the tools
  capture.sh       inspect the current Mac and write the files above
  bootstrap.sh     run once on a Mac to provision
  verify.sh        check that the Mac matches the repository
  unmanaged.sh     list what is on the Mac but not in the repository
  report.sh        open an HTML page that shows the result of the check
  report.lang/     the text of that page, one file per language
  nightly.sh       the optional nightly job

home/            what chezmoi applies to your home directory
  dot_* etc.       your config files, written by capture
  run_onchange_before_01-brew-bundle.sh.tmpl    brew bundle (when the Brewfile changes)
  run_onchange_after_01-import-repos.sh.tmpl    ghq import (when ghq.dump changes)
  run_onchange_after_02-nightly.sh.tmpl         register or unregister the nightly job (when nightly.conf changes)
  .chezmoi.toml.tmpl                            chezmoi config (records where this repository is)

.chezmoiroot     tells chezmoi that its source is home/
.agents/skills/  steps for AI agents (.claude/skills links here)
```

## History

reforge is the successor to [blister-pack](https://github.com/tell-k/blister-pack), a template that provisioned a Mac with Ansible playbooks and tested the result with Serverspec. The approach is described in this article (in Japanese): [Macの開発環境構築(Ansible + Serverspec + Travis CI)](https://qiita.com/tell-k/items/a449f60ad3494fda00fa). reforge does the same job with a Brewfile, chezmoi and shell scripts, and adds the capture step and the agent skills.

## Author

tell-k \<ffk2005 at gmail.com\>

## License

[MIT](LICENSE)
