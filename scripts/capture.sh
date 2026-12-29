#!/bin/bash
# capture.sh - inspect this Mac and write the files that describe its setup,
#              so that the same setup can be built on any Mac
#
#   ./scripts/capture.sh           keep an existing Brewfile and ghq.dump, and report what differs
#   ./scripts/capture.sh --reset   write the Brewfile and ghq.dump again from this Mac
#
#   Writes:
#     Brewfile     the first time: output of brew bundle dump. After that the file is yours:
#                  it is kept as it is, and what is installed but not in it is appended
#                  as comments. Cask candidates for apps installed by hand are comments too
#     home/dot_*   the files listed in dotfiles.list that exist (chezmoi add)
#     ghq.dump     the first time: URLs of the repositories managed by ghq (only if ghq is
#                  installed). After that it is kept, and CAPTURE.md lists what is not in it
#     CAPTURE.md   a summary of what was found, for you and for an AI agent to read next
#
#   Safe to run again and again. Check the result with git diff. The Mac itself is
#   not changed, except that chezmoi is installed with brew when it is missing.
set -u

cd "$(dirname "$0")/.." || exit 1
SRC="$PWD"
REPORT="$SRC/CAPTURE.md"

reset=0
case "${1:-}" in
    "") ;;
    --reset) reset=1 ;;
    *) sed -n '2,17p' "$0" | sed 's/^# \{0,1\}//'; exit 2 ;;
esac

say()  { printf '==> %s\n' "$*"; }
warn() { printf '!!  %s\n' "$*" >&2; }
count_lines() { grep -c . "$1" 2>/dev/null || true; }
strip_userinfo() { sed -E 's#^(https?://)[^/]*@#\1#'; }
# 'brew "some/tap/jq", link: true' -> 'brew jq'. A commented line (# brew "jq") gives the same key
brew_keys() { sed -nE 's/^(#[[:space:]]*)?([a-z_]+) "([^"]*)".*/\2 \3/p' | sed -E 's#^brew .*/#brew #' | sort -u; }

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

# ------------------------------------------------------------------
# Requirements
# ------------------------------------------------------------------
if ! command -v brew >/dev/null; then
    warn "Homebrew was not found. Install it from https://brew.sh and run this again"
    exit 1
fi
if ! command -v chezmoi >/dev/null; then
    say "chezmoi is missing, installing it (brew install chezmoi)"
    brew install chezmoi || exit 1
fi

# Is origin a private repository? The files written below must not be pushed anywhere else.
# origin is asked about explicitly: without an argument, gh may answer for another remote
# (upstream, for example). Anything that is not known to be private is treated as unsafe.
#   remote_state: none (no origin) | private | public | unknown (could not be verified)
remote_state="none"
origin_url="$(git -C "$SRC" remote get-url origin 2>/dev/null | sed -E 's#^(https?://)[^/]*@#\1#')"
if [ -n "$origin_url" ]; then
    remote_state="unknown"
    if command -v gh >/dev/null; then
        case "$(gh repo view "$origin_url" --json visibility -q .visibility 2>/dev/null)" in
            PRIVATE|INTERNAL) remote_state="private" ;;
            PUBLIC)           remote_state="public" ;;
        esac
    fi
fi

# ------------------------------------------------------------------
# 1. Brewfile
# ------------------------------------------------------------------
#   brew_mode: new (written from the dump) | kept (an existing Brewfile, left as it is)
: > "$tmp/brew_known.txt"     # every key in the Brewfile, commented lines included
: > "$tmp/brew_active.txt"    # keys of the lines that are not comments
: > "$tmp/brew_new.txt"       # lines of the dump that the Brewfile doesn't have
: > "$tmp/brew_missing.txt"   # in the Brewfile but not installed
if [ "$reset" = 0 ] && [ -f "$SRC/Brewfile" ]; then
    brew_mode="kept"
    say "Comparing the Brewfile with what is installed (the Brewfile is kept; --reset writes it again)"
    if ! brew bundle dump --file=- > "$tmp/dump.raw" 2> "$tmp/dump.err"; then
        warn "brew bundle dump failed"
        cat "$tmp/dump.err" >&2
        exit 1
    fi
    # A tap line can carry a URL with credentials in it (https://user:token@host/...).
    # Remove them here, so that they reach neither the Brewfile nor CAPTURE.md
    sed -E 's#(https?://)[^/"[:space:]]*@#\1#g' "$tmp/dump.raw" > "$tmp/dump.txt"
    rm -f "$tmp/dump.raw"
    brew_keys < "$SRC/Brewfile" > "$tmp/brew_known.txt"
    grep -v '^[[:space:]]*#' "$SRC/Brewfile" | brew_keys > "$tmp/brew_active.txt"
    while IFS= read -r line; do
        key="$(printf '%s\n' "$line" | brew_keys)"
        [ -n "$key" ] || continue
        grep -qxF "$key" "$tmp/brew_known.txt" || printf '%s\n' "$line" >> "$tmp/brew_new.txt"
    done < "$tmp/dump.txt"
    # Asked of brew itself: a formula that is installed as a dependency is not in the dump.
    # brew prints the list on stderr
    brew bundle check --no-upgrade --verbose --file="$SRC/Brewfile" 2>&1 |
        sed -nE 's/^(→|->) *//p' > "$tmp/brew_missing.txt"
else
    brew_mode="new"
    say "Writing Brewfile"
    if ! brew bundle dump --force --file="$SRC/Brewfile" 2> "$tmp/dump.err"; then
        warn "brew bundle dump failed"
        cat "$tmp/dump.err" >&2
        exit 1
    fi
fi

# ------------------------------------------------------------------
# 2. Apps that are not managed by brew or the App Store
# ------------------------------------------------------------------
say "Looking at /Applications"
brew list --cask -1 2>/dev/null > "$tmp/casks.txt"
brew casks 2>/dev/null > "$tmp/allcasks.txt"
find "$(brew --caskroom 2>/dev/null)" -maxdepth 3 -name '*.app' 2>/dev/null |
    sed 's|.*/||' | sort -u > "$tmp/caskapps.txt"
has_mas=0
command -v mas >/dev/null && has_mas=1

: > "$tmp/apps_suggest.tsv"   # app name<TAB>cask candidate
: > "$tmp/apps_manual.txt"    # no cask found
: > "$tmp/apps_mas.txt"       # App Store apps that are not in the Brewfile because mas is missing
for app in /Applications/*.app; do
    [ -d "$app" ] || continue
    name="${app##*/}"
    base="${name%.app}"
    bid="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Contents/Info.plist" 2>/dev/null)"
    case "$bid" in com.apple.*) continue ;; esac
    grep -qxF "$name" "$tmp/caskapps.txt" && continue
    token="$(printf '%s' "$base" | tr '[:upper:]' '[:lower:]' | sed 's/ /-/g')"
    grep -qxF "$token" "$tmp/casks.txt" && continue
    # Already a line of the Brewfile: a candidate that was accepted after an earlier capture
    grep -qxF "cask $token" "$tmp/brew_active.txt" && continue
    if [ -d "$app/Contents/_MASReceipt" ]; then
        [ "$has_mas" = 1 ] || echo "$base" >> "$tmp/apps_mas.txt"
        continue
    fi
    if grep -qxF "$token" "$tmp/allcasks.txt"; then
        printf '%s\t%s\n' "$base" "$token" >> "$tmp/apps_suggest.tsv"
    else
        echo "$base" >> "$tmp/apps_manual.txt"
    fi
done

# Append what the Brewfile doesn't have yet, as comments. A line that is already there,
# commented or not, is not added again: leave a line commented to keep it out for good
: > "$tmp/apps_new.tsv"
while IFS= read -r row; do
    grep -qxF "cask ${row##*	}" "$tmp/brew_known.txt" || printf '%s\n' "$row" >> "$tmp/apps_new.tsv"
done < "$tmp/apps_suggest.tsv"
if [ -s "$tmp/brew_new.txt" ]; then
    {
        echo ""
        echo "# --- Installed but not in this Brewfile (capture, $(date '+%Y-%m-%d')). Remove the # to keep a line; leave it commented and capture won't add it again ---"
        sed 's/^/# /' "$tmp/brew_new.txt"
    } >> "$SRC/Brewfile"
fi
if [ -s "$tmp/apps_new.tsv" ]; then
    {
        echo ""
        echo "# --- Apps installed by hand. A cask with the same name exists: remove the # if it is the same app ---"
        awk -F'\t' '{ printf "# cask \"%s\"  # %s.app\n", $2, $1 }' "$tmp/apps_new.tsv"
    } >> "$SRC/Brewfile"
fi

# ------------------------------------------------------------------
# 3. dotfiles
# ------------------------------------------------------------------
say "Capturing dotfiles (dotfiles.list)"
: > "$tmp/dot_added.txt"
: > "$tmp/dot_linked.tsv"
: > "$tmp/dot_failed.txt"
: > "$tmp/dot_stale.tsv"    # refused this time, but an earlier copy is still in the repository
if [ -f "$SRC/dotfiles.list" ]; then
    while IFS= read -r line || [ -n "$line" ]; do
        case "$line" in ''|'#'*) continue ;; esac
        target="$HOME/$line"
        if [ -L "$target" ]; then
            # A link made by something else (a dotfiles repository, for example). Not captured
            printf '%s\t%s\n' "$line" "$(readlink "$target")" >> "$tmp/dot_linked.tsv"
        elif [ -e "$target" ]; then
            # Files in which chezmoi finds a secret are not captured (--secrets error)
            if chezmoi --source "$SRC" add --secrets error "$target" 2>> "$tmp/add.err"; then
                echo "$line" >> "$tmp/dot_added.txt"
            else
                echo "$line" >> "$tmp/dot_failed.txt"
                old="$(chezmoi --source "$SRC" source-path "$target" 2>/dev/null)"
                if [ -n "$old" ] && [ -e "$old" ]; then
                    printf '%s\t%s\n' "$line" "${old#$SRC/}" >> "$tmp/dot_stale.tsv"
                fi
            fi
        fi
    done < "$SRC/dotfiles.list"
fi
# chezmoi's messages can contain the secret itself, so they are not printed
[ -s "$tmp/dot_failed.txt" ] && warn "Some dotfiles were not captured. See CAPTURE.md"
[ -s "$tmp/dot_stale.tsv" ] && warn "An earlier copy that may contain a secret is still in the repository. See CAPTURE.md"

# ------------------------------------------------------------------
# 4. Repositories
# ------------------------------------------------------------------
#   repo_mode: new (written from ghq) | kept (an existing ghq.dump, left as it is)
repos=0
stripped=0
repo_mode="new"
: > "$tmp/repo_extra.txt"   # cloned but not in ghq.dump
if command -v ghq >/dev/null; then
    ghq list -p 2>/dev/null | while IFS= read -r dir; do
        git -C "$dir" remote get-url origin 2>/dev/null
    done | sort -u > "$tmp/origins.txt"
    # Remove credentials from URLs of the form https://user:token@host/...
    # Strip up to the last @ so that a password containing @ is not left behind
    strip_userinfo < "$tmp/origins.txt" | sort -u > "$tmp/repo_have.txt"
    if [ "$reset" = 0 ] && [ -f "$SRC/ghq.dump" ]; then
        repo_mode="kept"
        say "Comparing ghq.dump with the repositories on this Mac (ghq.dump is kept; --reset writes it again)"
        strip_userinfo < "$SRC/ghq.dump" | sort -u > "$tmp/repo_known.txt"
        comm -23 "$tmp/repo_have.txt" "$tmp/repo_known.txt" > "$tmp/repo_extra.txt"
    else
        say "Writing the ghq repository list"
        cp "$tmp/repo_have.txt" "$SRC/ghq.dump"
    fi
    repos=$(count_lines "$SRC/ghq.dump")
    stripped=$(grep -cE '^https?://[^/]*@' "$tmp/origins.txt" || true)
fi

# ------------------------------------------------------------------
# 5. Lines that look like secrets (locations only, never the values)
# ------------------------------------------------------------------
say "Looking for lines that look like secrets"
# Scans exactly what capture writes or what you edit: everything under home/ and the
# top-level data files. Nothing is excluded by name, so a captured directory that
# happens to be called scripts or .agents is scanned too.
grep -rnIiE \
    -e '(token|secret|passw(or)?d|api[_-]?key|access[_-]?key)[a-z0-9_]*["'"'"']?[[:space:]]*[=:]' \
    -e '-----BEGIN [A-Z ]*PRIVATE KEY-----' \
    -e 'gh[pousr]_[A-Za-z0-9]{20,}' \
    -e 'github_pat_[A-Za-z0-9_]{20,}' \
    -e 'glpat-[A-Za-z0-9_-]{20,}' \
    -e 'xox[abprs]-[A-Za-z0-9-]{10,}' \
    -e 'https?://[^/[:space:]]+@' \
    -e 'AKIA[0-9A-Z]{16}' \
    -e 'sk-[A-Za-z0-9_-]{20,}' \
    "$SRC/home" "$SRC/Brewfile" "$SRC/ghq.dump" "$SRC/dotfiles.list" "$SRC/nightly.conf" 2>/dev/null |
    sed "s|^$SRC/||" | cut -d: -f1,2 > "$tmp/secrets.txt"

# ------------------------------------------------------------------
# 6. Summary
# ------------------------------------------------------------------
grep -E '^(Warning|Error)' "$tmp/dump.err" > "$tmp/dump.warn" 2>/dev/null
{
    echo "# Capture result"
    echo ""
    echo "Written by capture.sh. Edits made by hand are overwritten by the next run."
    echo ""
    echo "- Captured at: $(date '+%Y-%m-%d %H:%M')"
    echo "- macOS: $(sw_vers -productVersion) / $(uname -m)"
    case "$remote_state" in
        public)
            echo ""
            echo "**The remote \`origin\` is a public repository. Do not commit or push these files to it.** Create a private repository and point \`origin\` at it first (a fork of a public repository is public too)."
            ;;
        unknown)
            echo ""
            echo "**Could not verify that the remote \`origin\` is private. Do not push until you have confirmed it yourself.** (This check needs the GitHub CLI, signed in, and a repository on GitHub. For other hosts, check the repository settings.)"
            ;;
        none)
            echo ""
            echo "There is no remote \`origin\` yet. When you add one, make sure it is a private repository."
            ;;
    esac
    echo ""
    echo "## Brewfile"
    echo ""
    if [ "$brew_mode" = kept ]; then
        echo "The Brewfile was kept as it is. \`./scripts/capture.sh --reset\` writes it again from what is installed."
    else
        echo "Written from what is installed. From now on it is yours to edit: capture keeps it and only reports what differs."
    fi
    echo ""
    echo "| Type | Count |"
    echo "|---|---|"
    awk '/^[a-z]+ "/ { c[$1]++ } END { for (k in c) printf "| %s | %d |\n", k, c[k] }' "$SRC/Brewfile" | sort
    if [ -s "$tmp/dump.warn" ]; then
        echo ""
        echo "Warnings from brew bundle dump:"
        echo ""
        echo '```'
        cat "$tmp/dump.warn"
        echo '```'
    fi
    if [ -s "$tmp/brew_new.txt" ]; then
        echo ""
        echo "Installed but not in the Brewfile. These were appended at the end of the Brewfile as comments. Remove the # from the ones to keep. Leave the others commented: capture doesn't add a line that is already there."
        echo ""
        sed 's/.*/- `&`/' "$tmp/brew_new.txt"
    fi
    if [ -s "$tmp/brew_missing.txt" ]; then
        echo ""
        echo "In the Brewfile but not installed on this Mac. Nothing was removed. Delete the line if you no longer want it, or run \`make apply\` to install it."
        echo ""
        sed 's/^/- /' "$tmp/brew_missing.txt"
    fi
    echo ""
    echo "## Apps installed by hand"
    echo ""
    if [ -s "$tmp/apps_suggest.tsv" ]; then
        echo "A cask with the same name exists. They are in the Brewfile as comments. Check that the cask is the same app and not just a namesake, then remove the #."
        echo ""
        awk -F'\t' '{ printf "- %s → `cask \"%s\"`\n", $1, $2 }' "$tmp/apps_suggest.tsv"
        echo ""
    fi
    if [ -s "$tmp/apps_manual.txt" ]; then
        echo "No cask was found. Look for a cask under another name. If there is none, install the app by hand on the new Mac."
        echo ""
        sed 's/^/- /' "$tmp/apps_manual.txt"
        echo ""
    fi
    if [ -s "$tmp/apps_mas.txt" ]; then
        echo "App Store apps. Run \`brew install mas\` and capture again to get them into the Brewfile."
        echo ""
        sed 's/^/- /' "$tmp/apps_mas.txt"
        echo ""
    fi
    if [ ! -s "$tmp/apps_suggest.tsv" ] && [ ! -s "$tmp/apps_manual.txt" ] && [ ! -s "$tmp/apps_mas.txt" ]; then
        echo "None."
        echo ""
    fi
    echo "## dotfiles"
    echo ""
    if [ -s "$tmp/dot_added.txt" ]; then
        echo "Captured:"
        echo ""
        sed 's/^/- ~\//' "$tmp/dot_added.txt"
        echo ""
    fi
    if [ -s "$tmp/dot_linked.tsv" ]; then
        echo "Not captured because they are symbolic links. Make whatever manages the link target (a dotfiles repository, for example) available on the new Mac as well."
        echo ""
        awk -F'\t' '{ printf "- ~/%s → %s\n", $1, $2 }' "$tmp/dot_linked.tsv"
        echo ""
    fi
    if [ -s "$tmp/dot_failed.txt" ]; then
        echo "Not captured. chezmoi found something that looks like a secret, or could not read the file. Open the file yourself, move the secret into a separate file, then capture again. The contents and chezmoi's messages contain the value: do not show them in a screen share or in a conversation with an AI agent."
        echo ""
        sed 's/^/- ~\//' "$tmp/dot_failed.txt"
        echo ""
    fi
    if [ -s "$tmp/dot_stale.tsv" ]; then
        echo "**An earlier copy is still in the repository.** These files were refused this time, but what was captured before is still there. If it contains a secret, do all three of the following."
        echo ""
        echo "1. Remove the copy with \`chezmoi --source . forget ~/<path>\`"
        echo "2. If it was already committed or pushed, remove it from the git history as well"
        echo "3. Revoke the secret where it was issued, and create a new one"
        echo ""
        awk -F'\t' '{ printf "- ~/%s (in the repository: %s)\n", $1, $2 }' "$tmp/dot_stale.tsv"
        echo ""
    fi
    if [ ! -s "$tmp/dot_added.txt" ] && [ ! -s "$tmp/dot_linked.tsv" ] && [ ! -s "$tmp/dot_failed.txt" ]; then
        echo "None of the files in dotfiles.list exist on this Mac."
        echo ""
    fi
    echo "## Repositories"
    echo ""
    if command -v ghq >/dev/null; then
        if [ "$repo_mode" = kept ]; then
            echo "$repos in ghq.dump. It was kept as it is. \`./scripts/capture.sh --reset\` writes it again from this Mac."
        else
            echo "$repos in ghq.dump. From now on it is yours to edit: capture keeps it and only reports what differs."
        fi
        if [ -s "$tmp/repo_extra.txt" ]; then
            echo ""
            echo "Cloned on this Mac but not in ghq.dump. Add the ones you want on every Mac."
            echo ""
            sed 's/^/- /' "$tmp/repo_extra.txt"
        fi
        if [ "$stripped" != 0 ]; then
            echo ""
            echo "$stripped remote URLs on this Mac have credentials (a user name or a token) in them. capture never writes them to ghq.dump. Don't keep a token in the URL: take it out with \`git remote set-url\` and leave authentication to a credential helper or SSH."
        fi
    else
        echo "Not written, because ghq is not installed."
    fi
    echo ""
    echo "## Lines that look like secrets"
    echo ""
    if [ -s "$tmp/secrets.txt" ]; then
        echo "Check every line below (file:line) before you commit. If it is a real secret, delete the line or leave the whole file out."
        echo ""
        sed 's/^/- /' "$tmp/secrets.txt"
    else
        echo "None found. This is only a simple pattern search, so read the captured dotfiles yourself as well."
    fi
} > "$REPORT"

say "Done. Read CAPTURE.md and check the result with git diff"
[ -s "$tmp/secrets.txt" ] && warn "$(count_lines "$tmp/secrets.txt") lines look like secrets. See CAPTURE.md"
case "$remote_state" in
    public)  warn "origin is a PUBLIC repository. Do not commit or push these files to it" ;;
    unknown) warn "Could not verify that origin is private. Do not push until you have confirmed it" ;;
esac
exit 0
