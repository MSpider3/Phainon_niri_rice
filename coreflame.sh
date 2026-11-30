#!/bin/sh
# Switches the real session between the Coreflame shell and stock DMS.
# The DMS backend, your settings, plugins and keybinds are the same either way;
# only the interface files that `dms` loads change.
#
#   coreflame.sh on        build, then run DMS with the Coreflame interface
#   coreflame.sh off       go back to the stock DMS interface
#   coreflame.sh status    show which one is configured
#   coreflame.sh apps      give the form colours to more installed apps (Zed, Vesktop, Qt...);
#                          "on" does this too, "off" undoes it
#   coreflame.sh selftest  prove the fail-safe works: load a deliberately broken interface
#                          and confirm stock DMS comes back by itself (takes about a minute)
#
# Fail-safe: while Coreflame is on, any failure of DMS (it will not start, it crashes, it starts
# but never draws the island, or it cannot reach its backend) puts stock DMS back with the
# theme settings you had before, and leaves a note in ~/.config/coreflame/fallback.log.
set -eu

here=$(cd "$(dirname "$0")" && pwd)
home_cfg="${XDG_CONFIG_HOME:-$HOME/.config}"
state="$home_cfg/coreflame"
units="$home_cfg/systemd/user"
dropin_dir="$units/dms.service.d"
dropin="$dropin_dir/coreflame.conf"
shell_dir="$home_cfg/quickshell/coreflame"
runtime="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"

# Installs the guard and tells systemd to load the given interface folder, guarded.
arm() {
    target="$1"
    mkdir -p "$state" "$dropin_dir"
    cp "$here/tools/guard.sh" "$state/guard.sh"
    chmod +x "$state/guard.sh"
    # Remember the stock setup only when coming from stock, never while already armed.
    if [ ! -f "$dropin" ]; then
        sh "$state/guard.sh" snapshot
    fi
    cat > "$units/coreflame-fallback.service" << EOF
[Unit]
Description=Return to stock DMS after the Coreflame shell failed

[Service]
Type=oneshot
ExecStart=/bin/sh $state/guard.sh fallback
EOF
    cat > "$units/coreflame-leave.service" << EOF
[Unit]
Description=Leave the Coreflame shell and return to stock DMS

[Service]
Type=oneshot
ExecStart=/bin/sh $state/guard.sh fallback requested
EOF
    cat > "$dropin" << EOF
# Written by coreflame.sh. Remove this file (or run "coreflame.sh off") for stock DMS.
[Unit]
OnFailure=coreflame-fallback.service

[Service]
Environment=DMS_SHELL_DIR=$target
TimeoutStartSec=60
# One failure is enough to go back to stock; no retry loop.
Restart=no
# Start in this hour's form when forms follow the clock (never blocks the start).
ExecStartPre=-/bin/sh $state/guard.sh preselect
ExecStartPost=/bin/sh $state/guard.sh check
EOF
    systemctl --user daemon-reload
}

disarm() {
    rm -f "$dropin"
    systemctl --user daemon-reload
}

# Turns on DMS's colour templates for the apps installed here (as `dms matugen check` finds them),
# so they follow the form. GTK, kitty and niri are left as they are: the rice sets those up itself.
# Each value it changes is saved first in before.json, which "off" puts back.
apps() {
    # VS Code and Antigravity take the colours through DMS's own theme extension; DMS only detects
    # it once installed.
    vsix="$shell_dir/matugen/dms-theme.vsix"
    for editor in code antigravity-ide /opt/antigravity/bin/antigravity-ide; do
        command -v "$editor" > /dev/null && [ -f "$vsix" ] || continue
        "$editor" --list-extensions 2> /dev/null | grep -qi '^danklinux\.dms-theme$' && continue
        "$editor" --install-extension "$vsix" > /dev/null 2>&1 || echo "Could not install the DMS theme extension with $editor." >&2
    done
    # mpv, Telegram, Obsidian, kitty's readable colours, extra editor profiles, the text editors,
    # Vesktop, Brave/Chrome and qt6ct: Coreflame's own templates and settings.
    python3 -I "$here/tools/app-themes.py" "$here/dms-config/matugen" "$home_cfg" "$state" "$shell_dir" || echo "Skipped the extra app themes." >&2
    # Flatpak apps see GTK's colours only with (read-only) access to its folders and to the form's
    # stylesheet those link to. Harmless without the rice, so "off" leaves it.
    if command -v flatpak > /dev/null; then
        flatpak override --user --filesystem=xdg-config/gtk-3.0:ro --filesystem=xdg-config/gtk-4.0:ro \
            --filesystem=xdg-config/quickshell/coreflame:ro || echo "Could not give flatpak apps the GTK colours." >&2
    fi
    # Ptyxis and the text editors use Coreflame's palette and schemes.
    if command -v ptyxis > /dev/null; then
        profile=$(gsettings get org.gnome.Ptyxis default-profile-uuid 2> /dev/null | tr -d "'")
        [ -n "$profile" ] && gset "org.gnome.Ptyxis.Profile:/org/gnome/Ptyxis/Profiles/$profile/" palette "'Coreflame'"
    fi
    command -v gnome-text-editor > /dev/null && gset org.gnome.TextEditor style-scheme "'coreflame-light'"
    if command -v gedit > /dev/null; then
        gset org.gnome.gedit.preferences.editor style-scheme-for-light-theme-variant "'coreflame-light'"
        gset org.gnome.gedit.preferences.editor style-scheme-for-dark-theme-variant "'coreflame-dark'"
    fi
    found=$(dms matugen check 2> /dev/null) || { echo "dms matugen check failed; is DMS 2.0 installed?" >&2; return 1; }
    python3 -I - "$home_cfg/dms/settings.json" "$state/before.json" "$found" << 'PY'
import json, os, sys
settings, before, found = sys.argv[1:4]
names = {"zenbrowser": "ZenBrowser", "nvim": "Neovim"}
skip = {"gtk", "kitty", "niri", "hyprland", "mangowc"}
s = json.load(open(settings))
b = json.load(open(before)) if os.path.exists(before) else {}
saved = b.setdefault("settings", {})
on = []
keys = ["matugenTemplate" + names.get(a["id"], a["id"].capitalize()) for a in json.loads(found) if a.get("detected") and a["id"] not in skip]
if keys and s.get("runDmsMatugenTemplates") is False:
    # Flipping the master switch would also start every other default-on template.
    print("DMS colour templates are switched off in DMS Settings; leaving them off.")
    keys = []
elif keys:
    keys.append("runDmsMatugenTemplates")
for key in keys:
    # Neovim's template is the only one DMS ships switched off; a missing key means the default.
    if s.get(key, key != "matugenTemplateNeovim") is False:
        saved.setdefault(key, s.get(key))
        s[key] = True
        on.append(key)
# before.json first, so a failed write never leaves a change "off" cannot undo.
for path, data in ((before, b), (settings, s)) if on else ():
    tmp = path + ".coreflame-tmp"
    with open(tmp, "w") as f:
        json.dump(data, f, indent=2, ensure_ascii=False)
    os.replace(tmp, path)
print("Form colours go to: " + (", ".join(k[15:] for k in keys if k.startswith("matugenTemplate")) or "no extra apps found"))
if on:
    print("Turned on: " + ", ".join(on))
PY
}

# Sets a GNOME setting, first noting the value it had in gsettings.before, which "off" puts back.
gset() {
    gsettings writable "$1" "$2" > /dev/null 2>&1 || return 0
    old=$(gsettings get "$1" "$2")
    [ "$old" = "$3" ] && return 0
    mkdir -p "$state"
    grep -qF "$1	$2	" "$state/gsettings.before" 2> /dev/null || printf '%s\t%s\t%s\n' "$1" "$2" "$old" >> "$state/gsettings.before"
    gsettings set "$1" "$2" "$3"
}

stock_running() {
    systemctl --user is-active --quiet dms.service || return 1
    case "$(cat "$runtime/danklinux.path" 2>/dev/null)" in
    *danklinux-shell*) return 0 ;;
    esac
    return 1
}

case "${1:-status}" in
arm)
    arm "$shell_dir"
    ;;
disarm)
    disarm
    ;;
on)
    sh "$here/install.sh" build
    arm "$shell_dir"
    apps || echo "Skipped the app colours; run \"coreflame.sh apps\" later." >&2
    if systemctl --user restart dms.service; then
        echo "Coreflame shell is running. Pick a form: dms ipc call form set phainon | khaslana | reaver"
    else
        echo "Coreflame failed to start. Waiting for the fail-safe to put stock DMS back..." >&2
        tries=0
        while [ -f "$dropin" ] && [ "$tries" -lt 90 ]; do
            tries=$((tries + 1))
            sleep 1
        done
        echo "See $state/fallback.log" >&2
        exit 1
    fi
    ;;
off)
    # Same route as the button in the control panel: stock DMS, with the theme settings you had
    # before Coreflame.
    if [ -f "$dropin" ] && [ -x "$state/guard.sh" ]; then
        sh "$state/guard.sh" fallback requested
    else
        disarm
        systemctl --user restart dms.service
    fi
    echo "Back on the stock DMS interface."
    ;;
status)
    if [ -f "$dropin" ]; then echo "configured: Coreflame shell (fail-safe armed)"; else echo "configured: stock DMS"; fi
    if [ -f "$state/fallback.log" ]; then echo "last fail-safe note: $(tail -n 1 "$state/fallback.log")"; fi
    ;;
apps)
    if [ ! -f "$dropin" ]; then
        echo "Turn Coreflame on first (coreflame.sh on); its \"off\" is what puts these settings back." >&2
        exit 1
    fi
    apps
    # Have the running shell write the colours out now (the plugin's refresh forces a run even
    # though the form is the same).
    sleep 1
    form=$(dms ipc call form refresh 2> /dev/null | tail -n 1)
    case "$form" in
    phainon | khaslana | reaver)
        # The shell links Ptyxis's palette and the editors' schemes on each form change; this is the first.
        sh "$state/guard.sh" links "$form" "$shell_dir/assets/coreflame"
        ;;
    *) echo "The colours are written on the next form change." ;;
    esac
    [ -x /usr/local/sbin/coreflame-browser-theme ] && [ -x "$(command -v qt6ct)" ] && [ "$(flatpak info dev.vencord.Vesktop > /dev/null 2>&1 && echo y)" = y ] ||
        echo "Brave/Chrome, Qt apps and Vesktop need a one-time root step: sudo sh \"$here/tools/system-setup.sh\""
    ;;
selftest)
    if [ -f "$dropin" ]; then
        echo "Turn Coreflame off first (coreflame.sh off), then run the self-test." >&2
        exit 1
    fi
    broken="${XDG_CACHE_HOME:-$HOME/.cache}/coreflame-selftest"
    mkdir -p "$broken"
    printf 'import QtQuick\nThisIsDeliberatelyBroken {\n' > "$broken/shell.qml"
    echo "Loading a deliberately broken interface. Your bar will vanish for up to a minute..."
    arm "$broken"
    systemctl --user restart dms.service 2> /dev/null || true
    tries=0
    while [ "$tries" -lt 120 ]; do
        if [ ! -f "$dropin" ] && stock_running; then
            echo "PASS: the fail-safe put stock DMS back after $tries s."
            tail -n 3 "$state/fallback.log"
            exit 0
        fi
        tries=$((tries + 1))
        sleep 1
    done
    echo "FAIL: stock DMS did not come back by itself. Restoring it now." >&2
    disarm
    systemctl --user reset-failed dms.service 2> /dev/null || true
    systemctl --user restart dms.service
    exit 1
    ;;
*)
    echo "usage: $0 on | off | status | apps | selftest" >&2
    exit 2
    ;;
esac
