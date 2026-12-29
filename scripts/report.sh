#!/bin/bash
# report.sh - write a one-off HTML page that shows how this Mac compares with the repository
#
#   ./scripts/report.sh             write the page and open it in the browser
#   ./scripts/report.sh --no-open   write the page and print its path
#
#   The page is written to a temporary directory, not to the repository. It lists the
#   names of your software and repositories, so don't publish it. Nothing is changed
#   on the Mac or in the repository.
set -u

cd "$(dirname "$0")/.." || exit 1
SRC="$PWD"

open_page=1
case "${1:-}" in
    "") ;;
    --no-open) open_page=0 ;;
    *) sed -n '2,8p' "$0" | sed 's/^# \{0,1\}//'; exit 2 ;;
esac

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
if [ -f "$SRC/Brewfile" ]; then
    brew_keys < "$SRC/Brewfile" > "$w/brew_want.txt"
    sed -nE 's/^([a-z_]+) ".*/\1/p' "$SRC/Brewfile" | sort | uniq -c | awk '{ print $2 " " $1 }' > "$w/brew_types.txt"
    if brew bundle dump --file=- 2>/dev/null | brew_keys > "$w/brew_have.txt" && [ -s "$w/brew_have.txt" ]; then
        comm -23 "$w/brew_have.txt" "$w/brew_want.txt" > "$w/brew_extra.txt"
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
"$SRC/scripts/nightly.sh" status > "$w/nightly.txt" 2>&1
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
    git_ahead="$git_ahead commit(s) not pushed"
else
    git_ahead="the branch has no upstream"
fi
if [ -f "$SRC/CAPTURE.md" ]; then
    last_capture="$(stat -f '%Sm' -t '%Y-%m-%d %H:%M' "$SRC/CAPTURE.md")"
else
    last_capture="never"
fi

# ---- write ---------------------------------------------------------------

pill() {
    case "$1" in
        ok) echo '<span class="pill ok">OK</span>' ;;
        fail) echo '<span class="pill fail">FAIL</span>' ;;
        *) echo "<span class=\"pill skip\">${2:-Not checked}</span>" ;;
    esac
}
# list <file> <class> <title> [open]: a collapsible list, nothing when the file is empty
list() {
    n="$(count "$1")"
    [ "$n" -gt 0 ] || return 0
    printf '<details class="%s"%s><summary>%s <b>%s</b></summary><ul>\n' "$2" "${4:+ open}" "$3" "$n"
    esc < "$1" | sed 's|.*|<li><code>&</code></li>|'
    echo '</ul></details>'
}
pre() { printf '<pre>'; esc < "$1"; echo '</pre>'; }
card() { printf '<a class="card %s" href="#%s"><span class="name">%s</span>%s<span class="num">%s</span></a>\n' "$2" "$1" "$3" "$(pill "$2" "${5:-}")" "$4"; }

n_brew_missing="$(count "$w/brew_missing.txt")"
n_dot_bad=$(( $(count "$w/dot_missing.txt") + $(count "$w/dot_differs.txt") ))
n_repo_missing="$(count "$w/repo_missing.txt")"
brew_total="$(count "$w/brew_want.txt")"

{
cat <<HTML
<!doctype html>
<html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>reforge report</title>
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
<h1>reforge report</h1>
<p class="meta">$(date '+%Y-%m-%d %H:%M') · $(scutil --get ComputerName 2>/dev/null | esc) · macOS $(sw_vers -productVersion 2>/dev/null) · $(printf '%s' "$SRC" | esc)</p>
HTML

if [ "$verify_rc" = 0 ]; then
    echo '<div class="verdict ok">verify passes: this Mac matches the repository</div>'
else
    echo "<div class=\"verdict fail\">verify fails: $verify_rc of 4 checks did not pass</div>"
fi

echo '<div class="cards">'
card brewfile "$st_brew" "Brewfile" "$n_brew_missing of $brew_total not installed"
card dotfiles "$st_dot" "dotfiles" "$n_dot_bad of $dot_total differ or are missing"
card repos "$st_repo" "Repositories" "$n_repo_missing of $repo_total not cloned"
card nightly "$st_night" "Nightly job" "$(sed -n 's/^Settings: *//p' "$w/nightly.txt" | esc)" Off
echo '</div>'

# Brewfile
echo "<section id=\"brewfile\"><h2>Brewfile $(pill "$st_brew")</h2>"
if [ -s "$w/brew_types.txt" ]; then
    echo "<p class=\"sub\">In the Brewfile: $(awk '{ printf "%s%s %s", (NR > 1 ? ", " : ""), $2, $1 }' "$w/brew_types.txt" | esc)</p>"
else
    echo '<p class="sub">No Brewfile yet. Run <code>make capture</code>.</p>'
fi
list "$w/brew_missing.txt" bad "In the Brewfile but not installed" open
if [ "$st_brew" = fail ]; then
    echo '<p class="fix">To fix: <code>make apply</code> installs them. If you no longer want one, delete its line from the <code>Brewfile</code>.</p>'
    [ -s "$w/brew_missing.txt" ] || { section Brewfile > "$w/brew_raw.txt"; pre "$w/brew_raw.txt"; }
fi
list "$w/brew_extra.txt" note "Installed but not in the Brewfile"
[ -s "$w/brew_extra.txt" ] && echo '<p class="sub">These don&#39;t fail verify. <code>make capture</code> appends them to the Brewfile as comments: remove the # from the ones to keep.</p>'
echo '</section>'

# dotfiles
echo "<section id=\"dotfiles\"><h2>dotfiles $(pill "$st_dot")</h2>"
echo "<p class=\"sub\">$dot_total files are kept in <code>home/</code>.</p>"
list "$w/dot_missing.txt" bad "In the repository but not on this Mac" open
list "$w/dot_differs.txt" bad "Contents differ" open
[ "$st_dot" = fail ] && echo '<p class="fix">To fix: <code>make diff</code> shows the differences. <code>make apply</code> makes the Mac match the repository; <code>make capture</code> makes the repository match the Mac.</p>'
list "$w/dot_extra.txt" note "On this Mac but removed in the repository"
list "$w/dot_mode.txt" note "Only permissions differ"
echo '</section>'

# Repositories
echo "<section id=\"repos\"><h2>Repositories $(pill "$st_repo")</h2>"
if [ "$st_repo" = skip ]; then
    echo '<p class="sub">Not checked: there is no <code>ghq.dump</code>, or ghq is not installed.</p>'
else
    echo "<p class=\"sub\">$repo_total repositories are listed in <code>ghq.dump</code>.</p>"
fi
list "$w/repo_missing.txt" bad "In ghq.dump but not cloned" open
[ "$st_repo" = fail ] && echo '<p class="fix">To fix: <code>make apply</code> clones them (it runs when <code>ghq.dump</code> has changed), or <code>ghq get &lt;url&gt;</code> for one.</p>'
list "$w/repo_extra.txt" note "Cloned but not in ghq.dump"
[ -s "$w/repo_extra.txt" ] && echo '<p class="sub">These don&#39;t fail verify. Add the ones you want on every Mac to <code>ghq.dump</code>.</p>'
echo '</section>'

# Nightly job
echo "<section id=\"nightly\"><h2>Nightly job $(pill "$st_night" Off)</h2>"
pre "$w/nightly.txt"
[ "$st_night" = fail ] && echo '<p class="fix">To fix: <code>./scripts/nightly.sh sync</code> registers the job on this Mac.</p>'
[ "$st_night" = skip ] && echo '<p class="sub">The job is off. <code>./scripts/nightly.sh enable HH:MM</code> turns it on.</p>'
echo '</section>'

# chezmoi doctor
if [ "$doctor_rc" = 0 ]; then st_doc=ok; elif [ "$doctor_rc" = -1 ]; then st_doc=skip; else st_doc=fail; fi
echo "<section id=\"doctor\"><h2>chezmoi doctor $(pill "$st_doc")</h2>"
if [ "$st_doc" = skip ]; then
    echo '<p class="sub">chezmoi is not installed. Run <code>make bootstrap</code>.</p>'
elif [ -s "$w/doctor_bad.txt" ]; then
    echo '<p class="sub">Lines that are not ok or info (warnings don&#39;t fail the check):</p>'
    pre "$w/doctor_bad.txt"
else
    echo '<p class="sub">Every line is ok or info.</p>'
fi
echo '</section>'

# The repository
echo '<section id="repository"><h2>The repository</h2>'
echo "<p>Last capture: <b>$(printf '%s' "$last_capture" | esc)</b> · branch <code>$(printf '%s' "$git_branch" | esc)</code> · $git_dirty uncommitted file(s) · $(printf '%s' "$git_ahead" | esc)</p>"
echo '</section>'

echo '<section><h2>Output of verify.sh</h2><details><summary>Show</summary>'
pre "$w/verify.txt"
echo '</details></section>'
echo '<p class="sub">This page is a snapshot. It lists the names of your software and repositories: keep it on this Mac.</p>'
echo '</main></body></html>'
} > "$out"

rm -f "$w"/*
rmdir "$w"

say "Report: $out (verify exit code: $verify_rc)"
echo "$out"
[ "$open_page" = 1 ] && open "$out"
exit 0
