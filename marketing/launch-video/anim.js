const S = (inner, extra = '') =>
  `<svg viewBox="0 0 24 24" fill="none" stroke="#fff" stroke-width="1.8" stroke-linecap="round"` +
  ` stroke-linejoin="round" ${extra}>${inner}</svg>`;

const ICONS = {
  chat: S('<path d="M4 5h16v11H9l-5 4z"/>'),
  doc: S('<path d="M6 3h8l4 4v14H6z"/><path d="M14 3v4h4M9 12h6M9 16h6"/>'),
  timer: S('<circle cx="12" cy="13" r="7"/><path d="M12 13V9M10 3h4"/>'),
  music: S('<path d="M9 18V5l10-2v13"/><circle cx="6.5" cy="18" r="2.5"/><circle cx="16.5" cy="16" r="2.5"/>'),
  cloud: S('<path d="M7 18h10a4 4 0 0 0 0-8 6 6 0 0 0-11.5 1.5A3.5 3.5 0 0 0 7 18z"/>'),
  cpu: S('<rect x="7" y="7" width="10" height="10" rx="1.5"/><path d="M10 3v4M14 3v4M10 17v4M14 17v4M3 10h4M3 14h4M17 10h4M17 14h4"/>'),
  clip: S('<rect x="5" y="4" width="14" height="17" rx="2"/><rect x="9" y="2" width="6" height="4" rx="1"/>'),
  shield: S('<path d="M12 3l7 3v6c0 4.5-3 7.5-7 9-4-1.5-7-4.5-7-9V6z"/>'),
  eye: S('<path d="M2 12s4-7 10-7 10 7 10 7-4 7-10 7S2 12 2 12z"/><circle cx="12" cy="12" r="3"/>'),
  key: S('<circle cx="8" cy="12" r="4"/><path d="M12 12h9M18 12v3M21 12v3"/>'),
  bolt: S('<path d="M13 2L4 14h7l-1 8 9-12h-7z"/>'),
  rec: S('<circle cx="12" cy="12" r="8"/><circle cx="12" cy="12" r="4" fill="#ff5a5f" stroke="none"/>'),
  wifi: S('<path d="M2 9a15 15 0 0 1 20 0M5.5 12.5a10 10 0 0 1 13 0M9 16a5 5 0 0 1 6 0"/><circle cx="12" cy="19" r="1" fill="#fff"/>'),
  batt: S('<rect x="2" y="7" width="18" height="10" rx="2.5"/><rect x="4.5" y="9.5" width="11" height="5" rx="1" fill="#fff" stroke="none"/><path d="M22 10.5v3"/>'),
  cc: S('<rect x="3" y="5" width="18" height="6" rx="3"/><rect x="3" y="13" width="18" height="6" rx="3"/><circle cx="15" cy="8" r="1.6" fill="#fff"/><circle cx="9" cy="16" r="1.6" fill="#fff"/>'),
};

// Oldest first. The 7 oldest end up behind the notch.
const APPS = ['chat', 'doc', 'timer', 'music', 'cloud', 'cpu', 'clip', 'shield', 'eye', 'key', 'bolt', 'rec'];
const ADD_T = APPS.map((_, i) => 0.7 + i * 0.22);
const HIDDEN = 7;
const SYS_LEFT = 1130 - 44 * 3; // left edge of app area
const NOTCH_R = 750;
const ROW_X0 = 908;

const clamp = (v, a = 0, b = 1) => Math.min(b, Math.max(a, v));
const eo = (x) => 1 - Math.pow(1 - clamp(x), 3);
const eio = (x) => { x = clamp(x); return x < .5 ? 4 * x * x * x : 1 - Math.pow(-2 * x + 2, 3) / 2; };
const win = (t, a, b, f = .35) => clamp((t - a) / f) * clamp((b - t) / f);
const $ = (id) => document.getElementById(id);

const stage = $('stage');
const mk = (cls, html) => { const d = document.createElement('div'); d.className = cls; d.innerHTML = html; stage.appendChild(d); return d; };

['cc', 'wifi', 'batt'].forEach((k, i) => { const d = mk('ic', ICONS[k]); d.style.left = (SYS_LEFT + 44 * i) + 'px'; });
const barIcons = APPS.map((k) => mk('ic', ICONS[k]));
const rowIcons = APPS.slice(0, HIDDEN).map((k) => mk('ric', ICONS[k]));
const rowSlotX = (m) => ROW_X0 + 10 + 44 * m;

function render(t) {
  // Menu bar icons: each new one enters at the right and pushes the older ones left.
  barIcons.forEach((el, i) => {
    let slot = 0;
    for (let j = i + 1; j < APPS.length; j++) slot += eo((t - ADD_T[j]) / .25);
    const x = SYS_LEFT - 44 * (slot + 1);
    const pop = eo((t - ADD_T[i]) / .25);
    const vis = clamp((x - (NOTCH_R - 14)) / 14);
    el.style.left = x + 'px';
    el.style.opacity = pop * vis;
    el.style.transform = `scale(${0.4 + 0.6 * pop})`;
  });

  // Red ring around the notch.
  const ring = win(t, 3.4, 5.3, .3);
  $('ring').style.opacity = ring * (0.6 + 0.4 * Math.sin(t * 9));

  // Row slides out from under the menu bar.
  const rowIn = eio((t - 5.3) / .5);
  $('row').style.transform = `translateY(${-44 * (1 - rowIn)}px)`;
  $('more').style.opacity = rowIn;

  // Hidden icons fly from the notch into the row.
  rowIcons.forEach((el, m) => {
    const p = eio((t - (5.8 + m * 0.16)) / .55);
    const x0 = 618, y0 = 2, x1 = rowSlotX(m), y1 = 48;
    const x = x0 + (x1 - x0) * p;
    const y = y0 + (y1 - y0) * p - Math.sin(p * Math.PI) * -18;
    el.style.left = x + 'px';
    el.style.top = y + 'px';
    el.style.opacity = clamp(p * 3);
    el.style.transform = `scale(${0.5 + 0.5 * p})`;
    el.style.zIndex = p < 0.15 ? 5 : 12;
    el.style.background = '';
  });

  // Pointer clicks the timer and opens its popover.
  const timerX = rowSlotX(2);
  const pm = eio((t - 8.6) / .7);
  const ptr = $('ptr');
  ptr.style.opacity = win(t, 8.5, 10.6, .2);
  ptr.style.left = (760 + (timerX + 16 - 760) * pm) + 'px';
  ptr.style.top = (300 + (66 - 300) * pm) + 'px';
  const clicked = t > 9.35;
  if (clicked) rowIcons[2].style.background = 'rgba(255,255,255,.22)';
  const pop = clicked ? eo((t - 9.35) / .25) : 0;
  $('pop').style.opacity = pop;
  $('pop').style.transform = `translateY(${-8 * (1 - pop)}px)`;
  const secs = Math.max(0, 1499 - Math.floor(Math.max(0, t - 9.35) * 1));
  $('pop').querySelector('.t').textContent = `${Math.floor(secs / 60)}:${String(secs % 60).padStart(2, '0')}`;

  // Captions.
  $('c1').style.opacity = win(t, 0.3, 3.3);
  $('c2').style.opacity = win(t, 3.45, 5.3);
  $('c3').style.opacity = win(t, 5.5, 8.5);
  $('c4').style.opacity = win(t, 9.4, 10.9);
  ['c1', 'c2', 'c3', 'c4'].forEach((id) => {
    const o = +$(id).style.opacity;
    $(id).style.transform = `translateY(${12 * (1 - o)}px)`;
  });

  // Code card, then the end card.
  const code = win(t, 11.0, 14.6, .4);
  $('dim').style.opacity = clamp((t - 11.0) / .4);
  $('code').style.opacity = code;
  $('code').style.transform = `translateY(${16 * (1 - code)}px)`;
  const end = eo((t - 14.6) / .5);
  $('end').style.opacity = end;
  $('end').style.transform = `scale(${0.96 + 0.04 * end})`;
}
window.render = render;
render(0);
