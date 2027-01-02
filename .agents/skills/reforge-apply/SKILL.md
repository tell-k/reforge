---
name: reforge-apply
description: Provision the Mac in use from this repository - a new Mac, a Mac after a clean install, or another Mac to keep the same. Use when the user says "set up this Mac", "apply the migration", "build my environment", or "この Mac をセットアップして".
---

# reforge-apply

Build the setup described in this repository on the Mac in use.

Reply in the language the user writes in.

## Steps

1. Run `./scripts/bootstrap.sh`. It installs Homebrew and chezmoi and registers this repository as the chezmoi source. Installing Homebrew asks for the administrator password: when it does, ask the user to run the script in their own terminal.
2. Run `make diff` and check which files will be placed and which scripts will run. Show the user any change that overwrites a file that already exists, and get their agreement.
3. Run `make apply`. `brew bundle` takes a long time. A failure in one item doesn't stop the rest, so wait until the end.
4. Run `make verify` and look into anything that failed.
   - Try each formula or cask that didn't install with `brew install <name>` and find the cause. If it can't be installed on this CPU or macOS version, propose a replacement.
   - For repositories that couldn't be cloned, check authentication (`gh auth login`, SSH keys).
5. Run `./scripts/nightly.sh status`. If `nightly.conf` turns the nightly job on, `make apply` has registered it on this Mac: tell the user it will run and at what time. If they don't want it on this Mac, `./scripts/nightly.sh disable` turns it off (this changes `nightly.conf` for every Mac). The job keeps the `PATH` of the terminal that registered it: if `make apply` changed the shell configuration or installed a language version manager, have the user run `./scripts/nightly.sh sync` in a new terminal.
6. Report what is left: the apps under "Apps installed by hand" in `CAPTURE.md`, and anything that needs doing by hand (signing in, licences, moving SSH keys, accessibility permissions and so on).

## Next steps to propose

End the report with the ones that apply. Do them only when asked.

- Move secrets from the old Mac: SSH keys, tokens, credentials.
- Sign in to the apps and the App Store, and grant the permissions apps ask for.
- Once this Mac is in use, keep the repository current with "reflect what I installed in reforge" (the `reforge-capture` skill).
- Check for drift later with "check reforge for drift" (the `reforge-check` skill).

## Rules

- Don't run `make apply` before looking at `make diff`.
- Don't run commands that need sudo. Give them to the user to run.
