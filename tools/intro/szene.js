// Lumis Startfilm: gemalte Kulisse (Nacht oder Morgen) mit der echten 3D-Lumi aus Lumi.html.
// Läuft mit angehaltener Uhr: `bild(t)` zeichnet genau den Zeitpunkt t und liefert ein JPEG.
(() => {
'use strict';
const W = 1080, H = 2340, TAU = Math.PI * 2;
const tag = window.__tag === true;
// Vorstellung: Lumi bleibt ab HALT so viele Sekunden länger vor ihrem Schriftzug und spricht. `ablauf` ist die Zeit im
// kurzen Film; nur Sterne, Wolken, Staub und das Schweben laufen mit der echten Zeit weiter.
const HALT = 5.2, LAENGER = window.__laenger || 0;
const ablauf = t => t < HALT ? t : t < HALT + LAENGER ? HALT : t - LAENGER;
const F = tag ? {
  himmel: ['#7fa3a8', '#b9c9b4', '#ecdcae', '#f0d9a0'], berg: '#a9b999', fern: '#93aa8b', mitte: '#74967a', nah: '#527a62', wiese: '#e6d9a4', boden: '#3f6a53', vorn: '#2b4c3d',
  stamm: ['#7a5640', '#5c3e30'], stammLinie: '#a67c58', laub: ['#4f7a5f', '#6b9470', '#86a87c'], wand: ['#a8734c', '#8a5a3c'], dach: '#5f3f34', rahmen: '#4a2f26', ring: '#e2b27c',
  fenster: ['#fff1c9', '#f6cf8b', '#eab874'], gold: '#7a4a1e', glanz: 'rgba(255,246,214,', funke: '255,236,170', schluss: [250, 226, 176], leuchten: 'rgba(255,238,190,'
} : {
  himmel: ['#0f1830', '#1b2746', '#2e3c62', '#4a5880'], berg: '#4d5a80', fern: '#56648c', mitte: '#3f557a', nah: '#2c4766', wiese: '#a9b8d4', boden: '#203a55', vorn: '#121d33',
  stamm: ['#2b3853', '#1c2740'], stammLinie: '#4c5f85', laub: ['#22405a', '#2d5068', '#3a6076'], wand: ['#46537a', '#333f61'], dach: '#1b2540', rahmen: '#121a30', ring: '#7183ab',
  fenster: ['#ffeab0', '#f8c667', '#e99a3f'], gold: '#f5c451', glanz: 'rgba(255,214,130,', funke: '255,214,128', schluss: [246, 196, 112], leuchten: 'rgba(255,196,100,'
};

const c = document.createElement('canvas'); c.width = W; c.height = H;
const g = c.getContext('2d', { alpha: false });
let samen = 7;
const zufall = () => { samen = (samen * 16807) % 2147483647; return samen / 2147483647; };
const mix = (a, b, k) => a + (b - a) * k;
const klemme = (v, a = 0, b = 1) => Math.max(a, Math.min(b, v));
const weich = (t, a, b) => { const k = klemme((t - a) / (b - a)); return k * k * (3 - 2 * k); };
const ebene = (w, h, male) => { const e = document.createElement('canvas'); e.width = w; e.height = h; const x = e.getContext('2d'); male(x); return e; };

function koernung(x, w, h, n, farbe) {
  x.save(); x.globalCompositeOperation = 'source-atop'; x.fillStyle = farbe;
  for (let i = 0; i < n; i++) { const r = .6 + zufall() * 1.3; x.beginPath(); x.arc(zufall() * w, zufall() * h, r, 0, TAU); x.fill(); }
  x.restore();
}
function tanne(x, mx, fuss, hoehe, breite) {
  const stufen = 4 + Math.floor(zufall() * 2);
  x.beginPath(); x.moveTo(mx, fuss - hoehe);
  for (let i = 1; i <= stufen; i++) { const y = fuss - hoehe + hoehe * i / stufen, b = breite * (.25 + .75 * i / stufen); x.lineTo(mx + b, y); x.lineTo(mx + b * .55, y - hoehe * .035); }
  x.lineTo(mx, fuss);
  for (let i = stufen; i >= 1; i--) { const y = fuss - hoehe + hoehe * i / stufen, b = breite * (.25 + .75 * i / stufen); x.lineTo(mx - b * .55, y - hoehe * .035); x.lineTo(mx - b, y); }
  x.closePath(); x.fill();
}
const BREIT = 2700;
function wald(farbe, grund, hoehe, schritt, welle, verlauf) {
  return ebene(BREIT, 1500, x => {
    x.fillStyle = farbe;
    for (let mx = -40; mx < BREIT + 60; mx += schritt * (.55 + zufall() * .8)) {
      const hh = hoehe * (.6 + zufall() * .6); tanne(x, mx, grund + welle * Math.sin(mx / 330) + 12, hh, hh * .2);
    }
    x.beginPath(); x.moveTo(0, 1500);
    for (let mx = 0; mx <= BREIT; mx += 20) x.lineTo(mx, grund + welle * Math.sin(mx / 330));
    x.lineTo(BREIT, 1500); x.fill();
    const v = x.createLinearGradient(0, grund - hoehe, 0, grund + 500); v.addColorStop(0, 'rgba(0,0,0,0)'); v.addColorStop(1, verlauf);
    x.globalCompositeOperation = 'source-atop'; x.fillStyle = v; x.fillRect(0, 0, BREIT, 1500);
    koernung(x, BREIT, 1500, 900, 'rgba(255,255,255,.10)');
  });
}
const himmel = ebene(W, H, x => {
  const v = x.createLinearGradient(0, 0, 0, H * .72); F.himmel.forEach((f, i) => v.addColorStop(i / 3, f)); x.fillStyle = v; x.fillRect(0, 0, W, H);
  koernung(x, W, H, 700, 'rgba(255,255,255,.07)');
});
const berge = ebene(BREIT, 900, x => {
  x.fillStyle = F.berg; x.beginPath(); x.moveTo(0, 900);
  for (let mx = 0; mx <= BREIT; mx += 15) x.lineTo(mx, 260 + 90 * Math.sin(mx / 260 + 1) + 40 * Math.sin(mx / 110)); x.lineTo(BREIT, 900); x.fill();
  koernung(x, BREIT, 900, 400, 'rgba(255,255,255,.10)');
});
const waldFern = wald(F.fern, 420, 330, 62, 26, 'rgba(10,20,40,.10)');
const waldMitte = wald(F.mitte, 520, 400, 92, 34, 'rgba(10,20,40,.16)');
const waldNah = wald(F.nah, 620, 520, 150, 40, 'rgba(10,20,40,.22)');
const wiese = ebene(BREIT + 600, 900, x => {
  const linie = v => { x.beginPath(); x.moveTo(0, 900); for (let mx = 0; mx <= BREIT + 600; mx += 20) x.lineTo(mx, v + 60 * Math.sin(mx / 520 + .6)); x.lineTo(BREIT + 600, 900); x.fill(); };
  x.fillStyle = F.wiese; linie(120); x.fillStyle = F.boden; linie(152);
  koernung(x, BREIT + 600, 900, 1400, 'rgba(255,255,255,.10)');
});
const sterne = Array.from({ length: 95 }, () => ({ x: zufall() * W, y: zufall() * H * .52, r: 1 + zufall() * 2.4, p: zufall() * TAU, v: .6 + zufall() * 1.1 }));
const wolkenBilder = [0, 1, 2].map(() => ebene(620, 220, x => {
  x.fillStyle = tag ? 'rgba(250,246,228,.85)' : 'rgba(96,112,152,.42)';
  x.beginPath(); x.moveTo(40, 190); x.arc(110, 140, 52, Math.PI * .6, Math.PI * 1.7); x.arc(230 + zufall() * 40, 100, 78, Math.PI * 1.1, Math.PI * 1.9); x.arc(400, 120, 62, Math.PI * 1.25, Math.PI * 1.95); x.arc(520, 150, 42, Math.PI * 1.4, Math.PI * .4); x.closePath(); x.fill();
  koernung(x, 620, 220, 60, 'rgba(255,255,255,.25)');
}));
const wolken = [[120, 700, .8, 0, 9], [760, 380, .62, 1, 6], [420, 980, 1, 2, 14], [-260, 330, .7, 1, 7]];

// Die große Eiche mit Lumis Baumhaus; Fenstermitte bei (FX, FY)
const EB = 1500, EH = 2700, FX = 720, FY = 1120, FR = 150;
const eiche = ebene(EB, EH, x => {
  const laub = (mx, my, r, f) => { x.fillStyle = f; x.beginPath(); for (let i = 0; i < 9; i++) { const w = i / 9 * TAU; x.moveTo(mx, my); x.arc(mx + Math.cos(w) * r * .62, my + Math.sin(w) * r * .45, r * (.42 + .1 * Math.sin(i * 2.3)), 0, TAU); } x.fill();
    x.beginPath(); x.ellipse(mx, my, r * .7, r * .52, 0, 0, TAU); x.fill();
    // Einzelne Blätter, damit die Krone nicht wie eine Wolke wirkt
    for (let i = 0; i < r / 5; i++) { const w = zufall() * TAU, d = Math.sqrt(zufall()) * .92, bx = mx + Math.cos(w) * r * d, by = my + Math.sin(w) * r * .74 * d; x.save(); x.translate(bx, by); x.rotate(zufall() * TAU); x.fillStyle = zufall() > .5 ? 'rgba(255,255,255,.07)' : 'rgba(0,10,30,.10)'; x.beginPath(); x.moveTo(0, -24); x.quadraticCurveTo(15, 0, 0, 24); x.quadraticCurveTo(-15, 0, 0, -24); x.fill(); x.restore(); }
    x.beginPath(); };
  laub(720, 420, 560, F.laub[0]); laub(400, 640, 330, F.laub[0]); laub(1130, 620, 340, F.laub[0]);
  // Stamm und Äste
  const v = x.createLinearGradient(430, 0, 1010, 0); v.addColorStop(0, F.stamm[0]); v.addColorStop(1, F.stamm[1]); x.fillStyle = v;
  x.beginPath(); x.moveTo(380, EH); x.bezierCurveTo(520, 2200, 470, 1700, 480, 1250); x.bezierCurveTo(470, 980, 330, 800, 170, 700); x.lineTo(210, 650); x.bezierCurveTo(400, 720, 520, 800, 580, 900);
  x.bezierCurveTo(600, 740, 610, 560, 560, 380); x.lineTo(650, 370); x.bezierCurveTo(720, 560, 740, 640, 760, 760); x.bezierCurveTo(800, 640, 850, 520, 960, 400); x.lineTo(1030, 450);
  x.bezierCurveTo(930, 600, 890, 760, 880, 900); x.bezierCurveTo(960, 820, 1080, 760, 1230, 740); x.lineTo(1250, 800); x.bezierCurveTo(1080, 860, 970, 1000, 960, 1250); x.bezierCurveTo(970, 1700, 930, 2200, 1080, EH); x.fill();
  x.strokeStyle = F.stammLinie; x.lineWidth = 5; x.lineCap = 'round'; x.globalAlpha = .55;
  for (const [a, b] of [[530, 30], [590, -20], [850, 24], [905, -14]]) { x.beginPath(); x.moveTo(a, 1500); x.bezierCurveTo(a + b, 1750, a - b, 2050, a + b * 1.5, 2500); x.stroke(); }
  x.globalAlpha = 1;
  // Haus: Bretterwand, Dach, Balken
  const wa = x.createLinearGradient(0, 820, 0, 1420); wa.addColorStop(0, F.wand[0]); wa.addColorStop(1, F.wand[1]); x.fillStyle = wa;
  x.beginPath(); x.roundRect(430, 830, 580, 580, 46); x.fill();
  x.strokeStyle = 'rgba(0,0,0,.16)'; x.lineWidth = 4; for (let i = 1; i < 7; i++) { x.beginPath(); x.moveTo(430 + i * 83, 850); x.lineTo(430 + i * 83 + 6 * Math.sin(i), 1400); x.stroke(); }
  x.fillStyle = F.dach; x.beginPath(); x.moveTo(350, 880); x.quadraticCurveTo(560, 790, 720, 610); x.quadraticCurveTo(880, 790, 1090, 880); x.quadraticCurveTo(900, 868, 720, 868); x.quadraticCurveTo(540, 868, 350, 880); x.fill();
  x.fillStyle = F.stamm[1]; x.beginPath(); x.roundRect(370, 1400, 700, 44, 22); x.fill();
  x.strokeStyle = F.stamm[1]; x.lineWidth = 26; for (const [a, b] of [[450, 560], [990, 880]]) { x.beginPath(); x.moveTo(a, 1430); x.lineTo(b, 1620); x.stroke(); }
  // Rahmen des runden Fensters
  x.fillStyle = F.rahmen; x.beginPath(); x.arc(FX, FY, FR + 34, 0, TAU); x.fill(); x.fillStyle = F.ring; x.beginPath(); x.arc(FX, FY, FR + 24, 0, TAU); x.fill(); x.fillStyle = F.rahmen; x.beginPath(); x.arc(FX, FY, FR + 6, 0, TAU); x.fill();
  laub(400, 500, 250, F.laub[1]); laub(1040, 480, 270, F.laub[1]); laub(720, 300, 330, F.laub[1]); laub(300, 800, 210, F.laub[1]); laub(1220, 800, 240, F.laub[1]); laub(330, 700, 140, F.laub[2]); laub(1130, 690, 150, F.laub[2]); laub(610, 230, 190, F.laub[2]); laub(1010, 390, 150, F.laub[2]); 
  koernung(x, EB, EH, 1300, 'rgba(255,255,255,.12)');
});
const blaetter = ebene(W, 520, x => {
  const blatt = (mx, my, w, l, f) => { x.save(); x.translate(mx, my); x.rotate(w); x.fillStyle = f; x.beginPath(); x.moveTo(0, 0); x.quadraticCurveTo(l * .26, -l * .5, 0, -l); x.quadraticCurveTo(-l * .26, -l * .5, 0, 0); x.fill(); x.restore(); };
  for (const [mx, r] of [[60, 1], [1010, -1], [-10, 1], [1090, -1]]) for (let i = 0; i < 6; i++) blatt(mx + zufall() * 90 * r, 540, r * (-.7 + i * .33), 230 + zufall() * 200, i % 2 ? F.vorn : F.boden);
});

// ---- Lumi ----
const lumi = document.getElementById('owl');
const KEYS = [ // t, x, y, Größe, Neigung
  [.9, 742, 520, .035, .10], [1.7, 420, 640, .075, .16], [2.5, 330, 860, .16, -.05], [3.2, 700, 960, .34, -.14], [3.9, 590, 1010, .80, -.04], [4.4, 540, 1000, 1.0, 0], [6.15, 540, 990, 1.0, 0],
  [6.75, 470, 1050, .82, .08], [7.35, 560, 1010, .40, .10], [7.95, 540, 1010, .13, 0], [8.3, 540, 1008, .06, 0]
];
function bahn(t) {
  let i = 0; while (i < KEYS.length - 2 && t > KEYS[i + 1][0]) i++;
  const p0 = KEYS[Math.max(0, i - 1)], p1 = KEYS[i], p2 = KEYS[i + 1], p3 = KEYS[Math.min(KEYS.length - 1, i + 2)];
  const d = p2[0] - p1[0], k = klemme((t - p1[0]) / d);
  return [1, 2, 3, 4].map(n => { // Hermite mit zeitgerechten Tangenten
    const f = n === 3 ? Math.log : v => v, z = n === 3 ? Math.exp : v => v;
    const m1 = (f(p2[n]) - f(p0[n])) / Math.max(.001, p2[0] - p0[0]) * d, m2 = (f(p3[n]) - f(p1[n])) / Math.max(.001, p3[0] - p1[0]) * d;
    const k2 = k * k, k3 = k2 * k; return z((2 * k3 - 3 * k2 + 1) * f(p1[n]) + (k3 - 2 * k2 + k) * (p1 === p0 ? 0 : m1) + (-2 * k3 + 3 * k2) * f(p2[n]) + (k3 - k2) * (p3 === p2 ? 0 : m2));
  });
}
// Goldener Staub hinter der Laterne
const staub = [];
for (let t = 1.1; t < 8 + LAENGER; t += .022) { const a = ablauf(t); if (a > 4.3 && a < 6.2 && zufall() > .22) continue; const [x, y, s] = bahn(a); staub.push({ t, x: x + (zufall() - .5) * 200 * s, y: y + 90 * s + (zufall() - .5) * 120 * s, r: (2.6 + zufall() * 4.6) * (.6 + s * .8), dx: (zufall() - .5) * 26, d: 1.1 + zufall() * 1.1 }); }

function schein(x, y, r, a) { const v = g.createRadialGradient(x, y, 0, x, y, r); v.addColorStop(0, F.leuchten + a + ')'); v.addColorStop(.45, F.leuchten + a * .32 + ')'); v.addColorStop(1, F.leuchten + '0)'); g.fillStyle = v; g.fillRect(x - r, y - r, 2 * r, 2 * r); }

window.bild = (echt, anker) => {
  const t = ablauf(echt);
  // Kamera: ruhig nach unten, dann hinüber zur Eiche und ins Fenster hinein
  const senken = weich(t, 0, 4.2), schwenk = weich(t, 5.7, 7.5), zoom = 1 + 11 * Math.pow(weich(t, 7.35, 9.1), 2.2);
  g.setTransform(1, 0, 0, 1, 0, 0); g.globalAlpha = 1; g.drawImage(himmel, 0, 0);
  const hinab = (1 - senken) * 260;
  g.save(); g.translate(540, 1010); g.scale(zoom, zoom); g.translate(-540, -1010);
  if (!tag) for (const s of sterne) { g.globalAlpha = .35 + .55 * (.5 + .5 * Math.sin(echt * s.v * 1.7 + s.p)); g.fillStyle = '#f4ecd2'; g.beginPath(); g.arc(s.x - schwenk * 30, s.y + hinab * .12, s.r, 0, TAU); g.fill(); }
  g.globalAlpha = 1;
  const mx = 760 - schwenk * 60, my = 470 + hinab * .16;
  schein(mx, my, 420, tag ? .75 : .30);
  if (tag) { g.fillStyle = '#fbe6b0'; g.beginPath(); g.arc(mx, my, 104, 0, TAU); g.fill(); }
  else { g.fillStyle = '#f6e7b8'; g.beginPath(); g.arc(mx, my, 92, .22 * Math.PI, 1.42 * Math.PI); g.arc(mx + 36, my - 26, 88, 1.33 * Math.PI, .31 * Math.PI, true); g.fill(); }
  wolken.forEach(([x, y, s, b, v]) => { g.globalAlpha = tag ? .9 : 1; g.drawImage(wolkenBilder[b], x + echt * v - schwenk * 110, y + hinab * .3, 620 * s, 220 * s); }); g.globalAlpha = 1;
  g.drawImage(berge, -200 - schwenk * 160, 1180 + hinab * .4);
  g.drawImage(waldFern, -260 - schwenk * 260, 1080 + hinab * .55);
  g.drawImage(waldMitte, -300 - schwenk * 420, 1190 + hinab * .8);
  g.drawImage(waldNah, -340 - schwenk * 640, 1330 + hinab * 1.1);
  g.drawImage(wiese, -200 - schwenk * 900, 1830 + hinab * 1.3);
  const ox = 540 - FX * .9 + (1 - schwenk) * 1250, oy = 1010 - FY * .9;
  if (schwenk > 0) {
    g.save(); g.translate(ox, oy); g.scale(.9, .9);
    schein(FX, FY, 620, .42 + .04 * Math.sin(echt * 2)); g.drawImage(eiche, 0, 0);
    const v = g.createRadialGradient(FX, FY + 20, 10, FX, FY, FR); F.fenster.forEach((f, i) => v.addColorStop(i / 2, f)); g.fillStyle = v; g.beginPath(); g.arc(FX, FY, FR, 0, TAU); g.fill();
    schein(FX, FY, 330, .34); g.restore();
  }
  g.restore();
  g.drawImage(blaetter, 0, 1860 + hinab * 1.8 + schwenk * 520);

  // Staub, Lumi, Schriftzug
  for (const p of staub) { const k = (echt - p.t) / p.d; if (k < 0 || k > 1) continue; g.fillStyle = `rgba(${F.funke},${(.95 * Math.sin(Math.PI * Math.min(1, k * 1.3 + .12)) * (1 - k * .55)).toFixed(3)})`; g.beginPath(); g.arc(p.x + p.dx * k, p.y + 70 * k, p.r * (1 - .4 * k), 0, TAU); g.fill(); }
  const schrift = weich(t, 4.0, 5.0) * (1 - weich(t, 5.85, 6.45));
  if (schrift > 0) {
    if (!tag) schein(540, 1590, 560, .13 * schrift); else { g.globalAlpha = schrift; schein(540, 1590, 620, .8); }
    g.font = '600 300px FrauncesIntro'; g.textBaseline = 'alphabetic'; const wort = 'Lumi', breiten = [...wort].map((_, i) => g.measureText(wort.slice(0, i)).width), ges = g.measureText(wort).width;
    [...wort].forEach((z, i) => { const k = weich(t, 4.0 + i * .13, 4.75 + i * .13); g.globalAlpha = k * (1 - weich(t, 5.85, 6.45)); g.shadowColor = tag ? 'rgba(255,244,210,.9)' : 'rgba(10,16,38,.55)'; g.shadowBlur = 34; g.fillStyle = F.gold; g.fillText(z, 540 - ges / 2 + breiten[i], 1690 + (1 - k) * 46); g.shadowBlur = 0; });
    g.globalAlpha = 1;
  }
  if (t >= .9 && t < 8.3) {
    const [x, y, s, w] = bahn(t), da = weich(t, .9, 1.3) * (1 - weich(t, 8.0, 8.28)), yy = y + 14 * s * Math.sin(echt * 2.4);
    if (!tag) schein(x, y + 70 * s, 620 * s + 40, .34 * da);
    g.save(); g.globalAlpha = da; g.translate(x, yy); g.rotate(w); const f = s * 1.0; g.scale(f, f); g.imageSmoothingQuality = 'high'; g.drawImage(lumi, -anker[0], -anker[1], anker[2], anker[3]); g.restore();
  }
  // Warmes Licht füllt das Bild, Anfang aus dem Startblau der App
  const licht = weich(t, 8.25, 9.0); if (licht > 0) { g.fillStyle = `rgba(${F.schluss.join(',')},${licht})`; g.fillRect(0, 0, W, H); }
  const auf = 1 - weich(t, 0, 1.0); if (auf > 0) { g.fillStyle = `rgba(25,36,54,${auf})`; g.fillRect(0, 0, W, H); }
  return c.toDataURL('image/jpeg', .94);
};
})();
