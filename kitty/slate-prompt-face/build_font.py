"""Build the original Slate Prompt Face two-cell companion TrueType font."""
from pathlib import Path
import sys
from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen

UNITS_PER_EM = 1000
CELL = 600
MIDLINE = 360

def blank():
    return TTGlyphPen(None).glyph()

def dots():
    pen = TTGlyphPen(None)
    x, radius, control = 402, 53, 29
    for y in (MIDLINE - 150, MIDLINE + 150):
        pen.moveTo((x + radius, y))
        pen.qCurveTo((x + radius, y + control), (x + control, y + radius), (x, y + radius))
        pen.qCurveTo((x - control, y + radius), (x - radius, y + control), (x - radius, y))
        pen.qCurveTo((x - radius, y - control), (x - control, y - radius), (x, y - radius))
        pen.qCurveTo((x + control, y - radius), (x + radius, y - control), (x + radius, y))
        pen.closePath()
    return pen.glyph()

def three():
    pen = TTGlyphPen(None)
    pen.moveTo((110, 650))
    pen.qCurveTo((175, 710), (286, 710))
    pen.qCurveTo((490, 710), (490, 525))
    pen.qCurveTo((490, 412), (405, MIDLINE))
    pen.qCurveTo((490, 308), (490, 195))
    pen.qCurveTo((490, 10), (286, 10))
    pen.qCurveTo((175, 10), (110, 70))
    pen.lineTo((160, 125))
    pen.qCurveTo((210, 88), (286, 88))
    pen.qCurveTo((409, 88), (409, 196))
    pen.qCurveTo((409, 320), (283, 320))
    pen.lineTo((225, 320))
    pen.lineTo((225, 400))
    pen.lineTo((283, 400))
    pen.qCurveTo((409, 400), (409, 524))
    pen.qCurveTo((409, 632), (286, 632))
    pen.qCurveTo((210, 632), (160, 595))
    pen.closePath()
    return pen.glyph()

def main():
    target = Path(sys.argv[1])
    builder = FontBuilder(UNITS_PER_EM, isTTF=True)
    glyphs = {".notdef": blank(), "space": blank(), "faceDots": dots(), "faceThree": three()}
    builder.setupGlyphOrder(list(glyphs))
    builder.setupCharacterMap({0x20: "space", 0xEFFE: "faceDots", 0xEFFF: "faceThree"})
    builder.setupGlyf(glyphs)
    builder.setupHorizontalMetrics({name: (CELL, getattr(glyph, "xMin", 0)) for name, glyph in glyphs.items()})
    builder.setupHorizontalHeader(ascent=1020, descent=-300, lineGap=0)
    builder.setupNameTable({
        "familyName": "Slate Prompt Face",
        "styleName": "Regular",
        "uniqueFontIdentifier": "SlatePromptFace-Regular-1.0",
        "fullName": "Slate Prompt Face Regular",
        "psName": "SlatePromptFace-Regular",
        "version": "Version 1.0",
        "copyright": "Copyright (c) 2026 SlateShell contributors",
        "licenseDescription": "MIT License",
        "licenseInfoURL": "https://opensource.org/license/mit",
    })
    builder.setupOS2(sTypoAscender=1020, sTypoDescender=-300, sTypoLineGap=0,
                     usWinAscent=1020, usWinDescent=300, sCapHeight=730, sxHeight=550)
    builder.setupPost(isFixedPitch=1)
    builder.setupMaxp()
    builder.save(target)

if __name__ == "__main__":
    main()
