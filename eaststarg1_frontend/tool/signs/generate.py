"""Generates the app's road signs: SVG sources and the PNGs the app loads.
Usage: python3 generate.py FONT.ttf SVG_DIR PNG_DIR (needs fonttools and rsvg-convert).
All shapes are original drawings. Lettering is IBM Plex Sans Condensed Bold (SIL OFL 1.1), converted to outlines."""
import math, os, subprocess, sys
from fontTools.ttLib import TTFont
from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen
FONT, SVG, PNG = sys.argv[1:4]
F = TTFont(FONT); GS = F.getGlyphSet(); CM = F.getBestCmap(); CAP = F['OS/2'].sCapHeight
K, Y, R, W, LG = '#16181a', '#fdc82f', '#c8202f', '#ffffff', '#cfe52e'

def text(s, cx, base, cap, fill=K, maxw=None):
    k = cap / CAP; w = sum(GS[CM[ord(c)]].width for c in s) * k
    sx = k * min(1, maxw / w) if maxw else k; w = w / k * sx
    x = cx - w / 2; d = ''
    for c in s:
        g = CM[ord(c)]; p = SVGPathPen(GS, ntos=lambda v: f'{v:.1f}')
        GS[g].draw(TransformPen(p, (sx, 0, 0, -k, x, base))); d += p.getCommands(); x += GS[g].width * sx
    return f'<path fill="{fill}" d="{d}"/>'
def poly(pts, fill=K, extra=''): return f'<polygon points="{" ".join(f"{x:g},{y:g}" for x, y in pts)}" fill="{fill}" {extra}/>'
def rect(x, y, w, h, fill=K, r=0, extra=''): return f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{r}" fill="{fill}" {extra}/>'
def circ(x, y, r, fill=K, extra=''): return f'<circle cx="{x}" cy="{y}" r="{r}" fill="{fill}" {extra}/>'
def line(d, w, c=K, cap='butt', join='round', extra=''): return f'<path d="{d}" fill="none" stroke="{c}" stroke-width="{w}" stroke-linecap="{cap}" stroke-linejoin="{join}" {extra}/>'
def path(d, fill=K, extra=''): return f'<path d="{d}" fill="{fill}" {extra}/>'
def g(t, *b): return f'<g transform="{t}">{"".join(b)}</g>'
def head(x, y, s, a=0, fill=K):  # arrow head, tip at x,y pointing up, rotated by a
    return g(f'rotate({a} {x} {y})', poly([(x, y), (x + s, y + s * 1.15), (x - s, y + s * 1.15)], fill))
def diamond(*b): return (512, 512, g('rotate(45 256 256)', rect(86, 86, 340, 340, Y, 26), rect(97, 97, 318, 318, 'none', 17, f'stroke="{K}" stroke-width="8"')) + ''.join(b))
def panel(w, h, *b, fill=W, ink=K, r=24):
    return (w, h, rect(3, 3, w - 6, h - 6, fill, r, f'stroke="#8d9296" stroke-width="2"') + rect(14, 14, w - 28, h - 28, 'none', r - 8, f'stroke="{ink}" stroke-width="8"') + ''.join(b))
def ban(cx, cy, r, *b, w=None):
    w = w or r * .17; q = r * math.cos(math.pi / 4)
    return ''.join(b) + circ(cx, cy, r, 'none', f'stroke="{R}" stroke-width="{w}"') + line(f'M{cx-q} {cy-q}L{cx+q} {cy+q}', w, R)
def octagon(cx, cy, r, fill, extra=''): return poly([(round(cx + r * math.cos(math.radians(22.5 + 45 * i)), 1), round(cy + r * math.sin(math.radians(22.5 + 45 * i)), 1)) for i in range(8)], fill, extra)
def car_rear(cx, cy, s, win=Y):  # car seen from behind, about 100 x 80 before scaling
    return g(f'translate({cx} {cy}) scale({s})', path('M-34 -38Q-32 -42 -27 -42H27Q32 -42 34 -38L44 -8Q50 -5 50 2V26H-50V2Q-50 -5 -44 -8Z'), path('M-26 -33H26L33 -10H-33Z', win), rect(-46, 22, 20, 18, K, 4), rect(26, 22, 20, 18, K, 4), rect(-43, 3, 15, 8, win, 3), rect(28, 3, 15, 8, win, 3))
def person(x, y, s, flip=1, fill=K, bag=False):  # walking figure, about 100 tall
    return g(f'translate({x} {y}) scale({s*flip} {s})', circ(3, -44, 9.5, fill), path('M-9 -31Q0 -36 9 -31L11 6H-9Z', fill, 'stroke-linejoin="round"'),
             line('M7 -27L19 -11L27 -7', 7, fill, 'round'), line('M-7 -27L-15 -10L-10 2', 7, fill, 'round'), line('M5 3L13 25L23 46', 9, fill, 'round'), line('M-3 3L-6 25L-20 44', 9, fill, 'round'), rect(-20, 0, 15, 13, fill, 2) if bag else '')

S = {}
S['stop'] = (512, 512, octagon(256, 256, 268, W, 'stroke="#8d9296" stroke-width="2"') + octagon(256, 256, 250, R) + text('STOP', 256, 324, 136, W, 400))
S['yield'] = (512, 456, path('M44 14H468Q506 16 488 50L278 424Q256 452 234 424L24 50Q6 16 44 14Z', R, 'stroke="#fff" stroke-width="8"') + path('M158 98H354Q366 100 360 112L264 284Q256 294 248 284L152 112Q146 100 158 98Z', W))
S['railway_crossing'] = (512, 512, ''.join(line(d, 78, R) for d in ('M58 58L454 454', 'M454 58L58 454')) + ''.join(line(d, 54, W) for d in ('M66.5 66.5L445.5 445.5', 'M445.5 66.5L66.5 445.5')))
S['do_not_enter'] = panel(512, 512, circ(256, 256, 200, R), rect(92, 224, 328, 64, W, 4))
S['one_way'] = panel(640, 224, poly([(52, 82), (436, 82), (436, 44), (594, 112), (436, 180), (436, 142), (52, 142)], W), fill=K, ink=W)
S['speed_limit_changes'] = panel(400, 512, head(200, 52, 66), rect(176, 120, 48, 78), text('50', 200, 452, 206, K, 312))
S['do_not_pass'] = panel(512, 512, ban(256, 256, 188, car_rear(180, 268, 1.15, W), car_rear(334, 268, 1.15, W)))
S['slower_traffic_keep_right'] = panel(400, 512, *[text(t, 200, 122 + i * 108, 72, K, 320) for i, t in enumerate(('SLOWER', 'TRAFFIC', 'KEEP', 'RIGHT'))])
a = panel(300, 372, text('PEDESTRIAN', 150, 84, 42, K, 244), line('M72 118L228 326M228 118L72 326', 46))
b = panel(300, 372, path('M20 36Q20 20 36 20H264Q280 20 280 36V192H20Z', R), text('NO', 150, 92, 54, W), text('PASSING', 150, 168, 54, W, 236), text('HERE TO', 150, 256, 44, K, 220), text('CROSSING', 150, 324, 44, K, 236))
S['pedestrian_crossover'] = (624, 372, a[2] + g('translate(324 0)', b[2]))
S['hov_lane'] = panel(340, 540, rect(28, 28, 124, 190, K, 6), path('M90 48L128 123L90 198L52 123Z', W), path('M90 80L111 123L90 166L69 123Z'),
    rect(188, 40, 100, 84, K, 12), rect(198, 52, 80, 34, W, 5), rect(196, 116, 20, 16), rect(260, 116, 20, 16), circ(208, 104, 6, W), circ(268, 104, 6, W),
    path('M204 146H272L284 176Q292 180 292 190V212H184V190Q184 180 192 176Z'), rect(190, 208, 20, 14), rect(266, 208, 20, 14), text('2', 238, 204, 44, W),
    text('2 or More', 170, 338, 62, K, 268), text('Persons', 170, 440, 62, K, 268))
S['narrow_bridge'] = diamond(line('M178 142L216 200V312L178 370', 30, join='miter'), line('M334 142L296 200V312L334 370', 30, join='miter'))
S['winding_road'] = diamond(line('M256 400V366C256 340 214 332 214 302S294 268 294 234S256 196 256 172V146', 36), head(256, 104, 46))
S['merge'] = diamond(rect(236, 150, 40, 248), head(256, 96, 50), line('M334 372V360C334 312 268 312 262 236', 34))
S['right_lane_ends'] = diamond(rect(160, 148, 28, 208), line('M262 252V356', 22, extra='stroke-dasharray="46 20"'), line('M270 148V196L346 272V356', 28, join='miter'))
def skid(x): return line(f'M{x} 288C{x+34} 312 {x-34} 336 {x} 362S{x+10} 392 {x+4} 402', 15, cap='round')
S['slippery_when_wet'] = diamond(car_rear(256, 220, 1.35), skid(212), skid(300), *[path(f'M{x} {y}q9 14 0 20q-9 -6 0 -20Z') for x, y in ((190,130),(256,92),(322,130),(224,122),(288,122),(130,214),(158,254),(118,262),(382,214),(354,254),(394,262))])
S['deer_crossing'] = diamond(g('translate(38 46) scale(.86)', path('M160 262C176 226 214 226 250 224C272 222 284 204 292 176L302 150Q318 140 330 152L360 170Q362 180 350 182L330 184C326 214 322 236 300 254C270 270 220 262 196 282Q176 296 160 286Q170 274 160 262Z'),
    line('M292 240L336 262L322 300M282 250L306 288L280 312', 13, cap='round'), line('M182 268L150 306L116 322M196 270L186 316L156 346', 14, cap='round'), line('M304 154L292 116L306 88M296 128L272 112L270 90M318 150L328 112L350 94M325 124L346 124', 8, cap='round'), poly([(158, 258), (138, 244), (166, 242)])))
S['steep_hill'] = diamond(poly([(132, 330), (380, 330), (380, 214)]), g('translate(256 262) rotate(-25)', rect(-20, -92, 106, 66, K, 3), path('M-28 -76V-26H-78V-50L-62 -76Z'), path('M-36 -68V-50H-66L-56 -68Z', Y), circ(-54, -20, 16, K, f'stroke="{Y}" stroke-width="5"'), circ(56, -20, 16, K, f'stroke="{Y}" stroke-width="5"')), text('18%', 256, 402, 48))
S['share_the_road'] = diamond(car_rear(194, 270, 1.25), circ(340, 172, 15), path('M320 194Q340 184 360 194L356 250H324Z'), line('M322 200L308 232L322 246M358 200L372 232L358 246', 9, cap='round'), line('M330 250L326 292M350 250L354 292', 11, cap='round'), rect(334, 262, 12, 70, K, 6), line('M312 246H368', 7, cap='round'), rect(126, 336, 262, 9))
def arc(a0, a1, r=88):
    p = lambda a, q: (256 + q * math.cos(math.radians(a)), 256 + q * math.sin(math.radians(a)))
    x0, y0 = p(a0, r); x1, y1 = p(a1, r); t = p(a1 - 34, r + 1); i = p(a1 + 2, r - 44); o = p(a1 + 2, r + 44)
    return line(f'M{x0:.1f} {y0:.1f}A{r} {r} 0 0 0 {x1:.1f} {y1:.1f}', 34) + poly([(round(u, 1), round(v, 1)) for u, v in (t, i, o)])
S['roundabout_ahead'] = diamond(*[arc(a, a - 66) for a in (40, 160, 280)])
S['stop_for_school_bus'] = panel(640, 320, text('STOP FOR', 320, 86, 50), text('SCHOOL BUS', 320, 158, 50), text('WHEN SIGNALS', 320, 220, 38), text('FLASHING', 320, 280, 38))
S['school_zone'] = (512, 500, path('M256 6L502 196Q506 200 506 208V480Q506 494 492 494H20Q6 494 6 480V208Q6 200 10 196Z', LG, 'stroke="#8d9296" stroke-width="2"') + path('M256 28L486 206V474H26V206Z', 'none', f'stroke="{K}" stroke-width="8" stroke-linejoin="round"') + person(200, 336, 1.95, bag=True) + person(320, 316, 2.35, bag=True))
S['no_u_turn'] = panel(512, 512, ban(256, 256, 188, line('M318 368V224A56 56 0 0 0 206 224V312', 40), head(206, 362, 52, 180)))
S['no_right_on_red'] = panel(360, 540, ban(180, 152, 112, line('M150 220V142H224', 28, join='miter'), head(258, 142, 36, 90)), rect(132, 288, 96, 220, K, 14), circ(180, 330, 28, R), circ(180, 398, 28, W), circ(180, 466, 28, W))
S['two_way_left_turn'] = panel(512, 512, line('M286 474C286 392 232 344 134 344', 56, W), head(58, 344, 74, -90, W), line('M226 38C226 120 280 168 378 168', 56, W), head(454, 168, 74, 90, W), fill=K, ink=W)
S['stop_sign_ahead'] = diamond(head(256, 82, 50), rect(238, 132, 36, 54), octagon(256, 296, 92, W), octagon(256, 296, 84, R))
S['divided_highway_ends'] = diamond(line('M212 136C212 200 184 214 184 270V308', 34), head(184, 354, 46, 180), line('M328 354C328 290 300 276 300 220V178', 34), head(300, 132, 46), path('M224 410V356Q256 316 288 356V410Z'))
S['railway_ahead'] = diamond(rect(238, 120, 36, 272), rect(116, 226, 280, 14), rect(116, 272, 280, 14), *[rect(x, 210, 14, 92) for x in (132, 166, 200, 298, 332, 366)])
S['hidden_school_bus_stop'] = diamond(head(256, 62, 42), rect(240, 104, 32, 42), rect(196, 170, 120, 154, K, 14), rect(208, 196, 96, 52, Y, 5), circ(214, 183, 8, R), circ(298, 183, 8, R), rect(206, 316, 24, 28), rect(282, 316, 24, 28), circ(220, 284, 9, Y), circ(292, 284, 9, Y), person(158, 284, 1.12), person(354, 290, 1.0, -1), rect(120, 344, 272, 8))
S['chevron'] = (400, 512, rect(3, 3, 394, 506, Y, 24, f'stroke="{K}" stroke-width="5"') + poly([(28, 28), (206, 28), (374, 256), (206, 484), (28, 484), (196, 256)]))
S['no_stopping'] = panel(512, 512, ban(256, 196, 144, octagon(256, 196, 88, K)), line('M96 420H176M336 420H416', 28), head(48, 420, 42, -90), head(464, 420, 42, 90))

assert len(S) == 30, len(S)
os.makedirs(SVG, exist_ok=True)
for n, (w, h, b) in S.items():
    f = f'{SVG}/{n}.svg'
    open(f, 'w').write(f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {w} {h}">{b}</svg>\n')
    k = 512 / max(w, h)
    subprocess.run(['rsvg-convert', '-w', str(round(w * k)), '-h', str(round(h * k)), '-o', f'{PNG}/{n}.png', f], check=True)
