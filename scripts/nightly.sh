#!/bin/bash
# nightly.sh - optional nightly job: update Homebrew packages, then check the Mac
#
#   ./scripts/nightly.sh enable [HH:MM] [--no-upgrade]   turn it on (default 04:00) and register it
#   ./scripts/nightly.sh disable                         turn it off and unregister it
#   ./scripts/nightly.sh status                          show the settings and whether it is registered
#   ./scripts/nightly.sh sync                            make this Mac match nightly.conf (used by make apply)
#                                                        and give the job the PATH of this terminal
#   ./scripts/nightly.sh run                             what the job runs each night
#
#   The settings are kept in nightly.conf, so another Mac provisioned from this
#   repository gets the same job. It is off until you enable it.
set -u

cd "$(dirname "$0")/.." || exit 1
SRC="$PWD"
CONF="$SRC/nightly.conf"
LABEL="reforge.nightly"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
LOG="$HOME/Library/Logs/reforge-nightly.log"
DOMAIN="gui/$(id -u)"

die() { printf '!!  %s\n' "$*" >&2; exit 1; }

# Read KEY=value from nightly.conf. Only letters and digits are accepted as a value
conf_get() {
    v="$(sed -n "s/^$1=\([A-Za-z0-9]*\)[[:space:]]*\$/\1/p" "$CONF" 2>/dev/null | tail -1)"
    if [ -n "$v" ]; then echo "$v"; else echo "$2"; fi
}

conf_write() {
    cat > "$CONF" <<EOF
# Settings for the nightly job. Change them with ./scripts/nightly.sh, or edit and run ./scripts/nightly.sh sync.
# ENABLED: 1 = on, 0 = off
ENABLED=$1
# When to run (24-hour clock, local time)
HOUR=$2
MINUTE=$3
# UPGRADE: 1 = run brew update / upgrade --formula / cleanup before the check, 0 = check only
UPGRADE=$4
EOF
}

load_brew() {
    command -v brew >/dev/null && return 0
    if [ -x /opt/homebrew/bin/brew ]; then
        eval "$(/opt/homebrew/bin/brew shellenv)"
    elif [ -x /usr/local/bin/brew ]; then
        eval "$(/usr/local/bin/brew shellenv)"
    fi
}

xml_esc() { printf '%s' "$1" | sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g'; }

is_loaded() { launchctl print "$DOMAIN/$LABEL" >/dev/null 2>&1; }

sync_job() {
    enabled="$(conf_get ENABLED 0)"
    hour="$(conf_get HOUR 4)"
    minute="$(conf_get MINUTE 0)"
    case "$hour$minute" in ''|*[!0-9]*) die "HOUR and MINUTE in nightly.conf must be numbers" ;; esac
    launchctl bootout "$DOMAIN/$LABEL" 2>/dev/null
    if [ "$enabled" != 1 ]; then
        rm -f "$PLIST"
        echo "==> The nightly job is off on this Mac"
        return 0
    fi
    mkdir -p "$HOME/Library/LaunchAgents" "$HOME/Library/Logs"
    src_xml="$(xml_esc "$SRC")"
    # launchd starts the job with a minimal environment. brew bundle needs the PATH of the terminal
    # to find npm and node from a version manager, and GOPATH to find the tools installed with go
    env_xml="<key>PATH</key><string>$(xml_esc "$PATH")</string>"
    [ -n "${GOPATH:-}" ] && env_xml="$env_xml<key>GOPATH</key><string>$(xml_esc "$GOPATH")</string>"
    cat > "$PLIST" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>$LABEL</string>
  <key>ProgramArguments</key>
  <array>
    <string>/bin/bash</string>
    <string>$src_xml/scripts/nightly.sh</string>
    <string>run</string>
  </array>
  <key>EnvironmentVariables</key>
  <dict>$env_xml</dict>
  <key>StartCalendarInterval</key>
  <dict><key>Hour</key><integer>$((10#$hour))</integer><key>Minute</key><integer>$((10#$minute))</integer></dict>
  <key>ProcessType</key>
  <string>Background</string>
</dict>
</plist>
EOF
    launchctl bootstrap "$DOMAIN" "$PLIST" || die "Could not register the job with launchd"
    printf '==> The nightly job is registered: every day at %02d:%02d (log: %s)\n' "$((10#$hour))" "$((10#$minute))" "$LOG"
}

case "${1:-}" in
    enable)
        shift
        hour="$(conf_get HOUR 4)"
        minute="$(conf_get MINUTE 0)"
        upgrade="$(conf_get UPGRADE 1)"
        for arg in "$@"; do
            case "$arg" in
                --no-upgrade) upgrade=0 ;;
                --upgrade)    upgrade=1 ;;
                [0-9]:[0-9][0-9]|[0-9][0-9]:[0-9][0-9])
                    hour="$((10#${arg%%:*}))"
                    minute="$((10#${arg##*:}))"
                    ;;
                *) die "Unknown argument: $arg (expected HH:MM, --upgrade or --no-upgrade)" ;;
            esac
        done
        [ "$hour" -le 23 ] && [ "$minute" -le 59 ] || die "The time must be between 00:00 and 23:59"
        conf_write 1 "$hour" "$minute" "$upgrade"
        sync_job
        ;;
    disable)
        conf_write 0 "$(conf_get HOUR 4)" "$(conf_get MINUTE 0)" "$(conf_get UPGRADE 1)"
        sync_job
        ;;
    sync)
        sync_job
        ;;
    status)
        if [ "$(conf_get ENABLED 0)" = 1 ]; then
            printf 'Settings:   on, every day at %02d:%02d' "$((10#$(conf_get HOUR 4)))" "$((10#$(conf_get MINUTE 0)))"
            if [ "$(conf_get UPGRADE 1)" = 1 ]; then echo ", brew upgrade then check"; else echo ", check only"; fi
        else
            echo "Settings:   off"
        fi
        if is_loaded; then echo "This Mac:   registered"; else echo "This Mac:   not registered"; fi
        if [ -f "$LOG" ]; then echo "Last run:   $(head -1 "$LOG")"; else echo "Last run:   never"; fi
        ;;
    run)
        mkdir -p "$HOME/Library/Logs"
        exec > "$LOG" 2>&1
        date
        load_brew
        rc=0
        if [ "$(conf_get UPGRADE 1)" = 1 ]; then
            echo "=== brew update / upgrade / cleanup ==="
            # A formula that fails to upgrade is logged here. The check below decides the result
            brew update && { brew upgrade --formula; brew cleanup; }
        fi
        echo ""
        echo "=== chezmoi doctor ==="
        chezmoi --source "$SRC" doctor || rc=1
        echo ""
        "$SRC/scripts/verify.sh" || rc=1
        echo ""
        echo "=== Not in the repository ==="
        # Shows its own notification for what is new. That is not a failure
        "$SRC/scripts/unmanaged.sh" --record || rc=1
        if [ "$rc" != 0 ]; then
            osascript -e 'display notification "See ~/Library/Logs/reforge-nightly.log" with title "reforge: the nightly check found a problem"' 2>/dev/null
        fi
        exit "$rc"
        ;;
    *)
        sed -n '2,12p' "$0" | sed 's/^# \{0,1\}//'
        exit 1
        ;;
esac
