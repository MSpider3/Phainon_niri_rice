#!/bin/sh
# tools/app-themes.py must keep the user's own matugen and mpv settings, stay idempotent, and
# put mpv's include where mpv reads it for every file (before the first [profile]).
#   usage: sh dev/tests/app_themes_test.sh
set -u
here=$(cd "$(dirname "$0")/../.." && pwd)
fails=0
t=$(mktemp -d)
vault="$t/My Notes's vault"
mkdir -p "$t/cfg/coreflame/matugen" && : > "$t/cfg/coreflame/matugen/old-copy.css" && mkdir -p "$t/bin" "$t/cfg/mpv" "$t/cfg/matugen" "$vault/.obsidian" "$t/.var/app/md.obsidian.Obsidian/config/obsidian"
for b in mpv gnome-text-editor gedit brave-browser qt6ct; do printf '#!/bin/sh\n' > "$t/bin/$b" && chmod +x "$t/bin/$b"; done
mkdir -p "$t/cfg/qt6ct" "$t/.local/share/flatpak/app/dev.vencord.Vesktop" "$t/.var/app/dev.vencord.Vesktop/config/vesktop/settings"
printf '[Appearance]\nicon_theme=Mine\n' > "$t/cfg/qt6ct/qt6ct.conf"
printf '{"autoUpdate": false, "enabledThemes": ["other.css"]}\n' > "$t/.var/app/dev.vencord.Vesktop/config/vesktop/settings/settings.json"
mkdir -p "$t/shell/matugen/templates" && printf '/* vesktop */\n' > "$t/shell/matugen/templates/vesktop.css"
mkdir -p "$t/cfg/kitty" "$t/.vscode/extensions/danklinux.dms-theme-0.0.3" "$t/.editor2/extensions/danklinux.dms-theme-0.0.3" "$t/shell/matugen/templates"
printf 'font_size 12\ninclude dank-theme.conf\n' > "$t/cfg/kitty/kitty.conf"
for v in default dark light; do printf '{}\n' > "$t/shell/matugen/templates/vscode-color-theme-$v.json"; done
printf 'hwdec=vaapi\n\n[av1]\nhwdec=no\n' > "$t/cfg/mpv/mpv.conf"
printf '[config]\n\n[templates.mine]\ninput_path = "a"\noutput_path = "b"\n' > "$t/cfg/matugen/config.toml"
python3 -c 'import json,sys; json.dump({"vaults": {"x": {"path": sys.argv[1]}, "y": {"path": "/nonexistent"}}}, open(sys.argv[2], "w"))' \
    "$vault" "$t/.var/app/md.obsidian.Obsidian/config/obsidian/obsidian.json"

for run in 1 2; do
    HOME="$t" XDG_DATA_HOME="$t/.local/share" PATH="$t/bin:$PATH" python3 -I "$here/tools/app-themes.py" "$here/dms-config/matugen" "$t/cfg" "$t/cfg/coreflame" "$t/shell" > /dev/null || fails=$((fails + 1))
done

check() {
    if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fails=$((fails + 1)); fi
}
toml="$t/cfg/matugen/config.toml"
check "user's own template kept" 'grep -q "templates.mine" "$toml"'
check "one Coreflame block after two runs" '[ "$(grep -c ">>> coreflame" "$toml")" = 1 ]'
check "config.toml parses as TOML" 'python3 -c "import tomllib,sys; tomllib.load(open(sys.argv[1],\"rb\"))" "$toml"'
check "vault with a space and quote links to the one Obsidian theme" '[ "$(readlink "$vault/.obsidian/themes/Coreflame/theme.css")" = "$t/cfg/coreflame/obsidian/theme.css" ]'
check "matugen never writes into a vault (a drive not mounted at login fails every app's colours)" '! grep -q "obsidian/themes" "$toml" && grep -q "coreflame/obsidian/theme.css" "$toml"'
check "missing vault skipped" '[ ! -e /nonexistent ] && [ "$(grep -c cfobsidian "$toml")" = 1 ]'
check "Obsidian manifest written" '[ -f "$vault/.obsidian/themes/Coreflame/manifest.json" ]'
check "mpv include once, before the first profile" '[ "$(grep -c coreflame-colors "$t/cfg/mpv/mpv.conf")" = 1 ] && awk "/coreflame-colors/{i=NR} /^\\[/{if(!p)p=NR} END{exit !(i && i<p)}" "$t/cfg/mpv/mpv.conf"'
check "mpv settings kept" 'grep -q "^hwdec=vaapi" "$t/cfg/mpv/mpv.conf" && grep -q "^\[av1\]" "$t/cfg/mpv/mpv.conf"'
check "Telegram template lines are all key: value;" '! tail -n +2 "$here/dms-config/matugen/telegram.tdesktop-palette" | grep -vqE "^[A-Za-z0-9_]+: [^;]+;$"'
check "kitty include once, after DMS's theme" '[ "$(grep -c "^include coreflame-form.conf" "$t/cfg/kitty/kitty.conf")" = 1 ] && [ "$(tail -n 1 "$t/cfg/kitty/kitty.conf")" = "include coreflame-form.conf" ]'
check "extra editor profile gets the VS Code theme" 'grep -q "editor2/extensions/danklinux.dms-theme-0.0.3/themes/dankshell-dark.json" "$toml"'
check "editor DMS writes itself is skipped" '! grep -q "/.vscode/" "$toml"'
check "committed kitty, Ptyxis and editor colours match the generator (and so pass its contrast check)" 'python3 -I -B -c "
import importlib.util, json, os, sys
root = sys.argv[1]
spec = importlib.util.spec_from_file_location(\"k\", root + \"/tools/readable-forms.py\"); k = importlib.util.module_from_spec(spec); spec.loader.exec_module(k)
for v in json.load(open(root + \"/dms-config/theme/coreflame/theme.json\"))[\"variants\"][\"options\"]:
    dark = v[\"id\"] != \"phainon\"
    p = v[\"dark\" if dark else \"light\"]
    assert open(root + \"/overlay/assets/coreflame/kitty/\" + v[\"id\"] + \".conf\").read() == k.form_conf(v[\"id\"], p, dark), v[\"id\"]
    assert open(root + \"/overlay/assets/coreflame/ptyxis/\" + v[\"id\"] + \".palette\").read() == k.ptyxis_palette(v[\"id\"], p, dark), v[\"id\"]
    for app, gedit in k.EDITORS:
        for mode in (\"light\", \"dark\"):
            assert open(root + \"/overlay/assets/coreflame/\" + app + \"/\" + v[\"id\"] + \"-\" + mode + \".xml\").read() == k.editor_scheme(mode, v[mode], gedit), (app, v[\"id\"], mode)
" "$here"'
for d in gtksourceview-5 libgedit-gtksourceview-300; do
    check "$d: styles folder made for the shell's links" '[ -d "$t/.local/share/$d/styles" ]'
done
# The committed schemes, each loaded by the library its editor uses (one library per process).
for lib in 5:gtksourceview-5 300:libgedit-gtksourceview-300; do
    for form in phainon khaslana reaver; do
        mkdir -p "$t/load-${lib#*:}/$form"
        for mode in light dark; do cp "$here/overlay/assets/coreflame/${lib#*:}/$form-$mode.xml" "$t/load-${lib#*:}/$form/coreflame-$mode.xml"; done
    done
    check "every form's schemes load in GtkSource ${lib%%:*}" 'python3 -I -B -c "
import sys, glob, gi
gi.require_version(\"GtkSource\", sys.argv[1])
from gi.repository import GtkSource
for form in (\"phainon\", \"khaslana\", \"reaver\"):
    m = GtkSource.StyleSchemeManager.new(); m.set_search_path([sys.argv[3] + \"/\" + form])
    for mode in (\"light\", \"dark\"):
        assert m.get_scheme(\"coreflame-\" + mode), (form, mode)
" "${lib%%:*}" "$here/overlay/assets/coreflame/${lib#*:}" "$t/load-${lib#*:}"' 
done
check "guard.sh links points Ptyxis and both editors at the form" '
    mkdir -p "$t/links/org.gnome.Ptyxis/palettes" "$t/links/gtksourceview-5/styles" &&
    XDG_DATA_HOME="$t/links" XDG_CONFIG_HOME="$t/links-cfg" sh "$here/tools/guard.sh" links reaver /assets &&
    [ "$(readlink "$t/links/org.gnome.Ptyxis/palettes/Coreflame.palette")" = /assets/ptyxis/reaver.palette ] &&
    [ "$(readlink "$t/links/gtksourceview-5/styles/coreflame-dark.xml")" = /assets/gtksourceview-5/reaver-dark.xml ] &&
    [ ! -e "$t/links/libgedit-gtksourceview-300" ]'
check "kept templates never look like the real files (Telegram's picker)" '[ -z "$(ls "$t/cfg/coreflame/matugen" | grep -v "\.template$")" ] && [ -f "$t/cfg/coreflame/matugen/telegram.tdesktop-palette.template" ]'
check "browser colour goes through guard.sh" 'grep -q "post_hook = .*guard.sh.* browser " "$toml"'
check "qt6ct: palette set, icon theme kept" 'grep -q "^custom_palette=true" "$t/cfg/qt6ct/qt6ct.conf" && grep -q "^icon_theme=Mine" "$t/cfg/qt6ct/qt6ct.conf" && grep -q "QT_QPA_PLATFORMTHEME=qt6ct" "$t/cfg/environment.d/90-coreflame-qt.conf"'
check "Vesktop (Flathub): theme written in the sandbox and switched on, settings kept" 'grep -q "dev.vencord.Vesktop/config/vesktop/themes/dank-discord.css" "$toml" && python3 -c "import json,sys; s=json.load(open(sys.argv[1])); assert s[\"autoUpdate\"] is False and s[\"enabledThemes\"] == [\"other.css\", \"dank-discord.css\"]" "$t/.var/app/dev.vencord.Vesktop/config/vesktop/settings/settings.json"'

# The root helper accepts one colour and nothing else.
helper="$here/tools/coreflame-browser-theme"
policy="$t/root/etc/brave/policies/managed/coreflame.json"
check "browser helper writes the colour for Brave and Chrome" 'COREFLAME_POLICY_ROOT="$t/root" sh "$helper" "#1a2B3c" && python3 -c "import json,sys; assert json.load(open(sys.argv[1])) == {\"BrowserThemeColor\": \"#1a2B3c\"}" "$policy" && [ -f "$t/root/etc/opt/chrome/policies/managed/coreflame.json" ]'
for bad in "#12345g" "#1234567" "red" '#123456", "ExtensionInstallForcelist": "x'; do
    check "browser helper refuses $bad" '! COREFLAME_POLICY_ROOT="$t/root" sh "$helper" "$bad" 2> /dev/null && grep -q "#1a2B3c" "$policy"'
done
check "browser helper refuses extra arguments" '! COREFLAME_POLICY_ROOT="$t/root" sh "$helper" "#123456" x 2> /dev/null'
check "browser helper off removes the policy" 'COREFLAME_POLICY_ROOT="$t/root" sh "$helper" off && [ ! -f "$policy" ]'
rm -rf "$t"
exit "$fails"
