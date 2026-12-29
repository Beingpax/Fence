const MOODS = __MOODS__, CAST = __DATA__, ART = __ART__, IMG = __IMG__;
const $ = (q, r = document) => r.querySelector(q), byId = Object.fromEntries(MOODS.map(m => [m.id, m])), fixed = /t=([\d.]+)/.exec(location.hash), still = matchMedia('(prefers-reduced-motion:reduce)').matches;
const pics = {}; for (const k in IMG) { const i = new Image(); i.src = URL.createObjectURL(new Blob([Uint8Array.from(atob(IMG[k]), c => c.charCodeAt(0))], { type: 'image/webp' })); pics[k] = i; }
const B = { x: -82, y: -94, w: 164, h: 146 }, EDGE = 38, sin = Math.sin, fr = v => v - Math.trunc(v), clamp = (v, a, b) => Math.min(b, Math.max(a, v)); let mood = 'idle';
/* The same idle as the app's MascotPictureRig */
function blink(t) { const b = 3.6, d = .14, i = Math.floor(t / b), n = Math.abs(fr(sin(i * 12.9898 + 1.7) * 43758.5453)), l = t - i * b - n * 2.4; let a = 0; if (l >= 0 && l <= d) a = sin(l / d * Math.PI); if (n > .66) { const s = l - d * 1.9; if (s >= 0 && s <= d) a = Math.max(a, sin(s / d * Math.PI)); } return a; }
function twitch(t) { const b = 4.7, i = Math.floor(t / b), n = Math.abs(fr(sin(i * 3.77 + 1.7) * 9187.1)), l = t - i * b - n * 3; return l > 0 && l < .25 && n > .35 ? sin(l / .25 * Math.PI) : 0; }
const MARK = { happy: 'star', cheer: 'star', proud: 'star', curious: 'question', thinking: 'question', resting: 'z', annoyed: 'steam' };
function draw(c, who, id, t, k, layer) {
  const p = byId[id].p, art = ART[who + '-' + id], lumi = who === 'Lumi', J = art.joints; c.setTransform(k, 0, 0, k, -B.x * k, -B.y * k);
  const put = part => { const r = art.parts[part]; if (r) c.drawImage(pics[part === 'ground' ? who + '-ground' : `${who}-${id}-${part}`], ...r); };
  const about = (q, a, f) => { c.save(); if (q) { c.translate(...q); c.rotate(a); c.translate(-q[0], -q[1]); } f(); c.restore(); };
  if (layer === 'hands') { if (art.parts.hands) for (const s of [-1, 1]) { c.save(); c.beginPath(); c.rect(s < 0 ? B.x : 0, B.y, 82, B.h); c.clip(); c.shadowColor = 'rgba(0,0,0,.22)'; c.shadowBlur = 3.2 * k; c.shadowOffsetY = 1.2 * k; c.translate(0, sin(t * 2 + s) * .8 - p.tap * Math.max(0, sin(t * 12 + (s > 0 ? 0 : 1.8))) * 3); put('hands'); c.restore(); } return; }
  const bob = sin(t * p.bobSpeed) * p.bobAmp * .5 - Math.abs(sin(t * 4.4)) * 3 * p.bounce, br = sin(t * 2) * .012, sway = lumi ? sin(t * .55) * .02 : sin(t * .9) * .026 + sin(t * .53) * .014, wave = sin(t * 7) * .09 - .08, ant = sin(t * 1.8) * .12 * (1 - clamp(p.droop, 0, 1) * .6) + twitch(t) * .25, m = MARK[id], behind = m === 'star' || m === 'steam', C = lumi ? [53, -57] : [56, -66];
  const figure = f => { c.save(); c.translate(0, bob); about([0, 44], sway, () => { c.translate(0, 44); c.scale(1 + br, 1 - br); c.translate(0, -44); f(); }); c.restore(); };
  const stamp = (x, y, s, o = 1) => { if (s < .02 || o < .01) return; c.globalAlpha = o; c.drawImage(pics['Mascot-' + m], x - 18 * s, y - 18 * s, 36 * s, 36 * s); c.globalAlpha = 1; };
  const marks = () => { if (!m) return; c.save(); c.translate(0, bob);
    if (m === 'star') for (let i = 0; i < 5; i++) { const a = i / 5 * 2 * Math.PI + t * .5; stamp(Math.cos(a) * 68, (lumi ? -36 : -38) + sin(a) * 46, .5 + .14 * sin(t * 3 + i * 1.7)); }
    if (m === 'question') stamp(C[0] * (id === 'curious' ? -1 : 1), C[1] + sin(t * 2.2) * 2, .9);
    if (m === 'z') for (let i = 0; i < 3; i++) { const f = fr(t * .35 + i / 3); stamp(C[0] - 14 + f * 26, C[1] + 16 - f * 42, .25 + f * .3, sin(f * Math.PI)); }
    if (m === 'steam') for (const s of [-1, 1]) { c.save(); c.scale(s, 1); for (let i = 0; i < 2; i++) { const f = fr(t * .8 + i * .5 + (s > 0 ? .25 : 0)); stamp(C[0] - 13 + f * 10, C[1] + 15 - f * 21, .35 + f * .4, (1 - f) * .95); } c.restore(); }
    c.restore(); };
  const light = () => { const [x, y] = J.light, r = lumi ? 26 : 58, a = Math.round(clamp(p.glowS * (p.cross ? .75 + .25 * sin(t * 7) : .9 + .1 * sin(t * 2.4)), 0, 1.4) * (lumi ? .55 : .4) * 255).toString(16).padStart(2, '0'), g = c.createRadialGradient(x, y, 2, x, y, r); g.addColorStop(0, byId[id].glow + a); g.addColorStop(1, byId[id].glow + '00'); c.fillStyle = g; c.fillRect(x - r, y - r, 2 * r, 2 * r); };
  figure(() => about(J.antenna, ant, light)); if (behind) marks();
  figure(() => { put('body'); const b = blink(t); if (b > .2 && art.parts.half) put(b > .75 ? 'shut' : 'half'); about(J.antenna, ant, () => put('antenna')); about(J.leftArm, -wave, () => put('leftArm')); about(J.rightArm, wave, () => put('rightArm')); }); put('ground'); if (!behind) marks();
}
const acts = [];
function stage(host, who, k, id) { const d = Math.max(2, devicePixelRatio), mk = l => { const c = document.createElement('canvas'); c.width = B.w * k * d; c.height = (l === 'body' ? EDGE - B.y : B.h) * k * d; Object.assign(c.style, { width: c.width / d + 'px', height: c.height / d + 'px', left: `calc(50% - ${B.w * k / 2}px)`, top: -(EDGE - B.y) * k + 'px' }); host.append(c); acts.push({ c: c.getContext('2d'), l, who, k: k * d, id }); }; mk('body'); mk('hands'); }
CAST.forEach(ch => {
  const s = document.createElement('section'); s.style.setProperty('--bg', ch.bg); s.style.setProperty('--bgd', ch.bgd); s.innerHTML = `<h2>${ch.id}</h2><div class="row"><div class="scene"><div class="nudge"><b></b><span></span></div></div><div class="faces"></div></div>`; $('main').append(s); stage($('.nudge', s), ch.id, 2);
  MOODS.forEach(m => { const b = document.createElement('button'); b.type = 'button'; b.dataset.m = m.id; b.onclick = () => setMood(m.id); b.innerHTML = '<i></i><span></span>'; $('span', b).textContent = m.label; $('.faces', s).append(b); stage($('i', b), ch.id, .8, m.id); });
});
function setMood(id) { mood = id; document.querySelectorAll('[data-m]').forEach(b => b.setAttribute('aria-pressed', b.dataset.m === id)); document.querySelectorAll('.nudge').forEach(n => { $('b', n).textContent = byId[id].card[0]; $('span', n).textContent = byId[id].card[1]; }); if (fixed || still) paint(); }
function paint(now = 700) { const t = fixed ? +fixed[1] : still ? .7 : now / 1000; for (const a of acts) { a.c.setTransform(1, 0, 0, 1, 0, 0); a.c.clearRect(0, 0, a.c.canvas.width, a.c.canvas.height); draw(a.c, a.who, a.id || mood, t, a.k, a.l); } }
addEventListener('keydown', e => { if (e.metaKey || e.ctrlKey || e.altKey) return; const d = { ArrowRight: 1, ArrowLeft: -1 }[e.key]; if (d) { e.preventDefault(); setMood(MOODS[(MOODS.findIndex(m => m.id === mood) + d + MOODS.length) % MOODS.length].id); } });
let last = 0; function loop(now) { requestAnimationFrame(loop); if (now - last < 30) return; last = now; paint(now); }
const open = /m=(\w+)/.exec(location.hash); setMood(open ? open[1] : 'idle'); if (fixed || still) Object.values(pics).forEach(i => i.complete ? 0 : i.addEventListener('load', () => paint())), paint(); else requestAnimationFrame(loop);
