"""blender -b -P pack.py -- DEST : crop each layer to what it shows, write JPEG XL and Mascots.json"""
import bpy, sys, os, json, subprocess, numpy as np
from concurrent.futures import ThreadPoolExecutor
H = os.path.dirname(os.path.abspath(__file__)); S, T, DEST = H + '/app/', H + '/crop/', sys.argv[sys.argv.index('--') + 1]; os.makedirs(T, exist_ok=True); os.makedirs(DEST, exist_ok=True)
MOODS = [m['id'] for m in json.load(open(H + '/moods.json'))]; SHUT = ('happy', 'cheer', 'proud', 'resting'); PART = dict(body='body', half='half', shut='shut', antenna='antenna', armL='leftArm', armR='rightArm', hands='hands'); JOINT = dict(bulb='light', antenna='antenna', armL='leftArm', armR='rightArm')
jobs = []
def crop(src, dst):
    i = bpy.data.images.load(S + src + '.png'); i.colorspace_settings.name = 'Non-Color'; w, h = i.size; A = np.empty(w * h * 4, np.float32); i.pixels.foreach_get(A); A = A.reshape(h, w, 4)[::-1]; bpy.data.images.remove(i); ys, xs = np.where(A[..., 3] > .004)
    if not len(ys): return None
    assert A[ys, xs, :3].mean() > .06, ('black', src)
    x0, x1, y0, y1 = max(0, xs.min() - 2), min(w, xs.max() + 3), max(0, ys.min() - 2), min(h, ys.max() + 3); C = A[y0:y1, x0:x1]; o = bpy.data.images.new('o', x1 - x0, y1 - y0, alpha=True); o.colorspace_settings.name = 'Non-Color'; o.alpha_mode = 'STRAIGHT'; o.pixels.foreach_set(C[::-1].astype(np.float32).ravel()); o.filepath_raw = T + dst + '.png'; o.file_format = 'PNG'; o.save(); bpy.data.images.remove(o); jobs.append(dst); u = w / 164; return [round(float(v), 2) for v in (x0 / u - 82, y0 / u - 94, (x1 - x0) / u, (y1 - y0) / u)]
out, miss = {}, []
for who in ('Lumi', 'Sunflower'):
    J = json.load(open(S + who.lower() + '.json')); g = crop('Sunflower-ground', 'Sunflower-ground') if who == 'Sunflower' else None
    for m in MOODS:
        n = f'{who}-{m}'; P = {}
        need = ['body'] + ([] if m in SHUT else ['half', 'shut']) + (['antenna'] if who == 'Lumi' else []) + (['armR'] if m in ('hello', 'happy') else []) + (['armL'] if who == 'Sunflower' and m == 'happy' else []) + (['hands'] if who == 'Lumi' and m != 'cheer' else [])
        for k in need:
            r = crop(f'{n}-{k}', f'{n}-{PART[k]}') if os.path.exists(f'{S}{n}-{k}.png') else None
            if r: P[PART[k]] = r
            else: miss.append(f'{n}-{k}')
        if g: P['ground'] = g
        out[n] = dict(parts=P, joints={JOINT[k]: v for k, v in J.get(m, {}).items()})
for s in ('star', 'question', 'z', 'steam'): subprocess.run(['cp', f'{S}Mascot-{s}.png', f'{T}Mascot-{s}.png'], check=True); jobs.append('Mascot-' + s)
def enc(n): subprocess.run(['cjxl', f'{T}{n}.png', f'{DEST}/{n}.jxl', '-d', '1.0', '-a', '1.0', '-e', '7', '--quiet'], check=True, env=dict(os.environ, PATH='/opt/homebrew/bin:' + os.environ['PATH']))
if not miss:
    [enc(n) for n in jobs]; f = open(DEST + '/Mascots.json', 'w'); f.write('{\n' + ',\n'.join(f'  {json.dumps(k)}: {json.dumps(v)}' for k, v in out.items()) + '\n}\n'); f.close()
print('OK' if not miss else 'MISSING', len(jobs), miss, flush=True)
