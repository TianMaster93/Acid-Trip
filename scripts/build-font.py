"""Extend LVDCGO__.TTF with matching 100-unit pixel-grid glyphs for Spanish accents and missing ASCII/UI symbols."""

from __future__ import annotations

import copy
from pathlib import Path
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.ttLib import TTFont


REPO_ROOT = Path(__file__).resolve().parent.parent
SRC_FONT = REPO_ROOT / "godot" / "assets" / "fonts" / "LVDCGO__.TTF"
OUT_FONT = REPO_ROOT / "godot" / "assets" / "fonts" / "LVDCGO_ES.TTF"


def rect_ccw(x0: int, y0: int, x1: int, y1: int) -> list[tuple[int, int]]:
    return [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]


def rect_cw(x0: int, y0: int, x1: int, y1: int) -> list[tuple[int, int]]:
    return [(x0, y0), (x0, y1), (x1, y1), (x1, y0)]


def glyph_from_contours(contours: list[list[tuple[int, int]]]):
    pen = TTGlyphPen(None)
    for contour in contours:
        pen.moveTo(contour[0])
        for pt in contour[1:]:
            pen.lineTo(pt)
        pen.closePath()
    g = pen.glyph()
    g.recalcBounds(None)
    return g


def extract_contours(glyf, glyph_name: str) -> list[list[tuple[int, int]]]:
    g = glyf[glyph_name]
    coords, end_pts, _flags = g.getCoordinates(glyf)
    contours: list[list[tuple[int, int]]] = []
    start = 0
    for end in end_pts:
        contours.append([(int(coords[i][0]), int(coords[i][1])) for i in range(start, end + 1)])
        start = end + 1
    return contours


def acute_contours(cx: int, y_bottom: int) -> list[list[tuple[int, int]]]:
    # Chunky 2-step pixel acute slash leaning right, matching LVDCGO's bold 100-unit style
    # Lower block shifted left, upper block shifted right, 160 units tall total
    pts = [
        (cx - 120, y_bottom),
        (cx + 80, y_bottom),
        (cx + 80, y_bottom + 70),
        (cx + 200, y_bottom + 70),
        (cx + 200, y_bottom + 150),
        (cx - 20, y_bottom + 150),
        (cx - 20, y_bottom + 80),
        (cx - 120, y_bottom + 80),
    ]
    return [pts]


def tilde_contours(cx: int, y_bottom: int) -> list[list[tuple[int, int]]]:
    # Chunky pixel wave matching LVDCGO's '~' silhouette
    pts = [
        (cx - 260, y_bottom),
        (cx - 80, y_bottom),
        (cx - 80, y_bottom + 60),
        (cx + 260, y_bottom + 60),
        (cx + 260, y_bottom + 150),
        (cx + 80, y_bottom + 150),
        (cx + 80, y_bottom + 90),
        (cx - 260, y_bottom + 90),
    ]
    return [pts]


def dieresis_contours(cx: int, y_bottom: int) -> list[list[tuple[int, int]]]:
    return [
        rect_ccw(cx - 260, y_bottom, cx - 80, y_bottom + 130),
        rect_ccw(cx + 80, y_bottom, cx + 260, y_bottom + 130),
    ]


def add_glyph(font: TTFont, name: str, codepoint: int, contours: list[list[tuple[int, int]]], advance: int) -> None:
    glyf = font["glyf"]
    hmtx = font["hmtx"]
    glyph = glyph_from_contours(contours)
    if name not in font.getGlyphOrder():
        order = font.getGlyphOrder()
        order.append(name)
        font.setGlyphOrder(order)
    glyf[name] = glyph
    lsb = int(glyph.xMin) if glyph.numberOfContours > 0 else 0
    hmtx[name] = (advance, lsb)
    for table in font["cmap"].tables:
        if table.isUnicode():
            table.cmap[codepoint] = name


def main() -> None:
    font = TTFont(SRC_FONT)
    glyf = font["glyf"]
    hmtx = font["hmtx"]
    cmap = font.getBestCmap()

    # Keep vertical line metrics compact while ensuring accents up to y=810 are not clipped
    font["hhea"].ascent = 720
    font["hhea"].descent = -100
    font["OS/2"].sTypoAscender = 720
    font["OS/2"].sTypoDescender = -100
    font["OS/2"].usWinAscent = 820
    font["OS/2"].usWinDescent = 100

    # Lowercase Spanish accented letters (body y=-100..500 -> accent y=560..710)
    for ch, name, base_ch, accent_fn in [
        ("á", "aacute", "a", acute_contours),
        ("é", "eacute", "e", acute_contours),
        ("ó", "oacute", "o", acute_contours),
        ("ú", "uacute", "u", acute_contours),
        ("ñ", "ntilde", "n", tilde_contours),
        ("ü", "udieresis", "u", dieresis_contours),
    ]:
        base_gn = cmap[ord(base_ch)]
        base_contours = extract_contours(glyf, base_gn)
        adv = hmtx[base_gn][0]
        g = glyf[base_gn]
        cx = int((g.xMin + g.xMax) // 2)
        add_glyph(font, name, ord(ch), base_contours + accent_fn(cx, 560), adv)

    # Lowercase í: keep 'i' stem (0..300, -100..300) and replace dot with chunky acute (y=400..560)
    i_stem = [rect_ccw(0, -100, 300, 300)]
    i_acute = [
        [
            (30, 400),
            (210, 400),
            (210, 470),
            (330, 470),
            (330, 560),
            (130, 560),
            (130, 490),
            (30, 490),
        ]
    ]
    add_glyph(font, "iacute", ord("í"), i_stem + i_acute, 400)

    # Uppercase Spanish accented letters (body y=-100..600 -> accent y=650..800)
    for ch, name, base_ch, accent_fn in [
        ("Á", "Aacute", "A", acute_contours),
        ("É", "Eacute", "E", acute_contours),
        ("Ó", "Oacute", "O", acute_contours),
        ("Ú", "Uacute", "U", acute_contours),
        ("Ñ", "Ntilde", "N", tilde_contours),
        ("Ü", "Udieresis", "U", dieresis_contours),
    ]:
        base_gn = cmap[ord(base_ch)]
        base_contours = extract_contours(glyf, base_gn)
        adv = hmtx[base_gn][0]
        g = glyf[base_gn]
        cx = int((g.xMin + g.xMax) // 2)
        add_glyph(font, name, ord(ch), base_contours + accent_fn(cx, 650), adv)

    # Uppercase Í: 'I' stem (0..300, -100..600) + acute above
    I_contours = extract_contours(glyf, cmap[ord("I")])
    I_acute = [
        [
            (30, 650),
            (210, 650),
            (210, 720),
            (330, 720),
            (330, 800),
            (130, 800),
            (130, 730),
            (30, 730),
        ]
    ]
    add_glyph(font, "Iacute", ord("Í"), I_contours + I_acute, 400)

    # Pipe '|' (U+007C): chunky vertical bar matching 'I' height
    add_glyph(font, "bar", ord("|"), [rect_ccw(100, -100, 300, 600)], 400)

    # Percent '%' (U+0025): 900x700 chunky arcade percent sign
    pct_top_dot = [rect_ccw(0, 350, 280, 600), rect_cw(90, 440, 190, 510)]
    pct_bot_dot = [rect_ccw(620, -100, 900, 150), rect_cw(710, -10, 810, 60)]
    pct_slash = [
        [
            (120, -100),
            (340, -100),
            (780, 600),
            (560, 600),
        ]
    ]
    add_glyph(font, "percent", ord("%"), pct_top_dot + pct_bot_dot + pct_slash, 1000)

    # Degree '°' (U+00B0): chunky 400x400 pixel ring at top
    deg_contours = [rect_ccw(0, 220, 400, 600), rect_cw(120, 330, 280, 490)]
    add_glyph(font, "degree", ord("°"), deg_contours, 500)

    # Inverted '¡' (U+00A1): 180-deg flip of '!' around x=150, y=250
    exclam_contours = extract_contours(glyf, cmap[ord("!")])
    inv_exclam = [[(300 - x, 500 - y) for (x, y) in c] for c in exclam_contours]
    add_glyph(font, "exclamdown", ord("¡"), inv_exclam, 400)

    # Inverted '¿' (U+00BF): 180-deg flip of '?' around x=450, y=250
    quest_contours = extract_contours(glyf, cmap[ord("?")])
    inv_quest = [[(900 - x, 500 - y) for (x, y) in c] for c in quest_contours]
    add_glyph(font, "questiondown", ord("¿"), inv_quest, 1000)

    # Backslash '\' (U+005C): horizontal mirror of '/'
    slash_contours = extract_contours(glyf, cmap[ord("/")])
    bslash = [[(300 - x, y) for (x, y) in reversed(c)] for c in slash_contours]
    add_glyph(font, "backslash", ord("\\"), bslash, 400)

    # Caret '^' (U+005E)
    caret = [[(0, 300), (200, 300), (300, 450), (400, 300), (600, 300), (400, 600), (200, 600)]]
    add_glyph(font, "asciicircum", ord("^"), caret, 700)

    # Grave '`' (U+0060)
    grave = [[(0, 600), (200, 600), (300, 400), (120, 400)]]
    add_glyph(font, "grave", ord("`"), grave, 400)

    # Middle dot '·' (U+00B7), bullet '•' (U+2022), em-dash '—' (U+2014)
    add_glyph(font, "periodcentered", ord("·"), [rect_ccw(0, 150, 220, 350)], 320)
    add_glyph(font, "bullet", ord("•"), [rect_ccw(0, 100, 300, 400)], 400)
    add_glyph(font, "emdash", ord("—"), [rect_ccw(0, 180, 900, 320)], 1000)

    # Update maxp/name cleanly
    font["maxp"].numGlyphs = len(font.getGlyphOrder())
    font.save(OUT_FONT)
    print(f"Generated {OUT_FONT} ({OUT_FONT.stat().st_size} bytes, {len(font.getGlyphOrder())} glyphs)")


if __name__ == "__main__":
    main()
