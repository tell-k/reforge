#!/bin/bash
# capture.sh - inspect this Mac and write the files that describe its setup,
#              so that the same setup can be built on any Mac
#
#   Writes:
#     Brewfile     output of brew bundle dump, plus cask candidates (as comments)
#                  for apps that were installed by hand
#     home/dot_*   the files listed in dotfiles.list that exist (chezmoi add)
#     ghq.dump     URLs of the repositories managed by ghq (only if ghq is installed)
#     CAPTURE.md   a summary of what was found, for you and for an AI agent to read next
#
#   Safe to run again and again. Check the result with git diff. The Mac itself is
#   not changed, except that chezmoi is installed with brew when it is missing.
set -u

cd "$(dirname "$0")/.." || exit 1
SRC="$PWD"
REPORT="$SRC/CAPTURE.md"

say()  { printf '==> %s\n' "$*"; }
warn() { printf '!!  %s\n' "$*" >&2; }
count_lines() { grep -c . "$1" 2>/dev/null || true; }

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
say "Writing Brewfile"
if ! brew bundle dump --force --file="$SRC/Brewfile" 2> "$tmp/dump.err"; then
    warn "brew bundle dump failed"
    cat "$tmp/dump.err" >&2
    exit 1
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

if [ -s "$tmp/apps_suggest.tsv" ]; then
    {
        echo ""
        echo "# --- Apps installed by hand. A cask with the same name exists: remove the # if it is the same app ---"
        awk -F'\t' '{ printf "# cask \"%s\"  # %s.app\n", $2, $1 }' "$tmp/apps_suggest.tsv"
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
repos=0
stripped=0
if command -v ghq >/dev/null; then
    say "Writing the ghq repository list"
    ghq list -p 2>/dev/null | while IFS= read -r dir; do
        git -C "$dir" remote get-url origin 2>/dev/null
    done | sort -u > "$tmp/origins.txt"
    # Remove credentials from URLs of the form https://user:token@host/...
    # Strip up to the last @ so that a password containing @ is not left behind
    sed -E 's#^(https?://)[^/]*@#\1#' "$tmp/origins.txt" | sort -u > "$SRC/ghq.dump"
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
    echo ""
    echo "## Apps installed by hand"
    echo ""
    if [ -s "$tmp/apps_suggest.tsv" ]; then
        echo "A cask with the same name exists. These are appended to the Brewfile as comments. Check that the cask is the same app and not just a namesake, then remove the #."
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
        echo "$repos in ghq.dump."
        if [ "$stripped" != 0 ]; then
            echo ""
            echo "$stripped remote URLs had credentials (a user name or a token) in them. They were removed before writing ghq.dump. Don't keep a token in the URL: take it out with \`git remote set-url\` and leave authentication to a credential helper or SSH."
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
