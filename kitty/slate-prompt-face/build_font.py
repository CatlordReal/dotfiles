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

def cat_face():
    pen = TTGlyphPen(None)
    # 32-unit design grid, mapped to a single 600-unit JetBrains Mono cell.
    def point(xy):
        x, y = xy
        return round(300 + (x - 16) * 20), round(360 + (16 - y) * 25)
    def m(x,y): pen.moveTo(point((x,y)))
    def l(x,y): pen.lineTo(point((x,y)))
    def q(*points): pen.qCurveTo(*(point(xy) for xy in points))
    def close(): pen.closePath()
    m(4.4,13); l(4.9,3.6); q((5,1.8),(6.7,2.8)); l(12.8,7.6)
    q((16,6.5),(19.2,7.6)); l(25.3,2.8); q((27,1.8),(27.1,3.6))
    l(27.6,13); q((29.6,16.5),(29.6,20.3)); q((29.6,30.2),(16,30.2))
    q((2.4,30.2),(2.4,20.3)); q((2.4,16.5),(4.4,13)); close()
    m(6.5,14); q((4.7,16.9),(4.7,20.3)); q((4.7,28),(16,28))
    q((27.3,28),(27.3,20.3)); q((27.3,16.9),(25.5,14)); l(24.9,5.9)
    l(19.6,10); q((16,8.5),(12.4,10)); l(7.1,5.9); l(6.5,14); close()
    for x in (10.6, 21.4):
        m(x+1.65,16.5); q((x+1.65,18.15),(x,18.15))
        q((x-1.65,18.15),(x-1.65,16.5)); q((x-1.65,14.85),(x,14.85))
        q((x+1.65,14.85),(x+1.65,16.5)); close()
    m(13.5,19.2); q((16,18.4),(18.5,19.2)); l(17,21.2)
    q((17.8,22.9),(19.8,22.3)); q((21.5,22),(21.1,23.4))
    q((18.4,25.4),(16,23.1)); q((13.6,25.4),(10.9,23.4))
    q((10.5,22),(12.2,22.3)); q((14.2,22.9),(15,21.2)); l(13.5,19.2); close()
    return pen.glyph()

def main():
    target = Path(sys.argv[1])
    builder = FontBuilder(UNITS_PER_EM, isTTF=True)
    glyphs = {".notdef": blank(), "space": blank(), "faceDots": dots(), "faceThree": three(), "catFace": cat_face()}
    builder.setupGlyphOrder(list(glyphs))
    builder.setupCharacterMap({0x20: "space", 0xEFFD: "catFace", 0xEFFE: "faceDots", 0xEFFF: "faceThree"})
    builder.setupGlyf(glyphs)
    builder.setupHorizontalMetrics({name: (CELL, getattr(glyph, "xMin", 0)) for name, glyph in glyphs.items()})
    builder.setupHorizontalHeader(ascent=1020, descent=-300, lineGap=0)
    builder.setupNameTable({
        "familyName": "Slate Prompt Face",
        "styleName": "Regular",
        "uniqueFontIdentifier": "SlatePromptFace-Regular-1.1",
        "fullName": "Slate Prompt Face Regular",
        "psName": "SlatePromptFace-Regular",
        "version": "Version 1.1",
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
