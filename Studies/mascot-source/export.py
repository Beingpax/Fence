"""blender -b -P export.py -- lumi|sunflower|sprites moods|all [samples]: one picture per moving part, cropped to the app's 164 x 146 box. K=1.5 in the environment makes them sharper: 4.5 pixels a unit, for the moods the iPhone shows large"""
import sys, os, time, importlib; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import emote; from emote import *
from bpy_extras.object_utils import world_to_camera_view as wcv
a = sys.argv[sys.argv.index('--') + 1:]; who, ids = a[0], list(MOODS) if a[1] == 'all' else a[1].split(','); SM = int(a[2]) if len(a) > 2 else 64
FENCED = who == 'lumi' and ids[0] in ('cheer', 'idle', 'curious', 'thinking')  # these also stand behind the iPhone's fence, so their bodies go on below the card
DST = HERE + '/app'; os.makedirs(DST, exist_ok=True); K = float(os.environ.get('K', 1)); U = 3 * K; W, H = round(164 * U), round(146 * U)
RES = round(dict(lumi=588, sunflower=540, sprites=588)[who] * K); RY = round(RES * 200 / 196); TOP = round(RY * .8); X0 = RES // 2 - W // 2; Y0 = TOP - round(132 * U)
SHUT = ('happy', 'cheer', 'proud', 'resting')
def save(A, name):
    im = bpy.data.images.new('o', A.shape[1], A.shape[0], alpha=True); im.colorspace_settings.name = 'Non-Color'; im.alpha_mode = 'STRAIGHT'; im.pixels.foreach_set(np.clip(A[::-1], 0, 1).astype(np.float32).ravel()); im.filepath_raw = f'{DST}/{name}.png'; im.file_format = 'PNG'; im.save(); bpy.data.images.remove(im)
def shoot(box):
    """Render only box (x0, y0, x1, y1 in full-frame pixels), returned as rows from the top"""
    s = bpy.context.scene; r = s.render; r.use_border = True; r.use_crop_to_border = False; x0, y0, x1, y1 = box
    r.border_min_x, r.border_max_x, r.border_min_y, r.border_max_y = x0 / RES, x1 / RES, 1 - y1 / RY, 1 - y0 / RY
    f = f'{DST}/_tmp-{os.getpid()}.png'; r.filepath = f; bpy.ops.render.render(write_still=True); im = bpy.data.images.load(f); im.colorspace_settings.name = 'Non-Color'; A = np.empty(RES * RY * 4, np.float32); im.pixels.foreach_get(A); bpy.data.images.remove(im); os.remove(f); return A.reshape(RY, RES, 4)[::-1]
def full(): return shoot((X0, Y0, X0 + W, Y0 + H))[Y0:Y0 + H, X0:X0 + W]
def things(): return [o for o in bpy.data.objects if o.type not in ('LIGHT', 'CAMERA', 'EMPTY') and o.name != 'Cube']
def show(only=None, hide=(), hold=False):
    k = bpy.data.objects['Cube']; k.is_holdout = k.visible_camera = only == ['hands']
    if FENCED: k.visible_shadow = k.visible_diffuse = k.visible_glossy = k.visible_transmission = only == ['hands']
    """only: names of layers to keep; hold: everything else cuts holes in them"""
    pick_ = lambda ns: {o.name for n in ns for o in LAY.get(n, [])}; on, off = pick_(only or ()), pick_(hide)
    for o in things(): keep = (o.name in on) if only else o.name not in off; cut = hold and not keep and o.name not in off; o.visible_camera = keep or cut; o.is_holdout = cut
    for o in LAY.get('ground', []): o.visible_shadow = o.visible_diffuse = o.visible_glossy = only == ['ground']  # its fence isn't always there
def at(P):
    R, v = P; s = bpy.context.scene; v = Vector(v); v = R.matrix_world @ v if R else v; q = wcv(s, s.camera, v); return q.x * RES, (1 - q.y) * RY
unit = lambda q: [round((q[0] - X0) / U - 82, 2), round((q[1] - Y0) / U - 94, 2)]
EXTRA = round((46 if ids[0] == 'cheer' else 24) * U) if FENCED else 0; RY += EXTRA
def taller():
    s = bpy.context.scene; s.render.resolution_y = RY; s.camera.data.shift_y -= EXTRA / 2 / RES
def make(i, **force):
    FORCE.clear(); FORCE.update(bounce=0, tap=0, sparkle=0, q=0, zzz=0, steam=0, **force); LAY.clear(); PTS.clear(); EYES.clear(); reset(RES, SM); taller(); m = MOODS[i]; importlib.import_module(who).build(dict(m['p']), lin(m['glow']), i); bpy.context.view_layer.update()
def edges(A, n):
    """Nothing may touch the box's sides or top"""
    al = A[..., 3]; e = dict(left=al[:int(130 * U), 0].max(), right=al[:int(130 * U), -1].max(), top=al[0].max()); [print('TOUCHES', n, k, flush=True) for k, v in e.items() if v > .05]
def one(i):
    t0 = time.time(); N = f'{who.capitalize()}-{i}'; make(i); arms = [k for k in ('armL', 'armR') if k in LAY]; loose = ['hands', 'antenna', 'ground'] + arms
    show(hide=loose); b = RY if FENCED else Y0 + H; A = shoot((X0, Y0, X0 + W, b))[Y0:b, X0:X0 + W]; save(A, N + '-body'); edges(A, N);
    pts = {k: unit(at(v)) for k, v in PTS.items()}
    if 'antenna' in LAY: show(['antenna'], hide=['hands'] + arms, hold=True); A = full(); save(A, N + '-antenna'); edges(A, N + ' antenna')
    for k in arms: show([k], hide=['hands', 'antenna', 'ground'] + [x for x in arms if x != k], hold=True); A = full(); save(A, f'{N}-{k}'); edges(A, f'{N} {k}')
    if LAY.get('hands'): show(['hands']); save(full(), N + '-hands')
    if i == 'idle' and 'ground' in LAY: show(['ground']); save(full(), f'{who.capitalize()}-ground')
    if i not in SHUT:
        Q = []
        for R, c, r in EYES: x, y = at((R, c)); k = r * RES / 19.6; Q.append((x - k * 1.75, y - k * 1.6, x + k * 1.75, y + k * 1.6))
        b = [int(max(X0, min(q[0] for q in Q))), int(max(Y0, min(q[1] for q in Q))), int(min(X0 + W, max(q[2] for q in Q))), int(min(Y0 + H, max(q[3] for q in Q)))]
        for nm, l in (('half', .62), ('shut', 1.)):
            make(i, lid=l, lidR=None); show(hide=loose); A = shoot(b); m = np.zeros((RY, RES)); h, w = b[3] - b[1], b[2] - b[0]; e = lambda n: np.clip(np.minimum(np.arange(n), np.arange(n)[::-1]) / 12, 0, 1); m[b[1]:b[3], b[0]:b[2]] = np.outer(e(h), e(w)); A = A.copy(); A[..., 3] *= m; save(A[Y0:Y0 + H, X0:X0 + W], f'{N}-{nm}')
    f = f'{DST}/{who}.json'; d = json.load(open(f)) if os.path.exists(f) else {}; d[i] = pts; json.dump(d, open(f, 'w'), indent=1); print('DONE', N, '%.0fs' % (time.time() - t0), flush=True)
def sprites():
    for n in (ids if ids != ['x'] else ('star', 'question', 'z', 'steam')):
        reset(RES, SM); y, z0 = -.6, 4.2
        if n == 'star':
            m = pbr('star', '#ffd23c', rough=.22, metal=.35, Emission_Color=(1, .62, .08, 1), Emission_Strength=.5, Coat_Weight=.6); t = np.arange(8) * np.pi / 4; q = np.where(np.arange(8) % 2, .42, 1) * 1.5; V = [(q[j] * math.sin(t[j]), 0, q[j] * math.cos(t[j])) for j in range(8)] + [(0, -.4, 0), (0, .4, 0)]; o = mesh('star', V, [(j, 8, (j + 1) % 8) for j in range(8)] + [(j, (j + 1) % 8, 9) for j in range(8)], m, None, smooth=False); weld(o); o.data.polygons.foreach_set('use_smooth', [False] * len(o.data.polygons)); b = o.modifiers.new('b', 'BEVEL'); b.width = .06; b.segments = 3; o.location = (0, y, z0); o.rotation_euler = (0, 0, .25)
        if n == 'question': G = lin('#5fe6d4'); m = pbr('ask', G * .8, rough=.25, Coat_Weight=.7, Emission_Color=(*G, 1), Emission_Strength=.35); c = np.array([0, y, z0 - .1]); S = 1.35; tube([c + np.array([a_, 0, b_]) * S for a_, b_ in ((-.44, .52), (-.2, .92), (.28, .9), (.42, .48), (.1, .1), (0, -.28))], .15 * S, mat=m, n=40); ellipsoid(c + np.array([0, 0, -.72]) * S, [.18 * S] * 3, 20, m)
        if n == 'z':
            m = pbr('zed', '#7f93ff', rough=.28, Coat_Weight=.6, Emission_Color=(.2, .28, 1, 1), Emission_Strength=.3); Q = [np.array([a_ * 1.1, y, z0 + b_ * 1.1]) for a_, b_ in ((-1, 1), (1, 1), (-1, -1), (1, -1))]
            for a_, b_ in zip(Q, Q[1:]): tube([a_, (a_ + b_) / 2, b_], .27, mat=m, n=12, k=16)
            for q in Q: ellipsoid(q, [.27] * 3, 20, m)
        if n == 'steam': m = pbr('steam', '#ffffff', rough=.9, Subsurface_Weight=.6, Subsurface_Scale=.4, Sheen_Weight=.4); blob([('e', (i - .1, y, z0 + j), (s, s * .8, s * .92)) for i, j, s in ((-.95, -.35, .42), (-.35, .15, .62), (.45, .3, .8), (.95, -.25, .55), (.1, -.4, .6))], m, voxel=.07, smooth=5)
        cx, cy = RES / 2, at((None, (0, y, z0)))[1]; b = (int(cx - 54), int(cy - 54), int(cx + 54), int(cy + 54)); A = shoot(b)[b[1]:b[3], b[0]:b[2]]; save(A, 'Mascot-' + n); print('DONE', n, 'edge', round(float(max(A[0, :, 3].max(), A[-1, :, 3].max(), A[:, 0, 3].max(), A[:, -1, 3].max())), 2), flush=True)
sprites() if who == 'sprites' else [one(i) for i in ids]
