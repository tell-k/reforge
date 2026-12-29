#!/bin/bash
# verify.sh - check that this Mac matches what the repository describes
set -u

cd "$(dirname "$0")/.." || exit 1
SRC="$PWD"
errors=0

# Load brew only when it is not on PATH (loading it again would reorder PATH)
if ! command -v brew >/dev/null; then
    if [ -x /opt/homebrew/bin/brew ]; then
        eval "$(/opt/homebrew/bin/brew shellenv)"
    elif [ -x /usr/local/bin/brew ]; then
        eval "$(/usr/local/bin/brew shellenv)"
    fi
fi

echo "=== Brewfile ==="
if [ -f "$SRC/Brewfile" ]; then
    # Only checks that things are installed. Outdated versions don't count
    if brew bundle check --no-upgrade --verbose --file="$SRC/Brewfile"; then
        echo "  OK"
    else
        errors=$((errors + 1))
    fi
else
    echo "  No Brewfile (run make capture first)"
fi

echo ""
echo "=== dotfiles ==="
dotdiff="$(chezmoi --source "$SRC" diff --exclude=scripts 2>/dev/null)"
if [ -z "$dotdiff" ]; then
    echo "  OK"
elif printf '%s\n' "$dotdiff" | grep -qE '^(@@|new file|deleted file)'; then
    echo "  FAIL: contents differ, or some files are not in place yet (see make diff)"
    errors=$((errors + 1))
else
    echo "  OK (only permissions differ for some files; see make diff)"
fi

echo ""
echo "=== Repositories ==="
if [ -f "$SRC/ghq.dump" ] && command -v ghq >/dev/null; then
    # Collected the same way as in capture.sh: origin URLs with credentials removed
    have="$(mktemp)"
    ghq list -p 2>/dev/null | while IFS= read -r dir; do
        git -C "$dir" remote get-url origin 2>/dev/null
    done | sed -E 's#^(https?://)[^/]*@#\1#' | sort -u > "$have"
    missing=0
    while IFS= read -r url; do
        [ -n "$url" ] || continue
        # Remove credentials before comparing or printing, even from a URL written by hand
        url="$(printf '%s' "$url" | sed -E 's#^(https?://)[^/]*@#\1#')"
        if ! grep -qxF "$url" "$have"; then
            echo "  Not cloned: $url"
            missing=$((missing + 1))
        fi
    done < "$SRC/ghq.dump"
    rm -f "$have"
    if [ "$missing" = 0 ]; then
        echo "  OK"
    else
        errors=$((errors + 1))
    fi
else
    echo "  Skipped (no ghq.dump, or ghq is not installed)"
fi

echo ""
echo "=== Nightly job ==="
if grep -q '^ENABLED=1' "$SRC/nightly.conf" 2>/dev/null; then
    if launchctl print "gui/$(id -u)/reforge.nightly" >/dev/null 2>&1; then
        echo "  OK"
    else
        echo "  FAIL: turned on in nightly.conf but not registered on this Mac (run ./scripts/nightly.sh sync)"
        errors=$((errors + 1))
    fi
else
    echo "  Off"
fi

echo ""
if [ "$errors" = 0 ]; then
    echo "All OK"
else
    echo "FAIL: $errors section(s)"
fi
exit "$errors"
