#!/usr/bin/env python3
"""Writes hero.svg, the image at the top of the READMEs: the whole banner is a casting mold.

Usage: python3 docs/img/hero.py

Look at the result with, for example: rsvg-convert docs/img/hero.svg -o /tmp/hero.png
"""
import os

W, H = 1280, 480
INK = '#07080a'

# Letters are drawn as polygons, so the image looks the same with any font installed.
# Cell: 80 wide, 150 tall. A second list is a hole.
LETTERS = {
    'E': [[(0, 0), (80, 0), (80, 24), (24, 24), (24, 63), (68, 63), (68, 87), (24, 87), (24, 126), (80, 126), (80, 150), (0, 150)]],
    'F': [[(0, 0), (80, 0), (80, 24), (24, 24), (24, 63), (68, 63), (68, 87), (24, 87), (24, 150), (0, 150)]],
    'O': [[(16, 0), (64, 0), (80, 16), (80, 134), (64, 150), (16, 150), (0, 134), (0, 16)],
          [(24, 30), (30, 24), (50, 24), (56, 30), (56, 120), (50, 126), (30, 126), (24, 120)]],
    'G': [[(16, 0), (64, 0), (80, 16), (80, 40), (56, 40), (56, 30), (50, 24), (30, 24), (24, 30), (24, 120), (30, 126), (50, 126),
           (56, 120), (56, 94), (40, 94), (40, 70), (80, 70), (80, 134), (64, 150), (16, 150), (0, 134), (0, 16)]],
    'R': [[(0, 0), (64, 0), (80, 16), (80, 68), (66, 82), (80, 150), (55, 150), (42, 88), (24, 88), (24, 150), (0, 150)],
          [(24, 24), (50, 24), (56, 30), (56, 58), (50, 64), (24, 64)]],
}
WORD = 'REFORGE'
LX, LY, SC, GAP = 478, 138, 1.08, 15   # where the word starts, its scale, the space between letters
RUN_Y = 92                             # the runner above the word
SPRUE_X = 446
# How full each letter's cavity is (1 = full). The iron arrives from the left
FILL = [1, 1, 1, 1, 1, 0.55, 0.12]


def letter_path(ch, x0):
    d = []
    for poly in LETTERS[ch]:
        d.append('M' + ' L'.join(f'{x0 + x * SC:.1f} {LY + y * SC:.1f}' for x, y in poly) + ' Z')
    return ' '.join(d)


def render(out):
    o = []
    a = o.append
    xs = [LX + i * (80 * SC + GAP) for i in range(len(WORD))]
    gates = [x + 40 * SC for x in xs]
    word_h = 150 * SC
    a(f'''<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" viewBox="0 0 {W} {H}" width="{W}" height="{H}" font-family="'Helvetica Neue',Arial,sans-serif">
<title>reforge: a mold with the name and a machine skull, iron being poured in</title>
<defs>
<linearGradient id="plate" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#34383f"/><stop offset="0.5" stop-color="#22252a"/><stop offset="1" stop-color="#131518"/></linearGradient>
<linearGradient id="steel" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#8b9099"/><stop offset="0.45" stop-color="#4c5058"/><stop offset="1" stop-color="#1d1f23"/></linearGradient>
<linearGradient id="bone" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#b8b2a2"/><stop offset="1" stop-color="#5d584e"/></linearGradient>
<linearGradient id="hot" gradientUnits="userSpaceOnUse" x1="{SPRUE_X}" y1="0" x2="{xs[-1] + 80 * SC}" y2="0"><stop offset="0" stop-color="#fff4b8"/><stop offset="0.3" stop-color="#ffb42e"/><stop offset="0.62" stop-color="#ee5a1a"/><stop offset="0.85" stop-color="#a11f0e"/><stop offset="1" stop-color="#5a120b"/></linearGradient>
<linearGradient id="hotv" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#fff4b8"/><stop offset="0.4" stop-color="#ffa62b"/><stop offset="1" stop-color="#c73a12"/></linearGradient>
<radialGradient id="vig" cx="0.5" cy="0.5" r="0.75"><stop offset="0.55" stop-color="#000" stop-opacity="0"/><stop offset="1" stop-color="#000" stop-opacity="0.75"/></radialGradient>
<filter id="grain" x="0" y="0" width="100%" height="100%"><feTurbulence type="fractalNoise" baseFrequency="0.85" numOctaves="3" seed="7"/><feColorMatrix values="0 0 0 0 0.6  0 0 0 0 0.6  0 0 0 0 0.6  0 0 0 0.35 -0.08"/></filter>
<filter id="pits" x="0" y="0" width="100%" height="100%"><feTurbulence type="fractalNoise" baseFrequency="0.035" numOctaves="4" seed="3"/><feColorMatrix values="0 0 0 0 0  0 0 0 0 0  0 0 0 0 0  0 0 0 1.6 -0.75"/></filter>
<filter id="glow" x="-20%" y="-40%" width="140%" height="180%"><feGaussianBlur stdDeviation="14"/></filter>
<filter id="glow2" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="5"/></filter>
<g id="sil"><ellipse cx="235" cy="166" rx="98" ry="108"/><rect x="110" y="236" width="250" height="120" rx="34"/><rect x="100" y="346" width="270" height="100" rx="26"/></g>
<clipPath id="silclip"><ellipse cx="235" cy="166" rx="110" ry="120"/><rect x="98" y="230" width="274" height="120"/><rect x="88" y="336" width="294" height="122" rx="30"/></clipPath>''')
    for i, ch in enumerate(WORD):
        a(f'<path id="L{i}" fill-rule="evenodd" d="{letter_path(ch, xs[i])}"/>')
        top = LY + word_h * (1 - FILL[i])
        a(f'<clipPath id="C{i}"><rect x="{xs[i] - 4:.1f}" y="{top:.1f}" width="{80 * SC + 8:.1f}" height="{word_h + 8:.1f}"/></clipPath>')
    a('</defs>')

    # the plate: the whole banner is one half of a mold
    a(f'<rect width="{W}" height="{H}" fill="#0b0c0e"/>')
    a(f'<rect x="10" y="10" width="{W - 20}" height="{H - 20}" rx="22" fill="url(#plate)" stroke="{INK}" stroke-width="4"/>')
    a(f'<rect x="10" y="10" width="{W - 20}" height="{H - 20}" rx="22" filter="url(#pits)" opacity="0.5"/>')
    a(f'<rect x="10" y="10" width="{W - 20}" height="{H - 20}" rx="22" filter="url(#grain)"/>')
    a(f'<rect x="30" y="30" width="{W - 60}" height="{H - 60}" rx="12" fill="none" stroke="{INK}" stroke-width="5" opacity="0.8"/>')
    a(f'<rect x="32" y="32" width="{W - 60}" height="{H - 60}" rx="12" fill="none" stroke="#70757e" stroke-width="1.2" opacity="0.5"/>')
    for bx, by in [(52, 52), (W - 52, 52), (52, H - 52), (W - 52, H - 52), (640, 52), (640, H - 52)]:
        a(f'<circle cx="{bx + 1.5}" cy="{by + 1.5}" r="11" fill="#6b7078" opacity="0.5"/><circle cx="{bx}" cy="{by}" r="11" fill="#17191c" stroke="{INK}" stroke-width="2"/>')
        a(f'<polygon points="{bx - 6},{by} {bx - 3},{by - 5.2} {bx + 3},{by - 5.2} {bx + 6},{by} {bx + 3},{by + 5.2} {bx - 3},{by + 5.2}" fill="#3a3e45" stroke="{INK}" stroke-width="1.5"/>')

    def recess(d, width):
        a(f'<path d="{d}" fill="none" stroke="#6b7078" stroke-width="{width}" stroke-linecap="round" stroke-linejoin="round" opacity="0.45" transform="translate(2.5,2.5)"/>')
        a(f'<path d="{d}" fill="none" stroke="{INK}" stroke-width="{width}" stroke-linecap="round" stroke-linejoin="round"/>')

    # recesses: sprue, runners, gates, vents
    runner = f'M{SPRUE_X} 20 V{RUN_Y} H{gates[-1]:.1f}'
    to_skull = f'M{SPRUE_X} {RUN_Y} C{SPRUE_X - 40} {RUN_Y} 400 46 340 46 H235 V66'
    recess(runner, 26)
    recess(to_skull, 22)
    for g in gates:
        recess(f'M{g:.1f} {RUN_Y} V{LY + 6}', 16)
    for vx in (xs[1] + 40 * SC, xs[3] + 40 * SC, xs[5] + 40 * SC):
        recess(f'M{vx:.1f} {LY + word_h - 4:.1f} V{LY + word_h + 26:.1f}', 5)
    recess('M112 420 H52 M358 420 H410', 6)
    a(f'<path d="M{SPRUE_X - 34} 12 H{SPRUE_X + 34} L{SPRUE_X + 14} 50 H{SPRUE_X - 14} Z" fill="{INK}" stroke="{INK}" stroke-width="6" stroke-linejoin="round"/>')

    # recesses: the skull's cavity and the letters
    a('<use xlink:href="#sil" fill="#6b7078" stroke="#6b7078" stroke-width="26" stroke-linejoin="round" opacity="0.45" transform="translate(3,3)"/>')
    a(f'<use xlink:href="#sil" fill="#0a0b0d" stroke="#0a0b0d" stroke-width="26" stroke-linejoin="round"/>')
    for i in range(len(WORD)):
        a(f'<use xlink:href="#L{i}" fill="#6b7078" opacity="0.5" transform="translate(3,3)"/>')
        a(f'<use xlink:href="#L{i}" fill="#08090b" stroke="{INK}" stroke-width="5" stroke-linejoin="round"/>')

    # molten iron: first its glow, then the iron itself
    full = gates[5]
    def iron(blur):
        f = ' filter="url(#glow)" opacity="0.85"' if blur else ''
        w = 10 if blur else 0
        a(f'<g{f}>')
        a(f'<path d="M{SPRUE_X} 0 V{RUN_Y} H{full:.1f}" fill="none" stroke="url(#hot)" stroke-width="{15 + w}" stroke-linecap="round" stroke-linejoin="round"/>')
        a(f'<path d="{to_skull}" fill="none" stroke="url(#hotv)" stroke-width="{12 + w}" stroke-linecap="round"/>')
        a(f'<path d="M{full:.1f} {RUN_Y} H{gates[6]:.1f} V{LY + 30}" fill="none" stroke="url(#hot)" stroke-width="{5 + w / 2}" stroke-linecap="round" stroke-linejoin="round"/>')
        for i, g in enumerate(gates[:6]):
            a(f'<path d="M{g:.1f} {RUN_Y} V{LY + 8}" fill="none" stroke="url(#hot)" stroke-width="{9 + w}" stroke-linecap="round"/>')
        for i in range(len(WORD)):
            a(f'<use xlink:href="#L{i}" fill="url(#hot)" clip-path="url(#C{i})"/>')
        a(f'<path d="M{SPRUE_X - 30} 14 H{SPRUE_X + 30} L{SPRUE_X + 12} 48 H{SPRUE_X - 12} Z" fill="url(#hotv)"/>')
        # iron that overflowed the pouring cup and crawls over the plate
        a(f'<path d="M{SPRUE_X + 26} 20 C{SPRUE_X + 60} 16 {SPRUE_X + 78} 34 {SPRUE_X + 66} 52 C{SPRUE_X + 84} 60 {SPRUE_X + 74} 78 {SPRUE_X + 58} 70 C{SPRUE_X + 50} 82 {SPRUE_X + 34} 74 {SPRUE_X + 34} 62 C{SPRUE_X + 22} 56 {SPRUE_X + 18} 34 {SPRUE_X + 26} 20 Z" fill="url(#hotv)"/>')
        a(f'<path d="M{SPRUE_X - 26} 22 C{SPRUE_X - 58} 20 {SPRUE_X - 66} 44 {SPRUE_X - 50} 56 C{SPRUE_X - 56} 76 {SPRUE_X - 36} 80 {SPRUE_X - 32} 64 C{SPRUE_X - 20} 60 {SPRUE_X - 18} 36 {SPRUE_X - 26} 22 Z" fill="url(#hotv)"/>')
        # the pool the skull lies in, and iron running down the cranium
        a('<g clip-path="url(#silclip)">')
        a('<path d="M80 408 C110 396 130 418 160 406 C190 394 210 420 240 408 C270 396 292 420 320 406 C346 394 366 414 392 402 V470 H80 Z" fill="url(#hotv)"/>')
        a('</g></g>')
    iron(True)
    iron(False)
    # crust on the cooling end, bright streaks on the hot end
    a(f'<path d="M{xs[5] + 2:.1f} {LY + word_h * 0.45:.1f} h{80 * SC - 4:.1f}" stroke="#ffcf6a" stroke-width="2.5" opacity="0.8" clip-path="url(#C5)"/>')
    a(f'<path d="M{SPRUE_X - 4} 4 V{RUN_Y - 6}" stroke="#fffbe0" stroke-width="4" stroke-linecap="round" opacity="0.9"/>')
    a(f'<path d="M{SPRUE_X + 14} {RUN_Y - 3} H{gates[2]:.1f}" stroke="#fffbe0" stroke-width="3" stroke-linecap="round" opacity="0.8"/>')
    for i in (0, 1, 2):
        a(f'<path d="M{xs[i] + 5:.1f} {LY + 10:.1f} v{word_h - 22:.1f}" stroke="#fffbe0" stroke-width="3" stroke-linecap="round" opacity="0.55"/>')

    # the machine skull, lying in its cavity
    a(f'<g stroke="{INK}" stroke-width="3" stroke-linejoin="round" stroke-linecap="round">')
    # cables from the back of the skull to the shoulders
    for sx in (1, -1):
        t = '' if sx == 1 else ' transform="translate(470,0) scale(-1,1)"'
        a(f'<g{t} fill="none">')
        for k, (x1, x2) in enumerate([(150, 122), (158, 142), (168, 164)]):
            a(f'<path d="M{x1} {178 + k * 14} C{x1 - 26} {250 + k * 8} {x2 - 10} {300} {x2} 366" stroke="{INK}" stroke-width="11"/>')
            a(f'<path d="M{x1} {178 + k * 14} C{x1 - 26} {250 + k * 8} {x2 - 10} {300} {x2} 366" stroke="#3b3f46" stroke-width="6"/>')
        a('</g>')
    # neck: stacked vertebrae and two pistons
    for k in range(5):
        a(f'<rect x="{217 + k}" y="{318 + k * 11}" width="{36 - 2 * k}" height="9" rx="3" fill="url(#steel)"/>')
    a('<path d="M204 322 L212 372 M266 322 L258 372" stroke-width="7" stroke="#2c2f35" fill="none"/>')
    # shoulders, sternum, ribs
    for sx in (1, -1):
        t = '' if sx == 1 else ' transform="translate(470,0) scale(-1,1)"'
        a(f'<g{t}>')
        a('<path d="M112 384 L204 360 L216 392 L150 424 L108 410 Z" fill="url(#steel)"/>')
        a('<circle cx="140" cy="394" r="5" fill="#15171a"/><circle cx="186" cy="378" r="4" fill="#15171a"/>')
        for k in range(3):
            y = 392 + k * 17
            a(f'<path d="M228 {y} C204 {y - 6} 182 {y + 4} {166 + k * 5} {y + 22}" fill="none" stroke="{INK}" stroke-width="12"/>')
            a(f'<path d="M228 {y} C204 {y - 6} 182 {y + 4} {166 + k * 5} {y + 22}" fill="none" stroke="#7a7468" stroke-width="7"/>')
        a('</g>')
    a('<rect x="226" y="372" width="18" height="76" rx="4" fill="url(#steel)"/>')
    # mandible and lower teeth
    a('<path d="M178 258 L186 302 C190 322 210 332 235 332 C260 332 280 322 284 302 L292 258 L280 280 L190 280 Z" fill="url(#steel)"/>')
    for k in range(8):
        a(f'<path d="M{197 + k * 9.6:.1f} 280 h8 l-1 15 h-6 Z" fill="url(#bone)" stroke-width="1.5"/>')
    # cranium
    a('<path d="M235 60 C178 60 144 100 144 158 C144 194 156 216 170 228 L175 252 C177 264 186 271 196 272 L274 272 C284 271 293 264 295 252 L300 228 C314 216 326 194 326 158 C326 100 292 60 235 60 Z" fill="url(#steel)"/>')
    a('<path d="M150 136 C176 122 294 122 320 136" fill="none" stroke-width="2.5"/>')
    a('<path d="M240 61 L231 84 L243 100 L236 124" fill="none" stroke-width="2.5"/>')
    for rx in (164, 188, 212, 258, 282, 306):
        a(f'<circle cx="{rx}" cy="{128 - abs(rx - 235) * 0.02:.1f}" r="2.6" fill="#15171a" stroke="none"/>')
    # brow, sockets, nose, cheeks
    for sx in (1, -1):
        t = '' if sx == 1 else ' transform="translate(470,0) scale(-1,1)"'
        a(f'<g{t}>')
        a('<path d="M160 146 L222 166 L216 202 C200 212 174 204 164 186 Z" fill="#030304"/>')
        a('<path d="M152 140 L226 160 L224 170 L158 152 Z" fill="#2a2d33"/>')
        a('<path d="M172 218 L200 226 L186 256 Z" fill="#0c0d0f" stroke="none" opacity="0.8"/>')
        a('<path d="M148 172 L160 178 M148 184 L158 188" fill="none" stroke-width="2"/>')
        a('</g>')
    a('<path d="M235 198 L222 230 L235 238 L248 230 Z" fill="#030304"/>')
    # upper teeth
    for k in range(9):
        a(f'<path d="M{193 + k * 9.4:.1f} 254 h8.4 l-0.8 20 h-6.8 Z" fill="url(#bone)" stroke-width="1.5"/>')
    a('</g>')
    # iron running down the cranium from the gate above it
    d = ('M222 58 C206 62 192 72 188 88 C184 104 196 108 194 124 C192 138 181 140 181 154 C181 165 192 165 192 154 '
         'C194 142 205 138 205 122 C205 108 214 104 216 92 C222 100 220 116 226 126 C231 135 240 130 238 120 '
         'C234 104 245 96 245 80 C253 88 262 86 266 96 C270 108 283 104 279 92 C273 72 250 54 222 58 Z')
    a(f'<path d="{d}" fill="#ff8a1c" filter="url(#glow2)" opacity="0.9"/>')
    a(f'<path d="{d}" fill="url(#hotv)" stroke="#7a2408" stroke-width="1.5"/>')
    a('<path d="M200 76 C196 86 202 96 200 110" fill="none" stroke="#fffbe0" stroke-width="3" stroke-linecap="round" opacity="0.8"/>')
    # the eyes
    for ex in (196, 274):
        a(f'<circle cx="{ex}" cy="184" r="13" fill="#ff9a1c" filter="url(#glow2)"/><circle cx="{ex}" cy="184" r="5.5" fill="#ffe08a"/><circle cx="{ex}" cy="184" r="2.2" fill="#fff"/>')

    # engraved lettering
    def engrave(x, y, size, spacing, text, anchor='start', weight=800):
        for dx, fill, op in ((1.6, '#8a909a', 0.75), (0, '#08090b', 1)):
            a(f'<text x="{x + dx}" y="{y + dx}" font-size="{size}" font-weight="{weight}" letter-spacing="{spacing}" fill="{fill}" opacity="{op}" text-anchor="{anchor}">{text}</text>')
    engrave(LX, 372, 30, 9, 'MAC PROVISIONING TOOL')
    engrave(LX, 410, 17, 4.5, 'CAPTURE YOUR MAC. CAST IT AGAIN, ANYWHERE.', weight=700)
    engrave(W - 84, 436, 13, 4, 'CAST NO. 01 &#183; FE 1538&#176;C', anchor='end', weight=700)
    engrave(86, 62, 13, 4, 'MOLD A', weight=700)

    # sparks, and darkness toward the edges
    for cx, cy, r in [(486, 26, 2.4), (402, 20, 2), (520, 60, 1.6), (380, 66, 1.8), (560, 34, 1.4), (600, 70, 1.6), (330, 26, 1.5), (700, 60, 1.3), (466, 118, 1.6), (300, 96, 1.4)]:
        a(f'<circle cx="{cx}" cy="{cy}" r="{r}" fill="#ffc45a"/>')
    a(f'<rect width="{W}" height="{H}" fill="url(#vig)"/>')
    a('</svg>')
    open(out, 'w').write('\n'.join(o) + '\n')


if __name__ == '__main__':
    render(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'hero.svg'))
