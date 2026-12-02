"""Make ShirdiVani's app icon from the photograph of Baba (Nikhil's pick, Dec 1, 2026: option E1d).

Baba is lifted out of the 1915 photograph (public domain, the app's Baba.imageset) with Apple's on-device
Vision subject lifting (lift.swift), so the stone wall and the stone he sits on drop away. The head and
shoulders are toned in the photograph's own warm range and set on saffron that deepens toward a clay diya
before him. Full bleed and no transparency: iOS rounds the corners.

Steps: lift.swift -> magick (crop, edge clean-up, tone) -> an SVG (kept in a temporary folder: it embeds
the photograph, 2 MB) -> rsvg-convert -> AppIcon-1024.png, also copied into the app's AppIcon set.
Usage: python3 -I design/icon/make_icon.py   (needs swift, magick and rsvg-convert)
"""
import base64
import subprocess
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[1]
PHOTO = REPO / "ios/ShirdiVani/ShirdiVani/Assets.xcassets/Baba.imageset/baba.jpg"
APP_ICON = REPO / "ios/ShirdiVani/ShirdiVani/Assets.xcassets/AppIcon.appiconset/AppIcon.png"

# Head and shoulders in the 1000 x 1318 photograph; the edge is pulled in 2 px so no wall shows around the cloth.
CROP = "470x470+235+125"
DARK, LIGHT = "#1f0f08", "#fbeedb"

DEFS = """
<linearGradient id="saffron" x1="0" y1="0" x2="0" y2="1">
  <stop offset="0" stop-color="#F4A23C"/><stop offset="0.6" stop-color="#D2621E"/><stop offset="1" stop-color="#6E1F0C"/>
</linearGradient>
<radialGradient id="halo" cx="0.5" cy="0.5" r="0.5">
  <stop offset="0" stop-color="#FFD27A" stop-opacity="0.38"/><stop offset="1" stop-color="#FFD27A" stop-opacity="0"/>
</radialGradient>
<linearGradient id="foot" x1="0" y1="0" x2="0" y2="1">
  <stop offset="0" stop-color="#6E1F0C" stop-opacity="0"/><stop offset="0.55" stop-color="#6E1F0C" stop-opacity="0.92"/>
  <stop offset="1" stop-color="#6E1F0C"/>
</linearGradient>
<radialGradient id="glow" cx="0.5" cy="0.5" r="0.5">
  <stop offset="0" stop-color="#FFD27A" stop-opacity="0.75"/><stop offset="0.45" stop-color="#FFB347" stop-opacity="0.28"/>
  <stop offset="1" stop-color="#FF9A3C" stop-opacity="0"/>
</radialGradient>
<radialGradient id="flame" cx="0.5" cy="0.78" r="0.75">
  <stop offset="0" stop-color="#FFFBEA"/><stop offset="0.35" stop-color="#FFE07A"/>
  <stop offset="0.75" stop-color="#FFA42A"/><stop offset="1" stop-color="#F06A12"/>
</radialGradient>
<linearGradient id="clay" x1="0" y1="0" x2="0" y2="1">
  <stop offset="0" stop-color="#D9742F"/><stop offset="1" stop-color="#7A2C0F"/>
</linearGradient>
<linearGradient id="rim" x1="0" y1="0" x2="0" y2="1">
  <stop offset="0" stop-color="#F6B06A"/><stop offset="1" stop-color="#B9531F"/>
</linearGradient>
"""


def lamp(cx, cy, s):
    """A clay diya with its flame and glow; (cx, cy) is the rim's center, s the scale."""
    return (f'<g transform="translate({cx} {cy}) scale({s})">'
            '<circle cx="0" cy="-170" r="330" fill="url(#glow)"/>'
            '<path d="M-212,0 C-202,112 -112,172 0,172 C112,172 202,112 212,0 Z" fill="url(#clay)"/>'
            '<path d="M-178,40 C-150,110 -80,142 0,146" stroke="#F7B27A" stroke-width="10" fill="none" '
            'stroke-linecap="round" opacity="0.45"/>'
            '<ellipse cx="0" cy="0" rx="212" ry="38" fill="url(#rim)"/>'
            '<ellipse cx="0" cy="-2" rx="182" ry="26" fill="#4A1607"/>'
            '<ellipse cx="-40" cy="-8" rx="70" ry="7" fill="#F2A31F" opacity="0.35"/>'
            '<path d="M0,-340 C42,-258 98,-176 98,-118 C98,-58 54,-14 0,-14 C-54,-14 -98,-58 -98,-118 '
            'C-98,-176 -42,-258 0,-340 Z" fill="url(#flame)"/>'
            '<path d="M0,-236 C21,-190 46,-144 46,-112 C46,-80 25,-56 0,-56 C-25,-56 -46,-80 -46,-112 '
            'C-46,-144 -21,-190 0,-236 Z" fill="#FFFCF2" opacity="0.92"/>'
            '<rect x="-5" y="-40" width="10" height="34" rx="5" fill="#3A1206"/></g>')


def main():
    with tempfile.TemporaryDirectory() as tmp:
        lifted, toned = Path(tmp) / "lifted.png", Path(tmp) / "toned.png"
        subprocess.run(["swift", str(HERE / "lift.swift"), str(PHOTO), str(lifted)], check=True)
        subprocess.run(["magick", str(lifted), "-crop", CROP, "+repage",
                        "(", "+clone", "-alpha", "extract", "-morphology", "Erode", "Disk:2", "-blur", "0x0.7", ")",
                        "(", "-clone", "0", "-alpha", "off", "-colorspace", "Gray", "-normalize",
                        "-sigmoidal-contrast", "5x45%", "+level-colors", f"{DARK},{LIGHT}", ")",
                        "-delete", "0", "+swap", "-compose", "CopyOpacity", "-composite", "-resize", "1024x1024",
                        str(toned)], check=True)
        uri = "data:image/png;base64," + base64.b64encode(toned.read_bytes()).decode()
        svg = ('<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" '
               'viewBox="0 0 1024 1024" width="1024" height="1024">'
               f'<defs>{DEFS}</defs>'
               '<rect width="1024" height="1024" fill="url(#saffron)"/>'
               '<circle cx="500" cy="330" r="430" fill="url(#halo)"/>'
               f'<image xlink:href="{uri}" href="{uri}" x="12" y="24" width="1000" height="1000"/>'
               '<rect y="700" width="1024" height="324" fill="url(#foot)"/>'
               + lamp(512, 890, 0.66) + '</svg>')
        svg_path = Path(tmp) / "shirdivani-icon.svg"
        svg_path.write_text(svg, encoding="utf-8")
        png = HERE / "AppIcon-1024.png"
        subprocess.run(["rsvg-convert", "-w", "1024", "-h", "1024", "-o", str(png), str(svg_path)], check=True)
    subprocess.run(["magick", str(png), "-alpha", "off", str(png)], check=True)   # App Store icons have no alpha
    APP_ICON.write_bytes(png.read_bytes())
    print("wrote", png.relative_to(REPO), "and", APP_ICON.relative_to(REPO))


if __name__ == "__main__":
    main()
