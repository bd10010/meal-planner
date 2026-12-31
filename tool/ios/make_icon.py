"""Draws the iPhone app icon from the Android one: python tool/ios/make_icon.py

The picture is android/.../drawable/ic_launcher_foreground.xml on its green.
Android shows the middle 72 of its 108 units; iOS wants that part as a full
square without rounding or see-through parts. Drawn by Edge (Windows).
"""
import pathlib
import re
import subprocess
import tempfile
import xml.etree.ElementTree as ET

from PIL import Image

root = pathlib.Path(__file__).resolve().parent.parent.parent
res = root / "android/app/src/main/res"
out = root / "ios/Runner/Assets.xcassets/AppIcon.appiconset"
A = "{http://schemas.android.com/apk/res/android}"
SIZE = 1024

green = re.search(r"#[0-9A-Fa-f]{6}", (res / "values/ic_launcher_background.xml").read_text("utf-8").split("<color")[1]).group()
paths = []
for p in ET.parse(res / "drawable/ic_launcher_foreground.xml").getroot().iter("path"):
    get = lambda n, d="none": p.get(A + n, d)
    paths.append(
        f'<path d="{get("pathData")}" fill="{get("fillColor")}" stroke="{get("strokeColor")}" '
        f'stroke-width="{get("strokeWidth", "0")}" stroke-linecap="{get("strokeLineCap", "butt")}" '
        f'stroke-linejoin="{get("strokeLineJoin", "miter")}"/>'
    )
svg = (
    f'<svg xmlns="http://www.w3.org/2000/svg" width="{SIZE}" height="{SIZE}" viewBox="18 18 72 72" '
    f'style="display:block"><rect x="18" y="18" width="72" height="72" fill="{green}"/>{"".join(paths)}</svg>'
)
with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as tmp:
    page, shot = pathlib.Path(tmp, "icon.html"), pathlib.Path(tmp, "icon.png")
    page.write_text(f'<body style="margin:0;background:{green}">{svg}</body>', "utf-8")
    subprocess.run(
        [r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe", "--headless=new", "--disable-gpu",
         f"--user-data-dir={tmp}/edge", "--hide-scrollbars", "--force-device-scale-factor=1",
         f"--window-size={SIZE},{SIZE + 200}", f"--screenshot={shot}", page.as_uri()],
        check=True, timeout=60, capture_output=True,
    )
    icon = Image.open(shot).convert("RGB").crop((0, 0, SIZE, SIZE))
for old in out.glob("*.png"):
    old.unlink()
icon.save(out / "icon-1024.png")
(out / "Contents.json").write_text(
    '{\n  "images" : [\n    {\n      "filename" : "icon-1024.png",\n      "idiom" : "universal",\n'
    '      "platform" : "ios",\n      "size" : "1024x1024"\n    }\n  ],\n'
    '  "info" : {\n    "author" : "xcode",\n    "version" : 1\n  }\n}\n', "utf-8", newline="\n")
print("wrote", out / "icon-1024.png")
