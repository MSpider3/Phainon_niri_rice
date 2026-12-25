#!/usr/bin/env python3
"""Build the README in the rice's three forms from .readme/text.md.

Every block of text is drawn as an SVG card in each form (.readme/<card>-<form>.svg), because
GitHub gives a README no fonts or colours of its own. Commands stay real code blocks and each
card's links sit in a row under it. Writes README.md (Phainon in GitHub's light mode, Khaslana in
dark mode) and forms/<form>.md (one whole page per form). Fonts from fonts/ and the screenshots
are embedded, since GitHub shows SVGs as images and loads nothing else. Only ornaments move, so
a viewer that never plays animations still shows every word.
Needs fontTools, brotli and Pillow. Usage: python3 tools/readme_cards.py"""
import base64, glob, html, io, os, re, sys
import xml.etree.ElementTree as ET
from fontTools import subset
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, ".readme")
SOURCE = os.path.join(OUT, "text.md")
FORMS = ["phainon", "khaslana", "reaver"]
FONTS = {  # family -> (file, weight for variable fonts)
    "cin": ("Cinzel[wght].ttf", 600),
    "mar": ("Marcellus-Regular.ttf", None),
    "cor": ("CormorantGaramond-Italic[wght].ttf", 500),
    "cha": ("ChakraPetch-Medium.ttf", None),
    "chb": ("ChakraPetch-SemiBold.ttf", None),
    "cfd": ("CoreflameDisplay-Regular.ttf", None),
    "cfb": ("CoreflameDisplay-Bold.ttf", None),
}
FALLBACK = {"cfd", "cfb"}  # Coreflame Display lacks ~ ` … and curly quotes; Chakra Petch fills in
# Lines from Form.qml only (Form.formLine); never write new ones here.
LINE = {"phainon": "Light up the dawn!", "khaslana": "I will never yield to such a fate.",
        "reaver": "the flame-chase will not end..."}
SUB = "A niri desktop in three forms, built on DankMaterialShell"
REDUCED = "@media (prefers-reduced-motion: reduce){*{animation:none!important}}"
THEMES = {
    "phainon": dict(bg="#F7F3E8", tile="#EFEADB", ink="#1E2752", title="#334786", accent="#A87A22",
                    link="#80590F", muted="#4A5484", line="#A08556", glow="#F1DA4F", head="cin",
                    body="mar", bold="cin", code="cha", case=None, shape="round",
                    name=("cin", 17, ""), button=(18, 0)),
    "khaslana": dict(bg="#070912", tile="#0E1224", ink="#F1E9C9", title="#D4B14A", accent="#E5544C",
                     link="#F07A70", muted="#B9B3CF", line="#947138", glow="#D4B14A", head="cin",
                     body="cha", bold="chb", code="cha", case="upper", shape="cut",
                     name=("cha", 15, 'letter-spacing="1"'), button=(14, 2)),
    "reaver": dict(bg="#0E0F0F", tile="#1A1B1D", ink="#C7C9DC", title="#B9AF93", accent="#7A6AA8",
                   link="#A496D0", muted="#9197A3", line="#5A6068", glow="#7A6AA8", head="cfd",
                   body="cfd", bold="cfb", code="cfd", case="lower", shape="slab",
                   name=("cfd", 17, ""), button=(17, 1)),
}
_fonts, _cmaps = {}, {}


def font(family):
    if family not in _fonts:
        path, weight = FONTS[family]
        f = TTFont(os.path.join(ROOT, "fonts", path))
        _fonts[family] = instancer.instantiateVariableFont(f, {"wght": weight}) if weight else f
        _cmaps[family] = _fonts[family].getBestCmap()
    return _fonts[family]


def width(family, words, size, spacing=0):
    font(family)
    units = 0
    for c in words:
        fam = "cha" if family in FALLBACK and ord(c) not in _cmaps[family] else family
        f = font(fam)
        units += f["hmtx"][_cmaps[fam].get(ord(c), ".notdef")][0] * 1000 / f["head"].unitsPerEm
    return units * size / 1000 + spacing * len(words)


def wrap(family, words, size, room):
    lines, line = [], ""
    for word in words.split():
        trial = f"{line} {word}".strip()
        if line and width(family, trial, size) > room:
            lines.append(line)
            trial = word
        line = trial
    return lines + [line]


def font_face(family, chars):
    f = TTFont(os.path.join(ROOT, "fonts", FONTS[family][0]))
    if FONTS[family][1]:
        f = instancer.instantiateVariableFont(f, {"wght": FONTS[family][1]})
    opts = subset.Options()
    opts.flavor = "woff2"
    opts.layout_features = ["kern", "liga"]
    sub = subset.Subsetter(opts)
    sub.populate(text=chars)
    sub.subset(f)
    buf = io.BytesIO()
    f.flavor = "woff2"
    f.save(buf)
    data = base64.b64encode(buf.getvalue()).decode()
    return f"@font-face{{font-family:{family};src:url(data:font/woff2;base64,{data}) format('woff2')}}"


def svg(w, h, name, body, css=""):
    chars = {f: "" for f in FONTS}
    for family, words in re.findall(r'<(?:text|tspan)\b[^>]*class="(\w+)[^"]*"[^>]*>([^<]*)', body):
        words = html.unescape(words)
        chars[family] += words
        if family in FALLBACK:
            font(family)
            chars["cha"] += "".join(c for c in words if ord(c) not in _cmaps[family])
    faces = "".join(font_face(f, c) for f, c in chars.items() if c)
    rules = "".join(f".{f}{{font-family:{f}{',cha' if f in FALLBACK else ''}}}" for f in FONTS)
    name = html.escape(name)
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {w:.0f} {h:.0f}" width="{w:.0f}" '
            f'height="{h:.0f}" role="img" aria-label="{name}"><title>{name}</title>'
            f"<style>{faces}{rules}{css}{REDUCED}</style>{body}</svg>")


def text(x, y, family, size, fill, words, extra="", cls=""):
    return (f'<text x="{x:.1f}" y="{y:.1f}" class="{family}{cls}" font-size="{size}" fill="{fill}" {extra}>'
            f"{html.escape(words)}</text>")


def label(t, words):
    return {"upper": words.upper(), "lower": words.lower()}.get(t["case"], words)


def panel(t, x, y, w, h, fill=None, r=28):
    fill, stroke = fill or t["bg"], t["line"]
    end = f'" fill="{fill}" stroke="{stroke}" stroke-width="1.5"/>'
    if t["shape"] == "round":
        return f'<rect x="{x}" y="{y}" width="{w:.1f}" height="{h:.1f}" rx="{r}{end}'
    X, Y = x + w, y + h
    if t["shape"] == "cut":
        c = r * 0.8
        return (f'<path d="M{x + c:.1f} {y}H{X - c:.1f}L{X:.1f} {y + c:.1f}V{Y - c:.1f}L{X - c:.1f} {Y:.1f}'
                f'H{x + c:.1f}L{x} {Y - c:.1f}V{y + c:.1f}Z{end}')
    if r < 24:  # the Flame Reaver: square slabs, the big ones with a torn corner
        return f'<rect x="{x}" y="{y}" width="{w:.1f}" height="{h:.1f}{end}'
    return (f'<path d="M{x} {y}H{X:.1f}V{Y - 26:.1f}L{X - 8:.1f} {Y - 17:.1f}L{X - 13:.1f} {Y - 22:.1f}'
            f'L{X - 21:.1f} {Y - 7:.1f}L{X - 27:.1f} {Y - 12:.1f}L{X - 34:.1f} {Y:.1f}H{x}Z{end}')


def emblem(t, cx, cy, s=14):
    if t["shape"] == "round":  # Phainon's sun
        return (f'<circle cx="{cx}" cy="{cy}" r="{s}" fill="{t["glow"]}" opacity=".4"/>'
                f'<circle cx="{cx}" cy="{cy}" r="{s * .45:.1f}" fill="{t["accent"]}"/>')
    if t["shape"] == "cut":  # Khaslana's gold diamond with a drop of golden blood
        return (f'<path d="M{cx} {cy - s}L{cx + s * .7:.1f} {cy}L{cx} {cy + s}L{cx - s * .7:.1f} {cy}Z" '
                f'fill="none" stroke="{t["title"]}" stroke-width="1.6"/>'
                f'<circle cx="{cx}" cy="{cy}" r="2.6" fill="{t["accent"]}"/>')
    return (f'<path d="M{cx - s * .3:.1f} {cy + s}L{cx + s * .1:.1f} {cy - s}L{cx + s * .35:.1f} {cy - s * .7:.1f}'
            f'L{cx:.1f} {cy + s}Z" fill="{t["accent"]}"/>')  # the Flame Reaver's violet shard


def bullet(t, x, y):
    if t["shape"] == "round":
        return f'<circle cx="{x}" cy="{y}" r="3" fill="{t["accent"]}"/>'
    if t["shape"] == "cut":
        return f'<path d="M{x} {y - 4}L{x + 3} {y}L{x} {y + 4}L{x - 3} {y}Z" fill="{t["title"]}"/>'
    return f'<path d="M{x - 4} {y + 1}H{x + 5}" stroke="{t["accent"]}" stroke-width="2"/>'


def meander(y, x0, x1, color):
    """Greek-key band: one hooked unit every 24 px."""
    d = "".join(f"M{x} {y + 10}v-10h16v8h-8v-4" for x in range(x0, x1 - 16, 24))
    return f'<path d="{d}" fill="none" stroke="{color}" stroke-width="2" opacity=".55"/>'


def drips(t, y, spots):
    return "".join(f'<path d="M{x - 8} {y}q8 {d} 16 0z" fill="{t["bg"]}" stroke="{t["line"]}"/>' for x, d in spots)


def title(t, words, y=60, size=28, x=44):
    return (emblem(t, x, y - size * .36, size / 2) +
            text(x + 32, y, t["head"], size, t["title"], label(t, words), 'letter-spacing="1.5"'))


# ---------------------------------------------------------------- heroes

def hero_phainon():
    arc = "M600 250 Q780 -10 960 250"
    css = (f".sun{{offset-path:path('{arc}');animation:sun 16s ease-in-out infinite alternate}}"
           "@keyframes sun{from{offset-distance:8%}to{offset-distance:92%}}")
    body = ('<rect x="1" y="1" width="998" height="298" rx="36" fill="#F7F3E8" stroke="#A08556" stroke-width="1.5"/>'
            + meander(22, 40, 960, "#A87A22") + meander(268, 40, 960, "#A87A22")
            + f'<path d="{arc}" fill="none" stroke="#A87A22" stroke-width="1.5" stroke-dasharray="3 7" opacity=".7"/>'
            '<g class="sun"><circle r="18" fill="#F1DA4F" opacity=".35"/><circle r="9" fill="#A87A22"/></g>'
            + text(60, 128, "cin", 44, "#334786", "PHAINON NIRI RICE", 'letter-spacing="3"')
            + text(62, 168, "mar", 19, "#4A5484", SUB)
            + text(62, 228, "cor", 28, "#A87A22", f"“{LINE['phainon']}”"))
    return svg(1000, 300, "Phainon niri rice", body, css)


def hero_khaslana():
    t = THEMES["khaslana"]
    css = (".ghost{animation:glitch 7s steps(1) infinite}"
           "@keyframes glitch{0%,90%,100%{opacity:0;transform:none}92%{opacity:.8;transform:translate(3px,-1px)}"
           "95%{opacity:.6;transform:translate(-2px,1px)}}"
           ".drop{animation:drop 6s ease-in infinite}.d2{animation-delay:2.7s}"
           "@keyframes drop{0%,60%{transform:translateY(0);opacity:0}65%{opacity:1}100%{transform:translateY(20px);opacity:0}}")
    body = ('<path d="M30 1H970L999 30V270L970 299H30L1 270V30Z" fill="#070912" stroke="#947138" stroke-width="1.5"/>'
            '<path d="M44 14H956L986 44V256L956 286H44L14 256V44Z" fill="none" stroke="#D4B14A" stroke-width=".8" opacity=".35"/>'
            # a few small golden-blood marks, clear of the text
            '<path d="M842 52l14 9M851 46l6 16M884 70l9-3" stroke="#E5544C" stroke-width="2" stroke-linecap="round" opacity=".8"/>'
            '<path d="M858 84l7 5" stroke="#D4B14A" stroke-width="2" stroke-linecap="round"/>'
            + text(60, 128, "cin", 44, "#E5544C", "PHAINON NIRI RICE", 'letter-spacing="3"', " ghost")
            + text(60, 128, "cin", 44, "#D4B14A", "PHAINON NIRI RICE", 'letter-spacing="3"')
            + text(62, 166, "cha", 15, "#B9B3CF", SUB.upper(), 'letter-spacing="2.5"')
            + text(62, 226, "cor", 28, "#F1E9C9", f"“{LINE['khaslana']}”")
            + drips(t, 298, [(140, 34), (182, 18), (610, 40), (655, 22), (870, 30)])
            + '<circle class="drop" cx="610" cy="314" r="3" fill="#E5544C"/>'
            '<circle class="drop d2" cx="870" cy="310" r="2.5" fill="#D4B14A"/>')
    return svg(1000, 340, "Phainon niri rice", body, css)


def hero_reaver():
    t = THEMES["reaver"]  # still: the Flame Reaver barely moves in the shell either
    body = (panel(t, 1, 1, 998, 298, r=36)
            + '<path d="M778 46L852 30L826 126Z" fill="#25282C" stroke="#5A6068"/>'
            '<path d="M862 74L944 52L906 196Z" fill="#1A1B1D" stroke="#7A6AA8"/>'
            '<path d="M800 156L872 144L836 252Z" fill="#25282C" stroke="#5A6068"/>'
            '<path d="M742 262L962 34" stroke="#7A6AA8" stroke-width="1.5" opacity=".7"/>'
            + text(60, 128, "cfd", 46, t["title"], "phainon niri rice", 'letter-spacing="2"')
            + text(62, 166, "cfd", 17, t["muted"], SUB.lower(), 'letter-spacing="1"')
            + text(62, 226, "cfd", 24, t["link"], LINE["reaver"]))
    return svg(1000, 300, "Phainon niri rice", body)


HEROES = {"phainon": hero_phainon, "khaslana": hero_khaslana, "reaver": hero_reaver}


# ---------------------------------------------------------------- small blocks

def button(t, words):
    words = label(t, words)
    size, spacing = t["button"]
    w = width(t["body"], words, size, spacing) + 76
    body = (panel(t, 1, 1, w - 2, 48, t["bg"], 24 if t["shape"] != "slab" else 0) + emblem(t, 30, 25, 9)
            + text(50, 31 if size < 16 else 32, t["body"], size, t["title"], words, f'letter-spacing="{spacing}"'))
    return svg(w, 50, words, body)


def divider(t):
    if t["shape"] == "round":
        return svg(1000, 24, "divider", meander(6, 4, 1000, t["accent"]))
    if t["shape"] == "cut":
        body = (f'<path d="M0 12H470M530 12H1000" stroke="{t["line"]}" stroke-width="1.2"/>'
                + emblem(t, 500, 12, 10) + drips(t, 12.5, [(300, 16), (720, 22)]))
        return svg(1000, 34, "divider", body)
    body = (f'<path d="M0 12H480M520 12H1000" stroke="{t["line"]}"/>' + emblem(t, 500, 12, 10)
            + f'<path d="M300 14l10 6l-14 2z M714 9l12-5l-3 9z" fill="{t["line"]}"/>')
    return svg(1000, 26, "divider", body)


def jpeg(name, w=560):
    im = Image.open(os.path.join(ROOT, "screenshots", name)).convert("RGB")
    im = im.resize((w, round(im.height * w / im.width)), Image.LANCZOS)
    buf = io.BytesIO()
    im.save(buf, "JPEG", quality=72, optimize=True, progressive=True)
    return "data:image/jpeg;base64," + base64.b64encode(buf.getvalue()).decode()


SHOTS = [("phainon-desktop.jpg", "Phainon", "parchment · lapis · sun gold", "cin"),
         ("khaslana-desktop.jpg", "Khaslana", "obsidian · gold · blood red", "cin"),
         ("reaver-desktop.jpg", "flame reaver", "charcoal · bone · one violet", "cfd")]


def frame_shape(i, x, y, w, h):
    """Each form's own outline: round, cut corners, torn bottom edge."""
    if i == 0:
        return f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="20"/>'
    if i == 1:
        return (f'<path d="M{x + 18} {y}H{x + w - 18}L{x + w} {y + 18}V{y + h - 18}L{x + w - 18} {y + h}'
                f'H{x + 18}L{x} {y + h - 18}V{y + 18}Z"/>')
    teeth = "".join(f"L{x + w - k * w / 12:.0f} {y + h - 8 + (7 if k % 2 else 0)}" for k in range(1, 13))
    return f'<path d="M{x} {y}H{x + w}V{y + h - 8}{teeth}Z"/>'


def gallery(t):
    fw, fh, gap, x0, y0 = 296, 167, 25, 38, 104
    body = panel(t, 1, 1, 998, 378) + title(t, "Three forms")
    for i, (img, name, mood, head) in enumerate(SHOTS):
        x = x0 + i * (fw + gap)
        clip = frame_shape(i, x, y0, fw, fh)
        outline = clip.replace("/>", f' fill="none" stroke="{t["line"]}" stroke-width="2"/>')
        body += (f'<clipPath id="c{i}">{clip}</clipPath><image href="{jpeg(img)}" x="{x}" y="{y0}" width="{fw}" '
                 f'height="{fh}" preserveAspectRatio="xMidYMid slice" clip-path="url(#c{i})"/>{outline}'
                 + text(x + 4, y0 + fh + 40, head, 22, t["title"], name)
                 + text(x + 4, y0 + fh + 64, t["body"], 13, t["muted"], mood))
    return svg(1000, 380, "Screenshots of the three forms: Phainon, Khaslana and the Flame Reaver", body)


FACTS = [("3", "forms that change shape, not only colour"), ("12", "Titan flames to earn"),
         ("0.35 %", "idle CPU, Flame Reaver"), ("33,550,336", "cycles, plus one each boot")]
GLANCE_ALT = "At a glance: " + "; ".join(f"{b} {s}" for b, s in FACTS)


def glance(t):
    body = panel(t, 1, 1, 998, 218) + title(t, "At a glance")
    tw = 226
    for i, (big, small) in enumerate(FACTS):
        x = 30 + i * (tw + 13)
        size = min(40, 40 * (tw - 36) / width(t["head"], big, 40))
        lines = wrap(t["body"], label(t, small), 13, tw - 36)
        body += (panel(t, x, 92, tw, 104, t["tile"], 18)
                 + text(x + 18, 142, t["head"], round(size), t["title"], big)
                 + "".join(text(x + 18, 168 + k * 17, t["body"], 13, t["muted"], ln) for k, ln in enumerate(lines[:2])))
    return svg(1000, 220, GLANCE_ALT, body)


FEATURES = [
    ("On the desktop", [
        ("No bar", "A dynamic island at the top centre and small tabs in the two corners."),
        ("A clock in the wallpaper", "A large clock stands behind the character, who passes in front of it."),
        ("Island pop-ups", "Volume, brightness, caps lock and workspace changes show in the island."),
        ("Dock and chimera", "A dock along the bottom edge, and a chimera that runs with your CPU.")]),
    ("Panels, drawn per form", [
        ("Dashboard", "Clock, calendar, music, weather, network and screen time on one page."),
        ("Control panel", "A scroll, the Black Tide or a torn shard, with every DMS switch."),
        ("Launcher", "An arch, a drawer of acts or a console, on the key you already use."),
        ("Power menu", "A loop of actions; every one but Lock needs a second press."),
        ("Every DMS window", "Settings, prompts, pickers and menus inside the form's frame."),
        ("Lock screen", "A laurel medallion, a stage or shards, around DMS's password box.")]),
    ("Motion and sound", [
        ("The Black Tide", "Windows open and close with a short eclipse, in every power mode."),
        ("Cinematics", "An opening film after boot and a closing one before shut down."),
        ("Forms by the hour", "Change at set times, or Phainon at sunrise and Khaslana at sunset."),
        ("Sounds", "A short sound on each form change and a chime on low battery.")]),
    ("Extras", [
        ("Your apps follow", "GTK apps, kitty, btop, Fastfetch, Zed, Vesktop, Qt apps and more."),
        ("The Flame-Chase", "Twelve Titan flames, earned one by one by things you do."),
        ("A safety net", "If the shell ever fails to start, stock DMS comes back by itself."),
        ("Light on a laptop", "The Flame Reaver barely moves and battery mode trims animation.")]),
]
FEATURES_ALT = "What you get: " + "; ".join(n for _, items in FEATURES for n, _ in items)


def features(t):
    body, y, tw, th = "", 100, 455, 104
    name_font, name_size, name_extra = t["name"]
    for group, items in FEATURES:
        body += text(32, y + 14, t["body"], 13, t["link"], label(t, group.upper()), 'letter-spacing="2"')
        y += 30
        for i, (name, words) in enumerate(items):
            x, yy = 30 + (i % 2) * (tw + 30), y + (i // 2) * (th + 14)
            words = words.lower() if t["case"] == "lower" else words
            lines = wrap(t["body"], words, 14, tw - 74)
            assert len(lines) <= 2, f"too long for a tile: {words}"
            body += (panel(t, x, yy, tw, th, t["tile"], 18) + emblem(t, x + 30, yy + 32, 11)
                     + text(x + 56, yy + 38, name_font, name_size, t["title"], label(t, name), name_extra)
                     + "".join(text(x + 56, yy + 64 + k * 20, t["body"], 14, t["muted"], ln) for k, ln in enumerate(lines)))
        y += -(-len(items) // 2) * (th + 14) + 18
    h = y + 10
    body = panel(t, 1, 1, 998, h - 2) + title(t, "What you get") + body
    return svg(1000, h, FEATURES_ALT, body)


# ---------------------------------------------------------------- prose cards

INLINE = re.compile(r"\*\*(.+?)\*\*|`([^`]+)`|\[([^\]]+)\]\(([^)\s]+)\)")
LINK = re.compile(r"\[([^\]]+)\]\(([^)\s]+)\)")


def runs(md):
    """Markdown inline text -> [(style, text)]: p plain, b bold, c code, a link."""
    out, pos = [], 0
    for m in INLINE.finditer(md):
        out.append(("p", md[pos:m.start()]))
        if m.group(1) is not None:
            out.append(("b", LINK.sub(r"\1", m.group(1)).replace("`", "")))
        elif m.group(2) is not None:
            out.append(("c", m.group(2)))
        else:
            out.append(("a", m.group(3)))
        pos = m.end()
    return [r for r in out + [("p", md[pos:])] if r[1]]


def plain(md):
    return "".join(s for _, s in runs(md))


def style(t, st):
    return {"p": (t["body"], t["ink"], ""), "b": (t["bold"], t["title"], ""), "c": (t["code"], t["link"], ""),
            "a": (t["body"], t["link"], ' text-decoration="underline"')}[st]


def lay(t, md, room, size):
    """Wrap styled text; a word glued to the next one with no space never breaks."""
    chunks, space = [], True
    for st, s in runs(md):
        if t["case"] == "lower" and st != "c":
            s = s.lower()
        for tok in re.findall(r"\s+|\S+", s):
            if tok.isspace():
                space = True
                continue
            if space or not chunks:
                chunks.append([])
            chunks[-1].append((st, tok))
            space = False
    gap = width(t["body"], " ", size)
    lines, used = [], 0
    for ch in chunks:
        w = sum(width(style(t, st)[0], tok, size) for st, tok in ch)
        if lines and used + gap + w <= room:
            lines[-1].append(ch)
            used += gap + w
        else:
            lines.append([ch])
            used = w
    return lines


def line_svg(t, x, y, line, size):
    spans = []
    for k, ch in enumerate(line):
        for i, (st, tok) in enumerate(ch):
            # a space between two styles stays plain, so a link's underline starts at its first word
            gap = st if spans and spans[-1][0] == st else "p"
            for st_, tok_ in ([(gap, " ")] if k and not i else []) + [(st, tok)]:
                if spans and spans[-1][0] == st_:
                    spans[-1][1] += tok_
                else:
                    spans.append([st_, tok_])
    inner = "".join(f'<tspan class="{style(t, st)[0]}" fill="{style(t, st)[1]}"{style(t, st)[2]}>'
                    f"{html.escape(s)}</tspan>" for st, s in spans)
    return f'<text x="{x}" y="{y}" class="{t["body"]}" font-size="{size}" xml:space="preserve">{inner}</text>'


def card_alt(card):
    heading, _, blocks = card
    return ". ".join(filter(None, [heading] + [plain(md) for _, md in blocks]))


def prose(t, card):
    """A card: optional title, then paragraphs (p) and list items (li)."""
    heading, level, blocks = card
    pad, size, lead = 44, 16, 27
    room = 1000 - 2 * pad - 8  # a little slack: browsers kern slightly wider than the metrics
    body, y = "", 14
    if heading:
        tsize = 28 if level == 2 else 22
        y = 48 if not blocks else 60
        body += title(t, heading, y, tsize)
        y += 16
    for kind, md in blocks:
        indent = 24 if kind == "li" else 0
        for n, line in enumerate(lay(t, md, room - indent, size)):
            y += lead
            if kind == "li" and n == 0:
                body += bullet(t, pad + 6, y - 5)
            body += line_svg(t, pad + indent, y, line, size)
        y += 6 if kind == "li" else 12
    h = y + (26 if blocks else 12)
    extra = 0
    if t["shape"] == "cut":  # the Black Tide drips under every Khaslana card
        seed = len(card_alt(card))
        body += drips(t, h - 1.5, [(140 + seed * 37 % 300, 14 + seed % 9), (620 + seed * 53 % 280, 20 - seed % 7)])
        extra = 16
    return svg(1000, h + extra, card_alt(card), panel(t, 1, 1, 998, h - 2, r=24) + body)


# ---------------------------------------------------------------- pages

def blocks_of(md):
    out, cur, fence = [], [], False
    for line in md.split("\n"):
        if line.startswith("```"):
            fence = not fence
        if not line.strip() and not fence:
            if cur:
                out.append("\n".join(cur))
            cur = []
        else:
            cur.append(line)
    return out + (["\n".join(cur)] if cur else [])


def items_of(block, groups=False):
    lines = block.split("\n")
    if block.startswith(("```", "![")) or (block.startswith("|") and "![" in block):
        return [("raw", block)]
    if block.startswith("|"):  # a text table becomes a list: first cell, then the rest
        rows = [[c.strip() for c in r.strip().strip("|").split("|")] for r in lines[2:]]
        return [("li", f"{r[0]}: {' '.join(r[1:])}") for r in rows]
    if block.startswith("### "):
        return [("title", block[4:].strip())]
    m = re.match(r"^\*\*([^*]+)\*\*\s*(.*)$", block)
    if groups and m and len(lines) == 1:
        note = m.group(2).strip("() ")
        return [("title", m.group(1))] + ([("p", note[:1].upper() + note[1:] + ".")] if note else [])
    if all(l.startswith("- ") for l in lines):
        return [("li", l[2:]) for l in lines]
    return [("p", " ".join(l.strip() for l in lines))]


def slug(words):
    return re.sub(r"[^a-z0-9]+", "-", words.lower()).strip("-")


def build_model():
    """The page once, as cards and raw markdown; every page variant renders it."""
    parts = re.split(r"^## (.+)$", open(SOURCE).read(), flags=re.M)
    cards, model = {}, []

    def emit(items, key, heading):
        state = {"pending": (heading, 2) if heading else None, "texts": [], "n": 0}

        def flush():
            pending, texts = state["pending"], state["texts"]
            if pending or texts:
                cid = f"{key}-{state['n']}"
                state["n"] += 1
                cards[cid] = (pending[0] if pending else None, pending[1] if pending else 2, texts)
                links = []
                for _, md in texts:
                    links += [l for l in LINK.findall(md) if l not in links]
                model.append(("card", cid, links))
            state["pending"], state["texts"] = None, []
        for kind, val in items:
            if kind == "raw":
                flush()
                model.append(("raw", val))
            elif kind == "title":
                flush()
                state["pending"] = (val, 3)
            else:
                state["texts"].append((kind, val))
        flush()

    emit([i for b in blocks_of(parts[0]) if not b.startswith(("# ", "![")) for i in items_of(b)], "intro", None)
    model += [("glance",), ("divider",)]
    for heading, md in zip(parts[1::2], parts[2::2]):
        key = slug(heading)
        model.append(("anchor", key))
        if key == "what-you-get":
            model += [("features",), ("details",)]
            emit([i for b in blocks_of(md) for i in items_of(b, groups=True)], key, None)
            model.append(("raw", "</details>"))
        else:
            emit([i for b in blocks_of(md) for i in items_of(b)], key, heading)
    return cards, model


BUTTONS = [("Install", "#install"), ("Setup guide", "SETUP.md"), ("Known issues", "#known-issues"),
           ("Performance", "PERFORMANCE.md")]
NAMES = {"phainon": "Phainon", "khaslana": "Khaslana", "reaver": "Flame Reaver"}
TALL = 'height="40"'


def page(cards, model, form):
    """form None: README.md, Phainon in light mode and Khaslana in dark. Else forms/<form>.md."""
    pre = "" if form is None else "../"

    def fix(md):  # relative links and images from forms/ point one folder up
        return re.sub(r"\]\((?!https?:|#)([^)]+)\)", lambda m: f"]({pre}{m.group(1)})", md)

    def img(cid, alt, size='width="100%"'):
        alt = html.escape(alt, quote=True)
        if form:
            return f'<img src="../.readme/{cid}-{form}.svg" {size} alt="{alt}">'
        return (f'<picture><source media="(prefers-color-scheme: dark)" srcset=".readme/{cid}-khaslana.svg">'
                f'<img src=".readme/{cid}-phainon.svg" {size} alt="{alt}"></picture>')

    here = "forms/" if form is None else ""
    switch = " ".join(f'<a href="{here}{f}.md"><img src="{pre}.readme/switch-{f}.svg" {TALL} '
                       f'alt="{NAMES[f]}: this page in that form"></a>' for f in FORMS)
    buttons = " ".join(f'<a href="{href if href.startswith("#") else pre + href}">{img("button-" + slug(w), w, TALL)}</a>'
                        for w, href in BUTTONS)
    out = ["<!-- Built by tools/readme_cards.py from .readme/text.md: edit those, not this file. -->",
           '<div align="center">', img("hero", "Phainon niri rice"), switch, buttons, img("divider", ""),
           img("gallery", "Screenshots of the three forms: Phainon, Khaslana and the Flame Reaver"), "</div>"]
    for el in model:
        kind = el[0]
        if kind == "card":
            out.append(img(el[1], card_alt(cards[el[1]])))
            if el[2]:
                out.append("<sub>Links: " + " · ".join(fix(f"[{a}]({u})") for a, u in el[2]) + "</sub>")
        elif kind == "raw":
            out.append(el[1] if el[1].startswith("```") else fix(el[1]))
        elif kind == "anchor":
            out.append(f'<a name="{el[1]}"></a>')
        elif kind == "glance":
            out.append(img("glance", GLANCE_ALT))
        elif kind == "features":
            out.append(img("features", FEATURES_ALT))
        elif kind == "details":
            out.append("<details>\n<summary>" + img("button-in-detail", "Everything it does, in detail", TALL) + "</summary>")
        elif kind == "divider":
            out.append(img("divider", ""))
    return "\n\n".join(out) + "\n"


def main():
    cards, model = build_model()
    jobs = {}
    for f in FORMS:
        t = THEMES[f]
        jobs[f"hero-{f}"] = HEROES[f]
        jobs[f"switch-{f}"] = lambda t=t, f=f: button(t, NAMES[f])
        for block in (divider, gallery, glance, features):
            jobs[f"{block.__name__}-{f}"] = lambda t=t, b=block: b(t)
        for words, _ in BUTTONS + [("In detail", "")]:
            jobs[f"button-{slug(words)}-{f}"] = lambda t=t, w=words: button(t, w)
        for cid, card in cards.items():
            jobs[f"{cid}-{f}"] = lambda t=t, c=card: prose(t, c)
    for old in glob.glob(os.path.join(OUT, "*.svg")):
        os.remove(old)
    total = 0
    for name, draw in jobs.items():
        data = draw()
        ET.fromstring(data)  # self-check: well-formed, and nothing GitHub would block
        assert "<script" not in data and "http" not in data.replace("http://www.w3.org/2000/svg", "")
        assert len(data) < 400_000, f"{name} is {len(data)} bytes"
        with open(os.path.join(OUT, name + ".svg"), "w") as fh:
            fh.write(data)
        total += len(data)
    os.makedirs(os.path.join(ROOT, "forms"), exist_ok=True)
    pages = {"README.md": page(cards, model, None)}
    pages.update({f"forms/{f}.md": page(cards, model, f) for f in FORMS})
    for path, md in pages.items():
        folder = os.path.dirname(os.path.join(ROOT, path))
        for ref in re.findall(r'(?:src|srcset)="([^"]+)"', md):  # self-check: every card exists
            assert os.path.exists(os.path.join(folder, ref)), f"{path}: missing {ref}"
        with open(os.path.join(ROOT, path), "w") as fh:
            fh.write(md)
    print(f"{len(jobs)} cards, {total // 1024} KB in .readme/, {len(pages)} pages")


if __name__ == "__main__":
    sys.exit(main())
