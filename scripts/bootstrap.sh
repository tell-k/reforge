#!/bin/bash
# bootstrap.sh - run once on a new Mac
#   Installs Homebrew and chezmoi, and registers this repository as the chezmoi source.
#   Nothing is applied here. Look at the changes with make diff, then run make apply.
set -eu

cd "$(dirname "$0")/.."

load_brew() {
    if [ -x /opt/homebrew/bin/brew ]; then
        eval "$(/opt/homebrew/bin/brew shellenv)"
    elif [ -x /usr/local/bin/brew ]; then
        eval "$(/usr/local/bin/brew shellenv)"
    fi
}

load_brew
if ! command -v brew >/dev/null; then
    echo "==> Installing Homebrew"
    /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
    load_brew
fi

if ! command -v chezmoi >/dev/null; then
    echo "==> Installing chezmoi"
    brew install chezmoi
fi

echo "==> Registering this repository with chezmoi"
chezmoi init --source="$PWD"

echo ""
echo "Ready. Continue in this order:"
echo "  make diff     see what will change"
echo "  make apply    apply (brew bundle, place the dotfiles, clone the repositories)"
echo "  make verify   check that everything is in place"
