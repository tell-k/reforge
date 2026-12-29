#!/bin/bash
# capture.sh - いまの Mac の状態を調べて、引っ越し用のファイルをこのリポジトリに書き出す
#
#   書き出すもの:
#     Brewfile     brew bundle dump の結果 + 手で入れたアプリの cask 候補（コメント）
#     dot_* など   dotfiles.list に書いたファイルのうち、実在するもの（chezmoi add）
#     ghq.dump     ghq で管理しているリポジトリの URL（ghq があるときだけ）
#     CAPTURE.md   調べた結果のまとめ。人と AI エージェントが次に読むファイル
#
#   何度実行してもよい。結果は git diff で確かめる。Mac の側は変更しない
#   （chezmoi が無いときだけ brew install chezmoi を実行する）。
set -u

cd "$(dirname "$0")" || exit 1
SRC="$PWD"
REPORT="$SRC/CAPTURE.md"

say()  { printf '==> %s\n' "$*"; }
warn() { printf '!!  %s\n' "$*" >&2; }
count_lines() { grep -c . "$1" 2>/dev/null || true; }

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

# ------------------------------------------------------------------
# 前提
# ------------------------------------------------------------------
if ! command -v brew >/dev/null; then
    warn "Homebrew が見つからない。https://brew.sh の手順で入れてから、もう一度実行する"
    exit 1
fi
if ! command -v chezmoi >/dev/null; then
    say "chezmoi が無いので入れる（brew install chezmoi）"
    brew install chezmoi || exit 1
fi

# ------------------------------------------------------------------
# 1. Brewfile
# ------------------------------------------------------------------
say "Brewfile を書き出す"
if ! brew bundle dump --force --file="$SRC/Brewfile" 2> "$tmp/dump.err"; then
    warn "brew bundle dump に失敗した"
    cat "$tmp/dump.err" >&2
    exit 1
fi

# ------------------------------------------------------------------
# 2. brew / App Store で管理していないアプリ
# ------------------------------------------------------------------
say "/Applications を調べる"
brew list --cask -1 2>/dev/null > "$tmp/casks.txt"
brew casks 2>/dev/null > "$tmp/allcasks.txt"
find "$(brew --caskroom 2>/dev/null)" -maxdepth 3 -name '*.app' 2>/dev/null |
    sed 's|.*/||' | sort -u > "$tmp/caskapps.txt"
has_mas=0
command -v mas >/dev/null && has_mas=1

: > "$tmp/apps_suggest.tsv"   # アプリ名<TAB>cask の候補
: > "$tmp/apps_manual.txt"    # cask が見つからないもの
: > "$tmp/apps_mas.txt"       # App Store のアプリ（mas が無くて Brewfile に入らなかったもの）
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
        echo "# --- 手で入れたアプリ。同じ名前の cask があるので、合っていれば # を外す ---"
        awk -F'\t' '{ printf "# cask \"%s\"  # %s.app\n", $2, $1 }' "$tmp/apps_suggest.tsv"
    } >> "$SRC/Brewfile"
fi

# ------------------------------------------------------------------
# 3. dotfiles
# ------------------------------------------------------------------
say "dotfiles を取り込む（dotfiles.list）"
: > "$tmp/dot_added.txt"
: > "$tmp/dot_linked.tsv"
: > "$tmp/dot_failed.txt"
: > "$tmp/dot_stale.tsv"    # 取り込みを拒否されたのに、以前の写しがリポジトリに残っているもの
if [ -f "$SRC/dotfiles.list" ]; then
    while IFS= read -r line || [ -n "$line" ]; do
        case "$line" in ''|'#'*) continue ;; esac
        target="$HOME/$line"
        if [ -L "$target" ]; then
            # 別の仕組み（dotfiles リポジトリなど）が張ったリンク。中身は取り込まない
            printf '%s\t%s\n' "$line" "$(readlink "$target")" >> "$tmp/dot_linked.tsv"
        elif [ -e "$target" ]; then
            # chezmoi が秘密情報を見つけたファイルは取り込まない（--secrets error）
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
# chezmoi のメッセージには秘密情報の値が入ることがあるので、画面には出さない
[ -s "$tmp/dot_failed.txt" ] && warn "取り込まなかった dotfiles がある。CAPTURE.md を見る"
[ -s "$tmp/dot_stale.tsv" ] && warn "秘密情報が入ったかもしれない古い写しがリポジトリに残っている。CAPTURE.md を見る"

# ------------------------------------------------------------------
# 4. リポジトリの一覧
# ------------------------------------------------------------------
repos=0
stripped=0
if command -v ghq >/dev/null; then
    say "ghq のリポジトリを書き出す"
    ghq list -p 2>/dev/null | while IFS= read -r dir; do
        git -C "$dir" remote get-url origin 2>/dev/null
    done | sort -u > "$tmp/origins.txt"
    # https://ユーザー名:トークン@... の形で登録された URL から、認証情報を取り除く
    # 最後の @ までを取り除く（パスワードに @ が入っていても残さない）
    sed -E 's#^(https?://)[^/]*@#\1#' "$tmp/origins.txt" | sort -u > "$SRC/ghq.dump"
    repos=$(count_lines "$SRC/ghq.dump")
    stripped=$(grep -cE '^https?://[^/]*@' "$tmp/origins.txt" || true)
fi

# ------------------------------------------------------------------
# 5. 秘密情報らしき行（値は出さず、場所だけ出す）
# ------------------------------------------------------------------
say "秘密情報らしき行を探す"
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
    --exclude-dir=.git --exclude-dir=.claude --exclude-dir=.agents \
    --exclude=capture.sh --exclude=README.md --exclude=README.ja.md --exclude=AGENTS.md --exclude=CAPTURE.md \
    "$SRC" 2>/dev/null |
    sed "s|^$SRC/||" | cut -d: -f1,2 > "$tmp/secrets.txt"

# ------------------------------------------------------------------
# 6. まとめ
# ------------------------------------------------------------------
grep -E '^(Warning|Error)' "$tmp/dump.err" > "$tmp/dump.warn" 2>/dev/null
{
    echo "# capture の結果"
    echo ""
    echo "capture.sh が書き出す。手で編集しても、次の実行で上書きされる。"
    echo ""
    echo "- 実行日時: $(date '+%Y-%m-%d %H:%M')"
    echo "- macOS: $(sw_vers -productVersion) / $(uname -m)"
    echo ""
    echo "## Brewfile"
    echo ""
    echo "| 種別 | 件数 |"
    echo "|---|---|"
    awk '/^[a-z]+ "/ { c[$1]++ } END { for (k in c) printf "| %s | %d |\n", k, c[k] }' "$SRC/Brewfile" | sort
    if [ -s "$tmp/dump.warn" ]; then
        echo ""
        echo "brew bundle dump の警告:"
        echo ""
        echo '```'
        cat "$tmp/dump.warn"
        echo '```'
    fi
    echo ""
    echo "## 手で入れたアプリ"
    echo ""
    if [ -s "$tmp/apps_suggest.tsv" ]; then
        echo "同じ名前の cask があるもの。Brewfile の末尾にコメントで足してある。名前が同じなだけの別物でないか確かめてから # を外す。"
        echo ""
        awk -F'\t' '{ printf "- %s → `cask \"%s\"`\n", $1, $2 }' "$tmp/apps_suggest.tsv"
        echo ""
    fi
    if [ -s "$tmp/apps_manual.txt" ]; then
        echo "cask が見つからなかったもの。別名の cask があるか調べる。無ければ新しい Mac で手で入れる。"
        echo ""
        sed 's/^/- /' "$tmp/apps_manual.txt"
        echo ""
    fi
    if [ -s "$tmp/apps_mas.txt" ]; then
        echo "App Store のアプリ。\`brew install mas\` してから capture し直すと Brewfile に入る。"
        echo ""
        sed 's/^/- /' "$tmp/apps_mas.txt"
        echo ""
    fi
    if [ ! -s "$tmp/apps_suggest.tsv" ] && [ ! -s "$tmp/apps_manual.txt" ] && [ ! -s "$tmp/apps_mas.txt" ]; then
        echo "なし。"
        echo ""
    fi
    echo "## dotfiles"
    echo ""
    if [ -s "$tmp/dot_added.txt" ]; then
        echo "取り込んだもの:"
        echo ""
        sed 's/^/- ~\//' "$tmp/dot_added.txt"
        echo ""
    fi
    if [ -s "$tmp/dot_linked.tsv" ]; then
        echo "シンボリックリンクなので取り込まなかったもの。リンク先を管理している仕組み（dotfiles リポジトリなど）を、新しい Mac でも使えるようにする。"
        echo ""
        awk -F'\t' '{ printf "- ~/%s → %s\n", $1, $2 }' "$tmp/dot_linked.tsv"
        echo ""
    fi
    if [ -s "$tmp/dot_failed.txt" ]; then
        echo "取り込まなかったもの。chezmoi が秘密情報らしきものを見つけたか、読めなかった。自分でファイルを開いて確かめ、秘密情報を別のファイルに分けてから取り込む。中身や chezmoi のメッセージには値が入るので、画面の共有や AI エージェントとの会話に出さない。"
        echo ""
        sed 's/^/- ~\//' "$tmp/dot_failed.txt"
        echo ""
    fi
    if [ -s "$tmp/dot_stale.tsv" ]; then
        echo "**以前の写しがリポジトリに残っているもの。** 今回は取り込みを拒否されたが、前に取り込んだ内容がそのまま残っている。秘密情報が入っているなら、次の 3 つをすべて行う。"
        echo ""
        echo "1. \`chezmoi --source . forget ~/<パス>\` で写しを外す"
        echo "2. すでにコミットや push をしていたら、git の履歴からも消す"
        echo "3. その秘密情報を発行元で無効にして、作り直す"
        echo ""
        awk -F'\t' '{ printf "- ~/%s（リポジトリ内: %s）\n", $1, $2 }' "$tmp/dot_stale.tsv"
        echo ""
    fi
    if [ ! -s "$tmp/dot_added.txt" ] && [ ! -s "$tmp/dot_linked.tsv" ] && [ ! -s "$tmp/dot_failed.txt" ]; then
        echo "dotfiles.list に書いたファイルは、この Mac には無かった。"
        echo ""
    fi
    echo "## リポジトリ"
    echo ""
    if command -v ghq >/dev/null; then
        echo "ghq.dump に $repos 件。"
        if [ "$stripped" != 0 ]; then
            echo ""
            echo "URL に認証情報（ユーザー名やトークン）が入っていたリポジトリが $stripped 件あった。ghq.dump には取り除いて書いてある。トークンを URL に入れたままにせず、\`git remote set-url\` で外して、認証は credential helper か SSH に任せる。"
        fi
    else
        echo "ghq が無いので書き出していない。"
    fi
    echo ""
    echo "## 秘密情報らしき行"
    echo ""
    if [ -s "$tmp/secrets.txt" ]; then
        echo "コミットする前に、次の行を必ず確かめる（ファイル:行）。本物なら、その行を消すかファイルごと外す。"
        echo ""
        sed 's/^/- /' "$tmp/secrets.txt"
    else
        echo "見つからなかった。ただし単純なパターンで探しただけなので、取り込んだ dotfiles は自分の目でも確かめる。"
    fi
} > "$REPORT"

say "終わり。CAPTURE.md を読み、git diff で中身を確かめる"
[ -s "$tmp/secrets.txt" ] && warn "秘密情報らしき行が $(count_lines "$tmp/secrets.txt") 件ある。CAPTURE.md を見る"
exit 0
