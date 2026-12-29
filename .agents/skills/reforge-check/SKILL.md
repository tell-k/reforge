---
name: reforge-check
description: Report the differences between this Mac and the repository without changing anything. Use when the user says "check for drift", "does this match the Brewfile", "check the current state", or "ズレを確認して".
---

# reforge-check

Find the differences. Change neither the Mac nor the repository.

Reply in the language the user writes in.

## Steps

1. Run `make verify`. It shows what is in the repository but not on the Mac: formulae and casks that aren't installed, dotfiles that aren't in place, repositories that aren't cloned.
2. Find what is on the Mac but not in the repository.
   - Compare the output of `brew bundle dump --file=-` with `Brewfile` and list the lines that are missing from the `Brewfile`.
   - Run `chezmoi --source . diff` and list the dotfiles that were changed on the Mac.
3. Run `./scripts/nightly.sh status` and include whether the nightly job is on, whether it is registered on this Mac, and when it last ran.
4. Report in three groups: in the repository but not on the Mac, on the Mac but not in the repository, and present in both but different.

## Next steps to propose

- To make the repository match the Mac: the `reforge-capture` skill.
- To make the Mac match the repository: the `reforge-apply` skill.
- If nothing differs, say so, and mention when the last capture was (the date in `CAPTURE.md`).
