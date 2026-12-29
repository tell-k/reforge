#!/bin/bash
# bootstrap.sh - 新しい Mac で最初に 1 回だけ実行する
#   Homebrew と chezmoi を入れ、このリポジトリを chezmoi のソースとして登録する。
#   ここでは何も適用しない。適用は make diff で中身を見てから make apply で行う。
set -eu

cd "$(dirname "$0")"

load_brew() {
    if [ -x /opt/homebrew/bin/brew ]; then
        eval "$(/opt/homebrew/bin/brew shellenv)"
    elif [ -x /usr/local/bin/brew ]; then
        eval "$(/usr/local/bin/brew shellenv)"
    fi
}

load_brew
if ! command -v brew >/dev/null; then
    echo "==> Homebrew を入れる"
    /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
    load_brew
fi

if ! command -v chezmoi >/dev/null; then
    echo "==> chezmoi を入れる"
    brew install chezmoi
fi

echo "==> chezmoi にこのリポジトリを登録する"
chezmoi init --source="$PWD"

echo ""
echo "準備ができた。次の順に進める:"
echo "  make diff     何が変わるかを見る"
echo "  make apply    適用する（brew bundle、dotfiles の配置、リポジトリの clone）"
echo "  make verify   入ったかを確かめる"
