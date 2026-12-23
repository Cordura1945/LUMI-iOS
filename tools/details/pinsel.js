// Gemeinsame Malwerkzeuge: flächig, weich, mit Papierkörnung, wie die Kulissen.
window.bilder = {};
const TAU = Math.PI * 2;
let samen = 11;
const zufall = () => { samen = (samen * 16807) % 2147483647; return samen / 2147483647; };
function bild(name, w, h, male, korn = true) {
  const c = document.createElement('canvas'); c.width = w; c.height = h; const g = c.getContext('2d');
  samen = [...name].reduce((s, z) => (s * 31 + z.charCodeAt(0)) % 2147483000, 7) + 1;
  g.lineCap = g.lineJoin = 'round'; male(g, w, h);
  if (korn) { g.save(); g.globalCompositeOperation = 'source-atop'; for (let i = 0; i < w * h / 420; i++) { g.fillStyle = zufall() > .5 ? 'rgba(255,255,255,.13)' : 'rgba(60,30,20,.08)'; g.beginPath(); g.arc(zufall() * w, zufall() * h, .5 + zufall() * 1.1, 0, TAU); g.fill(); } g.restore(); }
  window.bilder[name] = c;
}
const verlauf = (g, x0, y0, x1, y1, ...f) => { const v = g.createLinearGradient(x0, y0, x1, y1); f.forEach((c, i) => v.addColorStop(i / (f.length - 1), c)); return v; };
const kugelfarbe = (g, x, y, r, hell, mittel, dunkel) => { const v = g.createRadialGradient(x - r * .35, y - r * .4, r * .1, x, y, r * 1.05); v.addColorStop(0, hell); v.addColorStop(.45, mittel); v.addColorStop(1, dunkel); return v; };
const kreis = (g, x, y, r, f) => { g.fillStyle = f; g.beginPath(); g.arc(x, y, r, 0, TAU); g.fill(); };
const oval = (g, x, y, a, b, f, w = 0) => { g.fillStyle = f; g.beginPath(); g.ellipse(x, y, a, b, w, 0, TAU); g.fill(); };
const flaeche = (g, f, zug) => { g.fillStyle = f; g.beginPath(); zug(g); g.closePath(); g.fill(); };
const strich = (g, f, b, zug) => { g.strokeStyle = f; g.lineWidth = b; g.beginPath(); zug(g); g.stroke(); };
const kasten = (g, x, y, w, h, r, f) => { g.fillStyle = f; g.beginPath(); g.roundRect(x, y, w, h, r); g.fill(); };
const schatten = (g, x, y, a, b, k = .28) => { const v = g.createRadialGradient(0, 0, 0, 0, 0, 1); v.addColorStop(0, `rgba(30,14,10,${k})`); v.addColorStop(1, 'rgba(30,14,10,0)'); g.save(); g.translate(x, y); g.scale(a, b); g.fillStyle = v; g.fillRect(-1, -1, 2, 2); g.restore(); };
const leuchten = (g, x, y, r, f, k = 1) => { const v = g.createRadialGradient(x, y, 0, x, y, r); v.addColorStop(0, `rgba(${f},${k})`); v.addColorStop(.35, `rgba(${f},${k * .4})`); v.addColorStop(1, `rgba(${f},0)`); g.fillStyle = v; g.fillRect(x - r, y - r, 2 * r, 2 * r); };
const stern = (g, x, y, r, f, w = -Math.PI / 2, innen = .48, n = 5) => { g.fillStyle = f; g.beginPath(); for (let i = 0; i < 2 * n; i++) { const a = w + i * Math.PI / n, q = i % 2 ? r * innen : r; g[i ? 'lineTo' : 'moveTo'](x + Math.cos(a) * q, y + Math.sin(a) * q); } g.closePath(); g.lineJoin = 'round'; g.strokeStyle = f; g.lineWidth = r * .22; g.stroke(); g.fill(); };
// Freundliches Tiergesicht: Augen, Glanz, Wangen
const augen = (g, x, y, d, r, zu = false) => { for (const s of [-1, 1]) { if (zu) strich(g, '#3a261e', r * .55, h => h.arc(x + s * d, y - r * .2, r * 1.1, .15 * Math.PI, .85 * Math.PI)); else { kreis(g, x + s * d, y, r, '#2f201a'); kreis(g, x + s * d + r * .3, y - r * .35, r * .36, '#fff'); } } };
const wangen = (g, x, y, d, r, f = 'rgba(232,132,110,.42)') => { for (const s of [-1, 1]) oval(g, x + s * d, y, r, r * .7, f); };
