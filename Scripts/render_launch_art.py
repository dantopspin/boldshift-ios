#!/usr/bin/env python3
"""Draws the launch pictures in the app icon's look, by day and by night (boards 140 and 141).

    python3 Scripts/render_launch_art.py      # needs Google Chrome on a Mac

Everything is drawn on a 390 pt wide page. `LaunchHills` and `LaunchPip` are the lowest 460 pt of it,
so the storyboard and `LaunchScene` pin both to the bottom edge. Change all three together.
"""
import base64
import json
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
ASSETS = ROOT / "BoldShift/Assets.xcassets"
FONT = ROOT / "BoldShift/Fonts/BricolageGrotesque.ttf"
CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
PAGE, BAND = (390, 844), (390, 460)

DAY = dict(sky=("#7CC1FF", "#EAF5FF"), orb=("#FFD76B", "#FFF0C4"), halo="#FFE2A0", radius=138, ink="#14161C",
           hills=(("#97C6BD", "#CFE5E2"), ("#86BAAE", "#C2DDD9"), ("#7FB5A8", "#A9CEC8")),
           body=("#FFE033", "#FFCC05", "#FF9D00"), rim="#FFFBE0", glow=("#FFF6C9", .7), eye="#F8F1EC", cheek="#FF9206")
NIGHT = dict(sky=("#0C1A2C", "#21394F"), orb=("#F1F3F5", "#C9D0D6"), halo="#CFE0F2", radius=130, ink="#F3F6FA",
             hills=(("#2B5F58", "#1B3B45"), ("#2C5E57", "#16323B"), ("#285850", "#12282E")),
             body=("#FFC62E", "#F2A90A", "#B4700A"), rim="#FFE27A", glow=("#FFC24A", .45), eye="#EFE4DA", cheek="#E87808")
STARS = ((34, 150, 1.3, .7), (88, 196, 1, .5), (120, 142, 1.2, .6), (150, 52, 1, .4), (238, 128, 1, .5), (262, 40, 1.3, .6),
         (330, 70, 1.1, .6), (366, 128, 1.3, .7), (356, 24, 1, .5), (60, 24, 1.1, .5), (306, 300, 1.2, .5), (214, 340, 1, .4))
# Pip as in the icon, on its 1024 square, continued below the edge.
PIP = ("M205 1240 C190 1000 232 850 300 720 C355 620 440 520 508 474 C524 464 536 474 535 490 C533 520 538 552 566 552 "
       "C640 546 742 380 776 216 C780 198 794 194 812 202 C900 244 985 352 1022 450 C1080 600 1100 900 1090 1240 Z")


def ramp(name, top, bottom):
    return f'<linearGradient id="{name}" x1="0" y1="0" x2="0" y2="1"><stop stop-color="{top}"/><stop offset="1" stop-color="{bottom}"/></linearGradient>'


def svg(size, defs, body):
    return f'<svg xmlns="http://www.w3.org/2000/svg" width="{size[0]}" height="{size[1]}" style="display:block"><defs>{defs}</defs>{body}</svg>'


def scene(content):  # the icon's square, placed on the lowest part of the page
    return f'<g transform="translate(-60 0) scale(.45)">{content}</g>'


def sky(c):
    stars = "".join(f'<circle cx="{x}" cy="{y}" r="{r}" fill="#DCE8F7" opacity="{o}"/>' for x, y, r, o in STARS) if c is NIGHT else ""
    return svg(PAGE, ramp("s", *c["sky"]), f'<rect width="390" height="844" fill="url(#s)"/>{stars}')


def hills(c):
    defs = (ramp("orb", *c["orb"]) + "".join(ramp(f"h{i}", *pair) for i, pair in enumerate(c["hills"]))
            + f'<radialGradient id="halo"><stop offset=".45" stop-color="{c["halo"]}" stop-opacity=".75"/><stop offset="1" stop-color="{c["halo"]}" stop-opacity="0"/></radialGradient>')
    return svg(BAND, defs, scene(
        f'<circle cx="314" cy="300" r="230" fill="url(#halo)"/><circle cx="314" cy="300" r="{c["radius"]}" fill="url(#orb)"/>'
        '<path d="M-200 700 L250 440 L400 380 Q436 360 480 378 L1100 660 V1240 H-200 Z" fill="url(#h0)"/>'
        '<path d="M-200 520 L150 330 Q186 308 224 330 L720 590 V1240 H-200 Z" fill="url(#h1)"/>'
        '<path d="M-200 650 L100 502 Q138 482 180 502 L560 700 V1240 H-200 Z" fill="url(#h2)"/>'))


def pip(c):
    def eye(x, y, w, h, turn, px, py):
        return (f'<ellipse cx="{x}" cy="{y}" rx="{w}" ry="{h}" fill="{c["eye"]}" transform="rotate({turn} {x} {y})"/>'
                f'<ellipse cx="{px}" cy="{py}" rx="44" ry="51" fill="#3A2820" transform="rotate(35 {px} {py})"/>'
                f'<circle cx="{px - 13}" cy="{py - 24}" r="13" fill="{c["eye"]}"/>')
    a, b, d = c["body"]
    defs = (f'<linearGradient id="b" x1=".2" y1=".1" x2="1" y2=".75"><stop stop-color="{a}"/><stop offset=".5" stop-color="{b}"/><stop offset="1" stop-color="{d}"/></linearGradient>'
            f'<clipPath id="c"><path d="{PIP}"/></clipPath>'
            '<filter id="r" x="-20%" y="-20%" width="140%" height="140%"><feGaussianBlur stdDeviation="13"/></filter>'
            '<filter id="g" x="-30%" y="-30%" width="160%" height="160%"><feGaussianBlur stdDeviation="26"/></filter>')
    return svg(BAND, defs, scene(
        f'<path d="{PIP}" fill="{c["glow"][0]}" opacity="{c["glow"][1]}" filter="url(#g)"/><path d="{PIP}" fill="url(#b)"/>'
        f'<g clip-path="url(#c)"><path d="{PIP}" fill="none" stroke="{c["rim"]}" stroke-width="34" filter="url(#r)"/></g>'
        + eye(513, 755, 88, 92, 28, 490, 713) + eye(768, 709, 96, 93, 20, 737, 668)
        + '<path d="M590 868 Q646 912 700 848" fill="none" stroke="#4A2E1C" stroke-width="16" stroke-linecap="round"/>'
        f'<ellipse cx="407" cy="886" rx="54" ry="36" fill="{c["cheek"]}" transform="rotate(-12 407 886)"/>'
        f'<ellipse cx="889" cy="815" rx="60" ry="36" fill="{c["cheek"]}" transform="rotate(-4 889 815)"/>'))


def name(c):
    font = base64.b64encode(FONT.read_bytes()).decode()
    return (f'<style>@font-face{{font-family:B;src:url(data:font/ttf;base64,{font});font-weight:200 800}}</style>'
            f'<div style="width:260px;height:60px;line-height:60px;text-align:center;font:800 44px/60px B;letter-spacing:-1px;color:{c["ink"]}">BoldShift</div>')


def render(html, size, scale, out):
    with tempfile.TemporaryDirectory() as folder:
        page = Path(folder) / "page.html"
        page.write_text(f'<meta charset="utf-8"><body style="margin:0;background:transparent">{html}')
        subprocess.run([CHROME, "--headless", "--disable-gpu", "--hide-scrollbars", "--default-background-color=00000000",
                        f"--force-device-scale-factor={scale}", f"--window-size={size[0]},{size[1]}", f"--screenshot={out}", page.as_uri()],
                       check=True, capture_output=True)


# The sky and hills are soft, so 2x is enough for them. That keeps the pictures light to unpack at launch.
for asset, draw, size, scales in (("LaunchSky", sky, PAGE, (2,)), ("LaunchHills", hills, BAND, (2,)),
                                  ("LaunchPip", pip, BAND, (2, 3)), ("LaunchName", name, (260, 60), (2, 3))):
    folder, images = ASSETS / f"{asset}.imageset", []
    folder.mkdir(exist_ok=True)
    for mode, colours in (("", DAY), ("-Dark", NIGHT)):
        for scale in scales:
            file = f"{asset}{mode}@{scale}x.png"
            render(draw(colours), size, scale, folder / file)
            entry = {"idiom": "universal", "filename": file, "scale": f"{scale}x"}
            if mode:
                entry["appearances"] = [{"appearance": "luminosity", "value": "dark"}]
            images.append(entry)
    (folder / "Contents.json").write_text(json.dumps({"images": images, "info": {"author": "xcode", "version": 1}}, indent=2) + "\n")
    print(asset, size)
