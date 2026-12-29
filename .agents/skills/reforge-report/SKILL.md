---
name: reforge-report
description: Write a one-off HTML page that shows the state of the setup - which verify checks pass, what is missing on this Mac, and what is on the Mac but not in the repository - and open it. Use when the user says "show me the status", "visualize the setup", "what is failing in verify", "make a report", or "状況を見せて".
---

# reforge-report

Show where things stand as a page in the browser. Change neither the Mac nor the repository.

Reply in the language the user writes in.

## Steps

1. Choose the language of the page: the language the user writes in. The page is English unless you pass `--lang <code>` (`ja`, `fr`, `de` and so on).
   - If `scripts/report.lang/<code>.txt` exists, use it.
   - If it doesn't, copy `scripts/report.lang/en.txt` to `scripts/report.lang/<code>.txt` and translate what follows each `=`. Keep the keys, every `%s` (in the same order) and the HTML tags as they are. Tell the user you added the file.
   - For English, pass nothing.
2. Run `./scripts/report.sh --lang <code>`. It takes up to a minute, writes `report.html` to a temporary directory, prints the path and opens the page. In a session without a browser, add `--no-open` and give the user the path.
3. Tell the user, in a few lines, what the page shows:
   - whether verify passes, and which of the four checks fail (Brewfile, dotfiles, Repositories, Nightly job)
   - how many items are behind each failure
   - what is on the Mac but not in the repository (it doesn't fail verify)
4. Don't paste the lists into the conversation unless the user asks. The page has them.

The page lists the names of the user's software and repositories. Don't copy it into the repository, and don't upload it anywhere.

## Next steps to propose

- A check fails because the Mac is behind the repository: the `reforge-apply` skill.
- Things are on the Mac but not in the repository, or a dotfile was changed on the Mac: the `reforge-capture` skill.
- The nightly job is on but not registered: `./scripts/nightly.sh sync`.
- Everything passes: say so, and mention the date of the last capture shown on the page.
