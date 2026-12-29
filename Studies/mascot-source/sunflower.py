import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from emote import *
X = dict(happy=(1.08, 0), cheer=(1.16, 0), proud=(1.1, 0), hello=(1.03, 0), sad=(.86, 1), resting=(.84, .5), annoyed=(1.03, 0), worried=(.9, .3), shy=(.9, .16), curious=(1, 0))
LEAN = dict(shy=-.45, worried=-.4, annoyed=.35, cheer=-.1, happy=-.05)
TINT = dict(annoyed=('#a3120c', '#d8280f', '#ee5a1c'), worried=('#e07008', '#f2920f', '#f9b62c'), sad=('#b98a20', '#d3b13c', '#e3cf74'), resting=('#a87a20', '#c29a38', '#d3b866'))
def build(p, G, mood):
    p = more(p, mood); R = root(p, k=.8); pt, wl = X.get(mood, (1, 0)); g = np.random.default_rng(11); hx, hz = wl * 2.2 + p['lookX'] * .3, lerp(3.75, 2.65, wl); H = link(bpy.data.objects.new('head', None)); H.parent = R; H.location = (hx, 1.5, hz); H.rotation_euler = ((-.04 + wl * .3 + p['lookY'] * .1), wl * 22 * D, p['lookX'] * .16)
    st = stem([(0, 2.2, -7), (-.25, 2.2, -2.6), (lerp(-.1, -.5, wl), 2.4, lerp(.6, 1.9, wl)), (hx * .8, 2.5, hz + wl * .7), (hx, 1.9, hz)], (.46, .36), lin('#4d8f2e'), R, 5000)
    # leaves, used as arms
    LM = leafy('leaf', .42, .3, coat=.15, sheen=.1); prof = lambda t: .09 + np.where(t > .3, np.clip(np.sin(np.pi * np.clip((t - .3) / .7, 0, 1) ** .7), 0, 1) ** .75, 0)
    for d, q in zip((-1, 1), arm_pose(mood, hx, hz, 4.7)): 
        side = {'hello': {1: 'armR'}, 'happy': {-1: 'armL', 1: 'armR'}}.get(mood, {}).get(d)
        with part(side): M = Many(); leaf_arm(M, [(-.15, 1.9, -2.5)] + q, 1.2 if len(q) < 3 else 1.05, prof, G, seed=d); M.make('leaves', LM, R, .03)
        if side: PTS[side] = (R, (-.15, 1.9, -2.5))
    # ray florets
    c0, c1, c2 = map(lin, TINT.get(mood, ('#eda200', '#fbd000', '#ffe838'))); PM = leafy('petal', .42, .42, sheen=.3); M = Many(); n, m = 26, 11
    for w, (cnt, off, y0, lean, k) in enumerate([(24, 0, .42, .30, 1.), (24, .5, .26, .16, .97), (15, .25, .12, -.02, .84)]):
        for i in range(cnt):
            a = (i + off) / cnt * 2 * np.pi + g.normal(0, .035); L = 2.4 * pt * k * g.uniform(.92, 1.09); V, T, S = blade(L, .56 * g.uniform(.9, 1.1) * (.8 if mood == 'annoyed' else 1), lambda t: np.clip(np.sin(np.pi * np.clip(.13 + .87 * t, 0, 1) ** .9), 0, 1) ** .72, n, m, cup=.16, bend=lean + LEAN.get(mood, 0) + g.normal(0, .1), tip=g.normal(-.15 if mood != 'annoyed' else -.5, .22) + wl * .5, twist=g.normal(0, .16), pleat=.022, wave=.05, seed=g.uniform(0, 9))
            st_ = .5 + .5 * np.sin(S * 15 + g.uniform(0, 6)); C = mixc(mixc(c0, c1, np.clip(T * 2.6, 0, 1)[:, None]), c2, (np.clip(T * 1.2 - .25, 0, 1) * .8 + st_ * .16)[:, None]) * g.uniform(.9, 1.06); V[:, 2] += 2.5; W = turn(V, a, 0, 0, (0, y0, 0))
            t2 = np.clip(np.hypot(W[:, 0], W[:, 2]) - 2.6, 0, 9); W[:, 2] -= wl * .13 * t2 ** 1.7; W[:, 1] -= wl * .1 * t2 * (np.cos(a) > 0); M.add(W, grid_faces(n, m), C)
    M.make('rays', PM, H)
    B = Many()
    for i in range(26): a = i / 26 * 2 * np.pi + .1; V, T, S = blade(1.5, .42, lambda t: (1 - t) ** .6, 10, 5, cup=.15, bend=.5); V[:, 2] += 2.2; B.add(turn(V, a, 0, 0, (0, .62, 0)), grid_faces(10, 5), mixc(lin('#3f7f2a'), lin('#7db348'), T[:, None]))
    B.make('bracts', LM, H); ellipsoid((0, .75, 0), (2.6, .55, 2.6), 32, pbr('back', '#4d8a30', rough=.6), H, 'back')
    # the disc: florets packed in the real spiral
    RD = 3.0; IN = 2.28; dome = lambda r: .3 - .74 * (1 - (r / RD) ** 2); q = np.linspace(0, 1, 34); a = np.linspace(0, 2 * np.pi, 84, False); Dv = [((RD * k) * math.cos(b), dome(RD * k), RD * k * math.sin(b)) for k in q for b in a]; dm = pbr('disc', rough=.62, attr='Col', bump=(16, .5, .05), Subsurface_Weight=.15, Subsurface_Scale=.12); disc = mesh('disc', Dv, grid_faces(34, 84, wrap_v=True), dm, H); weld(disc); inC, brown = lin('#f0c044'), lin('#5a2b0c'); F = Face([disc]); fx, fz = p['lookX'] * .2, .05 - p['lookY'] * .12 - p['faceY'] * .04; ex, ez, er = 1.12, .42 + fz, .88
    if mood == 'annoyed': inC = lin('#ee8a3a')
    def cheeks(x, z): return clamp(p['blush'] * .75) * sum(math.exp(-(((x - fx - d * 1.72) / .5) ** 2 + ((z - fz + .5) / .34) ** 2)) for d in (-1, 1))
    ck = np.vectorize(cheeks); paint(disc, lambda P: mixc(mixc(inC, lin('#f2603c'), ck(P[:, 0], P[:, 2])[:, None]), brown, clampa((np.hypot(P[:, 0], P[:, 2]) - IN - .02) / .25)[:, None])); ml = p['mw'] * .145
    K = Many(); cone = [(math.cos(b), z, math.sin(b)) for z in (0, 1) for b in np.linspace(0, 2 * np.pi, 6, False)] + [(0, 1.35, 0)]; cone = np.array(cone); cf = [(j, (j + 1) % 6, 6 + (j + 1) % 6, 6 + j) for j in range(6)] + [(6 + j, 6 + (j + 1) % 6, 12) for j in range(6)]; tot = 2350; bz = ez + 1.3
    for i in range(tot):
        r = RD * .985 * math.sqrt((i + .5) / tot); b = i * 2.399963; x, z = r * math.cos(b), r * math.sin(b)
        if r < IN:
            if any(math.hypot(x - fx - d * ex, (z - ez) / 1.08) < (.35 if shut(p, d) else er * 1.02) for d in (-1, 1)) or (abs(x - fx) < ml + .1 and -1.55 < z - fz < -.62): continue
            s, h, c = .042, .05 + .02 * g.random(), mixc(mixc(lin('#dca02a') if mood != 'annoyed' else lin('#d8641e'), lin('#f8d666') if mood != 'annoyed' else lin('#f7a04a'), g.random()), lin('#f4623e'), cheeks(x, z))
        elif r < IN + .36: s, h, c = .052, .2 + .07 * g.random(), mixc(lin('#3a1a08'), lin('#7a3c0e'), g.random())
        else: s, h, c = .05, .3 + .12 * g.random(), mixc(lin('#8a4a0c'), lin('#f0a516'), g.random() ** .7)
        v = cone * [s, -h, s]; v[6:12, [0, 2]] *= .72 if r < IN else 1.25; n_ = np.array([x / RD * .5, 0, z / RD * .5]); v[:, 0] += n_[0] * -v[:, 1]; v[:, 2] += n_[2] * -v[:, 1]; cc = np.tile(c, (13, 1)); cc[6:] = np.clip(cc[6:] * 1.5 + (.08 if r > IN else 0), 0, 1); K.add(v + [x, dome(r), z], cf, cc)
    K.make('florets', pbr('floret', rough=.6, attr='Col', Subsurface_Weight=.2, Subsurface_Scale=.08), H)
    lidm = pbr('lids', mixc(inC, lin('#e2a838'), .25), rough=.55, bump=(22, .35, .03), Subsurface_Weight=.2, Subsurface_Scale=.1); dark = pbr('line', '#2a1206', rough=.4); cav, tg = pbr('cavity', '#4a0f0c', rough=.6), pbr('tongue', '#f0686c', rough=.25, Subsurface_Weight=.4, Subsurface_Scale=.2, Coat_Weight=.6)
    emo_eyes(p, F, H, fx, ex, ez, er, lidm, dark, ('#1c0c05', '#7a451a'), lw=.13, off=-.12, sink=.3, ridge=.05, edge=1.05, base_pupil=.58)
    emo_brows(p, F, H, fx, ex + .04, ez + 1.2, .56, .125, pbr('brow', '#4a210a', rough=.7, bump=(20, .6, .03)), off=-.16, lift=.24, slope=.52)
    emo_mouth(p, F, H, fx, -.95 + fz, 1.2, dark, cav, tg, lw=.11, ck=.8, ok=.72, off=-.1)
    glow_light(R.matrix_world @ Vector((hx, 4.4, hz)), G, 900 * p['glowS'], 1.2); PTS['bulb'] = (R, (hx, 1.5, hz))
    with part('ground'): ground(p, G)
    if p['tear'] > .5: [drop((fx + a, F.y(fx + a, ez + b) - .24, ez + b), c, H) for a, b, c in ((-1.42, -1.12, .3), (1.5, -.95, .23))]
    if p['sweat'] > .5: [drop((a, F.y(a, b) - .36, b), c, H) for a, b, c in ((2.15, 1.35, .32), (-2.3, .95, .25))]
    effects(p, R, G, (hx + 5.4, hz + 2.6, -.6), .95)
def ground(p, G):
    """White picket fence, soil and grass"""
    m = pbr('paint', '#f4f3ee', rough=.42, Coat_Weight=.15); noise_bump(m, 5, .5, .05, 8, (5, 1, .5)); M = lambda c, r: None; g = np.random.default_rng(4)
    for i in range(11):
        x = -8 + i * 1.6; w, top, tip = .5, -2.2 + g.normal(0, .02), -1.62; P = [(-w, -8), (w, -8), (w, top), (0, tip), (-w, top)]; V = [(a, y, b) for y in (0, .22) for a, b in P]; o = mesh('picket', V, [(0, 1, 2, 3, 4), (9, 8, 7, 6, 5)] + [(j, 5 + j, 5 + (j + 1) % 5, (j + 1) % 5) for j in range(5)], m, smooth=False); weld(o); o.data.polygons.foreach_set('use_smooth', [False] * len(o.data.polygons)); b = o.modifiers.new('b', 'BEVEL'); b.width = .05; b.segments = 3; o.location = (x, .5 + g.normal(0, .015), 0); o.rotation_euler = (0, g.normal(0, .012), 0)
        ellipsoid((x, .49, -2.68), (.06, .03, .06), 12, bpy.data.materials.get('nail') or pbr('nail', '#8d9096', rough=.35, metal=1))
    for z in (-2.7, -3.36): bpy.ops.mesh.primitive_cube_add(size=1); r = bpy.context.object; r.scale = (17.1, .16, .3); r.location = (0, .84, z); bpy.ops.object.transform_apply(location=False, rotation=False, scale=True); r.data.materials.append(m); b = r.modifiers.new('b', 'BEVEL'); b.width = .03; b.segments = 2
    n = 90; u = np.linspace(-8.3, 8.3, n); v = np.linspace(1.1, 5, 30); U, W = np.meshgrid(u, v, indexing='ij'); Z = -3.9 + 1.25 * np.exp(-(U / 3.4) ** 2) + g.normal(0, .05, U.shape); s = mesh('soil', np.stack([U, W, Z], -1).reshape(-1, 3), grid_faces(n, 30, flip=True), pbr('soil', '#4a2c18', rough=.95, bump=(7, 1., .2))); s.data.calc_loop_triangles()
    N = np.empty(len(s.data.vertices) * 3); s.data.vertices.foreach_get('normal', N)
    if N[2] < 0: s.data.flip_normals()
    fur(s, 5200, lambda P: .9 + .55 * np.abs(np.sin(P[:, 0] * 2.1)) * 1.0, lambda P: mixc(lin('#3d7a1e'), lin('#7fb53a'), np.random.default_rng(6).random((len(P), 1))), leafhair(), comb=lambda P: np.stack([np.sin(P[:, 0] * 5) * .6, -.5 + 0 * P[:, 0], 0 * P[:, 0]], 1), lay=.3, radius=.034, clump=.0, fuzz=.22, k=7, seed=8, droop=.5, density=lambda P: np.clip(np.abs(P[:, 0]) / 2.2 - .35, .05, 1) * (np.abs(P[:, 0]) < 7.6), name='grass')
def leafhair():
    m = bpy.data.materials.new('blade'); m.use_nodes = True; nt = m.node_tree; b = nt.nodes['Principled BSDF']; a = nt.nodes.new('ShaderNodeAttribute'); a.attribute_name = 'col'; nt.links.new(a.outputs['Color'], b.inputs['Base Color']); b.inputs['Roughness'].default_value = .5; return m
if __name__ == '__main__': run('sunflower', build)
