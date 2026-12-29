#!/usr/bin/env python3
"""Draws Pip. The poses below are the source; `BoldShift/DesignSystem/PipPoses.swift` is made from them.

    python3 Scripts/draw_pip.py            # rewrite PipPoses.swift
    python3 Scripts/draw_pip.py --svg DIR  # also write each pose as SVG, to look at

Shapes are SVG on a 200 x 215 page, feet at y 207. Each point gets the same small nudge
for the same place, so lines look drawn by hand while a fill and its outline stay together.
"""
import math
import re
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SOFT = '#39435F'
AIR = '#39435E'  # lines beside Pip, drawn on the page itself: light at night
WOBBLE = 0.5

# ---- shapes
N='#1B2440'; Y='#FFCF3D'; O='#FF8A2B'; W='#FFFFFF'; C='#FFF0B3'; SK='#BFE3FF'
BODY='M105 20 C117 45 158 76 157 127 C156 163 131 183 99 183 C66 182 43 163 44 126 C45 101 59 86 67 64 C71 76 77 83 86 83 C97 70 91 43 105 20 Z'
_n=[0]
def tube(d,c=Y,w=9): return f'<path d="{d}" fill="none" stroke="{N}" stroke-width="{w+9}" stroke-linecap="round" stroke-linejoin="round"/><path d="{d}" fill="none" stroke="{c}" stroke-width="{w}" stroke-linecap="round" stroke-linejoin="round"/>'
def hand(x,y,r=9,c=Y): return f'<circle cx="{x}" cy="{y}" r="{r}" fill="{c}" stroke="{N}" stroke-width="4.5"/>'
def ln(d,w=4.5,c=N): return f'<path d="{d}" fill="none" stroke="{c}" stroke-width="{w}" stroke-linecap="round" stroke-linejoin="round"/>'
def shp(d,f,w=4.5): return f'<path d="{d}" fill="{f}" stroke="{N}" stroke-width="{w}" stroke-linejoin="round" stroke-linecap="round"/>'
def eye(x,y,r=13,px=0,py=0,pr=5,lid=0,tilt=0,low=0):
    _n[0]+=1; i=f'e{_n[0]}'; s=f'<clipPath id="{i}"><circle cx="{x}" cy="{y}" r="{r}"/></clipPath><g clip-path="url(#{i})"><circle cx="{x}" cy="{y}" r="{r}" fill="{W}"/><circle cx="{x+px}" cy="{y+py}" r="{pr}" fill="{N}"/>'
    if lid: ly=y-r+2*r*lid; s+=f'<g transform="rotate({tilt} {x} {ly})"><rect x="{x-30}" y="{ly-50}" width="60" height="50" fill="{Y}"/><path d="M{x-30} {ly}H{x+30}" stroke="{N}" stroke-width="4.5"/></g>'
    if low: ly=y+r-2*r*low; s+=f'<rect x="{x-30}" y="{ly}" width="60" height="50" fill="{Y}"/><path d="M{x-30} {ly}H{x+30}" stroke="{N}" stroke-width="4"/>'
    return s+f'</g><circle cx="{x}" cy="{y}" r="{r}" fill="none" stroke="{N}" stroke-width="4"/>'
def cheeks(o=1): return f'<ellipse cx="60" cy="137" rx="7" ry="4.5" fill="{O}" opacity="{o}"/><ellipse cx="140" cy="137" rx="7" ry="4.5" fill="{O}" opacity="{o}"/>'
def drop(x,y,s=1): return f'<g transform="translate({x} {y}) scale({s})">'+shp('M0 -11 C6 -3 8 1 8 5 A8 8 0 0 1 -8 5 C-8 1 -6 -3 0 -11 Z',SK,3.6)+'</g>'
def feet(a=(80,200),b=(120,200),la='M82 178V196',lb='M118 178V196'):
    f=lambda x,y:shp(f'M{x-15} {y+6} C{x-16} {y-5} {x-5} {y-9} {x+2} {y-7} C{x+12} {y-6} {x+17} {y} {x+15} {y+6} Z',O)
    return tube(la,O,6)+tube(lb,O,6)+f(*a)+f(*b)
def pip(face,back='',front='',ft=None,tilt=0,defs=''):
    return (ft or feet())+f'<g transform="rotate({tilt} 100 190)">'+back+shp(BODY,Y,5)+face+front+'</g>'
# ---- faces
F={}
F['happy']=eye(82,116,12,1,1,5.5)+eye(119,115,12,-1,1,5.5)+shp('M86 139 Q100 143 115 138 Q112 157 100 157 Q89 156 86 139 Z',N,3)+f'<path d="M94 153 Q101 147 108 152 Q101 158 94 153Z" fill="{O}"/>'+cheeks()
F['nervous']=eye(81,116,14,6,1,4)+eye(120,115,14,6,1,4)+ln('M66 97 Q73 90 82 92')+ln('M136 96 Q129 89 120 91')+ln('M83 147 q5 -7 10 0 t10 0 t10 0')+cheeks(.8)
F['scared']=eye(79,113,17,0,0,3)+eye(121,113,17,0,0,3)+ln('M60 92 Q68 82 78 86')+ln('M141 92 Q133 82 122 86')+shp('M76 142 Q100 134 125 142 Q128 158 118 158 L83 158 Q73 158 76 142 Z',W,4)+ln('M76 149.5H125',2.6)+ln('M88 140V157M100 138V157M112 140V157',2.6)
F['determined']=eye(82,117,14,5,0,5,.2,10)+eye(121,116,14,5,0,5,.2,-10)+ln('M66 97 L91 103',5.5)+ln('M138 95 L112 102',5.5)+ln('M86 145 Q102 154 119 141')+ln('M118 137 q4 1 5 5',4)+cheeks()
F['relieved']=ln('M69 117 Q81 126 93 117')+ln('M107 117 Q119 126 131 117')+ln('M68 100 Q76 94 85 97')+ln('M132 100 Q124 94 115 97')+shp('M94 143 q7 -6 13 0 q3 8 -6 9 q-10 -1 -7 -9Z',N,2)+cheeks()
F['proud']=ln('M69 120 Q81 106 93 120',5)+ln('M107 120 Q119 106 131 120',5)+shp('M78 137 Q100 143 123 137 Q120 162 100 162 Q81 161 78 137 Z',N,3)+f'<path d="M82 140 Q100 145 119 140 L118 146 Q100 150 83 146Z" fill="{W}"/><path d="M90 157 Q100 148 111 156 Q101 162 90 157Z" fill="{O}"/>'+cheeks()
F['sleepy']=eye(81,118,13,1,4,5,.66,4)+eye(120,118,13,1,4,5,.58,-4)+ln('M91 146 Q100 150 110 145')+cheeks(.7)
arm=lambda d,x,y:tube(d)+hand(x,y)
P={}
P['happy']=pip(F['happy'],arm('M52 140 Q34 146 27 130',26,127)+arm('M148 138 Q170 128 171 104',171,101))
P['nervous']=pip(F['nervous'],'',tube('M53 152 Q58 173 86 169')+tube('M148 151 Q144 173 116 169')+hand(92,168)+hand(109,170)+drop(150,72,1.05),tilt=-3)
P['scared']=pip(F['scared'],'',tube('M50 142 Q36 126 48 112')+hand(49,110)+tube('M151 142 Q166 126 153 112')+hand(152,110)+drop(31,72,.9)+drop(170,66,1.1)+ln('M29 160 q-5 5 0 10 M171 160 q5 5 0 10',4),feet((76,200),(114,200)))
P['determined']=pip(F['determined'],arm('M52 140 Q30 142 24 124',24,121),tube('M150 142 Q172 150 180 134')+hand(181,130,10)+drop(40,70,.95)+ln('M20 158h-14 M26 174h-18 M18 190h-10',4,AIR),feet((66,196),(141,200),'M82 176Q80 190 64 192','M118 176Q124 190 138 196'),tilt=7)
P['relieved']=pip(F['relieved'],arm('M52 142 Q36 158 33 176',33,177)+arm('M149 142 Q165 158 168 176',168,177),shp('M118 152 q8 -7 13 0 q9 0 7 8 q-1 6 -9 4 q-8 4 -10 -3 q-6 -4 -1 -9Z',W,3.6),tilt=2)
P['proud']=pip(F['proud'],arm('M50 136 Q26 118 27 88',27,85)+arm('M151 136 Q175 118 174 88',174,85),ln('M14 66 l-6 -8 M30 58 l-1 -10 M186 66 l6 -8 M171 58 l1 -10',4.5,O),'<g transform="translate(0 -9)">'+feet((74,203),(126,203),'M82 178L77 198','M118 178L123 198')+'</g>')
P['sleepy']=pip(F['sleepy'],arm('M52 144 Q38 156 36 172',36,173),tube('M149 144 Q160 160 134 151')+hand(131,149,8)+f'<g fill="none" stroke="{AIR}" stroke-width="4" stroke-linecap="round" stroke-linejoin="round"><path d="M160 74h12l-12 14h12"/><path d="M181 48h9l-9 11h9"/></g>',tilt=-5)
# ---- poses
def ground(x1,x2,y=207): return ln(f'M{x1} {y}H{x2}',5,AIR)
cue=lambda x,y,r:f'<g transform="translate({x} {y}) rotate({r})">'+shp('M-24 -15H24V16H-24Z',W,4.5)+ln('M-14 -5H13M-14 4H6',3,O)+'</g>'
paper=lambda x,y,r:f'<g transform="translate({x} {y}) rotate({r})">'+shp('M-13 -8H13V9H-13Z',W,4)+ln('M-7 0H6',2.6,O)+'</g>'
mic=ln('M206 207V92',5)+shp('M188 208 Q206 196 224 208 Z',N,4)+f'<g transform="rotate(-38 206 88)">'+shp('M200 84H212V106H200Z',N,3)+f'<circle cx="206" cy="75" r="13" fill="{O}" stroke="{N}" stroke-width="4.5"/>'+ln('M196 70L216 80M197 80L215 69',2.4)+'</g>'
speak=ground(6,240)+mic+pip(F['nervous'],'',cue(98,176,-5)+tube('M51 146 Q42 170 66 177')+hand(71,178)+tube('M150 146 Q159 170 131 175')+hand(126,174)+drop(153,70,1.05)+ln('M60 188 q-6 -3 -8 -8 M140 187 q6 -3 8 -8',3.6,AIR),tilt=0)+paper(29,196,-16)+paper(176,198,14)+ln('M22 170 q6 5 1 12',3.4,AIR)
cur='#E8543F'; curd='#C93F2E'
curtain=shp('M112 -14 C118 40 104 84 116 130 C122 160 108 186 112 207 H236 V-14 Z',cur,5)+''.join(ln(f'M{x} -4 C{x+6} 60 {x-7} 120 {x} 200',4.5,curd) for x in(142,170,198,224))+shp('M100 -26H240V-10H100Z',O,5)
peek=ground(4,236)+f'<g transform="rotate(-9 100 190)">'+pip(eye(77,114,15,-6,1,4)+eye(116,113,15,-6,1,4)+ln('M62 93 Q69 86 78 88')+ln('M131 93 Q124 86 115 88')+ln('M74 147 q5 -7 10 0 t10 0')+f'<ellipse cx="58" cy="136" rx="7" ry="4.5" fill="{O}"/>',feet() and '',drop(40,66,1))+'</g>'+curtain+tube('M122 150 Q112 158 106 152',Y,7)+''.join(hand(x,y,7) for x,y in((113,138),(110,150),(112,162)))


SMALL = shp(BODY,Y,11)+''.join(f'<ellipse cx="{x}" cy="117" rx="8" ry="11" fill="{N}"/>' for x in(80,121))+ln('M84 144 Q100 158 118 143',9)
# What the app shows: (drawing, page x, page y, page width, page height)
BOX = (-8.7, 10, 217.4, 217.4)
NEAR = (17, 12, 168, 178)
POSES = {k: (P[k], *BOX) for k in ('happy','nervous','determined','relieved','proud','sleepy')}
POSES |= {k + 'Face': (shp(BODY,Y,6.5)+F[k], *NEAR) for k in ('happy','nervous','determined','relieved','proud','sleepy')}
POSES |= {'mini': (SMALL, 26, 10, 148, 182), 'curtain': (peek, 0, -30, 240, 245), 'microphone': (speak, 0, 0, 240, 215)}
ROLES = {N:'ink', SOFT:'outline', AIR:'air', Y:'body', O:'orange', W:'white', SK:'sweat', '#E8543F':'curtain', '#C93F2E':'fold'}
THIN = {5:4.2, 4.5:3.8, 4:3.4, 3.6:3.1, 6.5:5.6, 11:9.6, 18:16.2, 16:14.2, 15:13.4}


def segments(d):
    """Absolute M, L, C and Z from any path used above."""
    d = d.replace('A8 8 0 0 1 -8 5', 'C8 16 -8 16 -8 5')
    tokens = re.findall(r'[A-Za-z]|-?\d*\.?\d+', d)
    i, x, y, sx, sy, cmd, last, out = 0, 0, 0, 0, 0, '', None, []
    def num():
        nonlocal i
        i += 1
        return float(tokens[i - 1])
    while i < len(tokens):
        if tokens[i].isalpha():
            cmd = tokens[i]; i += 1
        c, (ox, oy) = cmd.upper(), ((x, y) if cmd.islower() else (0, 0))
        if c == 'Z':
            out.append(('Z', [])); x, y = sx, sy
        elif c == 'M':
            x, y = num() + ox, num() + oy; sx, sy = x, y
            out.append(('M', [(x, y)])); cmd = 'l' if cmd == 'm' else 'L'
        elif c in 'HVL':
            if c != 'V': nx = num() + ox
            else: nx = x
            ny = y if c == 'H' else num() + oy
            # Long straight lines get points to bend at.
            n = max(1, round(math.hypot(nx - x, ny - y) / 22))
            for k in range(1, n + 1): out.append(('L', [(x + (nx - x) * k / n, y + (ny - y) * k / n)]))
            x, y = nx, ny
        elif c in 'QT':
            p = (num() + ox, num() + oy) if c == 'Q' else (2 * x - last[0], 2 * y - last[1])
            nx, ny = num() + ox, num() + oy; last = p
            out.append(('C', [(x + 2/3 * (p[0] - x), y + 2/3 * (p[1] - y)), (nx + 2/3 * (p[0] - nx), ny + 2/3 * (p[1] - ny)), (nx, ny)]))
            x, y = nx, ny
        elif c == 'C':
            pts = [(num() + ox, num() + oy) for _ in range(3)]
            out.append(('C', pts)); x, y = pts[2]
        else:
            raise ValueError(cmd)
    return out


def ellipse(cx, cy, rx, ry):
    k = .5523
    return (f'M{cx+rx} {cy}C{cx+rx} {cy+ry*k} {cx+rx*k} {cy+ry} {cx} {cy+ry}C{cx-rx*k} {cy+ry} {cx-rx} {cy+ry*k} {cx-rx} {cy}'
            f'C{cx-rx} {cy-ry*k} {cx-rx*k} {cy-ry} {cx} {cy-ry}C{cx+rx*k} {cy-ry} {cx+rx} {cy-ry*k} {cx+rx} {cy}Z')


def outline(node):
    a = node.attrib
    if node.tag == 'path': return a['d']
    if node.tag == 'circle': return ellipse(float(a['cx']), float(a['cy']), float(a['r']), float(a['r']))
    if node.tag == 'ellipse': return ellipse(*(float(a[k]) for k in ('cx', 'cy', 'rx', 'ry')))
    if node.tag == 'rect':
        x, y, w, h = (float(a[k]) for k in ('x', 'y', 'width', 'height'))
        return f'M{x} {y}L{x+w} {y}L{x+w} {y+h}L{x} {y+h}Z'
    return None


def times(m, n):
    a, b, c, d, e, f = m; g, h, i, j, k, l = n
    return (a*g + c*h, b*g + d*h, a*i + c*j, b*i + d*j, a*k + c*l + e, b*k + d*l + f)


def transform(text):
    m = (1, 0, 0, 1, 0, 0)
    for name, args in re.findall(r'(\w+)\(([^)]*)\)', text or ''):
        v = [float(n) for n in re.split(r'[ ,]+', args.strip())]
        if name == 'translate': m = times(m, (1, 0, 0, 1, v[0], v[1]))
        elif name == 'scale': m = times(m, (v[0], 0, 0, v[0], 0, 0))
        elif name == 'rotate':
            r, (x, y) = math.radians(v[0]), (v[1:] or (0, 0))
            m = times(times(times(m, (1, 0, 0, 1, x, y)), (math.cos(r), math.sin(r), -math.sin(r), math.cos(r), 0, 0)), (1, 0, 0, 1, -x, -y))
    return m


def layers(art, phase):
    root, found, clips = ET.fromstring(f'<g>{art}</g>'), [], {}
    def nudge(x, y):
        return (x + WOBBLE * (.9 * math.sin(x*.075 + y*.06 + phase) + .5 * math.sin(y*.11 - x*.05 + phase*2)),
                y + WOBBLE * (.9 * math.sin(y*.07 - x*.065 + phase + 2) + .5 * math.sin(x*.1 + y*.05 + phase)))
    def path(d, m):
        text = ''
        for c, points in segments(d):
            moved = [nudge(x, y) for x, y in points]
            text += c + ' '.join(f'{m[0]*x + m[2]*y + m[4]:.1f} {m[1]*x + m[3]*y + m[5]:.1f}' for x, y in moved)
        return text
    def walk(node, m, style, clip):
        m = times(m, transform(node.get('transform')))
        style = {**style, **{k: node.get(k) for k in ('fill', 'stroke', 'stroke-width', 'opacity') if node.get(k)}}
        if node.tag == 'clipPath':
            clips[node.get('id')] = path(outline(node[0]), m); return
        if node.get('clip-path'): clip = clips[node.get('clip-path')[5:-1]]
        d = outline(node)
        if d:
            fill, stroke = style.get('fill', 'none'), style.get('stroke', 'none')
            scale = math.hypot(m[0], m[1]); width = float(style.get('stroke-width', 1))
            if stroke in (N, AIR): stroke, width = SOFT if stroke == N else AIR, THIN.get(width, width)
            found.append(dict(d=path(d, m), fill=ROLES.get(fill), stroke=ROLES.get(stroke), width=round(width * scale, 2),
                              opacity=float(style.get('opacity', 1)), clip=clip))
        for child in node: walk(child, m, style, clip)
    walk(root, (1, 0, 0, 1, 0, 0), {}, None)
    return found


def main():
    swift = ['// Made by Scripts/draw_pip.py. Change the poses there, not here.', '', 'extension PipPose {']
    for n, (name, (art, x, y, w, h)) in enumerate(POSES.items()):
        made = layers(art, len(name) * .7)
        swift.append(f'    static let {name} = PipPose(x: {x}, y: {y}, width: {w}, height: {h}, layers: [')
        for l in made:
            parts = [f'"{l["d"]}"']
            if l['fill']: parts.append(f'fill: .{l["fill"]}')
            if l['stroke']: parts.append(f'stroke: .{l["stroke"]}, width: {l["width"]:g}')
            if l['opacity'] != 1: parts.append(f'opacity: {l["opacity"]:g}')
            if l['clip']: parts.append(f'clip: "{l["clip"]}"')
            swift.append(f'        .init({", ".join(parts)}),')
        swift.append('    ])')
    swift.append('}')
    (ROOT / 'BoldShift/DesignSystem/PipPoses.swift').write_text('\n'.join(swift) + '\n')
    if '--svg' in sys.argv:
        folder = Path(sys.argv[sys.argv.index('--svg') + 1]); folder.mkdir(parents=True, exist_ok=True)
        colour = {v: k for k, v in ROLES.items()}
        for name, (art, x, y, w, h) in POSES.items():
            body = ''
            for i, l in enumerate(layers(art, len(name) * .7)):
                clip = f' clip-path="url(#c{i})"' if l['clip'] else ''
                if clip: body += f'<clipPath id="c{i}"><path d="{l["clip"]}"/></clipPath>'
                body += (f'<path d="{l["d"]}" fill="{colour.get(l["fill"], "none")}" stroke="{colour.get(l["stroke"], "none")}" '
                         f'stroke-width="{l["width"]}" opacity="{l["opacity"]}" stroke-linecap="round" stroke-linejoin="round"{clip}/>')
            (folder / f'{name}.svg').write_text(f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{x} {y} {w} {h}">{body}</svg>')


if __name__ == '__main__':
    main()
