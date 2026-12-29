---
name: reforge-capture
description: Inspect this Mac and update the repository (Brewfile, dotfiles, ghq.dump, extra scripts) so that the same setup can be built on any Mac. Use when the user says "inspect this Mac", "record this Mac's setup", "get ready to migrate", "reflect what I installed", "update the Brewfile", or "Mac の状態を調べて".
---

# reforge-capture

Inspect the Mac in use and update this repository so that the same setup can be built on another Mac.
The Mac is not changed. Only files in this repository are.

Reply in the language the user writes in.

## Steps

1. Run `./scripts/capture.sh`. The first time it writes `Brewfile`, the dotfiles, `ghq.dump` and `CAPTURE.md`. When a `Brewfile` or `ghq.dump` already exists it is kept as it is: what is installed but not in the `Brewfile` is appended there as comments, and the other differences are listed in `CAPTURE.md`.
2. Read `CAPTURE.md` and `git diff` (`git status` the first time) and work through them in this order. Ask the user before changing anything that needs a decision.
   - **A public or unverified remote**: if `CAPTURE.md` says `origin` is public or could not be verified as private, stop and follow step 2 of the `reforge-setup` skill before anything else.
   - **Lines that look like secrets**: look at these first. If a line holds a real secret, delete the line, or remove the file with `chezmoi --source . forget` and take it out of `dotfiles.list`. Never print the value in the conversation.
   - **Dotfiles that were not captured**: chezmoi refused them because of a possible secret. Don't open them or rerun the command to see why: ask the user to look at the file themselves and move the secret into a separate file. If `CAPTURE.md` says an earlier copy is still in the repository, tell the user the three steps listed there.
   - **Apps installed by hand**: for each cask candidate commented out at the end of the `Brewfile`, check with `brew info --cask <name>` that it is the same app, and remove the `#` if so. For apps with no cask, try `brew search --cask <word>` for another name.
   - **Installed but not in the Brewfile**: the commented lines `capture.sh` appended at the end. Ask the user which to keep, remove the `#` from those and move them where they belong. Leave the rest commented, so that the next capture doesn't add them again.
   - **In the Brewfile but not installed**: listed in `CAPTURE.md`. Ask whether each is still wanted. Delete the line if not; otherwise leave it for `make apply`.
   - **Cloned but not in ghq.dump**: listed in `CAPTURE.md`. Add the ones the user wants on every Mac.
   - **Tidying the Brewfile**: ask the user what they no longer use and remove those lines. Only remove them from the `Brewfile`: don't uninstall anything from the Mac.
   - **Dotfiles that are symbolic links**: decide how whatever manages the link target (a dotfiles repository, for example) gets onto the new Mac. If it is a repository, add a script that clones and applies it.
3. Look at what `capture.sh` doesn't cover. Show the user what you found and reflect only what they want carried over.
   - Config files that aren't in `dotfiles.list`: look at `ls -A ~` and `ls ~/.config`, add what should be carried over to `dotfiles.list`, and run `./scripts/capture.sh` again.
   - Language version managers (mise, asdf, rbenv, nodenv, pyenv, nvm, volta, rustup and so on) and the versions installed now.
   - Commands installed outside brew: `npm ls -g --depth=0`, `pipx list`, `uv tool list`, `cargo install --list`, `gem list` and so on, for the tools this Mac has.
   - The user's own background jobs in `~/Library/LaunchAgents`.
   - macOS settings changed by hand (Dock, key repeat, Finder and so on). Check the values with `defaults read`.
4. Write what was chosen in step 3 as `home/run_onchange_before_NN-<name>.sh.tmpl` (runs before config files are placed) or `home/run_onchange_after_NN-<name>.sh.tmpl` (runs after). Follow the style of the existing scripts in `home/`: files at the top of the repository are reached with `{{ $root := dir .chezmoi.sourceDir -}}`. Check the result with `make diff`. Write them so that running them twice gives the same result.
5. Show `git status` and `git diff --stat`, and report what was added and what will still need doing by hand on the new Mac. Commit and push only when the user asks, and never to a public repository.

## Next steps to propose

End the report with the ones that apply. Do them only when asked.

- Commit and push to the private repository.
- Run `make verify` to confirm the repository matches this Mac.
- Things found in step 3 that the user hasn't decided on yet.
- How to move secrets (SSH keys, tokens) to the new Mac, since they are not in the repository.
- On the new Mac: clone the repository and say "set up this Mac" (the `reforge-apply` skill).

## Rules

- Never put secrets in the repository: tokens, keys, passwords, `.env` files, the keys in `~/.ssh`, `~/.aws/credentials` and the like.
- `capture.sh` rewrites `CAPTURE.md` every time. It keeps an existing `Brewfile` and `ghq.dump` and only appends comments to the `Brewfile`. Never run `./scripts/capture.sh --reset` without asking: it writes both files again from the Mac and discards the user's edits.
- Shell scripts must work with the bash 3.2 that ships with macOS.
