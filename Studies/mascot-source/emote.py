from flora import *
FORCE, LAY, PTS, EYES = {}, {}, {}, []
class part:
    """Everything made inside belongs to one picture layer"""
    def __init__(s, n): s.n = n
    def __enter__(s): s.b = {o.name for o in bpy.data.objects}
    def __exit__(s, *a):
        if s.n: LAY.setdefault(s.n, []).extend(o for o in bpy.data.objects if o.name not in s.b)
# what each mood adds on top of the shared table
MORE = dict(
 idle=dict(curve=.8, mw=7.5, browL=.3, browR=.3),
 hello=dict(open=.62, curve=1, mw=9, browL=.8, browR=.8, teeth=1, lower=.2, tilt=-6, blush=.8),
 thinking=dict(browL=1.05, browR=-.35, lidR=.34, mouth='purse', mw=4.5, mx=3.5, tilt=-8, q=1),
 shy=dict(blush=1.5, lookX=-.75, lookY=.6, lid=.22, lower=.3, browA=.7, browL=.45, browR=.45, mouth='wob', curve=.55, mw=5, tilt=-11, handsIn=1, sink=.1),
 curious=dict(eye=1.13, pupil=1.18, browL=.55, browR=1.25, mouth='oh', mw=3.2, tilt=12, q=1, lookX=.5, lookY=-.3),
 cheeky=dict(wink=-1, lid=.2, mouth='smirk', curve=1, mw=7.5, mx=2, browL=-.1, browR=1.15, tilt=9, tongue=1, blush=.6),
 worried=dict(eye=1.18, pupil=.62, browA=1.7, browL=.75, browR=.75, mouth='wob', curve=-.45, mw=7.5, handsIn=.85, sweat=1, lookX=-.15),
 annoyed=dict(browA=-1.75, browL=-.35, browR=-.35, lid=.4, lower=.55, curve=-.95, mw=7, steam=1, flush=1.15, tilt=-3, pupil=.72, puff=1),
 happy=dict(open=.85, curve=1.05, mw=10.5, teeth=1, blush=1.1, browL=.7, browR=.7, sparkle=1),
 cheer=dict(open=1.35, curve=1.05, mw=10.5, teeth=1, blush=1, squeeze=1, browL=.8, browR=.8, sparkle=1, bounce=1.3),
 proud=dict(smile=0, content=1, curve=1.15, mw=9, mx=1.5, browL=1.1, browR=1.1, tilt=-9, sparkle=1, blush=.9, dimple=1),
 resting=dict(lid=.8, mouth='oh', mw=2.2, tilt=-12, zzz=1, blush=.7, browL=.1, browR=.1),
 sad=dict(pupil=1.2, eye=1.02, lid=.2, browA=1.8, browL=.45, browR=.45, mouth='wob', curve=-.95, mw=7.5, wet=1, tear=1, blush=.6, lookY=.3))
def more(p, mood):
    p = dict(dict(lower=0, teeth=0, mouth='', wink=0, content=0, wet=0, lidR=None, tongue=0, puff=0, dimple=0), **p); p.update(MORE.get(mood, {})); p.update(FORCE); return p
def shut(p, d):
    if p['wink'] == d or p['smile'] > .5: return 'arc'
    return 'squeeze' if p['squeeze'] > .5 else 'closed' if p['content'] or p['lid'] > .7 else ''
def pick(name, *a, **k): return bpy.data.materials.get(name) or pbr(name, *a, **k)
def emo_eyes(p, F, R, fx, ex, ez, r, lidmat, dark, iris, coat=None, lw=.13, off=-.1, sz=1.12, sink=.4, ridge=.06, edge=.96, base_pupil=.5, w=.92):
    wh = pick('spark', '#ffffff', rough=.1, Emission_Color=(1, 1, 1, 1), Emission_Strength=1.5); water = pick('wet', '#bfe6ff', rough=0, IOR=1.33, Transmission_Weight=.6, Coat_Weight=1.); em = eye_mat(iris, pupil=base_pupil * p['pupil'] + .05, edge=edge); body = lambda t: lw * (.5 + .5 * np.sin(np.pi * t) ** .7)
    for d in (-1, 1):
        s = shut(p, d); X = fx + d * ex; EYES.append((R, (X, F.y(X, ez), ez), r))
        if s:
            q = np.linspace(-1, 1, 21)
            if s == 'arc': P = [(X + d * a * r * w, ez + r * (.52 - .98 * abs(a) ** 2.1)) for a in q]
            elif s == 'closed': P = [(X + d * a * r * w, ez - r * (.42 - .5 * abs(a) ** 2.0)) for a in q]
            else: P = [(X + d * r * w * (abs(a) * 1.45 - .72), ez + r * .62 * a) for a in q]
            tube(F.on(P, off), body if s != 'squeeze' else lambda t: np.full_like(t, lw * 1.05), mat=dark, parent=R, n=44, raw=False)
            if s == 'closed':
                for i, a in enumerate((.45, .8, 1.0)): b = np.array([X + d * a * r * w, ez - r * (.42 - .5 * a ** 2)]); e = b + [d * r * .16 * (1 + i * .5), -r * (.3 - i * .1)]; tube(F.on([b, (b + e) / 2, e], off), (lw * .5, lw * .2), mat=dark, parent=R, n=8, k=8)
            continue
        c = np.array([X, F.y(X, ez) + r * sink, ez]); lx, ly = clamp(p['lookX'], -1, 1), clamp(p['lookY'], -1, 1); o = ellipsoid((0, 0, 0), (r, r, r), 56, em, R, 'eyeball'); o.location = c; o.rotation_euler = (ly * 21 * D, 0, lx * 24 * D); o.scale = (1, 1, sz)
        ld = p['lidR'] if d > 0 and p['lidR'] is not None else p['lid']; up = lerp(60, -16, max(ld, abs(p['browA']) * .07)) + (p['eye'] - 1) * 90; lo = lerp(-52, -10, p['lower']) - (p['eye'] - 1) * 60; sl = d * p['browA'] * 12
        A = lid(c, r * 1.05, sz, 200, up, sl, lidmat, R, ridge, dark, d); B = lid(c, r * 1.045, sz, -200, lo, sl * .35, lidmat, R, ridge * .4, dark, d)
        if coat: coat(A, 1), coat(B, -1)
        hi = min(27, up - 17); big = 1.25 if p['wet'] else 1.
        for a, b, q, k in ((-19 + lx * 10, hi - ly * 7, .27 * big, .9), (24 + lx * 10, -24 - ly * 5 if not p['wet'] else -30, .13 * big, .955)) + (((-6, -34, .1, .965),) if p['wet'] else ()): a, b = a * D, b * D; v = np.array([math.sin(a) * math.cos(b), -math.cos(a) * math.cos(b), math.sin(b) * sz]); ellipsoid(c + v * r * k, [r * q] * 3, 20, wh, R, 'spark')
        if p['wet']: g = (lo + 5) * D; tube([c + np.array([r * 1.04 * math.cos(a), -r * 1.04 * math.sin(a) * math.cos(g), r * 1.04 * sz * math.sin(a) * math.sin(g)]) for a in np.linspace(.55, np.pi - .55, 24)], lambda t: r * .1 * (.35 + .65 * np.sin(np.pi * t)), mat=water, parent=R, raw=True, k=12)
def emo_mouth(p, F, R, x, z, k, dark, cav, tg, lw=.13, ck=1., ok=1., off=-.06):
    kind, w, X, cu = p['mouth'], p['mw'] * k * .1, x + p['mx'] * k * .1, p['curve'] * .8 * ck; body = lambda t: lw * (.55 + .45 * np.sin(np.pi * t) ** .5); q = np.linspace(-1, 1, 41)
    def tick(a, b, s): tube(F.on([(a - s * lw * .5, b - lw * 1.3), (a + s * lw * .55, b), (a - s * lw * .2, b + lw * 1.4)], off), lw * .55, mat=dark, parent=R, n=12, k=8)
    if kind == 'wob': tube(F.on([(X + a * w, z - cu * .55 * (1 - a * a) + .135 * w * math.sin(a * (8.4 if w > .65 * k else 5.6)) * (1 - .3 * a * a)) for a in q], off), body, mat=dark, parent=R, raw=True, k=10); return
    if kind == 'purse': tube(F.on([(X + a * w, z + .16 * k * a + .07 * k * math.cos(a * 4)) for a in q], off), body, mat=dark, parent=R, raw=True, k=10); tick(X + w, z + .11 * k, 1); return
    if kind == 'oh':
        a = np.linspace(0, 2 * np.pi, 49); h = w * 1.18; G = np.array([(X + u * w * math.cos(b), z + u * h * math.sin(b)) for u in np.linspace(.02, 1, 8) for b in a]); mesh('mouth', F.on(G, off + .02), grid_faces(8, 49), cav, R); tube(F.on([(X + w * math.cos(b), z + h * math.sin(b)) for b in a], off), lw * .85, mat=dark, parent=R, raw=True, k=10, cap=False); return
    if kind == 'smirk':
        P = [(X + a * w, z - cu * .4 * (1 - a * a) + .3 * k * ((a + 1) / 2) ** 2) for a in q]
        if p['tongue']: tx, tz = X + w * .36, z - cu * .1; y = F.y(tx, tz - .2 * k); e = ellipsoid((tx, y + off, tz - .16 * k), (.27 * k, .13 * k, .34 * k), 28, tg, R, 'tongue'); tube([(tx, y + off - .135 * k, tz + .06 * k), (tx, y + off - .14 * k, tz - .24 * k)], .02 * k, mat=cav, parent=R, n=6, k=6)
        tube(F.on(P, off), body, mat=dark, parent=R, raw=True, k=10); tick(P[-1][0], P[-1][1], 1); return
    mouth(p, F, z, k, R, dark, cav, tg, x=x, lw=lw, ck=ck, ok=ok, off=off)
    if p['open'] > .12:
        op = p['open'] * 1.4 * ok; s = np.linspace(0, 1, 34); u = 2 * s - 1; top = -.5 * cu * .55 * (1 - u * u); h = (cu + op) * .78; b = lambda t: -3 * (1 - t) ** 2 * t * h - 3 * t * t * (1 - t) * h; bx = lambda t: -w * (1 - t) ** 3 - 3 * (1 - t) ** 2 * t * w * .86 + 3 * (1 - t) * t * t * w * .86 + w * t ** 3
        if p['teeth']: G = np.array([(X + lerp(-w + 2 * w * s[i], bx(s[i]), j / 5 * .3) * .9, z - lw * .3 + lerp(top[i], b(s[i]), .04 + j / 5 * .27)) for i in range(34) for j in range(6)]); Y = F.on(G, off - .055); mesh('teeth', Y, grid_faces(34, 6), pick('teeth', '#fffdf6', rough=.18, Coat_Weight=.6, Subsurface_Weight=.2, Subsurface_Scale=.1), R)
    if p['dimple'] or p['open'] > .12 or p['curve'] > .6:
        for sd in (-1, 1): tick(X + sd * w, z, sd)
def emo_brows(p, F, R, fx, ex, z0, w, th, mat, coat=None, off=-.12, lift=.42, slope=.5):
    for d, l in ((-1, p['browL']), (1, p['browR'])):
        A = [(fx + d * (ex + a * w), z0 + l * lift + w * .3 * (1 - a * a) * (1 if p['browA'] >= 0 else -.1) - p['browA'] * w * slope * a) for a in np.linspace(-1, 1, 9)]; b = tube(F.on(A, off), lambda t: th * (.6 + .4 * np.sin(np.pi * t)), mat=mat, parent=R, n=26)
        if coat: coat(b, d)
def effects(p, R, G, a, scale=1.):
    """Small real objects beside the head: stars, a question mark, z's, steam. a: right side x, top z, depth"""
    x, z, y = a; S = scale
    if p['sparkle'] and p['sparkle'] > .9:
        m = pick('star', '#ffd23c', rough=.22, metal=.35, Emission_Color=(1, .62, .08, 1), Emission_Strength=.5, Coat_Weight=.6)
        for i, (px, pz, s) in enumerate(((x * 1.06, z + 1.1, 1.15), (-x * 1.06, z + .7, .9), (x * .74, z + 2.5, .7))):
            t = np.arange(8) * np.pi / 4 + .12 * i; q = np.where(np.arange(8) % 2, .4, 1) * s * S; V = [(q[j] * math.sin(t[j]), 0, q[j] * math.cos(t[j])) for j in range(8)] + [(0, -.26 * s * S, 0), (0, .26 * s * S, 0)]; o = mesh('star', V, [(j, 8, (j + 1) % 8) for j in range(8)] + [(j, (j + 1) % 8, 9) for j in range(8)], m, None, smooth=False); weld(o); o.data.polygons.foreach_set('use_smooth', [False] * len(o.data.polygons)); b = o.modifiers.new('b', 'BEVEL'); b.width = .035; b.segments = 2; o.location = (px, y, pz); o.rotation_euler = (0, 0, .35 - i * .3)
    if p['q'] > .5: m = pbr('ask', G * .8, rough=.25, Coat_Weight=.7, Emission_Color=(*G, 1), Emission_Strength=.35); c = np.array([x * 1.02, y, z + .2]); tube([c + np.array([a_, 0, b_]) * S for a_, b_ in ((-.44, .52), (-.2, .92), (.28, .9), (.42, .48), (.1, .1), (0, -.28))], .15 * S, mat=m, n=40); ellipsoid(c + np.array([0, 0, -.72]) * S, [.18 * S] * 3, 20, m)
    if p['zzz'] > .5:
        m = pbr('zed', '#dfe7ff', rough=.3, Coat_Weight=.5, Emission_Color=(.6, .7, 1, 1), Emission_Strength=.25)
        for px, pz, s in ((x * .86, z - .3, .4), (x * 1.08, z + .85, .56), (x * 1.0, z + 2.25, .74)): tube([np.array([px, y, pz]) + np.array([a_, 0, b_]) * s * S for a_, b_ in ((-.6, .6), (.6, .6), (-.6, -.6), (.6, -.6))], .13 * s * S * 1.3, mat=m, raw=True, k=10)
    if p['steam'] > .5:
        m = pbr('steam', '#ffffff', rough=.9, Subsurface_Weight=.6, Subsurface_Scale=.4, Sheen_Weight=.4)
        for d in (-1, 1): blob([('e', (d * (x * .92 + i), y, z + j), (s, s * .8, s * .92)) for i, j, s in ((0, -.55, .3), (.42, -.2, .42), (.95, .15, .54), (.7, .5, .36), (1.4, .35, .38))], m, voxel=.07, smooth=5)
def leaf_arm(M, Q, W, prof, g, n=70, m=21, cup=.25, tilt=0., cols=('#2f7a26', '#57a336', '#a7cf6a'), wav=.04, serr=0., seed=1):
    """A leaf on a stalk that bends like an arm; Q runs from the stem to the tip"""
    P = curvept(Q, n); t = np.linspace(0, 1, n); T = np.gradient(P, axis=0); T /= np.linalg.norm(T, axis=1)[:, None]; B = np.cross(T, [0, -1, 0]); B /= np.linalg.norm(B, axis=1)[:, None] + 1e-6; N = np.cross(B, T); N = N * np.where((N[:, 1] > 0)[:, None], -1, 1); s = np.linspace(-1, 1, m); w = prof(t) * W; V, C = [], []; a, b, c = map(lin, cols)
    for i in range(n):
        vein = np.clip(np.exp(-(s / .06) ** 2) + sum(np.exp(-((t[i] - .34 - .11 * j - np.abs(s) * .12) / .009) ** 2) for j in range(6)) * (np.abs(s) < .93) * .7, 0, 1); ang = tilt * t[i]; side = B[i] * math.cos(ang) + N[i] * math.sin(ang); V.append(P[i] + side * (s * w[i])[:, None] + N[i] * ((-cup * w[i] * (1 - s * s)) + wav * np.sin(t[i] * 11 + seed + s) * s * s + .035 * vein)[:, None]); C.append(mixc(mixc(a, b, (.5 + .5 * np.sin(t[i] * 7 + s * 3))[:, None] * .6), c, vein[:, None] * .6))
    M.add(np.concatenate(V), grid_faces(n, m), np.concatenate(C))
# where each leaf hand goes: (x, y, z) of elbow and tip for the left and right side
def arm_pose(mood, hx, hz, r):
    """r: how far out the head reaches"""
    f = lambda x, z, y=-1.6: (hx + x, y, hz + z); rest = lambda d: [(d * 2.3, 1.2, -1.9), (d * 4.7, .9, -.9)]
    wave = lambda d: [(d * (r * .72), .4, hz - r * .78), (d * (r * 1.16), -.6, hz + r * .02)]; up = lambda d: [(d * (r * .82), .2, hz - r * .72), (d * (r * 1.18), -.8, hz + r * .42)]; hip = lambda d: [(d * 4.0, .8, -1.2), (d * 3.7, .2, -2.5), (d * 1.1, .2, -2.9)]; limp = lambda d: [(d * 2.4, 1.2, -1.5), (d * 4.6, .8, -3.3)]
    face = lambda d, x, z: [(d * (r * .62), -.6, hz - r * .82), (d * (r * .74), -1.6, hz - r * .5), f(d * x, z)]
    cross = lambda d: [(d * r * .86, -.9 - d * .25, hz - r * .98), (d * r * .5, -1.5 - d * .3, hz - r * .74), (-d * r * .4, -1.7 - d * .3, hz - r * .68)]; heart = lambda d: [(d * r * .82, -.7, hz - r * .95), (d * r * .5, -1.5, hz - r * .78), (-d * r * .1, -1.8, hz - r * .66)]
    return dict(idle=(rest(-1), rest(1)), hello=(rest(-1), wave(1)), thinking=(rest(-1), face(1, .5, -r * .5)), shy=(face(-1, r * .3, -r * .22), face(1, r * .3, -r * .22)), curious=(rest(-1), rest(1)), cheeky=(rest(-1), rest(1)), worried=(face(-1, .62, -r * .44), face(1, .62, -r * .44)), annoyed=(cross(-1), cross(1)), happy=(wave(-1), wave(1)), cheer=(up(-1), up(1)), proud=(heart(-1), rest(1)), resting=(limp(-1), limp(1)), sad=(limp(-1), limp(1)))[mood]
