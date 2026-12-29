#!/bin/bash
# verify.sh - この Mac がリポジトリの内容どおりになっているかを確かめる
set -u

cd "$(dirname "$0")" || exit 1
SRC="$PWD"
errors=0

# brew が PATH に無いときだけ読み込む（すでにあるときに読み込むと PATH の順番が変わる）
if ! command -v brew >/dev/null; then
    if [ -x /opt/homebrew/bin/brew ]; then
        eval "$(/opt/homebrew/bin/brew shellenv)"
    elif [ -x /usr/local/bin/brew ]; then
        eval "$(/usr/local/bin/brew shellenv)"
    fi
fi

echo "=== Brewfile ==="
if [ -f "$SRC/Brewfile" ]; then
    # 入っているかだけを見る。バージョンが古いだけのものは数えない
    if brew bundle check --no-upgrade --verbose --file="$SRC/Brewfile"; then
        echo "  OK"
    else
        errors=$((errors + 1))
    fi
else
    echo "  Brewfile が無い（先に capture.sh を実行する）"
fi

echo ""
echo "=== dotfiles ==="
dotdiff="$(chezmoi --source "$SRC" diff --exclude=scripts 2>/dev/null)"
if [ -z "$dotdiff" ]; then
    echo "  OK"
elif printf '%s\n' "$dotdiff" | grep -qE '^(@@|new file|deleted file)'; then
    echo "  FAIL: 中身が違うか、まだ配置されていないファイルがある（make diff で見る）"
    errors=$((errors + 1))
else
    echo "  OK（パーミッションだけが違うものがある。make diff で見られる）"
fi

echo ""
echo "=== リポジトリ ==="
if [ -f "$SRC/ghq.dump" ] && command -v ghq >/dev/null; then
    # capture.sh と同じ方法（認証情報を取り除いた origin の URL）で集めて比べる
    have="$(mktemp)"
    ghq list -p 2>/dev/null | while IFS= read -r dir; do
        git -C "$dir" remote get-url origin 2>/dev/null
    done | sed -E 's#^(https?://)[^/@]*@#\1#' | sort -u > "$have"
    missing=0
    while IFS= read -r url; do
        [ -n "$url" ] || continue
        # 認証情報が入った URL が手で書かれていても、比べる前に取り除く（画面にも出さない）
        url="$(printf '%s' "$url" | sed -E 's#^(https?://)[^/@]*@#\1#')"
        if ! grep -qxF "$url" "$have"; then
            echo "  未取得: $url"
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
    echo "  ghq.dump か ghq が無いので確かめない"
fi

echo ""
if [ "$errors" = 0 ]; then
    echo "すべて OK"
else
    echo "FAIL: $errors 項目"
fi
exit "$errors"
