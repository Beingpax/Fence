from lib import *
def leafy(name, rough=.45, trans=.35, attr='Col', bump=None, coat=0., sheen=.2, sat=1.25):
    """Petal or leaf: light passes through it"""
    m = pbr(name, rough=rough, attr=attr, Sheen_Weight=sheen, Coat_Weight=coat, Coat_Roughness=.25); nt = m.node_tree; N, L = nt.nodes, nt.links; b = N['Principled BSDF']; a = next(n for n in N if n.type == 'ATTRIBUTE'); t = N.new('ShaderNodeBsdfTranslucent'); hs = N.new('ShaderNodeHueSaturation'); hs.inputs['Saturation'].default_value = sat; hs.inputs['Value'].default_value = 1.1; L.new(a.outputs['Color'], hs.inputs['Color']); L.new(hs.outputs[0], t.inputs[0])
    mx = N.new('ShaderNodeMixShader'); mx.inputs[0].default_value = trans; o = N['Material Output']; L.new(b.outputs[0], mx.inputs[1]); L.new(t.outputs[0], mx.inputs[2]); L.new(mx.outputs[0], o.inputs[0])
    if bump: noise_bump(m, *bump)
    return m
class Many:
    """Gathers many small pieces into one coloured mesh"""
    def __init__(s): s.V, s.F, s.C, s.n = [], [], [], 0
    def add(s, V, F, C): V = np.asarray(V); s.V.append(V); s.F += [tuple(i + s.n for i in f) for f in F]; s.C.append(np.broadcast_to(C, V.shape)); s.n += len(V)
    def make(s, name, mat, parent=None, thick=0):
        o = mesh(name, np.concatenate(s.V), s.F, mat, parent); C = np.ones((s.n, 4)); C[:, :3] = np.clip(np.concatenate(s.C), 0, 1); a = o.data.color_attributes.new('Col', 'FLOAT_COLOR', 'POINT'); a.data.foreach_set('color', C.ravel())
        if thick: q = o.modifiers.new('t', 'SOLIDIFY'); q.thickness = thick; q.offset = 0
        return o
def blade(L, W, prof, n=22, m=9, cup=.0, bend=0., tip=0., twist=0., pleat=0., wave=0., seed=0):
    """A strip along +z facing -y. Returns points and its (t, s) coordinates"""
    t = np.linspace(0, 1, n); s = np.linspace(-1, 1, m); T, S = np.meshgrid(t, s, indexing='ij'); w = W * prof(T); X = S * w; a = bend * T + tip * T ** 3; da = np.cumsum(np.concatenate([[0], np.diff(t)])[:, None] * np.sin(a), 0) * L; dz = np.cumsum(np.concatenate([[0], np.diff(t)])[:, None] * np.cos(a), 0) * L
    Y = da - cup * w * (1 - S ** 2) * -1 + pleat * np.cos(S * np.pi * 2.5) * np.sin(np.pi * T) + wave * np.sin(T * 9 + seed + S * 1.3) * S * S * W; tw = twist * T; return np.stack([X * np.cos(tw) - Y * np.sin(tw) * .3, Y + X * np.sin(tw), dz], -1).reshape(-1, 3), T.ravel(), S.ravel()
def turn(V, ay=0., ax=0., az=0., loc=(0, 0, 0)): M = np.array(Matrix.Rotation(ay, 3, 'Y') @ Matrix.Rotation(ax, 3, 'X') @ Matrix.Rotation(az, 3, 'Z')); return V @ M.T + np.array(loc)
def stem(Q, r, col, parent=None, hair=0, n=60):
    m = leafy('stem', .5, .12); o = tube(Q, r, n=n, k=20, mat=m, parent=parent, name='stem'); g = np.random.default_rng(3); paint(o, lambda P: mixc(col, np.array(col) * [1.5, 1.25, .8], (.5 + .5 * np.sin(P[:, 0] * 14))[:, None] * .3))
    if hair: fur(o, hair, .13, lambda P: np.tile([.8, .85, .7], (len(P), 1)), hairmat('fuzz'), parent, comb=(0, 0, .2), lay=.15, radius=.006, clump=0, seed=2)
    return o
def dew(F, pts, parent, off=0.):
    for x, z, r in pts:
        y = F.y(x, z)
        if y is not None: ellipsoid((x, y + off - r * .25, z), (r, r * .62, r * 1.08), 20, bpy.data.materials.get('dew') or pbr('dew', '#f2fbff', rough=0, IOR=1.33, Transmission_Weight=1.), parent, 'dew')
def arm_angle(p, d, lo, hi): up = max(p['wave'], p['fist'], p['thumb'] * .9, p['chin'] * .8) if d > 0 else p['fist']; return lerp(lo, hi, clamp(up)), up
