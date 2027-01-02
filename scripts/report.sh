#!/bin/bash
# report.sh - write a one-off HTML page that shows how this Mac compares with the repository
#
#   ./scripts/report.sh             write the page and open it in the browser
#   ./scripts/report.sh --no-open   write the page and print its path
#   ./scripts/report.sh --lang ja   write the page in another language (default: en)
#
#   The text of the page is in scripts/report.lang/<code>.txt. To add a language,
#   copy en.txt to <code>.txt and translate what follows each "=".
#
#   The page is written to a temporary directory, not to the repository. It lists the
#   names of your software and repositories, so don't publish it. Nothing is changed
#   on the Mac or in the repository.
set -u

cd "$(dirname "$0")/.." || exit 1
SRC="$PWD"

usage() { sed -n '2,12p' "$0" | sed 's/^# \{0,1\}//'; exit 2; }
open_page=1
lang="en"
while [ $# -gt 0 ]; do
    case "$1" in
        --no-open) open_page=0 ;;
        --lang)    lang="${2:-}"; [ $# -ge 2 ] && shift ;;
        --lang=*)  lang="${1#--lang=}" ;;
        *) usage ;;
    esac
    shift
done
case "$lang" in ''|*[!A-Za-z0-9_-]*) usage ;; esac
LANG_DIR="$SRC/scripts/report.lang"
if [ ! -f "$LANG_DIR/$lang.txt" ]; then
    printf '!!  There is no text for "%s". Copy %s/en.txt to %s/%s.txt and translate what follows each "=".\n' \
        "$lang" "$LANG_DIR" "$LANG_DIR" "$lang" >&2
    exit 2
fi

# t KEY [values...]: the text for KEY in the chosen language, with each %s filled in.
# A key that the language file doesn't have is taken from en.txt
lookup() { awk -v k="$2=" 'index($0, k) == 1 { print substr($0, length(k) + 1); exit }' "$1"; }
t() {
    key="$1"
    shift
    fmt="$(lookup "$LANG_DIR/$lang.txt" "$key")"
    [ -n "$fmt" ] || fmt="$(lookup "$LANG_DIR/en.txt" "$key")"
    [ -n "$fmt" ] || fmt="$key"
    # shellcheck disable=SC2059
    printf "$fmt" "$@"
}

# Load brew only when it is not on PATH (loading it again would reorder PATH)
if ! command -v brew >/dev/null; then
    if [ -x /opt/homebrew/bin/brew ]; then
        eval "$(/opt/homebrew/bin/brew shellenv)"
    elif [ -x /usr/local/bin/brew ]; then
        eval "$(/usr/local/bin/brew shellenv)"
    fi
fi

dir="$(mktemp -d "${TMPDIR:-/tmp}/reforge-report.XXXXXX")" || exit 1
w="$dir/work"
mkdir "$w"
out="$dir/report.html"

say() { printf '==> %s\n' "$*" >&2; }
esc() { sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g' -e 's/"/\&quot;/g'; }
count() { if [ -f "$1" ]; then grep -c . "$1" || true; else echo 0; fi; }
strip_userinfo() { sed -E 's#^(https?://)[^/]*@#\1#'; }
# "brew "jq", link: true" -> "brew jq"
brew_keys() { sed -nE 's/^([a-z_]+) "([^"]*)".*/\1 \2/p' | sort -u; }

# ---- collect -------------------------------------------------------------

say "Running verify.sh"
"$SRC/scripts/verify.sh" > "$w/verify.txt" 2>&1
verify_rc=$?

section() { awk -v s="=== $1 ===" '$0 == s { f = 1; next } /^=== / { f = 0 } f' "$w/verify.txt"; }
# ok / fail / skip, read from what verify.sh printed for the section
status_of() {
    if section "$1" | grep -q '^  OK'; then echo ok
    elif section "$1" | grep -qE '^  (Off|Skipped|No Brewfile)'; then echo skip
    else echo fail
    fi
}
st_brew="$(status_of Brewfile)"
st_dot="$(status_of dotfiles)"
st_repo="$(status_of Repositories)"
st_night="$(status_of 'Nightly job')"

say "Comparing the Brewfile with what is installed"
section Brewfile | sed -nE 's/^(→|->) *//p' > "$w/brew_missing.txt"
: > "$w/brew_extra.txt"
: > "$w/brew_types.txt"
: > "$w/brew_error.txt"   # why what is installed could not be listed
if [ -f "$SRC/Brewfile" ]; then
    brew_keys < "$SRC/Brewfile" > "$w/brew_want.txt"
    sed -nE 's/^([a-z_]+) ".*/\1/p' "$SRC/Brewfile" | sort | uniq -c | awk '{ print $2 " " $1 }' > "$w/brew_types.txt"
    if brew bundle dump --file=- > "$w/brew_dump.txt" 2> "$w/brew_dump.err"; then
        brew_keys < "$w/brew_dump.txt" > "$w/brew_have.txt"
        comm -23 "$w/brew_have.txt" "$w/brew_want.txt" > "$w/brew_extra.txt"
    else
        # From the first error on. A tap URL can have credentials in it
        sed -n '/^Error/,$p' "$w/brew_dump.err" | sed -E 's#(https?://)[^/"[:space:]]*@#\1#g' > "$w/brew_error.txt"
        [ -s "$w/brew_error.txt" ] || echo "brew bundle dump failed" > "$w/brew_error.txt"
    fi
fi

say "Comparing the dotfiles"
: > "$w/dot.tsv"
dot_total=0
if command -v chezmoi >/dev/null; then
    dot_total="$(chezmoi --source "$SRC" managed --exclude=scripts,dirs 2>/dev/null | grep -c . || true)"
    # Only the file names and the kind of difference are kept. The contents never reach the page
    chezmoi --source "$SRC" diff --exclude=scripts 2>/dev/null | awk '
        function flush() { if (f != "") print k "\t" f }
        /^diff --git a\// { flush(); f = substr($0, 14); i = index(f, " b/"); if (i) f = substr(f, 1, i - 1); k = "mode"; next }
        /^new file/     { k = "missing" }
        /^deleted file/ { k = "extra" }
        /^@@/           { if (k == "mode") k = "differs" }
        END { flush() }' > "$w/dot.tsv"
fi
for k in missing differs extra mode; do
    awk -F'\t' -v k="$k" '$1 == k { print "~/" $2 }' "$w/dot.tsv" > "$w/dot_$k.txt"
done

say "Comparing the repositories"
section Repositories | sed -n 's/^  Not cloned: //p' > "$w/repo_missing.txt"
: > "$w/repo_extra.txt"
repo_total=0
if [ -f "$SRC/ghq.dump" ] && command -v ghq >/dev/null; then
    strip_userinfo < "$SRC/ghq.dump" | grep . | sort -u > "$w/repo_want.txt"
    repo_total="$(count "$w/repo_want.txt")"
    ghq list -p 2>/dev/null | while IFS= read -r d; do
        git -C "$d" remote get-url origin 2>/dev/null
    done | strip_userinfo | sort -u > "$w/repo_have.txt"
    comm -23 "$w/repo_have.txt" "$w/repo_want.txt" > "$w/repo_extra.txt"
fi

say "Reading the nightly job and chezmoi doctor"
# Read from nightly.conf and launchd, not from the English output of nightly.sh status
conf() { sed -n "s/^$1=\([A-Za-z0-9]*\)[[:space:]]*\$/\1/p" "$SRC/nightly.conf" 2>/dev/null | tail -1; }
night_enabled="$(conf ENABLED)"
night_time="$(printf '%02d:%02d' "$((10#$(conf HOUR | grep . || echo 4)))" "$((10#$(conf MINUTE | grep . || echo 0)))")"
night_upgrade="$(conf UPGRADE | grep . || echo 1)"
night_loaded=0
launchctl print "gui/$(id -u)/reforge.nightly" >/dev/null 2>&1 && night_loaded=1
night_last=""
[ -f "$HOME/Library/Logs/reforge-nightly.log" ] && night_last="$(head -1 "$HOME/Library/Logs/reforge-nightly.log")"
doctor_rc=-1
: > "$w/doctor_bad.txt"
if command -v chezmoi >/dev/null; then
    chezmoi --source "$SRC" doctor > "$w/doctor.txt" 2>&1
    doctor_rc=$?
    awk 'NR > 1 && $1 != "ok" && $1 != "info"' "$w/doctor.txt" > "$w/doctor_bad.txt"
fi

git_branch="$(git -C "$SRC" branch --show-current 2>/dev/null)"
git_dirty="$(git -C "$SRC" status --porcelain 2>/dev/null | grep -c . || true)"
if git_ahead="$(git -C "$SRC" rev-list --count '@{u}..HEAD' 2>/dev/null)"; then
    git_ahead="$(t git_ahead "$git_ahead")"
else
    git_ahead="$(t git_no_upstream)"
fi
if [ -f "$SRC/CAPTURE.md" ]; then
    last_capture="$(stat -f '%Sm' -t '%Y-%m-%d %H:%M' "$SRC/CAPTURE.md")"
else
    last_capture="$(t capture_never)"
fi

# ---- write ---------------------------------------------------------------

pill() {
    case "$1" in
        ok) echo "<span class=\"pill ok\">$(t pill_ok)</span>" ;;
        fail) echo "<span class=\"pill fail\">$(t pill_fail)</span>" ;;
        *) echo "<span class=\"pill skip\">$(t "${2:-pill_skip}")</span>" ;;
    esac
}
# list <file> <class> <key of the title> [open]: a collapsible list, nothing when the file is empty
list() {
    n="$(count "$1")"
    [ "$n" -gt 0 ] || return 0
    printf '<details class="%s"%s><summary>%s <b>%s</b></summary><ul>\n' "$2" "${4:+ open}" "$(t "$3")" "$n"
    esc < "$1" | sed 's|.*|<li><code>&</code></li>|'
    echo '</ul></details>'
}
pre() { printf '<pre>'; esc < "$1"; echo '</pre>'; }
p() { printf '<p class="%s">%s</p>\n' "$1" "$2"; }
# card <id> <status> <key of the name> <text> [key of the pill when skipped]
card() { printf '<a class="card %s" href="#%s"><span class="name">%s</span>%s<span class="num">%s</span></a>\n' "$2" "$1" "$(t "$3")" "$(pill "$2" "${5:-}")" "$4"; }
h2() { printf '<section id="%s"><h2>%s %s</h2>\n' "$1" "$(t "$2")" "${3:-}"; }

n_brew_missing="$(count "$w/brew_missing.txt")"
n_dot_bad=$(( $(count "$w/dot_missing.txt") + $(count "$w/dot_differs.txt") ))
n_repo_missing="$(count "$w/repo_missing.txt")"
brew_total="$(count "$w/brew_want.txt")"
if [ "$night_enabled" = 1 ]; then night_text="$(t night_on "$night_time")"; else night_text="$(t night_off)"; fi
checks=4

{
cat <<HTML
<!doctype html>
<html lang="$lang"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>$(t title)</title>
<style>
:root { --bg:#f6f7f9; --panel:#fff; --ink:#1f2a44; --sub:#5b6577; --line:#dfe3ea; --ok:#2e8b57; --okbg:#eaf7ee; --fail:#c0392b; --failbg:#fdecea; --skip:#6b7280; --skipbg:#eef0f3; --note:#9a6a00; --notebg:#fff5e0; }
@media (prefers-color-scheme: dark) { :root { --bg:#14171c; --panel:#1c2028; --ink:#e6e9ef; --sub:#9aa4b5; --line:#2c323d; --okbg:#173224; --failbg:#3a1c19; --skipbg:#272c35; --notebg:#3a2e12; --ok:#5fc48a; --fail:#f0796b; --skip:#9aa4b5; --note:#e2b04a; } }
* { box-sizing: border-box; }
body { margin:0; background:var(--bg); color:var(--ink); font:15px/1.6 -apple-system,BlinkMacSystemFont,"Hiragino Sans","Helvetica Neue",Arial,sans-serif; }
main { max-width:980px; margin:0 auto; padding:32px 20px 64px; }
h1 { font-size:22px; margin:0 0 4px; } h2 { font-size:17px; margin:0; display:flex; gap:10px; align-items:center; }
.meta { color:var(--sub); font-size:13px; margin:0 0 20px; }
.verdict { padding:14px 18px; border-radius:10px; font-weight:700; font-size:17px; margin-bottom:18px; }
.verdict.ok { background:var(--okbg); color:var(--ok); } .verdict.fail { background:var(--failbg); color:var(--fail); }
.cards { display:grid; grid-template-columns:repeat(auto-fit,minmax(200px,1fr)); gap:12px; margin-bottom:26px; }
.card { background:var(--panel); border:1px solid var(--line); border-left:5px solid var(--skip); border-radius:10px; padding:12px 14px; text-decoration:none; color:inherit; display:flex; flex-direction:column; gap:6px; }
.card.ok { border-left-color:var(--ok); } .card.fail { border-left-color:var(--fail); }
.card .name { font-weight:700; } .card .num { color:var(--sub); font-size:13px; }
.pill { display:inline-block; align-self:flex-start; padding:1px 10px; border-radius:999px; font-size:12px; font-weight:700; }
.pill.ok { background:var(--okbg); color:var(--ok); } .pill.fail { background:var(--failbg); color:var(--fail); } .pill.skip { background:var(--skipbg); color:var(--skip); }
section { background:var(--panel); border:1px solid var(--line); border-radius:10px; padding:18px 20px; margin-bottom:16px; }
section p { margin:8px 0; } .sub { color:var(--sub); font-size:13px; }
details { border:1px solid var(--line); border-radius:8px; margin:10px 0; } summary { cursor:pointer; padding:8px 12px; }
details.bad { border-color:var(--fail); } details.bad summary { background:var(--failbg); color:var(--fail); border-radius:7px; }
details.note summary { background:var(--notebg); color:var(--note); border-radius:7px; }
ul { margin:0; padding:8px 12px 10px 32px; columns:2; column-gap:28px; } li { break-inside:avoid; overflow-wrap:anywhere; }
@media (max-width:700px) { ul { columns:1; } }
code, pre { font:12.5px/1.5 ui-monospace,SFMono-Regular,Menlo,monospace; } pre { margin:0; padding:10px 12px; overflow-x:auto; white-space:pre-wrap; }
.fix { background:var(--skipbg); border-radius:8px; padding:8px 12px; font-size:13.5px; }
</style></head><body><main>
<h1>$(t title)</h1>
<p class="meta">$(date '+%Y-%m-%d %H:%M') · $(scutil --get ComputerName 2>/dev/null | esc) · macOS $(sw_vers -productVersion 2>/dev/null) · $(printf '%s' "$SRC" | esc)</p>
HTML

if [ "$verify_rc" = 0 ]; then
    echo "<div class=\"verdict ok\">$(t verdict_ok)</div>"
else
    echo "<div class=\"verdict fail\">$(t verdict_fail "$verify_rc" "$checks")</div>"
fi

echo '<div class="cards">'
card brewfile "$st_brew" sec_brewfile "$(t card_brew "$n_brew_missing" "$brew_total")"
card dotfiles "$st_dot" sec_dotfiles "$(t card_dot "$n_dot_bad" "$dot_total")"
card repos "$st_repo" sec_repos "$(t card_repo "$n_repo_missing" "$repo_total")"
card nightly "$st_night" sec_nightly "$night_text" pill_off
echo '</div>'

# Brewfile
h2 brewfile sec_brewfile "$(pill "$st_brew")"
if [ -s "$w/brew_types.txt" ]; then
    p sub "$(t brew_types "$(awk '{ printf "%s%s %s", (NR > 1 ? ", " : ""), $2, $1 }' "$w/brew_types.txt" | esc)")"
else
    p sub "$(t brew_none)"
fi
list "$w/brew_missing.txt" bad brew_missing open
if [ "$st_brew" = fail ]; then
    p fix "$(t brew_fix)"
    [ -s "$w/brew_missing.txt" ] || { section Brewfile > "$w/brew_raw.txt"; pre "$w/brew_raw.txt"; }
fi
list "$w/brew_extra.txt" note brew_extra
[ -s "$w/brew_extra.txt" ] && p sub "$(t brew_extra_note)"
if [ -s "$w/brew_error.txt" ]; then
    p fix "$(t brew_extra_error)"
    pre "$w/brew_error.txt"
fi
echo '</section>'

# dotfiles
h2 dotfiles sec_dotfiles "$(pill "$st_dot")"
p sub "$(t dot_total "$dot_total")"
list "$w/dot_missing.txt" bad dot_missing open
list "$w/dot_differs.txt" bad dot_differs open
[ "$st_dot" = fail ] && p fix "$(t dot_fix)"
list "$w/dot_extra.txt" note dot_extra
list "$w/dot_mode.txt" note dot_mode
echo '</section>'

# Repositories
h2 repos sec_repos "$(pill "$st_repo")"
if [ "$st_repo" = skip ]; then
    p sub "$(t repo_skip)"
else
    p sub "$(t repo_total "$repo_total")"
fi
list "$w/repo_missing.txt" bad repo_missing open
[ "$st_repo" = fail ] && p fix "$(t repo_fix)"
list "$w/repo_extra.txt" note repo_extra
[ -s "$w/repo_extra.txt" ] && p sub "$(t repo_extra_note)"
echo '</section>'

# Nightly job
h2 nightly sec_nightly "$(pill "$st_night" pill_off)"
if [ "$night_enabled" = 1 ]; then
    if [ "$night_upgrade" = 1 ]; then what="$(t night_upgrade)"; else what="$(t night_check_only)"; fi
    if [ "$night_loaded" = 1 ]; then where="$(t night_registered)"; else where="$(t night_not_registered)"; fi
    printf '<p><b>%s</b> · %s %s</p>\n' "$night_text" "$what" "$where"
    p sub "$(t night_last_run "$(printf '%s' "${night_last:-$(t night_never)}" | esc)")"
else
    printf '<p><b>%s</b></p>\n' "$night_text"
    p sub "$(t night_enable)"
fi
[ "$st_night" = fail ] && p fix "$(t night_fix)"
echo '</section>'

# chezmoi doctor
if [ "$doctor_rc" = 0 ]; then st_doc=ok; elif [ "$doctor_rc" = -1 ]; then st_doc=skip; else st_doc=fail; fi
h2 doctor sec_doctor "$(pill "$st_doc")"
if [ "$st_doc" = skip ]; then
    p sub "$(t doctor_missing)"
elif [ -s "$w/doctor_bad.txt" ]; then
    p sub "$(t doctor_bad)"
    pre "$w/doctor_bad.txt"
else
    p sub "$(t doctor_ok)"
fi
echo '</section>'

# The repository
h2 repository sec_repository
printf '<p>%s</p>\n' "$(t repo_state "$(printf '%s' "$last_capture" | esc)" "$(printf '%s' "$git_branch" | esc)" "$git_dirty" "$(printf '%s' "$git_ahead" | esc)")"
echo '</section>'

printf '<section><h2>%s</h2><details><summary>%s</summary>\n' "$(t sec_verify_output)" "$(t show)"
pre "$w/verify.txt"
echo '</details></section>'
p sub "$(t footer)"
echo '</main></body></html>'
} > "$out"

rm -f "$w"/*
rmdir "$w"

say "Report: $out (verify exit code: $verify_rc)"
echo "$out"
[ "$open_page" = 1 ] && open "$out"
exit 0
