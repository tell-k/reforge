---
name: reforge-setup
description: First-time setup of reforge. Works out whether this Mac is the one to capture or a new Mac to set up, makes sure the repository is private, runs the capture or the apply, and proposes next steps. Use when the user says "set up reforge", "initialize reforge", "get started with reforge", or "reforge の初期設定をして".
---

# reforge-setup

The entry point. Take the user from a fresh clone to a working setup in one go, then tell them what to do next.

Reply in the language the user writes in.

## 1. Find out where things stand

Run these and read the results before changing anything.

- `git remote -v` and `git status --short`
- `gh repo view "$(git remote get-url origin)" --json nameWithOwner,visibility,isFork` (always name `origin` explicitly: without an argument `gh` may answer for `upstream`)
- `ls Brewfile ghq.dump CAPTURE.md 2>/dev/null`

Then pick the case:

| Case | How to tell | What to do |
|---|---|---|
| A. First capture | No `Brewfile` in the repository | Continue with step 2 |
| B. New Mac | `Brewfile` exists, and `make verify` reports many things missing or Homebrew is not installed | Follow the `reforge-apply` skill, then go to step 7 |
| C. Already set up | `Brewfile` exists and `make verify` passes or nearly passes | Follow the `reforge-check` skill, then go to step 6 if `./scripts/nightly.sh status` says the job is off, otherwise to step 7 |

If you can't tell, ask the user which Mac this is.

## 2. Make the repository private (case A)

The captured files list the software the user runs and the names of their private repositories. They must never reach a public repository. A fork of a public repository is public, and so is the template itself. A repository created with "Use this template" and set to private is the expected starting point.

- If `origin` is confirmed private (`PRIVATE` or `INTERNAL`), continue.
- If the visibility can't be confirmed (`gh` is missing or not signed in, or the host is not GitHub), treat it as not private: ask the user to check the repository settings and tell you, and don't push until they have.
- If `origin` is public, or there is no `origin`, tell the user why this matters and, with their agreement:
  1. `git remote rename origin upstream` (keeps the template available for updates)
  2. Ask for a repository name (suggest `reforge-private`), then `gh repo create <name> --private --source=. --remote=origin`
  3. Confirm with `gh repo view "$(git remote get-url origin)" --json visibility` that it is `PRIVATE`
- If `gh` is not available, ask the user to create an empty private repository on their git host and give you the URL, then `git remote rename origin upstream` and `git remote add origin <URL>`.
- If the user doesn't want a remote yet, continue locally, and don't push anything.

Do not go on to step 3 while `origin` is public or unconfirmed, unless the user has chosen to work without pushing.

## 3. Capture

Follow every step of the `reforge-capture` skill: run `./scripts/capture.sh`, deal with possible secrets first, review the apps installed by hand, then look for what the script doesn't cover and add scripts for what the user wants to carry over.

## 4. Commit and push

1. Show `git status --short` and a short summary of what will be committed.
2. Check once more that `CAPTURE.md` lists no unresolved line under "Lines that look like secrets".
3. When the user agrees, commit and `git push -u origin HEAD`. Check the visibility of `origin` again right before pushing, with the explicit command above. Push only when it is confirmed private.

## 5. Verify

Run `make verify`. On the Mac that was just captured it should pass. If it doesn't, find out why and fix the repository, not the Mac.

## 6. Ask about the nightly job

The repository ships an optional nightly job (`nightly.sh`). It is off until the user turns it on. Always ask; never turn it on without an answer.

Explain what it does: every night it runs `brew update`, `brew upgrade --formula` and `brew cleanup`, then `chezmoi doctor`, `./scripts/verify.sh` and `./scripts/unmanaged.sh --record`, writes `~/Library/Logs/reforge-nightly.log`, and shows a macOS notification when a check fails or when something new on the Mac is not in the repository. Then ask these three questions:

1. Turn it on? (default: no)
2. At what time? (default: 04:00. The Mac must be awake then, so suggest a time when it usually is)
3. Upgrade Homebrew packages as part of it, or only run the checks? (default: upgrade)

If the answer to the first question is yes, run `./scripts/nightly.sh enable HH:MM` (add `--no-upgrade` for checks only), confirm with `./scripts/nightly.sh status`, and commit the changed `nightly.conf` with the user's agreement so that other Macs provisioned from the repository get the same job. If the answer is no, leave it off and mention that `./scripts/nightly.sh enable` turns it on later.

## 7. Report and propose next steps

Finish with a short report: what was captured or applied, what is left for the user to do by hand, and the next steps below that apply to them. Offer to do each one, and do it only when asked.

- **Finish the app list**: cask candidates still commented out in the `Brewfile`, and apps with no cask.
- **Carry over more**: language version managers and their versions, globally installed packages, jobs in `~/Library/LaunchAgents`, macOS settings changed by hand. Each becomes a `run_onchange_` script.
- **Move secrets separately**: SSH keys, tokens and credentials are not in the repository. Suggest a password manager or a direct copy between the Macs.
- **Keep it current**: after installing or changing something, say "reflect what I installed in reforge" (the `reforge-capture` skill). To see drift without changing anything, say "check reforge for drift" (the `reforge-check` skill).
- **The nightly job**: if it is off, remind the user that `./scripts/nightly.sh enable HH:MM` turns it on. If it is on, tell them where the log is and that `./scripts/nightly.sh disable` turns it off.
- **On the new Mac**: clone the private repository, open the agent there and say "set up this Mac" (the `reforge-apply` skill).
- **Get template updates**: add the template as a remote if it is missing (`git remote add upstream https://github.com/tell-k/reforge.git`), then `git fetch upstream && git merge upstream/main`. A repository created with "Use this template" shares no history with the template, so the first merge needs `--allow-unrelated-histories` and may need conflicts resolved by hand.

## Rules

- Never commit or push captured files to a public repository.
- Never print the value of a secret in the conversation.
- Commit and push only when the user agrees.
- Don't run commands that need sudo. Give them to the user to run.
