const $ = id => document.getElementById(id);
const still = matchMedia('(prefers-reduced-motion: reduce)');
const clamp = (v, a = 0, b = 1) => Math.max(a, Math.min(b, v));
const mix = (a, b, t) => a + (b - a) * t;
const ease = (p, a, b) => { const t = clamp((p - a) / (b - a)); return t * t * (3 - 2 * t); };

/* ---------- The film: a ribbon of windows flattens into the strip on a Mac ---------- */

const SCREEN = 1200, GAP = 12, RADIUS = 1050;
const film = $('film'), hero = $('hero'), world = $('world'), ribbon = $('ribbon'), desk = $('desk'), mac = $('mac'), haze = $('haze');
const veils = [...document.querySelectorAll('.veil')];
const captions = [...document.querySelectorAll('.cap')];
const panes = WINDOWS.map(w => {
  const el = document.createElement('div');
  el.className = 'win ' + w.cls;
  el.innerHTML = w.html;
  const width = w.f * (SCREEN - GAP) - GAP;
  el.style.width = width + 'px';
  el.style.marginLeft = -width / 2 + 'px';
  ribbon.append(el);
  return {...w, el, width};
});
const index = cls => panes.findIndex(p => p.cls === cls);

// Left edge of every window, with the late one taking up `room` of its space.
function edges(room) {
  let x = 0;
  return panes.map(p => { const at = x; x += (p.width + GAP) * (p.late ? room : 1); return at; });
}
const e0 = edges(0), e1 = edges(1);
const photos = panes[index('photos')];
const STOPS = {
  hero: e0[index('photos')] + photos.width / 2 - SCREEN / 2,
  first: e0[index('photos')] - GAP,
  next: e0[index('term')] - GAP,
  opened: e1[index('cal')] - GAP,
};

let vw, vh, flatScale, heroScale, flatY, heroY;
function measure() {
  vw = document.documentElement.clientWidth;
  vh = $('frame').clientHeight;
  const small = vw < 760;
  flatScale = Math.min(vh * .6 / 780, vw * (small ? .86 : .66) / SCREEN);
  heroScale = Math.min(vh * .62 / 696, vw / 860);
  flatY = small ? vh * .43 : Math.max(vh * .3, 190);
  heroY = Math.max(vh * .52, hero.offsetTop + hero.offsetHeight + 36) - 42 * heroScale;
}

let p = 0, nudge = 0, nudgeTo = 0, look = 0, lookTo = 0;
function progress() {
  const r = film.getBoundingClientRect();
  return clamp(-r.top / (r.height - vh));
}

let shownApp = '';
function render(now) {
  const flat = ease(p, 0, .19), screen = ease(p, .1, .23), room = ease(p, .63, .88);
  const k = still.matches ? 0 : (1 - flat) / RADIUS;
  const scale = mix(heroScale, flatScale, flat);
  world.style.transform = `translate(-50%, ${mix(heroY, flatY, flat)}px) scale(${scale})`;

  const drift = still.matches ? 0 : Math.sin(now / 5200) * 90 + look * 130;
  let offset = mix(STOPS.hero + drift, STOPS.first, flat);
  offset = mix(offset, STOPS.next, ease(p, .23, .6));
  offset = mix(offset, STOPS.opened, room) + nudge;

  const left = edges(room);
  panes.forEach((w, i) => {
    const u = left[i] + w.width / 2 - offset - SCREEN / 2;
    const a = u * k;
    const x = k ? Math.sin(a) / k : u, z = k ? (1 - Math.cos(a)) / k : 0;
    const seen = Math.abs(a) < 1.35;
    w.el.style.visibility = seen ? 'visible' : 'hidden';
    if (!seen) return;
    const grow = w.late ? mix(.86, 1, room) : 1;
    w.el.style.opacity = w.late ? ease(p, .69, .82) : 1;
    w.el.style.transform = `translate3d(${x}px, 0, ${z}px) rotateY(${-a}rad) scale(${grow})`;
  });

  desk.style.opacity = mac.style.opacity = haze.style.opacity = screen;
  veils.forEach(v => { v.style.opacity = screen * .7; });
  mac.style.transform = `scale(${mix(1.12, 1, screen)})`;
  mac.style.visibility = screen ? 'visible' : 'hidden';

  const app = p < .42 ? 'Photos' : p < .76 ? 'Calendar' : 'Notes';
  if (app !== shownApp) $('app').textContent = shownApp = app;

  const out = ease(p, .03, .1);
  hero.style.opacity = 1 - out;
  hero.style.transform = `translateY(${-50 * out}px)`;
  hero.style.visibility = out < 1 ? 'visible' : 'hidden';
  [[.1, .16, .33, .38], [.38, .44, .58, .63], [.63, .69, 2, 3]].forEach(([a, b, c, d], i) => {
    const on = ease(p, a, b) * (1 - ease(p, c, d));
    captions[i].style.opacity = on;
    captions[i].style.transform = `translateY(${(1 - ease(p, a, b)) * 24 - ease(p, c, d) * 24}px)`;
  });
}

let visible = true, running = false, last = 0;
function tick(now) {
  if (!visible) { running = false; return; }
  // The film follows the scroll exactly: any smoothing here reads as lag.
  const dt = Math.min(now - last, 50);
  last = now;
  p = progress();
  nudge = mix(nudge, nudgeTo, 1 - Math.exp(-dt / 45));
  look = mix(look, lookTo, 1 - Math.exp(-dt / 320));
  render(now);
  requestAnimationFrame(tick);
}
const wake = () => { if (!running) { running = true; requestAnimationFrame(tick); } };
new IntersectionObserver(([e]) => { visible = e.isIntersecting; if (visible) wake(); }).observe(film);
new ResizeObserver(measure).observe($('frame'));
document.fonts.ready.then(measure);
measure();
p = progress();

// Swipe or drag sideways to move the strip by hand; scrolling on puts it back.
const push = d => { nudgeTo = clamp(nudgeTo + d, -900, 900); };
let lastY = scrollY;
addEventListener('scroll', () => {
  if (Math.abs(scrollY - lastY) > 40) { nudgeTo = 0; lastY = scrollY; }
}, {passive: true});
$('frame').addEventListener('wheel', e => {
  if (Math.abs(e.deltaX) <= Math.abs(e.deltaY)) return;
  e.preventDefault();
  push(e.deltaX / flatScale);
}, {passive: false});
let held = null;
world.addEventListener('pointerdown', e => { held = e.clientX; world.setPointerCapture(e.pointerId); });
world.addEventListener('pointermove', e => { if (held !== null) { push((held - e.clientX) / flatScale); held = e.clientX; } });
for (const end of ['pointerup', 'pointercancel']) world.addEventListener(end, () => { held = null; });
addEventListener('pointermove', e => { if (e.pointerType === 'mouse') lookTo = e.clientX / vw * 2 - 1; }, {passive: true});

/* ---------- Shortcuts: press the keys, watch the strip ---------- */

const third = 1 / 3, half = 1 / 2;
const base = {cols: [['a', third], ['b', half], ['c', third], ['d', half]], focus: 'b', at: 0};
const ACTIONS = [
  {name: 'Move', key: '→', codes: ['ArrowRight', 'KeyL'], said: 'Go to the next window. The strip scrolls just far enough to show it.', from: base, to: {...base, focus: 'c', at: third + half + third - 1}},
  {name: 'Resize', key: 'R', codes: ['KeyR'], said: 'Step through a quarter, a third, half, two thirds and three quarters of the screen.', from: base, to: {...base, cols: [['a', third], ['b', 2 / 3], ['c', third], ['d', half]]}},
  {name: 'Stack', key: '[', codes: ['BracketLeft'], said: 'Put a window in the column to its left, one above the other.', from: {...base, focus: 'c', at: third + half + third - 1}, to: {cols: [['a', third], ['bc', half], ['d', half]], focus: 'c', at: third}},
  {name: 'Pin', key: 'P', codes: ['KeyP'], said: 'Keep a window at the edge while the rest scrolls past it.', from: {...base, focus: 'a'}, to: {...base, focus: 'a', pin: 'a', at: half}},
  {name: 'Centre', key: 'C', codes: ['KeyC'], said: 'Bring a window to the middle of the screen.', from: base, to: {...base, at: third - half / 2}},
];
const mini = $('mini'), blocks = {};
for (const id of 'abcd') { blocks[id] = document.createElement('div'); mini.append(blocks[id]); }
function lay(s) {
  let x = 0;
  for (const [ids, w] of s.cols) {
    [...ids].forEach((id, i) => {
      const st = blocks[id].style, pinned = s.pin === id;
      st.left = (pinned ? 0 : x - s.at) * 100 + '%';
      st.width = w * 100 + '%';
      st.top = i / ids.length * 100 + '%';
      st.height = 100 / ids.length + '%';
      blocks[id].className = (s.focus === id ? 'focus' : '') + (pinned ? ' pinned' : '');
    });
    x += w;
  }
}
let timers = [];
function play(i) {
  const a = ACTIONS[i];
  timers.forEach(clearTimeout);
  $('letter').textContent = a.key;
  $('said').textContent = a.said;
  [...$('acts').children].forEach((b, j) => b.setAttribute('aria-pressed', i === j));
  mini.classList.add('cut'); lay(a.from); mini.offsetWidth; mini.classList.remove('cut');
  timers = [
    setTimeout(() => $('caps').classList.add('down'), 260),
    setTimeout(() => lay(a.to), 340),
    setTimeout(() => $('caps').classList.remove('down'), 620),
  ];
}
ACTIONS.forEach((a, i) => {
  const b = document.createElement('button');
  b.textContent = a.name;
  b.addEventListener('click', () => play(i));
  $('acts').append(b);
});
lay(base);
$('said').textContent = ACTIONS[0].said;
new IntersectionObserver(([e], o) => { if (e.isIntersecting) { o.disconnect(); play(0); } }, {threshold: .7}).observe(mini);
addEventListener('keydown', e => {
  if (!e.ctrlKey || !e.altKey || e.repeat) return;
  const i = ACTIONS.findIndex(a => a.codes.includes(e.code));
  if (i >= 0) { e.preventDefault(); play(i); }
});

/* ---------- Install ---------- */

$('copy').addEventListener('click', async () => {
  const b = $('copy');
  try {
    await navigator.clipboard.writeText($('cmd').textContent);
    b.textContent = 'Copied';
  } catch {
    getSelection().selectAllChildren($('cmd'));
    b.textContent = 'Press ⌘C';
  }
  setTimeout(() => { b.textContent = 'Copy'; }, 2000);
});

// Point the download at the newest release; the link in the page is the fallback.
fetch('https://api.github.com/repos/majnioui/SlideScroll/releases/latest')
  .then(r => r.ok ? r.json() : null)
  .then(r => {
    const dmg = r?.assets?.find(a => a.name.endsWith('.dmg'));
    if (dmg) $('dmg').href = dmg.browser_download_url;
  })
  .catch(() => {});
