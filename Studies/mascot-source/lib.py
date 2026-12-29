import warnings; warnings.filterwarnings('ignore')
import bpy, numpy as np, math, json, sys, os
from mathutils import Vector, Matrix, kdtree
from mathutils.bvhtree import BVHTree
HERE = os.path.dirname(os.path.abspath(__file__)); D = math.pi / 180; EDGE = -3.8; OUT = os.environ.get('OUT', 'out')
MOODS = {m['id']: m for m in json.load(open(HERE + '/moods.json'))}
rng = np.random.default_rng(7)
clamp = lambda v, a=0., b=1.: max(a, min(b, v))
lerp = lambda a, b, t: a + (b - a) * t
def lin(h):
    """hex to linear rgb"""
    v = np.array([int(h[i:i+2], 16) for i in (1, 3, 5)]) / 255
    return np.where(v <= .04045, v / 12.92, ((v + .055) / 1.055) ** 2.4)
mixc = lambda a, b, t: np.asarray(a) * (1 - t) + np.asarray(b) * t

# ---------- scene ----------
def reset(res=784, samples=96):
    bpy.ops.wm.read_factory_settings(use_empty=True); s = bpy.context.scene
    pr = bpy.context.preferences.addons['cycles'].preferences; pr.compute_device_type = 'METAL'; pr.get_devices()
    for d in pr.devices: d.use = d.type == 'METAL'
    s.render.engine = 'CYCLES'; c = s.cycles; c.device = 'GPU'; c.samples = samples; c.use_adaptive_sampling = True; c.adaptive_threshold = .02; c.use_denoising = True; c.denoiser = 'OPENIMAGEDENOISE'
    c.max_bounces = 10; c.transparent_max_bounces = 24; c.transmission_bounces = 8; c.caustics_reflective = False; c.caustics_refractive = False; c.sample_clamp_indirect = 6; s.cycles_curves.shape = 'RIBBONS'
    s.render.film_transparent = True; s.render.resolution_x = res; s.render.resolution_y = round(res * 200 / 196); s.render.image_settings.file_format = 'PNG'; s.render.image_settings.color_mode = 'RGBA'
    s.view_settings.view_transform = os.environ.get('VT', 'Khronos PBR Neutral'); s.view_settings.look = os.environ.get('LOOK', 'AgX - Medium High Contrast') if 'AgX' in s.view_settings.view_transform else 'None'; s.view_settings.exposure = float(os.environ.get('EXP', '-.1'))
    cam = bpy.data.cameras.new('cam'); o = link(bpy.data.objects.new('cam', cam)); h = 7.; dist = 64.; o.location = (0, -dist, 2.2 + h); o.rotation_euler = (math.pi / 2, 0, 0); cam.sensor_width = 36; cam.sensor_fit = 'HORIZONTAL'; cam.lens = 36 * dist / 19.6; cam.shift_y = -h / 19.6; cam.clip_end = 400; s.camera = o
    w = bpy.data.worlds.new('w'); s.world = w; w.use_nodes = True; nt = w.node_tree; bg = nt.nodes.get('Background') or nt.nodes.new('ShaderNodeBackground'); e = nt.nodes.new('ShaderNodeTexEnvironment')
    e.image = bpy.data.images.load(os.path.join(bpy.utils.system_resource('DATAFILES', path='studiolights/world'), 'interior.exr')); mp = nt.nodes.new('ShaderNodeMapping'); tc = nt.nodes.new('ShaderNodeTexCoord'); mp.inputs['Rotation'].default_value[2] = 2.2
    nt.links.new(tc.outputs['Generated'], mp.inputs[0]); nt.links.new(mp.outputs[0], e.inputs[0]); nt.links.new(e.outputs[0], bg.inputs[0]); bg.inputs[1].default_value = .55
    out = nt.nodes.get('World Output') or nt.nodes.new('ShaderNodeOutputWorld'); nt.links.new(bg.outputs[0], out.inputs[0])
    light('key', (-13, -20, 17), 9000, 9, '#fff1dc'); light('fill', (17, -22, 5), 2300, 14, '#dfe9ff'); light('rim', (13, 15, 15), 4800, 7, '#ffffff'); light('rim2', (-15, 13, 9), 2000, 6, '#ffe9d2')
    # the card: hides what's behind it, still bounces light
    bpy.ops.mesh.primitive_cube_add(size=1); k = bpy.context.object; k.scale = (40, .4, 14); k.location = (0, .2, EDGE - 7); k.is_holdout = True; k.data.materials.append(pbr('card', '#f4f4f6', rough=.6))
    return s
def link(o): bpy.context.scene.collection.objects.link(o); return o
def light(n, loc, power, size, col, target=(0, 0, 0)):
    l = bpy.data.lights.new(n, 'AREA'); l.shape = 'DISK'; l.size = size; l.energy = power; l.color = lin(col); o = link(bpy.data.objects.new(n, l)); o.location = loc; o.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler(); return o
SPOT = [None]
def glow_light(loc, col, power, r=.5, name='glow'):
    SPOT[0] = Vector(loc)
    l = bpy.data.lights.new(name, 'POINT'); l.energy = power; l.color = col; l.shadow_soft_size = r; o = link(bpy.data.objects.new(name, l)); o.location = loc; o.visible_glossy = False; o.visible_camera = False; return o
def render(path):
    s = bpy.context.scene; s.render.filepath = path; bpy.ops.render.render(write_still=True)

# ---------- materials ----------
def pbr(name, col='#ffffff', rough=.5, metal=0, attr=None, bump=None, **kw):
    m = bpy.data.materials.new(name); m.use_nodes = True; nt = m.node_tree; b = nt.nodes.get('Principled BSDF')
    c = lin(col) if isinstance(col, str) else np.asarray(col); b.inputs['Base Color'].default_value = (*c, 1); b.inputs['Roughness'].default_value = rough; b.inputs['Metallic'].default_value = metal
    for k, v in kw.items(): b.inputs[k.replace('_', ' ')].default_value = v
    if attr: a = nt.nodes.new('ShaderNodeAttribute'); a.attribute_name = attr; nt.links.new(a.outputs['Color'], b.inputs['Base Color'])
    if bump: noise_bump(m, *bump)
    return m
def noise_bump(m, scale, strength, dist=.05, detail=6, stretch=(1, 1, 1), to_rough=0):
    nt = m.node_tree; b = nt.nodes['Principled BSDF']; tc = nt.nodes.new('ShaderNodeTexCoord'); mp = nt.nodes.new('ShaderNodeMapping'); mp.inputs['Scale'].default_value = stretch; n = nt.nodes.new('ShaderNodeTexNoise'); n.inputs['Scale'].default_value = scale; n.inputs['Detail'].default_value = detail
    bp = nt.nodes.new('ShaderNodeBump'); bp.inputs['Strength'].default_value = strength; bp.inputs['Distance'].default_value = dist
    nt.links.new(tc.outputs['Object'], mp.inputs[0]); nt.links.new(mp.outputs[0], n.inputs['Vector']); nt.links.new(n.outputs[0], bp.inputs['Height']); nt.links.new(bp.outputs[0], b.inputs['Normal'])
    if to_rough: r = nt.nodes.new('ShaderNodeMapRange'); r.inputs[3].default_value = b.inputs['Roughness'].default_value - to_rough; r.inputs[4].default_value = b.inputs['Roughness'].default_value + to_rough; nt.links.new(n.outputs[0], r.inputs[0]); nt.links.new(r.outputs[0], b.inputs['Roughness'])
    return m

# ---------- meshes ----------
def mesh(name, V, F, mat=None, parent=None, smooth=True):
    me = bpy.data.meshes.new(name); me.from_pydata([tuple(v) for v in np.asarray(V, float)], [], [tuple(int(i) for i in f) for f in F]); me.update()
    if smooth: me.polygons.foreach_set('use_smooth', [True] * len(me.polygons))
    o = link(bpy.data.objects.new(name, me)); 
    if mat: me.materials.append(mat)
    if parent: o.parent = parent
    return o
def grid_faces(n, m, wrap_u=False, wrap_v=False, flip=False):
    F = []
    for i in range(n if wrap_u else n - 1):
        for j in range(m if wrap_v else m - 1):
            a, b, c, d = i * m + j, ((i + 1) % n) * m + j, ((i + 1) % n) * m + (j + 1) % m, i * m + (j + 1) % m; F.append((a, d, c, b) if flip else (a, b, c, d))
    return F
def ellipsoid(c, r, n=48, mat=None, parent=None, name='ell', pw=2., rot=None):
    u = np.linspace(0, 2 * np.pi, n, False); v = np.linspace(-np.pi / 2, np.pi / 2, n // 2 + 1); U, V = np.meshgrid(u, v, indexing='ij'); sp = lambda x, e: np.sign(x) * np.abs(x) ** e; e = 2 / pw
    P = np.stack([r[0] * sp(np.cos(V), e) * sp(np.cos(U), e), r[1] * sp(np.cos(V), e) * sp(np.sin(U), e), r[2] * sp(np.sin(V), e)], -1).reshape(-1, 3)
    if rot is not None: P = P @ np.array(Matrix(rot).to_3x3()).T
    o = mesh(name, P + np.array(c), grid_faces(n, n // 2 + 1, wrap_u=True), mat, parent); weld(o); return o
def weld(o, d=1e-4):
    import bmesh; bm = bmesh.new(); bm.from_mesh(o.data); bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=d); bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bm.to_mesh(o.data); bm.free(); o.data.polygons.foreach_set('use_smooth', [True] * len(o.data.polygons)); return o
def curvept(Q, n):
    """Catmull-Rom through Q, n samples"""
    Q = np.asarray(Q, float); m = len(Q) - 1; t = np.linspace(0, m, n); k = np.minimum(t.astype(int), m - 1); f = (t - k)[:, None]; a, b, c, d = Q[np.maximum(k - 1, 0)], Q[k], Q[k + 1], Q[np.minimum(k + 2, m)]
    return .5 * (2 * b + (c - a) * f + (2 * a - 5 * b + 4 * c - d) * f ** 2 + (3 * b - a - 3 * c + d) * f ** 3)
def tube(Q, r, n=32, k=14, mat=None, parent=None, name='tube', cap=True, raw=False):
    P = np.asarray(Q, float) if raw else curvept(Q, n); n = len(P); T = np.gradient(P, axis=0); T /= np.linalg.norm(T, axis=1)[:, None] + 1e-9; R = r(np.linspace(0, 1, n)) if callable(r) else np.linspace(*r, n) if isinstance(r, tuple) else np.full(n, r)
    N = np.cross(T[0], [0, 1, 0]); N = N if np.linalg.norm(N) > .1 else np.cross(T[0], [1, 0, 0]); N /= np.linalg.norm(N); V = []; a = np.linspace(0, 2 * np.pi, k, False)
    for i in range(n):
        N = N - T[i] * np.dot(N, T[i]); N /= np.linalg.norm(N) + 1e-9; B = np.cross(T[i], N); V.append(P[i] + R[i] * (np.cos(a)[:, None] * N + np.sin(a)[:, None] * B))
    V = np.concatenate(V); F = grid_faces(n, k, wrap_v=True)
    if cap:
        for i, d in ((0, -1), (n - 1, 1)):
            base = len(V); rings = [V[i * k:(i + 1) * k]]
            for q in (.5, .87): rings.append(P[i] + (rings[0] - P[i]) * math.sqrt(1 - q * q) + T[i] * d * R[i] * q)
            V = np.concatenate([V, rings[1], rings[2], [P[i] + T[i] * d * R[i]]]); ids = [np.arange(i * k, (i + 1) * k), np.arange(base, base + k), np.arange(base + k, base + 2 * k)]
            for A, Bq in zip(ids, ids[1:]): F += [(A[j], Bq[j], Bq[(j + 1) % k], A[(j + 1) % k]) for j in range(k)]
            F += [(ids[2][j], base + 2 * k, ids[2][(j + 1) % k]) for j in range(k)]
    o = mesh(name, V, F, mat, parent); weld(o, 1e-5); return o
def blob(parts, mat=None, parent=None, voxel=.055, smooth=6, name='blob', loc=(0, 0, 0), rot=(0, 0, 0), scale=1.):
    """Round parts melted into one body: ('e', centre, radii) or ('c', a, b, r0, r1)"""
    os_ = []
    for p in parts:
        if p[0] == 'e': os_.append(ellipsoid(p[1], p[2], 24))
        else:
            a, b = np.array(p[1], float), np.array(p[2], float); k = max(3, int(np.linalg.norm(b - a) / (min(p[3], p[4]) * .35)))
            for i in range(k + 1): os_.append(ellipsoid(lerp(a, b, i / k), [lerp(p[3], p[4], i / k)] * 3, 16))
    bpy.ops.object.select_all(action='DESELECT')
    for o in os_: o.select_set(True)
    bpy.context.view_layer.objects.active = os_[0]; bpy.ops.object.join(); o = bpy.context.object
    m = o.modifiers.new('r', 'REMESH'); m.mode = 'VOXEL'; m.voxel_size = voxel; sm = o.modifiers.new('s', 'SMOOTH'); sm.iterations = smooth; sm.factor = .6
    me = bpy.data.meshes.new_from_object(o.evaluated_get(bpy.context.evaluated_depsgraph_get())); bpy.data.objects.remove(o); me.transform(Matrix.LocRotScale(Vector(loc), Matrix.Rotation(rot[1], 3, 'Y') @ Matrix.Rotation(rot[0], 3, 'X') @ Matrix.Rotation(rot[2], 3, 'Z'), Vector((scale,) * 3)))
    me.polygons.foreach_set('use_smooth', [True] * len(me.polygons)); me.materials.clear(); o = link(bpy.data.objects.new(name, me))
    if mat: me.materials.append(mat)
    if parent: o.parent = parent
    return o
def verts(o): a = np.empty(len(o.data.vertices) * 3); o.data.vertices.foreach_get('co', a); return a.reshape(-1, 3)
def paint(o, fn, name='Col'):
    P = verts(o); C = np.ones((len(P), 4)); C[:, :3] = fn(P); a = o.data.color_attributes.new(name, 'FLOAT_COLOR', 'POINT'); a.data.foreach_set('color', C.ravel()); return o
def displace(o, fn):
    P = verts(o); N = np.empty(len(P) * 3); o.data.vertices.foreach_get('normal', N) if hasattr(o.data.vertices[0], 'normal') else None; P = P + N.reshape(-1, 3) * fn(P)[:, None]; o.data.vertices.foreach_set('co', P.ravel()); o.data.update(); return o

class Face:
    """Finds the front of a shape, so features can sit on it"""
    def __init__(s, objs):
        V, F, n = [], [], 0
        for o in objs: v = verts(o); V += [Vector(p) for p in v]; F += [[i + n for i in p.vertices] for p in o.data.polygons]; n += len(v)
        s.t = BVHTree.FromPolygons(V, F)
    def y(s, x, z):
        h = s.t.ray_cast(Vector((x, -60, z)), Vector((0, 1, 0))); return h[0].y if h[0] else None
    def on(s, pts, off=0., fallback=0.):
        out, last = [], fallback
        for x, z in pts: y = s.y(x, z); last = y if y is not None else last; out.append((x, last + off, z))
        return np.array(out)

# ---------- faces ----------
def eye_mat(iris=('#5b2f12', '#c47a2c'), pupil=.42, edge=.86, sclera='#fbf8f4'):
    m = bpy.data.materials.new('eye'); m.use_nodes = True; nt = m.node_tree; N, L = nt.nodes, nt.links; b = N['Principled BSDF']
    def nd(t, op=None, **i):
        n = N.new('ShaderNode' + t)
        if op: n.operation = op
        for k, v in i.items(): n.inputs[int(k[1:])].default_value = v
        return n
    tc = nd('TexCoord'); nm = nd('VectorMath', 'NORMALIZE'); L.new(tc.outputs['Object'], nm.inputs[0]); sx = nd('SeparateXYZ'); L.new(nm.outputs[0], sx.inputs[0])
    ny = nd('Math', 'MULTIPLY', i1=-1.); L.new(sx.outputs[1], ny.inputs[0]); th = nd('Math', 'ARCCOSINE'); L.new(ny.outputs[0], th.inputs[0]); an = nd('Math', 'ARCTAN2'); L.new(sx.outputs[2], an.inputs[0]); L.new(sx.outputs[0], an.inputs[1])
    cs, sn = nd('Math', 'COSINE'), nd('Math', 'SINE'); L.new(an.outputs[0], cs.inputs[0]); L.new(an.outputs[0], sn.inputs[0]); cv = nd('CombineXYZ'); L.new(cs.outputs[0], cv.inputs[0]); L.new(sn.outputs[0], cv.inputs[1]); t4 = nd('Math', 'MULTIPLY', i1=.35); L.new(th.outputs[0], t4.inputs[0]); L.new(t4.outputs[0], cv.inputs[2])
    ns = nd('TexNoise'); ns.inputs['Scale'].default_value = 9; ns.inputs['Detail'].default_value = 5; L.new(cv.outputs[0], ns.inputs['Vector'])
    fr = nd('Mix'); fr.data_type = 'RGBA'; fr.inputs[6].default_value = (*lin(iris[0]), 1); fr.inputs[7].default_value = (*lin(iris[1]), 1)
    lo = nd('MapRange', i1=.75, i2=-.75, i3=-.12, i4=.62); L.new(sx.outputs[2], lo.inputs[0]); ad = nd('Math', 'ADD'); ad.use_clamp = True; L.new(ns.outputs[0], ad.inputs[0]); sub = nd('Math', 'SUBTRACT', i1=.22); L.new(ad.outputs[0], sub.inputs[0]); sub.use_clamp = True; L.new(lo.outputs[0], ad.inputs[1]); L.new(sub.outputs[0], fr.inputs[0])
    def band(a, w, src): r = nd('MapRange', i1=a - w, i2=a + w, i3=0., i4=1.); r.interpolation_type = 'SMOOTHSTEP'; L.new(src, r.inputs[0]); return r.outputs[0]
    def mix(f, A, B): x = nd('Mix'); x.data_type = 'RGBA'; L.new(f, x.inputs[0]); (L.new(A, x.inputs[6]) if hasattr(A, 'links') else setattr(x.inputs[6], 'default_value', A)); (L.new(B, x.inputs[7]) if hasattr(B, 'links') else setattr(x.inputs[7], 'default_value', B)); return x.outputs[2]
    dark = (*lin('#170a06'), 1); c = mix(band(pupil, .03, th.outputs[0]), (.002, .0015, .002, 1), fr.outputs[2]); c = mix(band(edge * .93, .1, th.outputs[0]), c, dark); c = mix(band(edge, .035, th.outputs[0]), c, (*lin(sclera), 1)); L.new(c, b.inputs['Base Color'])
    b.inputs['Roughness'].default_value = .22; b.inputs['Coat Weight'].default_value = 1; b.inputs['Coat Roughness'].default_value = .01; b.inputs['Coat IOR'].default_value = 1.6; b.inputs['Specular IOR Level'].default_value = .3; return m
def lid(c, r, sz, e0, e1, slant, mat, parent, ridge, rmat, side, thick=.045):
    """A shell from the back of the eye round to its edge; e1 is that edge, in degrees up from the front"""
    u = np.linspace(.02, np.pi - .02, 40); ph = np.linspace(e0, e1, 22) * D; R = Matrix.Rotation(slant * D, 3, 'Y'); P = []
    for a in u:
        for q in ph: P.append((r * math.cos(a), -r * math.sin(a) * math.cos(q), r * math.sin(a) * math.sin(q)))
    P = np.array(P) @ np.array(R).T; P[:, 2] *= sz; o = mesh('lid', P + np.array(c), grid_faces(40, 22), mat, parent); so = o.modifiers.new('t', 'SOLIDIFY'); so.thickness = thick; so.offset = 0
    if ridge: E = np.array([(r * 1.012 * math.cos(a), -r * 1.012 * math.sin(a) * math.cos(e1 * D), r * 1.012 * math.sin(a) * math.sin(e1 * D)) for a in np.linspace(.1, np.pi - .1, 30)]) @ np.array(R).T; E[:, 2] *= sz; tube(E + np.array(c), lambda t: ridge * (.45 + .55 * np.sin(np.pi * t)), mat=rmat, parent=parent, raw=True, k=8)
    return o
def eyes(p, F, x, z, r, mat, lidmat, line, parent, sz=1.1, sink=.42, open_=(58, -50), ridge=.05, dy=0, flat=.3, happy=1.9, coat=None):
    out = []
    for d in (-1, 1):
        hap = p['smile'] > .5 or p['squeeze'] > .5; y = F.y(d * x, z) + r * (sink + (flat if hap else .24 if p['lid'] > .7 else 0)) + dy; c = (d * x, y, z); lx, ly = clamp(p['lookX'], -1, 1), clamp(p['lookY'], -1, 1); k = p['eye']
        o = ellipsoid((0, 0, 0), (r, r, r), 56, mat, parent, 'eyeball'); o.location = c; o.rotation_euler = (ly * 21 * D, 0, lx * 24 * D); o.scale = (1, 1, sz)
        ld = max(p['lid'], abs(p['browA']) * .16); up, lo = lerp(open_[0], -16, ld) + (k - 1) * 90, open_[1]; sl = d * p['browA'] * 13
        if hap: up, lo = 27, 26; sl = d * (-7 if p['squeeze'] > .5 else 0)
        elif ld > .7: up, lo = -17, -18
        if p['smile'] <= .5 and p['blush'] > .8: lo += 9
        A = lid(c, r * 1.05, sz, 200, up, sl, lidmat, parent, ridge * (happy if hap else 1), line, d); B = lid(c, r * 1.045, sz, -200, lo, sl * .4 if not hap else sl, lidmat, parent, ridge * .5 if not hap else 0, line, d); out.append(c)
        if coat: coat(A, 1), coat(B, -1)
    return out
def mouth(p, F, z, k, parent, line, dark, tongue, x=0., lw=.13, ck=1., ok=1., off=0.):
    w, cu, op, X = p['mw'] * k * .1, p['curve'] * .8 * ck, p['open'] * 1.4 * ok, x + p['mx'] * k * .1; q2 = lambda a, b, c, t: (1 - t) ** 2 * a + 2 * t * (1 - t) * b + t * t * c
    t = np.linspace(0, 1, 34)
    if op < .12:
        pts = [(X + q2(-w, 0, w, s), z - q2(0, cu, 0, s)) for s in t]; tube(F.on(pts, off + lw * .12), lambda s: lw * (.55 + .45 * np.sin(np.pi * s) ** .5), mat=line, parent=parent, raw=True, k=10); return
    top = np.array([(q2(-w, 0, w, s), -q2(0, cu * .55, 0, s)) for s in t]); b3 = lambda a, b, c, d, s: (1 - s) ** 3 * a + 3 * s * (1 - s) ** 2 * b + 3 * s * s * (1 - s) * c + s ** 3 * d; h = (cu + op) * .78; bot = np.array([(b3(-w, -w * .86, w * .86, w, s), -b3(0, h, h, 0, s)) for s in t])
    m = 14; G = np.array([(X + lerp(top[i, 0], bot[i, 0], j / (m - 1)), z + lerp(top[i, 1], bot[i, 1], j / (m - 1))) for i in range(34) for j in range(m)]); mesh('mouth', F.on(G, off - .035), grid_faces(34, m), dark, parent)
    e = 1 - .35 * np.abs(np.linspace(-1, 1, 34)) ** 2; T = []
    for i in range(34):
        for j in range(m): s = lerp(.52 + .2 * abs(i / 16.5 - 1) ** 2, .97, j / (m - 1)); T.append((X + lerp(top[i, 0], bot[i, 0], s) * .8, z + lerp(top[i, 1], bot[i, 1], s)))
    Y = F.on(T, off - .04); J = np.tile(np.linspace(0, 1, m), 34); I = np.repeat(np.linspace(-1, 1, 34), m); Y[:, 1] -= .2 * np.sin(np.pi * clampa(J * .8 + .1)) * (1 - I ** 2) - .03 * np.exp(-(I / .12) ** 2) - .02; mesh('tongue', Y, grid_faces(34, m), tongue, parent)
    ring = np.concatenate([top, bot[::-1][1:]]) + [X, z]; tube(F.on(ring, off), lw * .62, mat=line, parent=parent, raw=True, k=10, cap=False)
clampa = lambda a: np.clip(a, 0, 1)
def happy_eyes(p, F, x, z, w, h, mat, parent, lw=.1, off=0., fx=0.):
    """Eyes shut with joy: a thick lash line lying on the face"""
    k = p['squeeze'] > .5
    for d in (-1, 1):
        P = [(fx + d * (x + q * w), z + (h * (1 - abs(q) ** 2.2) - h * .5) * (1.05 if k else 1) - (d * 0 + q * h * (.42 if k else .0))) for q in np.linspace(-1, 1, 15)]; tube(F.on(P, off), lambda t: lw * (.55 + .45 * np.sin(np.pi * t)), mat=mat, parent=parent, n=40)
def drop(loc, r, parent=None):
    """A water drop"""
    m = pbr('water', '#8fd0f5', rough=.04, IOR=1.33, Transmission_Weight=.45, Coat_Weight=1., Coat_Roughness=.02); a = np.linspace(0, np.pi, 26); P = []; n = 24
    for t in a:
        rr = math.sin(t) * (math.sin(t / 2) ** 1.6) * 1.18
        for u in np.linspace(0, 2 * np.pi, n, False): P.append((rr * math.cos(u) * r, rr * math.sin(u) * r * .6, math.cos(t) * r * 1.35))
    o = mesh('drop', np.array(P) + np.array(loc), grid_faces(26, n, wrap_v=True), m, parent); weld(o); return o

# ---------- fur ----------
def hairmat(name='hair', attr='col', rough=.32, radial=.42, coat=.05, tint=0.):
    m = bpy.data.materials.new(name); m.use_nodes = True; nt = m.node_tree; nt.nodes.clear(); h = nt.nodes.new('ShaderNodeBsdfHairPrincipled'); h.model = 'CHIANG'; h.parametrization = 'COLOR'; a = nt.nodes.new('ShaderNodeAttribute'); a.attribute_name = attr; nt.links.new(a.outputs['Color'], h.inputs['Color'])
    h.inputs['Roughness'].default_value = rough; h.inputs['Radial Roughness'].default_value = radial; h.inputs['Coat'].default_value = coat; o = nt.nodes.new('ShaderNodeOutputMaterial'); nt.links.new(h.outputs[0], o.inputs[0]); return m
def fur(o, n, length, color, mat, parent=None, comb=(0, 0, -1), lay=.6, density=None, radius=.011, clump=.45, cell=.16, fuzz=.18, k=6, seed=1, droop=.25, name='fur'):
    g = np.random.default_rng(seed); me = o.data; me.calc_loop_triangles(); V = verts(o); T = np.empty(len(me.loop_triangles) * 3, int); me.loop_triangles.foreach_get('vertices', T); T = T.reshape(-1, 3); VN = np.empty(len(V) * 3); me.vertices.foreach_get('normal', VN); VN = VN.reshape(-1, 3)
    A = np.linalg.norm(np.cross(V[T[:, 1]] - V[T[:, 0]], V[T[:, 2]] - V[T[:, 0]]), axis=1); pick = g.choice(len(T), n, p=A / A.sum()); r1, r2 = np.sqrt(g.random(n)), g.random(n); w = np.stack([1 - r1, r1 * (1 - r2), r1 * r2], 1); P = (V[T[pick]] * w[..., None]).sum(1); N = (VN[T[pick]] * w[..., None]).sum(1); N /= np.linalg.norm(N, axis=1)[:, None]
    if density is not None: keep = g.random(n) < density(P); P, N = P[keep], N[keep]
    n = len(P); L = (length(P) if callable(length) else np.full(n, length)) * (.72 + .5 * g.random(n)); cb = comb(P) if callable(comb) else np.tile(np.array(comb, float), (n, 1)); cb = cb - N * (cb * N).sum(1)[:, None]; dr = N * (1 - lay * .75) + cb * lay + g.normal(0, fuzz, (n, 3)); dr /= np.linalg.norm(dr, axis=1)[:, None]
    t = np.linspace(0, 1, k)[None, :, None]; Q = P[:, None] + dr[:, None] * L[:, None, None] * t + (cb * droop)[:, None] * L[:, None, None] * t ** 2
    if clump:
        key = np.floor(P / cell + g.random(3)).astype(int); _, inv = np.unique(key, axis=0, return_inverse=True); inv = inv.ravel(); m = inv.max() + 1; cnt = np.bincount(inv, minlength=m)[:, None]; tip = np.stack([np.bincount(inv, Q[:, -1, i], m) for i in range(3)], 1) / cnt; Q += (tip[inv] - Q[:, -1])[:, None] * clump * t ** 1.6
    hc = bpy.data.hair_curves.new(name); hc.add_curves([k] * n); hc.position_data.foreach_set('vector', Q.ravel().astype(np.float32)); ra = hc.attributes.get('radius') or hc.attributes.new('radius', 'FLOAT', 'POINT'); ra.data.foreach_set('value', (radius * (1 - .82 * t[0, :, 0] ** 1.5)[None] * np.ones((n, 1))).ravel().astype(np.float32))
    C = np.ones((n, 4)); C[:, :3] = np.clip(color(P) * (.86 + .28 * g.random((n, 1))), 0, 1); ca = hc.attributes.new('col', 'FLOAT_COLOR', 'CURVE'); ca.data.foreach_set('color', C.ravel().astype(np.float32)); hc.materials.append(mat); h = link(bpy.data.objects.new(name, hc))
    if parent: h.parent = parent
    return h

# ---------- posing ----------
def hand_at(p, side, t=.35):
    S = 1.9; x, y, r, op, th, gr = side * lerp(66, 38, p['handsIn']), 71., 0., .6, 0., 1.
    if p['tap'] and side > 0: y -= 6
    def pull(w, X, Y, R, O, T):
        nonlocal x, y, r, op, th, gr
        w = clamp(w); x, y, r, op, th, gr = lerp(x, X, w), lerp(y, Y, w), lerp(r, R, w), lerp(op, O, w), lerp(th, T, w), lerp(gr, 0, w)
    if side > 0: pull(p['wave'], 120, -6, .3, 1, 0)
    pull(p['fist'], side * 112, -46, side * .15, 0, 0)
    if side > 0: pull(p['thumb'], 112, 10, 0, 0, 1); pull(p['chin'], 34, 50, -.5, .2, 0)
    return dict(x=x / S * .1, z=-(38.5 + (y - 71) / S) * .1, r=r, open=op, thumb=th, grip=gr, side=side)
def root(p, pivot=-4.4, k=1.):
    o = link(bpy.data.objects.new('root', None)); lift = -p['sink'] * 3.26 + p['bounce'] * .35; q = p['squash']
    o.matrix_world = Matrix.Translation((0, 0, lift + pivot)) @ Matrix.Rotation(p['tilt'] * D * k, 4, 'Y') @ Matrix.Diagonal((1 + q, 1, 1 - q, 1)) @ Matrix.Translation((0, 0, -pivot)); return o
def spot(name, i):
    """Where the mood light lands in the picture, for the page's halo"""
    from bpy_extras.object_utils import world_to_camera_view as w; s = bpy.context.scene; v = w(s, s.camera, SPOT[0]); f = f'{HERE}/{OUT}/{name}.json'; d = json.load(open(f)) if os.path.exists(f) else {}; d[i] = [round(v.x, 4), round(1 - v.y, 4)]; json.dump(d, open(f, 'w'))
def run(name, build, moods=None):
    """blender -b -P x.py -- moods res samples"""
    a = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []; ids = (a[0].split(',') if a and a[0] != 'all' else list(MOODS)); res = int(a[1]) if len(a) > 1 else 392; sm = int(a[2]) if len(a) > 2 else 48; os.makedirs(HERE + '/' + OUT, exist_ok=True)
    import time
    for i in ids: a0 = time.time(); reset(res, sm); m = MOODS[i]; build(dict(m['p']), lin(m['glow']), i); a1 = time.time(); render(f'{HERE}/{OUT}/{name}-{i}.png'); spot(name, i); print('DONE', name, i, 'build %.1f render %.1f' % (a1 - a0, time.time() - a1), flush=True)
