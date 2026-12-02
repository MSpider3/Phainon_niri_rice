#!/usr/bin/env python3
# Gives the form colours to apps DMS has no template for: mpv (uosc), Telegram, Obsidian, Vesktop from
# Flathub, Brave and Chrome (through guard.sh browser); sets up qt6ct and the text editors' folders.
# Adds Coreflame's templates to matugen's user config (inside a marked block; the rest of the file is
# left alone), so DMS rewrites them on every form change. Run by `coreflame.sh apps`.
#   usage: app-themes.py <templates dir> <config home> <coreflame state dir> [shell dir]
import configparser
import glob
import io
import json
import os
import re
import shutil
import sys

BEGIN, END = "# >>> coreflame (written by coreflame.sh apps)", "# <<< coreflame"
MPV_INCLUDE = 'include="~~/coreflame-colors.conf"'
KITTY_INCLUDE = "include coreflame-form.conf"
# Editor folders DMS writes its VS Code theme into itself; any other one with the extension
# (a second profile with its own --extensions-dir) gets Coreflame's copy of DMS's templates.
DMS_EDITORS = (".vscode", ".antigravity-ide")


def write(path, text):
    tmp = path + ".coreflame-tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        f.write(text)
    os.replace(tmp, path)


def flatpak(app):
    roots = ("/var/lib/flatpak/app", os.path.expanduser("~/.local/share/flatpak/app"))
    return any(os.path.isdir(os.path.join(r, app)) for r in roots)


def mpv_include(conf):
    """The include must come before the first [profile] section, or it only applies in that profile."""
    text = open(conf, encoding="utf-8").read() if os.path.exists(conf) else ""
    if MPV_INCLUDE in text:
        return
    lines = text.splitlines(keepends=True)
    at = next((i for i, l in enumerate(lines) if re.match(r"\s*\[", l)), len(lines))
    block = ["\n" if at and lines[at - 1].strip() else "", "# Coreflame form colours (coreflame.sh apps)\n", MPV_INCLUDE + "\n\n"]
    write(conf, "".join(lines[:at] + block + lines[at:]).lstrip("\n"))


def kitty_include(conf):
    """Last in the file, so the form's readable colours win over DMS's dank-theme.conf."""
    text = open(conf, encoding="utf-8").read()
    if KITTY_INCLUDE in text.splitlines():
        return
    write(conf, text.rstrip("\n") + "\n\n# Coreflame: the form's colours, readable in every form (coreflame.sh apps)\n" + KITTY_INCLUDE + "\n")


def qt6ct(cfg):
    """Qt apps take DMS's qt6ct colours (qt6ct/colors/matugen.conf) once qt6ct is their platform theme.
    The rest of qt6ct.conf (DMS keeps the icon theme there) is left as it is."""
    env = os.path.join(cfg, "environment.d", "90-coreflame-qt.conf")
    if not os.path.exists(env):
        os.makedirs(os.path.dirname(env), exist_ok=True)
        write(env, "# Coreflame (coreflame.sh apps): Qt apps use qt6ct, which DMS colours. From the next login.\nQT_QPA_PLATFORMTHEME=qt6ct\n")
    conf = os.path.join(cfg, "qt6ct", "qt6ct.conf")
    c = configparser.ConfigParser(interpolation=None)
    c.optionxform = str  # QSettings keys are case-sensitive
    c.read(conf, encoding="utf-8")
    if not c.has_section("Appearance"):
        c.add_section("Appearance")
    a = c["Appearance"]
    before = dict(a)
    a["custom_palette"] = "true"
    a["color_scheme_path"] = os.path.join(cfg, "qt6ct", "colors", "matugen.conf")
    if "style" not in a:
        a["style"] = "Breeze" if glob.glob("/usr/lib*/qt6/plugins/styles/breeze6.so") else "Fusion"
    if dict(a) != before:
        os.makedirs(os.path.dirname(conf), exist_ok=True)
        out = io.StringIO()
        c.write(out, space_around_delimiters=False)
        write(conf, out.getvalue())


def shell_quote(path):
    return "'" + path.replace("'", "'\\''") + "'"


def enable_theme(settings, theme):
    """Adds the theme to Vencord's enabled themes, keeping every other setting."""
    try:
        s = json.load(open(settings, encoding="utf-8"))
    except FileNotFoundError:
        s = {}  # first start: Vencord fills in its defaults around this
    if theme not in s.setdefault("enabledThemes", []):
        s["enabledThemes"].append(theme)
        os.makedirs(os.path.dirname(settings), exist_ok=True)
        write(settings, json.dumps(s, indent=4) + "\n")


def vaults(cfg):
    for listing in (os.path.expanduser("~/.var/app/md.obsidian.Obsidian/config/obsidian/obsidian.json"), os.path.join(cfg, "obsidian/obsidian.json")):
        if os.path.exists(listing):
            for v in json.load(open(listing)).get("vaults", {}).values():
                if os.path.isdir(os.path.join(v.get("path", ""), ".obsidian")):
                    yield v["path"]


def main(src, cfg, state, shell=None):
    keep = os.path.join(state, "matugen")
    os.makedirs(keep, exist_ok=True)
    # Kept copies end in .template, so a file picker (Telegram's "Choose from file") never offers an
    # unfilled one beside the real file; this clears copies made under their own names before.
    for old in os.listdir(keep):
        if not old.endswith(".template"):
            os.remove(os.path.join(keep, old))
    templates = []  # (name, template file, output path)
    sources = {}  # template file -> folder it is copied from (src unless noted)
    hooks = {}  # template name -> command matugen runs after writing it
    data = os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share")

    # kitty's colours are per-form files the shell links in; this only makes kitty read them.
    if os.path.exists(os.path.join(cfg, "kitty", "kitty.conf")):
        kitty_include(os.path.join(cfg, "kitty", "kitty.conf"))

    editors = [] if not shell else sorted(
        e for e in glob.glob(os.path.expanduser("~/.*/extensions/danklinux.dms-theme-*"))
        if os.path.relpath(e, os.path.expanduser("~")).split(os.sep)[0] not in DMS_EDITORS)
    for i, ext in enumerate(editors):
        for variant in ("default", "dark", "light"):
            name = f"vscode-color-theme-{variant}.json"
            sources[name] = os.path.join(shell, "matugen", "templates")
            templates.append((f"cfeditor{i}{variant}", name, os.path.join(ext, "themes", f"dankshell-{variant}.json")))

    if shutil.which("mpv"):
        mpv = os.path.join(cfg, "mpv")
        os.makedirs(mpv, exist_ok=True)
        templates.append(("cfmpv", "mpv-colors.conf", os.path.join(mpv, "coreflame-colors.conf")))
        mpv_include(os.path.join(mpv, "mpv.conf"))

    if shutil.which("telegram-desktop") or flatpak("org.telegram.desktop"):
        os.makedirs(os.path.join(state, "telegram"), exist_ok=True)
        templates.append(("cftelegram", "telegram.tdesktop-palette", os.path.join(state, "telegram", "coreflame.tdesktop-palette")))

    # GNOME Text Editor and gedit: the shell links the form's contrast-checked schemes into these
    # folders on each form change (guard.sh links); they only need to exist.
    for app, d in (("gnome-text-editor", "gtksourceview-5"), ("gedit", "libgedit-gtksourceview-300")):
        if shutil.which(app):
            os.makedirs(os.path.join(data, d, "styles"), exist_ok=True)

    # Vesktop from Flathub keeps its config in the sandbox, where DMS's own Vesktop template does not
    # look: the same template, written there, and switched on in Vencord's settings.
    vesktop = os.path.expanduser("~/.var/app/dev.vencord.Vesktop/config/vesktop")
    if shell and flatpak("dev.vencord.Vesktop"):
        os.makedirs(os.path.join(vesktop, "themes"), exist_ok=True)
        sources["vesktop.css"] = os.path.join(shell, "matugen", "templates")
        templates.append(("cfvesktop", "vesktop.css", os.path.join(vesktop, "themes", "dank-discord.css")))
        enable_theme(os.path.join(vesktop, "settings", "settings.json"), "dank-discord.css")

    # Brave and Chrome: matugen writes the colour, guard.sh hands it to the root-owned
    # helper that writes the browsers' theme policy (see tools/system-setup.sh).
    if shutil.which("brave-browser") or shutil.which("brave-browser-nightly") or shutil.which("google-chrome"):
        out = os.path.join(state, "browser-theme")
        templates.append(("cfbrowser", "browser-theme", out))
        hooks["cfbrowser"] = f"sh {shell_quote(os.path.join(state, 'guard.sh'))} browser {shell_quote(out)}"

    if shutil.which("qt6ct"):
        qt6ct(cfg)

    # Obsidian: matugen writes one theme here, and each vault's theme.css links to it. Writing into the
    # vaults directly failed the whole colour run (every app's) whenever a vault's drive was not
    # mounted yet, as at login.
    found = list(dict.fromkeys(vaults(cfg)))
    if found:
        shared = os.path.join(state, "obsidian", "theme.css")
        os.makedirs(os.path.dirname(shared), exist_ok=True)
        templates.append(("cfobsidian", "obsidian-theme.css", shared))
    for vault in found:
        theme = os.path.join(vault, ".obsidian", "themes", "Coreflame")
        os.makedirs(theme, exist_ok=True)
        write(os.path.join(theme, "manifest.json"), json.dumps({"name": "Coreflame", "version": "1.0.0", "minAppVersion": "1.0.0", "author": "Coreflame"}, indent=2) + "\n")
        link = os.path.join(theme, "theme.css")
        os.symlink(shared, link + ".coreflame-tmp")
        os.replace(link + ".coreflame-tmp", link)

    for _, name, _ in templates:
        shutil.copy(os.path.join(sources.get(name, src), name), os.path.join(keep, name + ".template"))

    # json.dumps gives valid TOML basic strings, so paths with spaces or quotes are safe.
    block = [BEGIN]
    for name, tmpl, out in templates:
        block += [f"[templates.{name}]", "input_path = " + json.dumps(os.path.join(keep, tmpl + ".template")), "output_path = " + json.dumps(out)]
        block += ["post_hook = " + json.dumps(hooks[name])] if name in hooks else []
        block.append("")
    block.append(END)

    toml = os.path.join(cfg, "matugen", "config.toml")
    os.makedirs(os.path.dirname(toml), exist_ok=True)
    text = open(toml, encoding="utf-8").read() if os.path.exists(toml) else "[config]\n"
    text = re.sub(re.escape(BEGIN) + r".*?" + re.escape(END) + r"\n?", "", text, flags=re.S).rstrip("\n") + "\n\n"
    write(toml, text + "\n".join(block) + "\n")

    labels = {"cfmpv": "mpv", "cftelegram": "Telegram", "cfvesktop": "Vesktop", "cfbrowser": "Brave/Chrome"}
    names = [labels[t[0]] for t in templates if t[0] in labels]
    if found:
        names.append(f"Obsidian ({len(found)} vault{'s' if len(found) != 1 else ''})")
    if editors:
        names.append(f"{len(editors)} more editor profile{'s' if len(editors) != 1 else ''}")
    print("Coreflame themes for: " + (", ".join(names) or "none of mpv, Telegram, Obsidian found"))


if __name__ == "__main__":
    main(*sys.argv[1:5])
