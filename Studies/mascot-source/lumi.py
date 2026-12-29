import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from emote import *
OR, DEEP, CREAM, PINK = lin('#ffa227'), lin('#f58a18'), lin('#fff8ea'), lin('#ff5a50')
def truefur():
    """Hair shine over true colour, so the sides don't turn olive"""
    m = hairmat('hair', coat=.03); nt = m.node_tree; N, L = nt.nodes, nt.links; h = next(n for n in N if n.type == 'BSDF_HAIR_PRINCIPLED'); a = next(n for n in N if n.type == 'ATTRIBUTE'); b = N.new('ShaderNodeBsdfPrincipled'); L.new(a.outputs['Color'], b.inputs['Base Color']); b.inputs['Roughness'].default_value = .6; b.inputs['Sheen Weight'].default_value = .25; x = N.new('ShaderNodeMixShader'); x.inputs[0].default_value = .62; o = next(n for n in N if n.type == 'OUTPUT_MATERIAL'); L.new(h.outputs[0], x.inputs[1]); L.new(b.outputs[0], x.inputs[2]); L.new(x.outputs[0], o.inputs[0]); return m
def build(p, G, mood):
    p = more(p, mood); R = root(p); skin = pbr('skin', '#f79420', rough=.6, Sheen_Weight=.6, Sheen_Tint=(1, .8, .5, 1), Subsurface_Weight=.25, Subsurface_Radius=(.5, .2, .08), Subsurface_Scale=.3); inner = pbr('inner', '#ff9b86', rough=.5, Subsurface_Weight=.5, Subsurface_Radius=(.6, .2, .15), Subsurface_Scale=.4)
    dark = pbr('line', '#2a130c', rough=.35); cav = pbr('cavity', '#4a0f12', rough=.5); tg = pbr('tongue', '#f0626a', rough=.25, Subsurface_Weight=.5, Subsurface_Radius=(.6, .15, .1), Subsurface_Scale=.3, Coat_Weight=.6, Coat_Roughness=.15); hm = truefur()
    fx, fz = p['lookX'] * .25, -.5 - p['lookY'] * .2 - p['faceY'] * .1
    body = ellipsoid((0, 3.5, -.8), (4.62, 3.1, 3.42), 96, skin, R, 'body', pw=2.75); F = Face([body])
    def tone(P):
        x, z = P[:, 0], P[:, 2]; c = mixc(OR, DEEP, clampa((-z - .2) * .16 + (P[:, 1] - 2.5) * .1)[:, None]); belly = clampa(1.25 - np.hypot((x - fx * .4) / 2.75, (z + 3.3) / 1.75) ** 2.4)[:, None]; c = mixc(c, CREAM, clampa(belly * 3) * (P[:, 1] < 3.4)[:, None])
        for d in (-1, 1): c = mixc(c, PINK, (.62 * p['blush'] * np.exp(-(((x - fx - d * 2.85) / .8) ** 2 + ((z - fz + .95) / .5) ** 2)))[:, None] * (P[:, 1] < 3)[:, None])
        return mixc(c, lin('#ff3b1e'), (.75 * p['flush'] * clampa((z + .2) / 2.6))[:, None])
    ex, ez, er = 1.78, fz + .5, 1.16; off_ = {d: bool(shut(p, d)) for d in (-1, 1)}
    def length(P):
        x, z = P[:, 0], P[:, 2]; L = np.full(len(P), .46); front = P[:, 1] < 3.2
        for d in (-1, 1): q = np.hypot((x - fx - d * ex) / 1.12, (z - ez) / 1.25); hp = off_[d]; L = np.where(front, L * clampa((q - (.3 if hp else .86)) / .75 + (.38 if hp else .1)), L)
        q = np.hypot((x - fx) / 1.7, (z - fz + 1.6) / 1.05); L = np.where(front, L * clampa((q - .3) / .8 + .28), L); return np.maximum(L, .05)
    def dens(P):
        x, z = P[:, 0], P[:, 2]; k = np.ones(len(P))
        for d in (-1, 1): k = np.where((np.hypot((x - fx - d * ex) / 1.14, (z - ez) / 1.25) < (0 if off_[d] else .9)) & (P[:, 1] < 3), 0, k)
        return k * (z > -4.6)
    def comb(P): c = np.stack([(P[:, 0] - fx) * .32, np.zeros(len(P)), -.55 - .12 * P[:, 2] * 0 + np.where(P[:, 2] > 1.2, .3, 0)], 1); return c
    fur(body, 120000, length, tone, hm, R, comb=comb, lay=.62, density=dens, radius=.013)
    torso = ellipsoid((0, 3.8, -6.6), (4.0, 2.7, 5.0), 64, skin, R, 'torso', pw=2.6); fur(torso, 40000, .42, lambda P: mixc(DEEP, CREAM, (clampa(1.6 - np.abs(P[:, 0]) / 1.5) * (P[:, 1] < 3))[:, None]), hm, R, lay=.6, radius=.013, seed=3)
    # ears
    for d, e in ((-1, p['earL']), (1, p['earR'])):
        M = Matrix.Translation((d * 3.05, 3.5, 1.75)) @ Matrix.Rotation(d * (20 + e * .7) * D, 4, 'Y'); ear = ellipsoid((0, 0, .75), (1.0, .55, 1.2), 40, skin, R, 'ear'); ear.data.transform(M); pad = ellipsoid((0, -.36, .72), (.56, .26, .74), 32, inner, R, 'pad'); pad.data.transform(M); Mi = M.inverted()
        def lc(P, Mi=Mi): return np.c_[P, np.ones(len(P))] @ np.array(Mi).T[:, :3]
        def inr(P): q = lc(P); return (np.hypot(q[:, 0] / .6, (q[:, 2] - .72) / .8) < 1) & (q[:, 1] < 0)
        fur(ear, 15000, lambda P: np.where(inr(P), .1, .36), lambda P: np.where(inr(P)[:, None], mixc(PINK, CREAM, .35), tone(P * [1, 1, .4])), hm, R, comb=(d * .3, 0, .8), lay=.5, density=lambda P: np.where(inr(P), .25, 1), radius=.012, seed=5 + d)
    # antenna: a wiry stalk with a glass bulb, lit from inside
    dr = clamp(p['droop']); a = dr + p['lookX'] * .1 + .07; b0 = np.array([0, 3.2, 2.45]); L = 3.0; tip = b0 + [math.sin(a) * L + dr * .5, -.2, math.cos(a) * L]; mid = b0 + [math.sin(a * .35) * L * .55, 0, math.cos(a * .35) * L * .55]
    ant = part('antenna'); ant.__enter__(); PTS['antenna'] = (R, b0); tube([b0 - [0, 0, .5], b0, mid, tip], (.17, .1), mat=pbr('stalk', '#4a2814', rough=.45, bump=(30, .4, .02)), parent=R, n=40); gc = G
    glass = pbr('glass', mixc(gc, [1, 1, 1], .55), rough=.02, IOR=1.4, Transmission_Weight=1.); B = tip + [math.sin(a) * .6, 0, math.cos(a) * .6]; ellipsoid(B, (.8, .8, .8), 48, glass, R, 'bulb')
    core = pbr('core', gc, Emission_Color=(*gc, 1), Emission_Strength=lerp(.4, 1.7, clamp(p['glowS'] / 1.3))); ellipsoid(B, (.42, .42, .46), 24, core, R, 'core'); tube([tip, B + [0, 0, -.25]], (.2, .13), mat=pbr('cap', '#c98a3a', rough=.25, metal=1), parent=R, n=8); ant.__exit__(); PTS['bulb'] = (R, B)
    l = glow_light(R.matrix_world @ Vector(B), gc, 420 * p['glowS'], .7)
    # face
    lash = lambda o, s: fur(o, 9000, .15, lambda P: np.tile(mixc(OR, DEEP, .3), (len(P), 1)), hm, o.parent, comb=(0, 0, s * .6), lay=.75, radius=.009, clump=.2, density=lambda P: P[:, 1] < 6, seed=40)
    emo_eyes(p, F, R, fx, ex, ez, er, skin, dark, ('#3a1a0a', '#a8601f'), coat=lash, lw=.19, off=-.3, sink=.44, edge=.9, base_pupil=.46)
    emo_brows(p, F, R, fx, ex + .05, ez + 1.72, .78, .21, dark, lambda b, d: fur(b, 3400, .24, lambda P: np.tile(lin('#4a2009'), (len(P), 1)), hm, R, comb=(d, 0, .15), lay=.75, radius=.012, seed=9, clump=.2), off=-.16)
    emo_mouth(p, F, R, fx, fz - 1.42, 1.62, dark, cav, tg, lw=.17, ok=1.05, off=-.24)
    effects(p, R, G, (5.2, 3.0, 1.0))
    # mittens
    light('low', (0, -19, -6), 1500, 9, '#fff2e0', (0, 0, -2))
    for s in (-1, 1):
        h = hand_at(p, s); waves = s > 0 and p['wave'] > .5
        with part('armR' if waves else 'hands' if h['grip'] > .5 else None): furry_hand(h, hm, skin, p)
        if waves: PTS['armR'] = (None, (3.6, 1.6, -4.6))
    if p['tear'] > .5: [drop((fx + a, F.y(fx + a, fz + b) - .4, fz + b), c, R) for a, b, c in ((-2.15, -1.05, .4), (2.3, -.75, .3))]
    if p['sweat'] > .5: [drop((a, F.y(a * .95, b - .2) - .34, b), c, R) for a, b, c in ((3.55, 1.45, .42), (-3.7, .9, .32))]
class Shift:
    def __init__(s, F, dx): s.F = F
    def y(s, x, z): return s.F.y(x, z)
def eyes_at(p, F, fx, x, z, r, em, lm, line, R, **k):
    class S:
        def y(s, X, Z): return F.y(X + fx, Z)
    R2 = link(bpy.data.objects.new('eyes', None)); R2.parent = R; R2.location = (fx, 0, 0); return eyes(p, S(), x, z, r, em, lm, line, R2, **k)
def furry_hand(h, hm, skin, p, white=lin('#fff4e2'), armc=OR):
    base = pbr('mitt', '#f6e3c6', rough=.7, Subsurface_Weight=.2, Subsurface_Scale=.2); s = h['side']; X, Z = h['x'], h['z']
    if h['grip'] > .5: parts = [('e', (0, .1, .12), (1.12, .62, .62))] + [('c', (x, -.12, .0), (x * 1.03, -.2, -.72 + abs(x) * .12), .3, .27) for x in (-.76, -.26, .26, .76)]; loc, rot = (X, -.18, Z + .1), (0, 0, 0)
    elif h['thumb'] > .5: parts = [('e', (0, 0, 0), (.95, .62, .9)), ('c', (-.35, -.05, .4), (-.45, -.1, 1.45), .36, .3)] + [('c', (.05, -.42, z), (.72, -.36, z), .25, .23) for z in (.5, .13, -.24, -.58)]; loc, rot = (X, -.1, Z), (0, 0, 0)
    elif p['chin'] > .5 and s > 0: parts = [('e', (0, 0, 0), (.95, .6, .85))] + [('c', (x, -.2, .3), (x * 1.05, -.4, .78), .27, .25) for x in (-.62, -.2, .22, .62)]; loc, rot = (X + .5, -.4, Z + .15), (0, -.5, 0)
    else:
        L = lerp(.35, 1.0, h['open']); parts = [('e', (0, 0, -.2), (.98, .5, .95)), ('c', (-s * .6, -.05, -.25), (-s * (1.0 + .3 * h['open']), -.1, .15 + .35 * h['open']), .3, .26)] + [('c', (math.sin(a) * .6, 0, .1 + math.cos(a) * .5), (math.sin(a) * (.75 + L), -.05, .1 + math.cos(a) * (.6 + L)), .29, .26) for a in (-.52, -.17, .17, .52)]; loc, rot = (X, -.1, Z), (0, h['r'], 0)
    o = blob(parts, base, loc=loc, rot=rot); fur(o, 16000, .2, lambda P: mixc(white, lin('#ffd9a0'), (.35 * clampa(-(P[:, 2] - Z)))[:, None]), hm, comb=(0, 0, -1) if h['grip'] > .5 else (0, 0, 1), lay=.62, radius=.0095, clump=.4, cell=.12, seed=20 + s)
    if h['grip'] < .5:
        a = tube([(s * 3.6, 1.6, -4.6), (lerp(s * 4.2, X, .5) + s * .5, .9, lerp(-4.4, Z, .45)), (X - s * .08, .1, Z - .75)], (.85, .62), mat=skin); fur(a, 17000, .34, lambda P: mixc(armc, DEEP, clampa(-(P[:, 2] + 1) * .2)[:, None]), hm, comb=(0, 0, .8), lay=.6, radius=.012, seed=30 + s)
if __name__ == '__main__': run('lumi', build)
