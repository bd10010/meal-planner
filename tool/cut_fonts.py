"""Cuts the fixed weights in assets/fonts/ from Google Fonts' variable files (D-430).

    python -m venv <somewhere>; <somewhere>/Scripts/python -m pip install fonttools
    <somewhere>/Scripts/python tool/cut_fonts.py <folder with the two files> assets/fonts

The two files, from https://github.com/google/fonts (SIL Open Font License):
  ofl/figtree/Figtree[wght].ttf                                  -> Figtree.ttf
  ofl/bricolagegrotesque/BricolageGrotesque[opsz,wdth,wght].ttf  -> Bricolage.ttf
"""

import sys

from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont

source, target = sys.argv[1:3]
for weight in (400, 500, 600, 700, 800):
    font = instantiateVariableFont(TTFont(f"{source}/Figtree.ttf"), {"wght": weight})
    font.save(f"{target}/Figtree-{weight}.ttf")
for weight in (600, 700, 800):
    font = instantiateVariableFont(
        TTFont(f"{source}/Bricolage.ttf"), {"wght": weight, "wdth": 100, "opsz": 20}
    )
    font.save(f"{target}/BricolageGrotesque-{weight}.ttf")
