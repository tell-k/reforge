#!/usr/bin/env python3
"""Writes the diagrams in the READMEs: architecture.svg (English) and architecture.ja.svg (Japanese).

Usage: python3 docs/img/architecture.py

Edit the labels in T or the coordinates below, run it, and look at the result
(for example with: rsvg-convert docs/img/architecture.svg -o /tmp/architecture.png).
"""
import os
from xml.sax.saxutils import escape as E


def render(lang, out):
    T = {
     'en': dict(
      L='The Mac you use now', C='Your private repository', R='The Mac to provision',
      Csub='on GitHub, created from this template',
      user=('You', ['"set up reforge"']), agent=('AI agent', ['skills: reforge-setup,', 'reforge-capture']),
      agent2=('AI agent, or you', ['skill: reforge-apply']),
      setup=('What is on the Mac', ['Homebrew packages, apps', 'config files', 'repositories']),
      capture=('capture', ['scripts/capture.sh', '(make capture)']),
      files=('Captured setup', ['Brewfile', 'home/  (config files, setup scripts)', 'ghq.dump, CAPTURE.md']),
      tools=('Tools', ['scripts/, Makefile', '.agents/skills/  (for AI agents)']),
      boot=('bootstrap', ['scripts/bootstrap.sh', 'installs Homebrew', 'and chezmoi']),
      apply=('apply', ['make apply  (chezmoi)', 'installs software, places', 'config files, clones repos']),
      verify=('verify', ['scripts/verify.sh', 'reports what differs']),
      night=('Nightly job', ['optional, off by default', 'upgrade, then check']),
      a=['ask', 'runs', 'inspect', 'write', 'clone', 'runs', 'apply', 'check'],
      leg1='The flow (in number order)', leg2='Optional nightly job (launchd)'),
     'ja': dict(
      L='いま使っている Mac', C='自分の非公開リポジトリ', R='環境を作る Mac',
      Csub='GitHub 上。この雛形から作る',
      user=('ユーザー', ['「reforge を初期設定して」']), agent=('AI エージェント', ['skill: reforge-setup、', 'reforge-capture']),
      agent2=('AI エージェントか自分', ['skill: reforge-apply']),
      setup=('Mac に入っているもの', ['パッケージ、アプリ', '設定ファイル', 'リポジトリ']),
      capture=('capture', ['scripts/capture.sh', '（make capture）']),
      files=('取り込んだ内容', ['Brewfile', 'home/（設定ファイル、追加の処理）', 'ghq.dump、CAPTURE.md']),
      tools=('道具', ['scripts/、Makefile', '.agents/skills/（AI エージェント向け）']),
      boot=('bootstrap', ['scripts/bootstrap.sh', 'Homebrew と chezmoi', 'を入れる']),
      apply=('apply', ['make apply（chezmoi）', 'ソフトを入れ、設定を置き、', 'リポジトリを clone する']),
      verify=('verify', ['scripts/verify.sh', '違いを報告する']),
      night=('夜間ジョブ', ['任意。既定では無効', '更新してからチェックする']),
      a=['頼む', '実行', '調べる', '書き出す', 'clone', '実行', '適用', '確かめる'],
      leg1='流れ（番号の順）', leg2='任意の夜間ジョブ（launchd）'),
    }[lang]
    INK, SUB = '#1f2a44', '#48546b'
    o = []
    W, H = 1460, 590
    o.append(f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {W} {H}" width="{W}" height="{H}" font-family="'Hiragino Sans','Hiragino Kaku Gothic ProN','Noto Sans JP','Yu Gothic',Meiryo,'Helvetica Neue',Arial,sans-serif">
<defs><marker id="a" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" orient="auto-start-reverse"><path d="M0 0L10 5L0 10z" fill="{INK}"/></marker><marker id="g" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" orient="auto-start-reverse"><path d="M0 0L10 5L0 10z" fill="#8a6d3b"/></marker></defs>
<rect width="{W}" height="{H}" fill="#ffffff"/>''')
    def group(x, y, w, h, fill, stroke, title, sub=None, right=False):
        o.append(f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="14" fill="{fill}" stroke="{stroke}" stroke-width="2"/>')
        tx, anc = (x+w-16, ' text-anchor="end"') if right else (x+16, '')
        o.append(f'<text x="{tx}" y="{y+26}" font-size="15" font-weight="700" fill="{stroke}"{anc}>{E(title)}</text>')
        if sub: o.append(f'<text x="{x+16}" y="{y+45}" font-size="12" fill="{SUB}">{E(sub)}</text>')
    def box(x, y, w, h, stroke, key, fill='#ffffff', dash=False):
        title, lines = T[key]
        d = ' stroke-dasharray="6 4"' if dash else ''
        o.append(f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="8" fill="{fill}" stroke="{stroke}" stroke-width="1.6"{d}/>')
        cx = x + w/2
        total = 15 + 19 + 17*(len(lines)-1) if lines else 15
        ty = y + (h - total)/2 + 13
        o.append(f'<text x="{cx}" y="{ty:.1f}" font-size="15" font-weight="700" fill="{INK}" text-anchor="middle">{E(title)}</text>')
        for i, l in enumerate(lines):
            o.append(f'<text x="{cx}" y="{ty+19+17*i:.1f}" font-size="12" fill="{SUB}" text-anchor="middle" xml:space="preserve">{E(l)}</text>')
    def arrow(x1, y1, x2, y2, n, label, lx, ly, anchor='middle', c=None):
        o.append(f'<path d="M{x1} {y1} L{x2} {y2}" fill="none" stroke="{INK}" stroke-width="2.2" marker-end="url(#a)"/>')
        cx, cy = c if c else ((x1+x2)/2, (y1+y2)/2)
        o.append(f'<circle cx="{cx}" cy="{cy}" r="14" fill="{INK}"/>')
        o.append(f'<text x="{cx}" y="{cy+5.5}" font-size="15" font-weight="700" fill="#ffffff" text-anchor="middle">{n}</text>')
        o.append(f'<text x="{lx}" y="{ly}" font-size="12.5" font-weight="600" fill="{INK}" text-anchor="{anchor}">{E(label)}</text>')

    BL, OR, GR = '#3b6fd6', '#c77d12', '#2e8b57'
    group(30, 130, 480, 390, '#eef4ff', BL, T['L'])
    group(580, 130, 300, 390, '#fff5e6', OR, T['C'], T['Csub'])
    group(950, 130, 480, 390, '#eaf7ee', GR, T['R'], right=True)
    box(50, 30, 180, 70, '#7c4ddb', 'user', fill='#f5efff')
    box(310, 30, 180, 70, '#6b7280', 'agent', fill='#f3f4f6')
    box(970, 30, 180, 70, '#6b7280', 'agent2', fill='#f3f4f6')
    box(50, 230, 180, 100, BL, 'setup')
    box(310, 230, 180, 100, BL, 'capture')
    box(600, 220, 260, 120, OR, 'files')
    box(600, 400, 260, 90, OR, 'tools')
    box(970, 230, 180, 100, GR, 'boot')
    box(1230, 230, 180, 100, GR, 'apply')
    box(1230, 400, 180, 90, GR, 'verify')
    box(970, 400, 180, 90, '#8a94a6', 'night', dash=True)
    a = T['a']
    arrow(230, 65, 310, 65, 1, a[0], 270, 40)
    arrow(400, 100, 400, 230, 2, a[1], 422, 172, 'start', c=(400, 168))
    arrow(230, 280, 310, 280, 3, a[2], 270, 254)
    arrow(490, 280, 600, 280, 4, a[3], 545, 254)
    arrow(860, 280, 970, 280, 5, a[4], 915, 254)
    arrow(1060, 100, 1060, 230, 6, a[5], 1082, 172, 'start', c=(1060, 168))
    arrow(1150, 280, 1230, 280, 7, a[6], 1190, 254)
    arrow(1320, 330, 1320, 400, 8, a[7], 1342, 370, 'start')
    o.append('<path d="M1150 445 L1230 445" fill="none" stroke="#8a6d3b" stroke-width="2.2" stroke-dasharray="6 5" marker-end="url(#g)"/>')
    o.append(f'<line x1="30" y1="558" x2="80" y2="558" stroke="{INK}" stroke-width="2.2" marker-end="url(#a)"/>')
    o.append(f'<text x="92" y="563" font-size="13" font-weight="500" fill="{INK}">{E(T["leg1"])}</text>')
    o.append('<line x1="330" y1="558" x2="380" y2="558" stroke="#8a6d3b" stroke-width="2.2" stroke-dasharray="6 5" marker-end="url(#g)"/>')
    o.append(f'<text x="392" y="563" font-size="13" font-weight="500" fill="{INK}">{E(T["leg2"])}</text>')
    o.append('</svg>')
    open(out, 'w').write('\n'.join(o) + '\n')


if __name__ == '__main__':
    here = os.path.dirname(os.path.abspath(__file__))
    render('en', os.path.join(here, 'architecture.svg'))
    render('ja', os.path.join(here, 'architecture.ja.svg'))
