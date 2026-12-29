#!/usr/bin/env python3
"""Writes hero.svg, the image at the top of the READMEs: a mold with the name and a figure, full of iron.

Usage: python3 docs/img/hero.py

Look at the result with, for example: rsvg-convert docs/img/hero.svg -o /tmp/hero.png
"""
import os

W, H = 1280, 440
o = []; a = o.append
SW = 13                       # one stroke width for everything that is cast
MONO = {
 'R': 'M0 100 V0 H32 A26 26 0 0 1 32 52 H0 M30 52 L58 100', 'E': 'M56 0 H0 V100 H56 M0 50 H44', 'F': 'M56 0 H0 V100 M0 50 H44',
 'O': 'M30 0 A30 30 0 0 1 60 30 V70 A30 30 0 0 1 0 70 V30 A30 30 0 0 1 30 0 Z', 'G': 'M58 24 A29 29 0 0 0 0 30 V70 A30 30 0 0 0 60 70 V54 H34',
}
GATE = {'R': 0, 'E': 0, 'F': 0, 'O': 30, 'G': 29}
# the figure, drawn with the same stroke. Its own coordinates: centre x = 0, height 232
FIG = ('M-38 68 H38 M0 56 V150 M-30 86 H30 M-26 104 H26 M-20 122 H20 M-22 150 H22 '
       'M-38 68 L-46 150 M38 68 L46 150 M-22 150 L-24 226 H-36 M22 150 L24 226 H36')
HEAD = 'M-10 -4 H10 A14 14 0 0 1 24 10 V28 L16 36 L13 48 H-13 L-16 36 L-24 28 V10 A14 14 0 0 1 -10 -4 Z M-17 13 L-5 18 L-6 25 L-15 23 Z M17 13 L5 18 L6 25 L15 23 Z M0 27 L-3 34 H3 Z'

def cast(d, tf='', w=SW, fill=False, cap='round'):
    """One cavity, full of iron."""
    f = ('fill="{c}" fill-rule="evenodd" stroke="{c}" stroke-width="3"' if fill else 'fill="none" stroke="{c}" stroke-width="%s"' % w)
    g = f'<g transform="{tf}" stroke-linecap="{cap}" stroke-linejoin="round">'
    wide = f.replace('stroke-width="%s"' % w, 'stroke-width="%s"' % (w + 7)).replace('stroke-width="3"', 'stroke-width="10"')
    a(g + f'<path d="{d}" {wide.format(c="#7b818b")} opacity="0.45" transform="translate(1.2,1.4)"/>'
          f'<path d="{d}" {wide.format(c="#060708")}/>'
          f'<path d="{d}" {f.format(c="#ff7a18")} filter="url(#glow)" opacity="0.35"/>'
          f'<path d="{d}" {f.format(c="url(#heat)")}/></g>')

SX, RY = 290, 84
a(f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {W} {H}" width="{W}" height="{H}" font-family="'Helvetica Neue',Arial,sans-serif">
<defs>
<linearGradient id="plate" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#2a2d32"/><stop offset="0.5" stop-color="#1b1d21"/><stop offset="1" stop-color="#101113"/></linearGradient>
<radialGradient id="heat" gradientUnits="userSpaceOnUse" cx="{SX}" cy="{RY}" r="1050"><stop offset="0" stop-color="#fff3c4"/><stop offset="0.12" stop-color="#ffc24a"/><stop offset="0.4" stop-color="#f4801a"/><stop offset="0.75" stop-color="#cf470e"/><stop offset="1" stop-color="#8f240a"/></radialGradient>
<radialGradient id="vig" cx="0.5" cy="0.5" r="0.8"><stop offset="0.5" stop-color="#000" stop-opacity="0"/><stop offset="1" stop-color="#000" stop-opacity="0.8"/></radialGradient>
<filter id="grain" x="0" y="0" width="100%" height="100%"><feTurbulence type="fractalNoise" baseFrequency="0.9" numOctaves="3" seed="7"/><feColorMatrix values="0 0 0 0 0.55  0 0 0 0 0.55  0 0 0 0 0.55  0 0 0 0.28 -0.08"/></filter>
<filter id="glow" x="-30%" y="-30%" width="160%" height="160%"><feGaussianBlur stdDeviation="7"/></filter>
</defs>
<rect width="{W}" height="{H}" fill="url(#plate)"/><rect width="{W}" height="{H}" filter="url(#grain)"/>''')

SC, GAP = 1.55, 30
LX, LY = 372, 158
ADV = [58, 56, 48, 60, 58, 60, 56]
xs = []
x = LX
for adv in ADV:
    xs.append(x); x += adv * SC + GAP
gates = [x + GATE[ch] * SC for x, ch in zip(xs, 'REFORGE')]
FX, FY = 200, 126
# sprue, runner, gates: thinner than what is cast
run = f'M{SX} 0 V{RY} M{FX} {RY} H{gates[-1]:.1f} M{FX} {RY} V{FY}'
for g in gates: run += f' M{g:.1f} {RY} V{LY}'
cast(run, w=6, cap='butt')
for x, ch in zip(xs, 'REFORGE'):
    cast(MONO[ch], f'translate({x:.1f},{LY}) scale({SC})', w=SW / SC * 1.25, cap='butt')
cast(FIG, f'translate({FX},{FY}) scale(1.12)', w=SW * 0.72)
cast(HEAD, f'translate({FX},{FY}) scale(1.12)', fill=True)
for dx, fill, op in ((1.1, '#9aa0aa', 0.85), (0, '#060708', 1)):
    a(f'<text x="{LX + dx - 6}" y="{384 + dx}" font-size="16" font-weight="500" letter-spacing="9" fill="{fill}" opacity="{op}">A PROVISIONING TOOL FOR MACOS</text>')
a(f'<rect width="{W}" height="{H}" fill="url(#vig)"/></svg>')
open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'hero.svg'), 'w').write('\n'.join(o) + '\n')
