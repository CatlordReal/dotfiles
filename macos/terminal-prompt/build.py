#!/usr/bin/env python3
"""Create an Apple Terminal profile and a renamed copy of your installed font."""
import argparse
from copy import deepcopy
from pathlib import Path
import plistlib
import subprocess

from fontTools.ttLib import TTFont
from fontTools.ttLib.tables._g_l_y_f import GlyphCoordinates

HERE = Path(__file__).resolve().parent
FONTS = Path.home() / "Library" / "Fonts"
POSITIONS = ((0xEFFD, "catFace", 0), (0xEFFE, "faceDots", 112), (0xEFFF, "faceThree", -32))
FAMILY = "Slate Terminal Mono"

def compose(base, companion, style, dst):
    font = TTFont(base, recalcTimestamp=False)
    outlines = font["glyf"]
    face = TTFont(companion)
    assert font["head"].unitsPerEm == face["head"].unitsPerEm == 1000
    cmap = font.getBestCmap()
    for code, glyph_name, dx in POSITIONS:
        assert code not in cmap, "Refusing to replace an existing glyph"
        name = "slate." + glyph_name
        glyph = deepcopy(face["glyf"][glyph_name])
        glyph.coordinates = GlyphCoordinates((x + dx, y) for x, y in glyph.coordinates)
        glyph.program.fromBytecode([])
        outlines[name] = glyph
        width, bearing = face["hmtx"][glyph_name]
        assert width == font["hmtx"][cmap[ord("0")]][0]
        font["hmtx"][name] = (width, bearing + dx)
        for table in font["cmap"].tables:
            if table.isUnicode() and table.format in (4, 12):
                table.cmap[code] = name
    font.setGlyphOrder(outlines.glyphOrder)
    display = style.replace("BoldItalic", "Bold Italic")
    ps = "SlateTerminalMono-" + style
    names = {1: FAMILY, 2: display, 3: "1.1;SLATE;" + ps, 4: FAMILY + " " + display,
             6: ps, 16: FAMILY, 17: display, 18: FAMILY + " " + display, 21: FAMILY, 22: display}
    for entry in font["name"].names:
        if entry.nameID in names:
            entry.string = names[entry.nameID].encode(entry.getEncoding())
    if "DSIG" in font:
        del font["DSIG"]
    font.save(dst)
    check = TTFont(dst)
    for code, glyph_name, dx in POSITIONS:
        name = check.getBestCmap()[code]
        assert check["glyf"][name].xMin == face["glyf"][glyph_name].xMin + dx
        assert check["hmtx"][name][0] == 600
    for char in "a0:3":
        assert check["hmtx"][check.getBestCmap()[ord(char)]] == font["hmtx"][cmap[ord(char)]]

def archive(value):
    return plistlib.dumps(value, fmt=plistlib.FMT_BINARY)

def make_profile(source):
    profile = source.copy()
    font = plistlib.loads(profile["Font"])
    objects = font["$objects"]
    roots = objects[font["$top"]["root"].data]
    objects[roots["NSName"].data] = "SlateTerminalMono-Regular"
    profile["Font"] = archive(font)
    cursor = {"$version": 100000, "$archiver": "NSKeyedArchiver",
              "$top": {"root": plistlib.UID(1)}, "$objects": [
                  "$null", {"NSRGB": b"0.850 0.910 1.000\x00", "NSColorSpace": 1,
                            "$class": plistlib.UID(2)},
                  {"$classname": "NSColor", "$classes": ["NSColor", "NSObject"]}]}
    profile.update(name="Slate :3 Bright", type="Window Settings", CursorType=0,
                   CursorBlink=False, CursorColor=archive(cursor),
                   CommandString="/usr/bin/env SLATE_PROMPT_FACE_GLYPHS=1 SLATE_PROMPT_CAT_GLYPHS=1 /bin/zsh -l",
                   RunCommandAsShell=False)
    return plistlib.dumps(profile)

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--fonts", type=Path, default=FONTS)
    parser.add_argument("--profile", default="Pro")
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    comp = HERE.parent.parent / "kitty/slate-prompt-face/SlatePromptFace-Regular.ttf"
    for style in ("Regular", "Bold", "Italic", "BoldItalic"):
        compose(args.fonts / f"JetBrainsMonoNerdFont-{style}.ttf", comp, style,
                args.output / f"SlateTerminalMono-{style}.ttf")
    preferences = plistlib.loads(subprocess.check_output(["defaults", "export", "com.apple.Terminal", "-"]))
    (args.output / "Slate - bright cursor.terminal").write_bytes(
        make_profile(preferences["Window Settings"][args.profile]))
    print(args.output)

if __name__ == "__main__":
    main()
