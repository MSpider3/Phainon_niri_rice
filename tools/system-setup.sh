#!/bin/sh
# One-time setup that needs root, for the app colours `coreflame.sh apps` cannot do as you:
#   - qt6ct, so Qt apps (VLC, KDE Connect, Kdenlive, Picard, DB Browser for SQLite) take the colours
#   - the Brave/Chrome colour helper, and a sudo rule that lets your user run only that helper
#     without a password (it accepts one colour and nothing else; see tools/coreflame-browser-theme)
#   - Vesktop (Discord with Vencord built in) from Flathub, which takes DMS's Discord colours
#
#   sudo sh tools/system-setup.sh            then, as yourself: sh coreflame.sh apps
#   sudo sh tools/system-setup.sh remove     takes the helper and its sudo rule out again
set -eu

[ "$(id -u)" = 0 ] || { echo "Run it with sudo: sudo sh $0" >&2; exit 1; }
user="${SUDO_USER:-}"
[ -n "$user" ] && [ "$user" != root ] || { echo "Run it with sudo from your own account." >&2; exit 1; }
here=$(cd "$(dirname "$0")" && pwd)
helper=/usr/local/sbin/coreflame-browser-theme
rule=/etc/sudoers.d/coreflame-browser-theme

case "${1:-install}" in
install)
    dnf install -y qt6ct
    install -o root -g root -m 0755 "$here/coreflame-browser-theme" "$helper"
    tmp=$(mktemp)
    printf '# Coreflame: lets %s set the Brave/Chrome theme colour (only that).\n%s ALL=(root) NOPASSWD: %s\n' "$user" "$user" "$helper" > "$tmp"
    # A broken sudoers file locks sudo out, so it is checked before it goes in.
    if visudo -cf "$tmp" > /dev/null; then
        install -o root -g root -m 0440 "$tmp" "$rule"
    else
        echo "The sudo rule did not pass visudo; left out." >&2
    fi
    rm -f "$tmp"
    flatpak install -y --system flathub dev.vencord.Vesktop || echo "Vesktop was not installed (Flathub unreachable?)." >&2
    echo "Done. Now, as yourself (no sudo): sh coreflame.sh apps"
    ;;
remove)
    [ -x "$helper" ] && "$helper" off
    rm -f "$rule" "$helper"
    echo "Removed the browser helper and its sudo rule."
    echo "qt6ct and Vesktop stay; remove them with: dnf remove qt6ct / flatpak uninstall dev.vencord.Vesktop"
    ;;
*)
    echo "usage: sudo sh $0 [remove]" >&2
    exit 2
    ;;
esac
