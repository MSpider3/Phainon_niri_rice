#!/bin/sh
# Coreflame fail-safe. Installed to ~/.config/coreflame/guard.sh by `coreflame.sh`.
#
#   guard.sh snapshot   remember the theme settings in use right now (your stock setup)
#   guard.sh preselect  run by systemd just before DMS starts: when forms follow the clock,
#                       write this hour's form into the settings, so the shell starts in it
#   guard.sh check      run by systemd just after DMS starts with the Coreflame interface:
#                       fails unless the shell answers and has drawn its top-of-screen pieces
#   guard.sh fallback   run by systemd when DMS fails while Coreflame is on (or by the shell
#                       itself when it cannot reach the backend): put stock DMS back with the
#                       remembered settings
set -u

home_cfg="${XDG_CONFIG_HOME:-$HOME/.config}"
state="$home_cfg/coreflame"
dropin="$home_cfg/systemd/user/dms.service.d/coreflame.conf"
settings="$home_cfg/dms/settings.json"
session="${XDG_STATE_HOME:-$HOME/.local/state}/dms/session.json"
log="$state/fallback.log"

mkdir -p "$state"

say() {
    echo "$(date '+%Y-%m-%d %H:%M:%S') $*" >> "$log"
}

ipc() {
    dms ipc call "$@" 2>/dev/null | tail -n 1
}

case "${1:-}" in
snapshot)
    python3 -I - "$settings" "$session" "$state/before.json" << 'EOF'
import json, subprocess, sys
settings, session, out = sys.argv[1:4]
s = json.load(open(settings))
keep = {"settings": {k: s.get(k) for k in ("currentThemeName", "currentThemeCategory", "customThemeFile", "registryThemeVariants", "iconThemeDark", "iconThemeLight", "cursorSettings")}}
try:
    st = json.load(open(session))
except Exception:
    st = {}
keep["session"] = {k: st.get(k) for k in ("isLightMode", "wallpaperCyclingEnabled", "wallpaperPath")}
keep["gsettings"] = {}
for key in ("color-scheme", "gtk-theme", "icon-theme", "cursor-theme"):
    try:
        keep["gsettings"][key] = subprocess.run(["gsettings", "get", "org.gnome.desktop.interface", key], capture_output=True, text=True).stdout.strip().strip("'")
    except Exception:
        pass
json.dump(keep, open(out, "w"), indent=2)
EOF
    ;;

# While a form is showing, GTK 3 and 4 apps use DMS's colours plus the form's own stylesheet
# (gtk.css imports dank-colors.css, then coreflame-form.css, a link to this form's sheet).
# Your own gtk.css is kept aside and put back on the way out.
#   guard.sh gtk-on [form-stylesheet]
gtk-on)
    for v in 3 4; do
        dir="$home_cfg/gtk-$v.0"
        css="$dir/gtk.css"
        mkdir -p "$dir"
        if [ -f "$css" ] && ! grep -q "coreflame" "$css"; then
            [ -f "$state/gtk$v-gtk.css.before" ] || cp "$css" "$state/gtk$v-gtk.css.before"
        fi
        grep -q "coreflame-form.css" "$css" 2> /dev/null ||
            printf '/* coreflame: the form colours and shapes; your own file is in %s */\n@import url("dank-colors.css");\n@import url("coreflame-form.css");\n' "$state/gtk$v-gtk.css.before" > "$css"
        [ -n "${2:-}" ] && [ -f "$2" ] && ln -sfn "$2" "$dir/coreflame-form.css"
    done
    ;;

gtk-off)
    # The Starship cycle tag belongs to the forms; without the file it simply stops showing.
    rm -f "$state/prompt"
    # kitty: without the form's file it goes back to DMS's colours.
    rm -f "$home_cfg/kitty/coreflame-form.conf" && pkill -USR1 -x kitty 2> /dev/null || true
    # Ptyxis, the text editors: the palette and schemes you had before `coreflame.sh apps`.
    data="${XDG_DATA_HOME:-$HOME/.local/share}"
    rm -f "$data/org.gnome.Ptyxis/palettes/Coreflame.palette"
    for d in gtksourceview-5 libgedit-gtksourceview-300; do
        rm -f "$data/$d/styles/coreflame-light.xml" "$data/$d/styles/coreflame-dark.xml"
    done
    if [ -f "$state/gsettings.before" ]; then
        while IFS='	' read -r schema key value; do
            gsettings set "$schema" "$key" "$value" 2> /dev/null
        done < "$state/gsettings.before"
        rm -f "$state/gsettings.before"
    fi
    # Brave and Chrome: their own theme again.
    sh "$0" browser off
    # Fastfetch: put your own config back in place of the form's.
    if [ -L "$home_cfg/fastfetch/config.jsonc" ] && [ -f "$state/fastfetch-config.jsonc.before" ]; then
        rm -f "$home_cfg/fastfetch/config.jsonc" && cp "$state/fastfetch-config.jsonc.before" "$home_cfg/fastfetch/config.jsonc"
    fi
    for v in 3 4; do
        dir="$home_cfg/gtk-$v.0"
        if [ -f "$state/gtk$v-gtk.css.before" ]; then
            cp "$state/gtk$v-gtk.css.before" "$dir/gtk.css" && rm -f "$state/gtk$v-gtk.css.before"
        elif grep -q "coreflame" "$dir/gtk.css" 2> /dev/null; then
            # nothing of yours was there: leave DMS's plain colour import
            printf '@import url("dank-colors.css");\n' > "$dir/gtk.css"
        fi
        rm -f "$dir/coreflame-form.css"
    done
    ;;

# Run by the shell on each form change (and by `coreflame.sh apps`): Ptyxis's palette and the text
# editors' light and dark schemes become the form's (tools/readable-forms.py writes them), wherever
# those apps keep theirs.
#   guard.sh links <form> <shell assets dir>
links)
    form="${2:-}" assets="${3:-}"
    case "$form" in phainon | khaslana | reaver) ;; *) exit 2 ;; esac
    data="${XDG_DATA_HOME:-$HOME/.local/share}"
    [ -d "$data/org.gnome.Ptyxis/palettes" ] && ln -sfn "$assets/ptyxis/$form.palette" "$data/org.gnome.Ptyxis/palettes/Coreflame.palette"
    for d in gtksourceview-5 libgedit-gtksourceview-300; do
        [ -d "$data/$d/styles" ] || continue
        for mode in light dark; do
            ln -sfn "$assets/$d/$form-$mode.xml" "$data/$d/styles/coreflame-$mode.xml"
        done
    done
    exit 0
    ;;

# Run by matugen after it writes the form's colour to the given file (or with "off"): hands it to the
# root-owned helper tools/system-setup.sh installs, then has running Brave and Chrome reread it.
#   guard.sh browser <colour file> | off
browser)
    helper=/usr/local/sbin/coreflame-browser-theme
    [ -x "$helper" ] || exit 0
    if [ "${2:-}" = off ]; then
        colour=off
    else
        colour=$(head -c 7 "${2:-/dev/null}" 2> /dev/null)
    fi
    sudo -n "$helper" "$colour" 2> /dev/null || exit 0
    # Only browsers that are open; the others read the policy when they start.
    refreshed=""
    for pair in brave:brave-browser-nightly brave:brave-browser chrome:google-chrome; do
        proc=${pair%%:*} cmd=${pair#*:}
        case " $refreshed " in *" $proc "*) continue ;; esac
        pgrep -x "$proc" > /dev/null && command -v "$cmd" > /dev/null || continue
        timeout 10 "$cmd" --refresh-platform-policy --no-startup-window > /dev/null 2>&1
        refreshed="$refreshed $proc"
    done
    exit 0
    ;;

check)
    # Only meaningful while the Coreflame interface is the one being loaded.
    [ -n "${DMS_SHELL_DIR:-}" ] || exit 0
    tries=0
    answer=""
    while [ "$tries" -lt 30 ]; do
        answer=$(ipc form get)
        case "$answer" in
        off | phainon | khaslana | reaver) break ;;
        esac
        answer=""
        tries=$((tries + 1))
        sleep 1
    done
    if [ -z "$answer" ]; then
        say "check failed: the shell did not answer within 30 s"
        exit 1
    fi
    # With a form active, the island and corner tabs must exist. niri lists them as a layer.
    if [ "$answer" != off ] && [ -n "${NIRI_SOCKET:-}" ]; then
        tries=0
        while [ "$tries" -lt 15 ]; do
            if niri msg -j layers 2>/dev/null | grep -q '"coreflame:chrome"'; then
                date +%s > "$state/started-ok"
                exit 0
            fi
            tries=$((tries + 1))
            sleep 1
        done
        say "check failed: the shell answered but never drew the island and corners"
        exit 1
    fi
    date +%s > "$state/started-ok"
    exit 0
    ;;

preselect)
    # This start has not passed its check yet.
    rm -f "$state/started-ok"
    # Run by systemd just before DMS starts. When forms follow the clock, start straight in this
    # hour's form, so the shell draws it first time: no switch at login, one theme build, the right
    # wallpaper from the first frame. Same rule as Form.scheduledForm; the sun mode is left to the shell.
    python3 -I - "$settings" "$session" "$state/schedule.json" "$HOME/Pictures/Phainon" << 'EOF'
import json, os, sys, time
settings, session, schedule, walls = sys.argv[1:5]
try:
    s = json.load(open(schedule))
    cfg = json.load(open(settings))
    ses = json.load(open(session))
except Exception:
    sys.exit(0)
if not s.get("enabled") or s.get("sun") or "coreflame" not in str(cfg.get("customThemeFile", "")):
    sys.exit(0)
defaults = {"phainon": "08:00", "khaslana": "17:00", "reaver": "01:00"}
def minutes(form):
    for value in (s.get(form), defaults[form]):
        try:
            h, m = str(value).split(":")
            return int(h) * 60 + int(m)
        except ValueError:
            pass
now = time.localtime()
at = now.tm_hour * 60 + now.tm_min
starts = sorted(((f, minutes(f)) for f in ("phainon", "khaslana", "reaver")), key=lambda x: x[1])
# Before the first start of the day, the last one of yesterday still holds.
pick = starts[-1][0]
for form, start in starts:
    if start <= at:
        pick = form
variants = cfg.get("registryThemeVariants") or {}
wall = os.path.join(walls, {"phainon": "phianon.png", "khaslana": "khaslana.png", "reaver": "flame reaver.jpeg"}[pick])
def save(path, data):
    tmp = path + ".coreflame-tmp"
    with open(tmp, "w") as f:
        json.dump(data, f, indent=2, ensure_ascii=False)
    os.replace(tmp, path)
if variants.get("coreflame") != pick:
    variants["coreflame"] = pick
    cfg["registryThemeVariants"] = variants
    save(settings, cfg)
light = pick == "phainon"
if ses.get("isLightMode") != light or (os.path.exists(wall) and ses.get("wallpaperPath") != wall):
    ses["isLightMode"] = light
    if os.path.exists(wall):
        ses["wallpaperPath"] = wall
    save(session, ses)
print(pick)
EOF
    exit 0
    ;;

fallback)
    # Run by systemd (no reason given): niri quitting at logout or reboot takes the shell down with
    # it (exit 1 once the display is gone). That is the session ending, not Coreflame failing, so
    # the rice stays armed for the next login.
    if [ -z "${2:-}" ]; then
        tries=0
        while [ "$tries" -lt 6 ]; do
            if ! systemctl --user is-active --quiet graphical-session.target || ! pgrep -u "$(id -u)" -x niri > /dev/null; then
                say "DMS stopped because the session is ending; Coreflame stays on"
                exit 0
            fi
            tries=$((tries + 1))
            sleep 0.5
        done
    fi
    # A shell that passed its start check and crashed later hit a runtime bug (a Qt crash, say),
    # not a broken interface: it gets one fresh start. A second crash within 10 minutes falls back.
    if [ -z "${2:-}" ] && [ -f "$state/started-ok" ]; then
        now=$(date +%s)
        last=$(cat "$state/last-crash" 2>/dev/null)
        case "$last" in '' | *[!0-9]*) last=0 ;; esac
        echo "$now" > "$state/last-crash"
        if [ $((now - last)) -gt 600 ]; then
            say "the Coreflame shell crashed after a good start; starting it again"
            rm -f "$state/started-ok"
            systemctl --user reset-failed dms.service 2>/dev/null
            systemctl --user start dms.service && exit 0
            say "it did not start again"
        fi
    fi
    say "falling back to stock DMS (${2:-DMS failed while the Coreflame interface was on})"
    systemctl --user stop dms.service 2>/dev/null
    rm -f "$dropin"
    systemctl --user daemon-reload
    # Put the remembered theme settings back while nothing is running.
    if [ -f "$state/before.json" ]; then
        python3 -I - "$settings" "$session" "$state/before.json" << 'EOF' && say "theme, wallpaper, icon and colour-scheme settings restored"
import json, os, subprocess, sys
settings, session, before = sys.argv[1:4]
b = json.load(open(before))

def patch(path, values):
    try:
        data = json.load(open(path))
    except Exception:
        return
    for k, v in (values or {}).items():
        if v is None:
            data.pop(k, None)
        else:
            data[k] = v
    tmp = path + ".coreflame-tmp"
    with open(tmp, "w") as f:
        json.dump(data, f, indent=2, ensure_ascii=False)
    os.replace(tmp, path)

patch(settings, b.get("settings"))
patch(session, b.get("session"))
for key, value in (b.get("gsettings") or {}).items():
    if value:
        subprocess.run(["gsettings", "set", "org.gnome.desktop.interface", key, value])
EOF
    fi
    sh "$0" gtk-off
    systemctl --user reset-failed dms.service 2>/dev/null
    systemctl --user start dms.service
    tries=0
    while [ "$tries" -lt 40 ]; do
        if systemctl --user is-active --quiet dms.service; then
            say "stock DMS is running again"
            case "${2:-}" in
            requested*) notify-send -a Coreflame "Back on stock DMS" "As you asked. Your earlier theme settings are restored." 2>/dev/null ;;
            *) notify-send -a Coreflame "Coreflame stopped" "Something failed, so your usual DMS is back. Details: $log" 2>/dev/null ;;
            esac
            exit 0
        fi
        tries=$((tries + 1))
        sleep 1
    done
    say "stock DMS did not come back within 40 s"
    exit 1
    ;;

*)
    echo "usage: $0 snapshot | preselect | check | fallback [reason] | gtk-on [stylesheet] | gtk-off | links <form> <assets> | browser <file>|off" >&2
    exit 2
    ;;
esac
