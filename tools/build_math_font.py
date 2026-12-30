"""Build the maths face used on the calculator display.

    python3 tools/build_math_font.py STIXTwoMath-Regular.otf <output folder>

Requires Python 3.10+ and fonttools. The input is the unmodified font from
STIX Fonts v2.13b171. The original and the derived font are both distributed
under the SIL OFL 1.1, see Calculator/Resources/Fonts/OFL.txt.
"""

import argparse
from hashlib import sha256
from pathlib import Path

from fontTools.otlLib.builder import buildLookup, buildPairPosGlyphsSubtable, buildValue
from fontTools.pens.t2CharStringPen import T2CharStringPen
from fontTools.pens.transformPen import TransformPen
from fontTools.ttLib import TTFont

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("source", type=Path)
parser.add_argument("output", type=Path, nargs="?")
args = parser.parse_args()
if (
    sha256(args.source.read_bytes()).hexdigest()
    != "3a5f3f26f40d5698b3c62dd085d48d6663696a3f80825aab8b553d5097518e8c"
):
    parser.error("Use the unmodified STIXTwoMath-Regular.otf from STIX release v2.13b171")
folder = args.output or args.source.parent
folder.mkdir(parents=True, exist_ok=True)
f = TTFont(args.source, recalcTimestamp=False)
assert f["name"].getDebugName(6) == "STIXTwoMath-Regular"
cmap = f.getBestCmap().copy()
cff = f["CFF "].cff
top = cff.topDictIndex[0]
family = "Paper Math"
postscript = "PaperMath-Regular"
for key, val in (
    (1, family),
    (2, "Regular"),
    (3, "1.001;PMTH;" + postscript),
    (4, family + " Regular"),
    (5, "Version 1.001"),
    (6, postscript),
    (8, "Scientific Calculator project"),
    (10, "Calculator display face based on STIX Two Math 2.13 b171."),
):
    f["name"].removeNames(nameID=key)
    f["name"].setName(val, key, 3, 1, 0x409)
    f["name"].setName(val, key, 1, 0, 0)
f["head"].fontRevision = 1.001
cff.fontNames[0] = postscript
top.FamilyName, top.FullName, top.version = family, family + " Regular", "1.001"
f["OS/2"].achVendID = "PMTH"
if "DSIG" in f:
    del f["DSIG"]

# Keep the underlying Unicode sequence intact for editing, clipboard and scoring.
# Keep operator names like 'min' upright.
variables = dict(zip("xyXYhklpqACO", "𝑥𝑦𝑋𝑌ℎ𝑘𝑙𝑝𝑞𝐴𝐶𝑂", strict=True))
remap = {**variables, "-": "−"}
for table in f["cmap"].tables:
    if table.isUnicode() and table.format in (4, 12):
        for source, dest in remap.items():
            table.cmap[ord(source)] = cmap[ord(dest)]

# Rebuild each superior from the optical script glyph rather than a shrunken
# body digit. The print reference is 7/12 with the baseline raised .47 em.
# A 64% script at .44 em keeps the 2 legible beside a parenthesis.
scripts = "⁰¹²³⁴⁵⁶⁷⁸⁹"
gs = f.getGlyphSet()
for c, base in zip(scripts + "⁺⁻⁼⁽⁾", "0123456789+−=()"):
    old = cmap[ord(c)]
    regular = cmap[ord(base)]
    source = regular + ".ssty" if regular + ".ssty" in gs else regular
    advance = round(f["hmtx"][source][0] * 0.64) + 43
    pen = T2CharStringPen(advance - top.Private.nominalWidthX, gs)
    gs[source].draw(TransformPen(pen, (0.64, 0, 0, 0.64, 23, 440)))
    top.CharStrings[old] = pen.getCharString(private=top.Private, globalSubrs=cff.GlobalSubrs)
    f["hmtx"][old] = (advance, round(f["hmtx"][source][1] * 0.64) + 23)
# Make room without changing the total line height.
f["hhea"].ascent = f["OS/2"].sTypoAscender = 884
f["hhea"].lineGap = f["OS/2"].sTypoLineGap = 128

# Optical spacing in compact input, for example x=3 or (3,2). Spaces already
# typed by hand keep their original width. A leading -4 stays compact.
pairs = {}


def kern(left, right, amount, following=0):
    for a in left:
        for b in right:
            pairs[cmap[ord(a)], cmap[ord(b)]] = (
                buildValue({"XAdvance": amount}),
                buildValue({"XAdvance": following}) if following else None,
            )


digits = "0123456789"
operands = digits + "".join(variables.values())
kern(operands + ")" + scripts, "=", 265)
kern("=", operands + "(−", 265)
kern(" ", "=", 43)
kern("=", " ", 43)
kern(operands + ")" + scripts, "+", 202)
kern("+", operands + "(", 202)
kern(operands + ")" + scripts, "−", 205, 205)
kern(",", operands + "−", 158)
gpos = f["GPOS"].table
lookup = buildLookup([buildPairPosGlyphsSubtable(pairs, f.getReverseGlyphMap())], table="GPOS")
idx = len(gpos.LookupList.Lookup)
gpos.LookupList.Lookup.append(lookup)
gpos.LookupList.LookupCount = idx + 1
for rec in gpos.FeatureList.FeatureRecord:
    if rec.FeatureTag == "kern":
        rec.Feature.LookupListIndex.append(idx)
        rec.Feature.LookupCount = len(rec.Feature.LookupListIndex)
path = folder / (postscript + ".otf")
f.save(path)
check = TTFont(path)
assert check["name"].getDebugName(6) == postscript and "MATH" in check
for plain, glyph in remap.items():
    assert check.getBestCmap()[ord(plain)] == cmap[ord(glyph)]
for plain in "0123456789(),.+=min":
    assert check.getBestCmap()[ord(plain)] == cmap[ord(plain)]
print(path.name, path.stat().st_size, "bytes")
