/* 3D assembly viewer for Module 7.
   Loads assets/models/biped_revL.glb (every rev L part in its assembled position, built from the team's
   SolidWorks assembly by tools/make_revL_glb.py) and assets/models/biped_revL.json (which step each part belongs to and where it flies in from).
   Step buttons in #steps carry data-step="1".."8". Edit the step text in module7.html, not here. */
import * as THREE from 'three';
import { GLTFLoader } from 'three/addons/loaders/GLTFLoader.js';
import { OrbitControls } from 'three/addons/controls/OrbitControls.js';

const $ = s => document.querySelector(s);
const screen = $('#screen'), ph = $('#ph'), phTxt = $('#phTxt');
const btns = [...document.querySelectorAll('#steps button')];
const N = btns.length;
let step = 1, started = false, ready = false;

const COLORS = { printed: 0xF2A06B, holder: 0x9AA0A8, servo: 0x3F6FD8, horn: 0xF4F4F4, board: 0x1F8F7A, plug: 0xE3C53A, hardware: 0x3A3D45 };

/* ---------- step list and captions (work even before the 3D model loads) ---------- */
let meta = null;
function prettyCount(st) {
  if (!meta) return '';
  const c = {};
  for (const [n, m] of Object.entries(meta.parts)) if (m.step === st) {
    let base = n.replace(/-\d+$/, '').replace(/^\d{3}-[A-Z] /, '').replace(/(\d)x(\d)/g, '$1×$2')
      .replace('ServoMotor 2', 'micro servo').replace(' ABX00027', '').replace(' ABX00041 XT30 under', '')
      .replace('XT30 male plug envelope', 'XT30 battery plug').replace(/ revJ hardware| v6 70mm| screw mount v3| M2 horn| drilled| nut pockets| nut wells CF| nut bosses| linkage/g, '').replace(/^arduino chassis/, 'chassis').replace('kit 18650 holder', 'kit 18650 holder, drilled');
    const code = (n.match(/^(\d{3}-[A-Z])/) || [])[1];
    const key = code ? base + ' (' + code + ')' : base;
    c[key] = (c[key] || 0) + 1;
  }
  return Object.entries(c).map(([k, v]) => (v > 1 ? v + ' × ' : '') + k).join(' · ');
}
function select(i, animate = true) {
  step = Math.max(1, Math.min(N, i));
  btns.forEach((b, k) => b.setAttribute('aria-current', k === step - 1 ? 'step' : 'false'));
  const b = btns[step - 1];
  $('#capT').textContent = 'Step ' + step + ': ' + b.querySelector('b').textContent;
  $('#capD').textContent = b.querySelector('span').textContent;
  $('#capP').textContent = meta ? 'Adds: ' + prettyCount(step) : '';
  if (ready) show(step, animate);
}
btns.forEach((b, k) => b.addEventListener('click', () => select(k + 1)));
$('#stPrev').addEventListener('click', () => select(step - 1));
$('#stNext').addEventListener('click', () => select(step + 1));
$('#stReplay').addEventListener('click', () => select(step));

/* ---------- 3D ---------- */
let renderer, scene, camera, controls, parts = [], anim = null, dirty = true;
const fallback = msg => { ph.hidden = false; ph.innerHTML = '<img src="assets/models/revL_assembled.png" alt="The assembled rev L biped" style="max-height:78%;max-width:90%;background:#fff;border-radius:8px"><span>' + msg + '</span>'; };

function visible() { return window.Deck && (Deck.isDoc() || (Deck.current() && Deck.current().id === 'assembly')); }

async function start() {
  if (started) return; started = true;
  try { meta = await (await fetch('assets/models/biped_revL.json')).json(); select(step, false); } catch (e) { /* captions only */ }
  if (location.protocol === 'file:') { fallback('The 3D view needs the site to be served over the web (it works on GitHub Pages). Opened as a file, it shows this picture instead.'); return; }
  try {
    renderer = new THREE.WebGLRenderer({ antialias: true, alpha: true });
  } catch (e) { fallback('This browser could not start 3D graphics, so here is a picture of the finished robot.'); return; }
  renderer.setPixelRatio(Math.min(2, devicePixelRatio || 1));
  screen.prepend(renderer.domElement);
  renderer.domElement.setAttribute('aria-label', '3D view of the robot being assembled. Drag to rotate, scroll or pinch to zoom.');
  scene = new THREE.Scene();
  camera = new THREE.PerspectiveCamera(32, 16 / 9, 1, 5000);
  scene.add(new THREE.HemisphereLight(0xffffff, 0x8a8f99, 1.6));
  const d1 = new THREE.DirectionalLight(0xffffff, 1.6); d1.position.set(-300, 500, 400); scene.add(d1);
  const d2 = new THREE.DirectionalLight(0xffffff, 0.6); d2.position.set(400, 200, -300); scene.add(d2);
  controls = new OrbitControls(camera, renderer.domElement);
  controls.enableDamping = true; controls.minDistance = 120; controls.maxDistance = 900;
  controls.addEventListener('change', () => dirty = true);
  phTxt.textContent = 'Loading the 3D model…';
  const gltf = await new GLTFLoader().loadAsync('assets/models/biped_revL.glb');
  const root = gltf.scene; scene.add(root);
  const byName = {};
  if (meta) for (const [n, m] of Object.entries(meta.parts)) byName[THREE.PropertyBinding.sanitizeNodeName(n)] = m;
  root.traverse(o => {
    if (!o.isMesh) return;
    let m = byName[o.name];
    if (!m && o.parent) m = byName[o.parent.name];
    if (!m) return;
    o.material = new THREE.MeshStandardMaterial({ color: COLORS[m.kind], roughness: m.kind === 'hardware' ? 0.45 : 0.7, metalness: m.kind === 'hardware' ? 0.5 : 0.05 });
    o.userData = { step: m.step, kind: m.kind, home: o.position.clone(), off: new THREE.Vector3(...m.off), base: new THREE.Color(COLORS[m.kind]) };
    parts.push(o);
  });
  camera.position.set(-330, 230, 420); controls.target.set(0, -10, 0); controls.update();
  ready = true; ph.hidden = true;
  new ResizeObserver(resize).observe(screen); resize();
  show(step, true); loop();
}

function resize() {
  if (!renderer) return;
  const w = screen.clientWidth, h = screen.clientHeight;
  renderer.setSize(w, h, false); renderer.domElement.style.width = '100%'; renderer.domElement.style.height = '100%';
  camera.aspect = w / h; camera.updateProjectionMatrix(); dirty = true;
}

const ease = t => 1 - Math.pow(1 - t, 3);
const faded = new THREE.Color(0xdcdfe4);
function show(s, animate) {
  const reduce = matchMedia('(prefers-reduced-motion: reduce)').matches;
  for (const o of parts) {
    const u = o.userData;
    o.visible = u.step <= s;
    o.material.color.copy(u.base);
    if (u.step < s) o.material.color.lerp(faded, 0.45);
    o.material.emissive.setHex(0);
    o.position.copy(u.home);
  }
  anim = animate && !reduce ? { s, t0: performance.now() } : null;
  frame(s, !reduce);
  dirty = true;
}

/* glide the camera so everything visible at this step fills the view */
let glide = null;
function frame(s, smooth) {
  const box = new THREE.Box3();
  for (const o of parts) if (o.userData.step <= s) box.expandByObject(o);
  if (box.isEmpty()) return;
  const sphere = box.getBoundingSphere(new THREE.Sphere());
  const dist = sphere.radius / Math.sin(THREE.MathUtils.degToRad(camera.fov / 2)) * (camera.aspect < 1 ? 1.35 : 1.08);
  const dir = camera.position.clone().sub(controls.target).normalize();
  const to = { target: sphere.center.clone(), pos: sphere.center.clone().addScaledVector(dir, dist) };
  if (!smooth) { controls.target.copy(to.target); camera.position.copy(to.pos); controls.update(); return; }
  glide = { t0: performance.now(), fromT: controls.target.clone(), fromP: camera.position.clone(), ...to };
}

function loop() {
  requestAnimationFrame(loop);
  if (!visible()) return;
  if (anim) {
    const t = (performance.now() - anim.t0) / 1000;
    let done = true;
    for (const o of parts) {
      const u = o.userData; if (u.step !== anim.s) continue;
      const delay = u.kind === 'hardware' ? 0.55 : 0.1;
      const k = Math.min(1, Math.max(0, (t - delay) / 1.1));
      if (k < 1) done = false;
      o.position.copy(u.home).addScaledVector(u.off, 1 - ease(k));
      const glow = Math.max(0, 1 - Math.max(0, t - delay - 1.1) / 0.8);
      o.material.emissive.setRGB(0.18 * glow, 0.14 * glow, 0.02 * glow);
    }
    if (done && t > 3) { anim = null; parts.forEach(o => o.material.emissive.setHex(0)); }
    dirty = true;
  }
  if (glide) {
    const k = Math.min(1, (performance.now() - glide.t0) / 900), e = ease(k);
    controls.target.lerpVectors(glide.fromT, glide.target, e);
    camera.position.lerpVectors(glide.fromP, glide.pos, e);
    if (k >= 1) glide = null;
    dirty = true;
  }
  if (controls.update()) dirty = true;
  if (dirty) { renderer.render(scene, camera); dirty = false; }
}

/* start when the assembly slide is first shown (the model is only downloaded then) */
select(1, false);
const maybeStart = s => { if (Deck.isDoc() || (s && s.id === 'assembly')) start(); };
Deck.onEnter(maybeStart);
maybeStart(Deck.current());
