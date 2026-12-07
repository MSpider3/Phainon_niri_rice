#!/bin/sh
# guard.sh fallback must tell a broken Coreflame shell from a session that is ending.
# When niri quits (logout, reboot) the shell loses its display and exits 1; the fail-safe used to
# read that as a Coreflame failure and disarm the rice, so the next login came back as stock DMS.
#   usage: sh dev/tests/guard_fallback_test.sh
set -u
here=$(cd "$(dirname "$0")/../.." && pwd)
fails=0

# One run of `guard.sh fallback` in a throwaway home with stub commands.
#   $1 graphical-session.target active? (yes/no)   $2 niri running? (yes/no)
#   $3 crashed: the shell had passed its start check; crashed-again: and crashed within 10 min
run() {
    t=$(mktemp -d)
    mkdir -p "$t/bin" "$t/cfg/systemd/user/dms.service.d" "$t/cfg/coreflame"
    : > "$t/cfg/systemd/user/dms.service.d/coreflame.conf"
    case "${3:-}" in
    crashed) date +%s > "$t/cfg/coreflame/started-ok" ;;
    crashed-again) date +%s > "$t/cfg/coreflame/started-ok" && date +%s > "$t/cfg/coreflame/last-crash" ;;
    esac
    cat > "$t/bin/systemctl" << EOF
#!/bin/sh
case "\$*" in
*"is-active --quiet graphical-session.target"*) [ "$1" = yes ] ;;
*) exit 0 ;;
esac
EOF
    printf '#!/bin/sh\n[ "%s" = yes ]\n' "$2" > "$t/bin/pgrep"
    # sudo and pkill too: the fallback must not reach the real browser helper or signal real apps.
    for c in notify-send dms gsettings sleep sudo pkill; do printf '#!/bin/sh\nexit 0\n' > "$t/bin/$c"; done
    chmod +x "$t/bin/"*
    PATH="$t/bin:$PATH" XDG_CONFIG_HOME="$t/cfg" XDG_STATE_HOME="$t/state" XDG_DATA_HOME="$t/data" sh "$here/tools/guard.sh" fallback > /dev/null 2>&1
    if [ -f "$t/cfg/systemd/user/dms.service.d/coreflame.conf" ]; then echo armed; else echo disarmed; fi
    rm -rf "$t"
}

check() {
    got=$(run "$2" "$3" "${5:-}")
    if [ "$got" = "$4" ]; then
        echo "ok   $1"
    else
        echo "FAIL $1: expected $4, got $got"
        fails=$((fails + 1))
    fi
}

check "niri gone (logout or reboot) keeps the rice armed" yes no armed
check "session target stopping keeps the rice armed" no yes armed
check "shell failing in a live session falls back to stock" yes yes disarmed
check "a crash after a good start restarts Coreflame once" yes yes armed crashed
check "a second crash within 10 minutes falls back to stock" yes yes disarmed crashed-again
exit "$fails"
