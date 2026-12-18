"""Draws the logo of gh-ops: the krm-demo wordmark [( gh-ops )] as paths (no font needed to show it).

The look of the header of krm-demo.org (site/kit/v1/head.css of core-utils): the name in JetBrains Mono Medium Italic,
the brackets in JetBrains Mono ExtraBold, a shade darker, on the dark blue band. Fonts: JetBrains Mono, SIL OFL 1.1.

  python3 assets/make-logo.py <dir with JetBrainsMono-ExtraBold-latin.woff and -MediumItalic-latin.woff>

Writes assets/logo.svg (the band, for README), assets/logo-mark.svg (square, for an avatar) and, with cairosvg if it
is there, assets/social-preview.png (1280x640, for Settings > Social preview).
"""
import os, sys
from fontTools.ttLib import TTFont
from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen
from fontTools.pens.boundsPen import BoundsPen

FONTS = sys.argv[1] if len(sys.argv) > 1 else "."
OUT = os.path.dirname(os.path.abspath(__file__))
BOLD = TTFont(os.path.join(FONTS, "JetBrainsMono-ExtraBold-latin.woff"))
ITALIC = TTFont(os.path.join(FONTS, "JetBrainsMono-MediumItalic-latin.woff"))
BAND, NAME, BRACKET = "#123a73", "#eef4fd", "#5f86c4"

def run(font, text, x, size):
    """the paths of text from x (baseline 0, y up in font units -> down in SVG), and the x after it"""
    glyphs, cmap, hmtx = font.getGlyphSet(), font.getBestCmap(), font["hmtx"]
    scale = size / font["head"].unitsPerEm
    pen = SVGPathPen(glyphs)
    for ch in text:
        name = cmap[ord(ch)]
        glyphs[name].draw(TransformPen(pen, (scale, 0, 0, -scale, x, 0)))
        x += hmtx[name][0] * scale
    return pen.getCommands(), x

def wordmark(size, gap=0.12):
    """[( gh-ops )] as (bracket paths, name paths, width)"""
    left, x = run(BOLD, "[(", 0, size)
    name, x = run(ITALIC, "gh-ops", x + gap * size, size)
    right, x = run(BOLD, ")]", x + gap * size, size)
    return left + right, name, x

def svg(width, height, size, rx, file):
    brackets, name, w = wordmark(size)
    tx, ty = (width - w) / 2, height / 2 + size * 0.36
    # the brackets a shade darker and slightly blurred, as in the header
    body = f'''<svg xmlns="http://www.w3.org/2000/svg" width="{width}" height="{height}" viewBox="0 0 {width} {height}" role="img" aria-label="[( gh-ops )]">
<title>gh-ops</title>
<defs><filter id="soft" x="-5%" y="-5%" width="110%" height="110%"><feGaussianBlur stdDeviation="{size * 0.012:.2f}"/></filter></defs>
<rect width="{width}" height="{height}" rx="{rx}" fill="{BAND}"/>
<g transform="translate({tx:.2f} {ty:.2f})">
<path d="{brackets}" fill="{BRACKET}" stroke="{BRACKET}" stroke-width="{size * 0.03:.2f}" filter="url(#soft)"/>
<path d="{name}" fill="{NAME}"/>
</g>
</svg>
'''
    with open(os.path.join(OUT, file), "w") as f:
        f.write(body)
    return body

svg(640, 160, 64, 16, "logo.svg")
svg(400, 400, 52, 48, "logo-mark.svg")
preview = svg(1280, 640, 120, 0, "social-preview.svg")
try:
    import cairosvg
    cairosvg.svg2png(bytestring=preview.encode(), write_to=os.path.join(OUT, "social-preview.png"))
    os.remove(os.path.join(OUT, "social-preview.svg"))
except ImportError:
    print("no cairosvg: social-preview.svg only (convert it to PNG for GitHub)")
print("written to", OUT)
