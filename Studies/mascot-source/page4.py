import json, base64, pathlib, subprocess
from concurrent.futures import ThreadPoolExecutor
H = pathlib.Path(__file__).parent; crop = H / 'crop'; web = H / 'web'; web.mkdir(exist_ok=True); moods = json.load(open(H / 'moods.json')); cards = json.load(open(H / 'cards.json')); [f.unlink() for f in web.glob('*')]
def enc(f): subprocess.run(['/opt/homebrew/bin/cwebp', '-quiet', '-q', '86', '-alpha_q', '90', str(f), '-o', str(web / (f.stem + '.webp'))], check=True)
[enc(f) for f in sorted(crop.glob('*.png'))]
img = {f.stem: base64.b64encode(f.read_bytes()).decode() for f in sorted(web.glob('*.webp'))}; art = json.load(open('/Users/beingpax/Downloads/Fence/Fence/Resources/Mascots/Mascots.json'))
data = [dict(id='Lumi', bg='#f3e6d2', bgd='#3a2f22'), dict(id='Sunflower', bg='#cfe6f6', bgd='#1d3646')]
speed = dict(resting=1.1, sad=1.0); ms = [dict(id=m['id'], label=m['label'], glow=m['glow'], p={**{k: m['p'][k] for k in ('bobAmp', 'bounce', 'glowS', 'droop', 'cross', 'tap')}, 'bobSpeed': speed.get(m['id'], 2)}, card=cards[m['id']]) for m in moods]
t = (H / 'page3.html').read_text()
a = t.index('  .art{position'); b = t.index('  .faces{display'); t = t[:a] + '  .nudge canvas,.faces canvas{position:absolute;pointer-events:none;z-index:2}\n  .nudge canvas:first-of-type,.faces canvas:first-of-type{z-index:-1}\n' + t[b:]
t = t.replace("  .faces button .art{z-index:2}\n", '').replace('  @media (prefers-reduced-motion:reduce){.art{animation:none}.art img,.halo{transition:none}}\n', '').replace('<title>Fence: Lumi</title>', '<title>Fence: Lumi and Sunflower</title>')
t = t.replace('.faces button{position:relative;height:140px','.faces button{position:relative;height:152px').replace('bottom:0;height:28px;line-height:28px','bottom:0;height:40px;padding-top:9px;line-height:28px')
t = t.replace('__JS__', (H / 'app4.js').read_text()).replace('__MOODS__', json.dumps(ms, ensure_ascii=False)).replace('__DATA__', json.dumps(data)).replace('__ART__', json.dumps(art)).replace('__IMG__', json.dumps(img))
o = pathlib.Path('/Users/beingpax/Downloads/Fence/Studies/lumi-ideas.html'); o.write_text(t); print(len(img), 'pictures', round(o.stat().st_size / 1e6, 1), 'MB')
