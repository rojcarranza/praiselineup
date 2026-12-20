#!/usr/bin/env python3
"""Generate DesignSystem/Tokens/DesignTokens.generated.swift from the delivered CSS tokens.

Run from the repository root:  python3 ios/Tools/generate_tokens.py
PraiseLineupTests/DesignSystem/DesignTokenParityTests.swift re-reads the CSS and fails when the
generated file is stale or edited by hand.
"""
import re, subprocess, sys, pathlib

ROOT = pathlib.Path(__file__).resolve().parents[2]
CSS = ROOT / "design-system/delivered/tokens"
OUT = ROOT / "ios/PraiseLineup/DesignSystem/Tokens/DesignTokens.generated.swift"


def camel(name):
    parts = name.split("-")
    return parts[0] + "".join(p[:1].upper() + p[1:] for p in parts[1:])


def decls(block):
    block = re.sub(r"/\*.*?\*/", "", block, flags=re.S)
    return re.findall(r"--([\w-]+)\s*:\s*([^;]+);", block)


def blocks(text):
    text = re.sub(r"/\*.*?\*/", "", text, flags=re.S)
    return re.findall(r"([^{}]+)\{([^{}]*)\}", text)


def rgba(v, resolve):
    v = v.strip()
    m = re.fullmatch(r"#([0-9A-Fa-f]{6})", v)
    if m:
        h = int(m.group(1), 16)
        return ((h >> 16) & 255, (h >> 8) & 255, h & 255, 1.0)
    m = re.fullmatch(r"rgba\(\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)\s*,\s*([\d.]+)\s*\)", v)
    if m:
        return (int(m.group(1)), int(m.group(2)), int(m.group(3)), float(m.group(4)))
    m = re.fullmatch(r"var\(--([\w-]+)\)", v)
    if m:
        return resolve(m.group(1))
    raise ValueError("unsupported colour " + v)


def fmt_c(c):
    return f"PLColorValue({c[0]}, {c[1]}, {c[2]}, {c[3]:g})"


colors = (CSS / "colors.css").read_text()
root_decls, dark_decls = [], []
for sel, body in blocks(colors):
    if ":root" in sel:
        root_decls += decls(body)
    elif 'data-theme="dark"' in sel:
        dark_decls += decls(body)

palette, light = {}, {}
for name, val in root_decls:
    val = val.strip()
    if re.fullmatch(r"#[0-9A-Fa-f]{6}", val) and not name.startswith(("bg-", "surface-", "text-")) and name.split("-")[0] in (
        "green", "sprout", "linen", "night", "dawn", "red", "sky", "shout", "string") :
        palette[name] = rgba(val, None)
for name, val in root_decls:
    if name not in palette:
        light[name] = rgba(val, lambda n: palette[n] if n in palette else light[n])
dark = dict(light)
for name, val in dark_decls:
    dark[name] = rgba(val, lambda n: palette[n] if n in palette else dark[n])
# aliases defined in light that reference others which dark overrides must follow the override
for name, val in root_decls:
    if name in light and name not in dict(dark_decls):
        m = re.fullmatch(r"var\(--([\w-]+)\)", val.strip())
        if m and m.group(1) in dict(dark_decls):
            dark[name] = dark[m.group(1)]

def shadow_layers(val):
    layers = []
    for layer in re.findall(r"-?\d+(?:px)?\s+-?\d+(?:px)?\s+\d+(?:px)?\s*(?:-?\d+(?:px)?\s+)?rgba\([^)]*\)", val):
        m = re.fullmatch(r"(-?\d+)(?:px)?\s+(-?\d+)(?:px)?\s+(\d+)(?:px)?\s*(?:(-?\d+)(?:px)?\s+)?(rgba\([^)]*\))", layer.strip())
        if not m:
            raise ValueError("shadow " + layer)
        layers.append((float(m.group(1)), float(m.group(2)), float(m.group(3)), float(m.group(4) or 0), rgba(m.group(5), None)))
    return layers


# Light themes (tokens/themes.css): each block overrides some light values; the theme's full light set is the base light set
# with those applied. A block that also holds :root is the default theme.
light_themes = []  # (id, name, is_default, {name: colour}, shadow-accent layers)
for sel, body in blocks((CSS / "themes.css").read_text()):
    m = re.search(r'data-light-theme="(\w+)"', sel)
    if not m:
        continue
    theme = dict(light)
    theme_name, shadow, icon = None, None, None
    for name, val in decls(body):
        val = val.strip()
        if name == "theme-name":
            theme_name = val
        elif name == "theme-icon":
            icon = val
        elif name == "shadow-accent":
            shadow = shadow_layers(val)
        else:
            theme[name] = rgba(val, lambda n: palette[n] if n in palette else theme[n])
    if theme_name is None or shadow is None or icon is None:
        raise ValueError("theme %s needs --theme-name, --theme-icon and --shadow-accent" % m.group(1))
    light_themes.append((m.group(1), theme_name, ":root" in sel, theme, shadow, icon))
if sum(1 for t in light_themes if t[2]) != 1:
    raise ValueError("themes.css needs exactly one default theme (the block that also holds :root)")

spacing = {}
shadows = {}
radii = {}
motion = {}
sizes = {}
for sel, body in blocks((CSS / "spacing.css").read_text()):
    for name, val in decls(body):
        val = val.strip()
        if name.startswith("space-"):
            spacing[name] = float(val.replace("px", ""))
        elif name.startswith("radius-") and val.endswith("px"):
            radii[name] = float(val[:-2])
        elif name.startswith("shadow-"):
            layers = shadow_layers(val)
            shadows[name] = layers
        elif name.startswith("dur-"):
            motion[name] = float(val.replace("ms", ""))
        elif name in ("screen-margin", "screen-margin-ipad", "hit-min", "hit-stage", "row-height", "tabbar-height", "navbar-height"):
            sizes[name] = float(val.replace("px", ""))
        elif name == "press-scale":
            sizes[name] = float(val)

types = {}
chart = {}
for sel, body in blocks((CSS / "typography.css").read_text()):
    for name, val in decls(body):
        val = val.strip()
        m = re.fullmatch(r"(\d+) (\d+)px/([\d.]+)(px)? var\(--font-(display|sans|mono)\)", val)
        if name.startswith("type-") and m:
            lh = float(m.group(3))
            if m.group(4) is None:
                lh *= float(m.group(2))  # unitless line height is relative to size
            types[name] = (int(m.group(1)), float(m.group(2)), lh, m.group(5))
        elif name in ("chart-size", "chart-size-min", "chart-stage-size"):
            chart[name] = float(val.replace("px", ""))
        elif name in ("chord-scale",):
            chart[name] = float(val)
        elif name == "chord-weight":
            chart[name] = float(val)
        elif name == "tracking-overline":
            chart[name] = float(val.replace("em", ""))

def n(x):
    return f"{x:g}"

o = []
o.append("// Generated by ios/Tools/generate_tokens.py from design-system/delivered/tokens/*.css. Do not edit by hand.\n")
o.append("import CoreGraphics\n\n")
o.append("struct PLColorValue: Equatable {\n    let r: Int, g: Int, b: Int, a: Double\n    init(_ r: Int, _ g: Int, _ b: Int, _ a: Double) { self.r = r; self.g = g; self.b = b; self.a = a }\n}\n\n")
o.append("struct PLShadowLayer: Equatable {\n    let x: CGFloat, y: CGFloat, blur: CGFloat, spread: CGFloat, color: PLColorValue\n}\n\n")
o.append("struct PLLightThemeToken: Equatable {\n    let id: String, name: String, appIcon: String, isDefault: Bool\n    let colors: [String: PLColorValue]\n    let accentShadow: [PLShadowLayer]\n}\n\n")
o.append("struct PLTypeToken: Equatable {\n    enum Family: String { case display, sans, mono }\n    let weight: Int, size: CGFloat, lineHeight: CGFloat, family: Family\n}\n\n")
o.append("enum DesignTokens {\n")
o.append("    /// Colour ramps (`--green-50` ... `--sky-500`).\n    static let palette: [String: PLColorValue] = [\n")
for k, v in palette.items(): o.append(f'        "{k}": {fmt_c(v)},\n')
o.append("    ]\n\n    /// Semantic aliases in the light theme.\n    static let light: [String: PLColorValue] = [\n")
for k, v in light.items(): o.append(f'        "{k}": {fmt_c(v)},\n')
o.append("    ]\n\n    /// Semantic aliases in the dark theme (`[data-theme=\"dark\"]`), including those it inherits.\n    static let dark: [String: PLColorValue] = [\n")
for k, v in dark.items(): o.append(f'        "{k}": {fmt_c(v)},\n')
o.append("    ]\n\n    /// The light mode themes, in the order Settings lists them. Each holds every light alias with the theme's values applied.\n    static let lightThemes: [PLLightThemeToken] = [\n")
for tid, tname, is_default, theme, shadow, icon in light_themes:
    o.append(f'        PLLightThemeToken(id: "{tid}", name: "{tname}", appIcon: "{icon}", isDefault: {"true" if is_default else "false"}, colors: [\n')
    for k, v in theme.items(): o.append(f'            "{k}": {fmt_c(v)},\n')
    o.append("        ], accentShadow: [\n")
    for l in shadow:
        o.append(f"            PLShadowLayer(x: {n(l[0])}, y: {n(l[1])}, blur: {n(l[2])}, spread: {n(l[3])}, color: {fmt_c(l[4])}),\n")
    o.append("        ]),\n")
o.append("    ]\n\n    static let spacing: [String: CGFloat] = [\n")
for k, v in spacing.items(): o.append(f'        "{k}": {n(v)},\n')
o.append("    ]\n\n    static let radii: [String: CGFloat] = [\n")
for k, v in radii.items(): o.append(f'        "{k}": {n(v)},\n')
o.append("    ]\n\n    static let sizes: [String: CGFloat] = [\n")
for k, v in sizes.items(): o.append(f'        "{k}": {n(v)},\n')
o.append("    ]\n\n    /// Motion durations in milliseconds.\n    static let durationsMs: [String: Double] = [\n")
for k, v in motion.items(): o.append(f'        "{k}": {n(v)},\n')
o.append("    ]\n\n    static let shadows: [String: [PLShadowLayer]] = [\n")
for k, ls in shadows.items():
    o.append(f'        "{k}": [\n')
    for l in ls:
        o.append(f"            PLShadowLayer(x: {n(l[0])}, y: {n(l[1])}, blur: {n(l[2])}, spread: {n(l[3])}, color: {fmt_c(l[4])}),\n")
    o.append("        ],\n")
o.append("    ]\n\n    static let types: [String: PLTypeToken] = [\n")
for k, (w, s, lh, f) in types.items(): o.append(f'        "{k}": PLTypeToken(weight: {w}, size: {n(s)}, lineHeight: {n(lh)}, family: .{f}),\n')
o.append("    ]\n\n    static let chart: [String: Double] = [\n")
for k, v in chart.items(): o.append(f'        "{k}": {n(v)},\n')
o.append("    ]\n}\n")
OUT.write_text("".join(o))
# The repository's own .swift-format rules apply to this file too, so a regeneration leaves the committed file as it was.
subprocess.run(["xcrun", "swift-format", "format", "--in-place", str(OUT)], check=True, cwd=ROOT)
print(len(light_themes), "light themes");print("wrote", OUT.relative_to(ROOT), len(palette), "palette", len(light), "aliases", len(types), "type styles", len(shadows), "shadows")
