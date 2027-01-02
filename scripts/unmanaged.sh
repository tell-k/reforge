#!/bin/bash
# unmanaged.sh - list what is on this Mac but not in the repository
#
#   ./scripts/unmanaged.sh            list it. "+" marks what has not been recorded yet. Changes nothing
#   ./scripts/unmanaged.sh --record   also record what is new and show a notification (used by the nightly job)
#
#   Only names are read, never the contents of the files. What was recorded is kept per Mac in
#   ~/.local/state/reforge/unmanaged.tsv. The first --record only records, without a notification.
#   To stop something from being listed, add it to the Brewfile (a commented line is enough) or to chezmoi.
#   Exits with 1 only when the list could not be made.
set -u
export LC_ALL=en_US.UTF-8

cd "$(dirname "$0")/.." || exit 1
SRC="$PWD"
STATE="${XDG_STATE_HOME:-$HOME/.local/state}/reforge/unmanaged.tsv"

die() { printf '!!  %s\n' "$*" >&2; exit 1; }

record=0
case "${1:-}" in
    '') ;;
    --record) record=1 ;;
    *) sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//'; exit 2 ;;
esac

# Load brew only when it is not on PATH (loading it again would reorder PATH)
if ! command -v brew >/dev/null; then
    if [ -x /opt/homebrew/bin/brew ]; then
        eval "$(/opt/homebrew/bin/brew shellenv)"
    elif [ -x /usr/local/bin/brew ]; then
        eval "$(/usr/local/bin/brew shellenv)"
    fi
fi
export HOMEBREW_NO_AUTO_UPDATE=1

if [ ! -f "$SRC/Brewfile" ]; then
    echo "  Skipped (no Brewfile, run make capture first)"
    exit 0
fi

w="$(mktemp -d)" || exit 1
trap 'rm -rf "$w"' EXIT

# A tap URL can have credentials in it
first_error() { grep -m1 '^Error' "$w/err" | sed -E 's#(https?://)[^/"[:space:]]*@#\1#g'; }

# 'brew "some/tap/jq", link: true' -> 'brew jq'. App Store apps are keyed by id, because their names
# vary. A commented line (# brew "jq") gives the same key: that is how a line is kept out for good
keys() {
    sed -E 's/^#[[:space:]]*//' |
        sed -nE -e 's/^mas "[^"]*", id: ([0-9]+).*/mas \1/p' -e '/^mas /!s/^([a-z_]+) "([^"]*)".*/\1 \2/p' |
        sed -E 's#^brew .*/#brew #'
}

# ---- What brew bundle knows: Homebrew, App Store, VS Code, npm and so on ---

brew bundle dump --file=- > "$w/dump" 2> "$w/err" ||
    die "brew bundle dump failed: $(first_error)"
keys < "$SRC/Brewfile" > "$w/managed"
while IFS= read -r line; do
    key="$(printf '%s\n' "$line" | keys)"
    [ -n "$key" ] || continue
    grep -qxF "$key" "$w/managed" && continue
    case "$line" in
        mas*) printf '%s\n' "$line" | sed -E 's/^mas "([^"]*)", id: ([0-9]+).*/mas \1 (\2)/' ;;
        *)    printf '%s\n' "$key" ;;
    esac
done < "$w/dump" > "$w/list"

# ---- Apps that come from neither a cask nor the App Store ------------------

: > "$w/casks.json"
casks="$(cat "$SRC/Brewfile" "$w/dump" | keys | sed -n 's/^cask //p' | sort -u)"
while [ -n "$casks" ]; do
    # shellcheck disable=SC2086 # one argument per cask
    brew info --cask --json=v2 $casks > "$w/casks.json" 2> "$w/err" && break
    # A single cask that Homebrew no longer has makes the command fail for all. Leave it out and ask again
    gone="$(sed -n "s/^Error: Cask '\([^']*\)' is unavailable.*/\1/p" "$w/err" | head -1)"
    [ -n "$gone" ] && printf '%s\n' "$casks" | grep -qxF "$gone" || die "brew info failed: $(first_error)"
    casks="$(printf '%s\n' "$casks" | grep -vxF "$gone")"
done
# Every app name that the definitions of the casks mention (what they install, and for a pkg what
# they uninstall)
grep -oE '[^"/]+\.app["/]' "$w/casks.json" | sed 's#["/]$##' | sort -u > "$w/cask_apps"
find /Applications "$HOME/Applications" -maxdepth 2 -name '*.app' -prune 2>/dev/null |
    while IFS= read -r app; do
        # Safari comes with macOS. The apps in Chrome Apps.localized are made by Chrome
        case "$app" in
            */.*|/Applications/Safari.app|*"/Chrome Apps.localized/"*) continue ;;
        esac
        [ -d "$app/Contents/_MASReceipt" ] && continue
        grep -qxF "${app##*/}" "$w/cask_apps" && continue
        printf 'app %s\n' "$app"
    done >> "$w/list"

# ---- Settings --------------------------------------------------------------

: > "$w/chezmoi"
if command -v chezmoi >/dev/null; then
    chezmoi --source "$SRC" managed --exclude=scripts > "$w/chezmoi" 2> "$w/err" ||
        die "chezmoi managed failed: $(head -1 "$w/err")"
fi
for f in "$HOME"/.[!.]* "$HOME"/.config/* "$HOME"/Library/LaunchAgents/*.plist; do
    # A link belongs to whatever made it (a dotfiles repository, for example)
    [ -e "$f" ] && [ ! -L "$f" ] || continue
    case "${f##*/}" in
        # Histories, caches and leftovers
        *history*|*.swp|*.lock|*.tmp*|*.bak|*backup*|*_sessions|.zcompdump*|.viminfo|.lesshst|.wget-hsts) continue ;;
        .DS_Store|.CFUserTextEncoding|.Trash|.cache|.config|.local) continue ;;
        # Registered by the nightly job and by brew services
        reforge.nightly.plist|homebrew.mxcl.*) continue ;;
    esac
    rel="${f#"$HOME"/}"
    grep -qxF "$rel" "$w/chezmoi" && continue
    printf 'config ~/%s\n' "$rel"
done >> "$w/list"

# ---- Compare with what was recorded, and report ----------------------------

first=0
[ -f "$STATE" ] || first=1
sort -u "$w/list" -o "$w/list"
cut -f2- "$STATE" 2>/dev/null > "$w/known"
grep -vxFf "$w/known" "$w/list" > "$w/new"

while IFS= read -r item; do
    if grep -qxF "$item" "$w/new"; then printf '  + %s\n' "$item"; else printf '    %s\n' "$item"; fi
done < "$w/list"
total="$(grep -c . "$w/list")"
new="$(grep -c . "$w/new")"
echo "  $total not in the repository, $new not recorded yet (+)"

[ "$record" = 1 ] || exit 0
[ "$new" != 0 ] || [ "$first" = 1 ] || exit 0
mkdir -p "$(dirname "$STATE")" && sed "s/^/$(date +%F)	/" "$w/new" >> "$STATE" || die "Could not write $STATE"
if [ "$first" = 1 ]; then
    echo "  First run: recorded without a notification"
    exit 0
fi
# The names are passed as an argument, so that they are never read as AppleScript
osascript -e 'on run argv' \
    -e 'display notification (item 2 of argv) with title ("reforge: " & (item 1 of argv) & " new, not in the repository")' \
    -e 'end run' "$new" "$(paste -sd, - < "$w/new" | sed 's/,/, /g')" >/dev/null 2>&1
exit 0
