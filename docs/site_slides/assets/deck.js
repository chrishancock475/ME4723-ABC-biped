/* Shared slide engine for every module page.
   A page needs: <main id="deck"> with <section class="slide" id=".." data-title="..">,
   the #hud / #ov / #prog markup, then:  Deck.start();
   Page scripts can add:  Deck.anim(canvas, t => draw(t))   and   Deck.onEnter(slide => ...) */
window.Deck = (function () {
  const $ = s => document.querySelector(s), $$ = s => [...document.querySelectorAll(s)];
  const body = document.body;
  const reduce = matchMedia('(prefers-reduced-motion: reduce)').matches;
  let slides = [], N = 0, cur = 0, doc = false;
  const hooks = [], anims = [], C = {};

  function setup() {
    slides = $$('.slide'); N = slides.length;
    /* kickers and reveal order */
    slides.forEach((s, i) => {
      const w = s.querySelector('.wrap');
      if (i > 0) { const k = document.createElement('p'); k.className = 'kick'; k.innerHTML = '<b>' + String(i).padStart(2, '0') + '</b>' + s.dataset.title; w.prepend(k); }
      let n = i === 0 ? 1 : 0;
      const mark = el => { el.classList.add('rv'); el.style.setProperty('--i', n++); };
      [...w.children].forEach(ch => {
        const parts = ch.matches('.two,.hero,.asm') ? [...ch.children] : [ch];
        parts.forEach(p => {
          if (p.matches('.grid,.flow')) [...p.children].forEach(mark);
          else if (p.matches('div') && !p.matches('.tw,.card,.note,.eq,.gm,.demo')) [...p.children].forEach(mark);
          else mark(p);
        });
      });
    });
    /* copy buttons on code */
    $$('pre').forEach(pre => {
      const box = document.createElement('div'); box.className = 'codebox'; pre.replaceWith(box); box.append(pre);
      const b = document.createElement('button'); b.className = 'copy'; b.type = 'button'; b.textContent = 'Copy'; box.append(b);
      b.onclick = () => { navigator.clipboard && navigator.clipboard.writeText(pre.innerText).then(() => { b.textContent = 'Copied'; setTimeout(() => b.textContent = 'Copy', 1400); }, () => {}); };
    });
    /* overview */
    const g = $('#ovGrid');
    slides.forEach((s, i) => { const b = document.createElement('button'); b.innerHTML = '<span>' + String(i).padStart(2, '0') + '</span>' + s.dataset.title; b.onclick = () => { closeOv(); go(i); }; g.append(b); });
    $('#ovBtn').onclick = openOv;
    $('#prev').onclick = () => go(cur - 1); $('#next').onclick = () => go(cur + 1);
    $$('[data-go]').forEach(b => b.onclick = () => go(+b.dataset.go));
    $$('[data-go-id]').forEach(b => b.onclick = () => go(slides.findIndex(s => s.id === b.dataset.goId)));
    $('#modeBtn').onclick = () => {
      if (doc) { let best = 0; slides.forEach((s, i) => { if (s.getBoundingClientRect().top < innerHeight * 0.4) best = i; }); cur = best; }
      setMode(!doc);
    };
    /* keys and swipes */
    document.addEventListener('keydown', e => {
      if (e.target.closest && e.target.closest('input,textarea,select,video,[contenteditable]')) return;
      if (!$('#ov').hidden) { if (e.key === 'Escape' || e.key === 'o' || e.key === 'O') closeOv(); return; }
      if (doc) return;
      if (e.key === 'ArrowRight' || e.key === 'PageDown') { e.preventDefault(); go(cur + 1); }
      else if (e.key === 'ArrowLeft' || e.key === 'PageUp') { e.preventDefault(); go(cur - 1); }
      else if (e.key === 'Home') go(0); else if (e.key === 'End') go(N - 1);
      else if (e.key === 'o' || e.key === 'O') openOv();
    });
    let tx = 0, ty = 0, tOk = false;
    document.addEventListener('touchstart', e => { const t = e.touches[0]; tx = t.clientX; ty = t.clientY; tOk = !doc && !e.target.closest('.tw,pre,canvas,input,video,.screen'); }, { passive: true });
    document.addEventListener('touchend', e => { if (!tOk) return; const t = e.changedTouches[0], dx = t.clientX - tx, dy = t.clientY - ty; if (Math.abs(dx) > 60 && Math.abs(dx) > 1.5 * Math.abs(dy)) go(cur + (dx < 0 ? 1 : -1)); }, { passive: true });
    addEventListener('hashchange', () => { const i = slides.findIndex(s => '#' + s.id === location.hash); if (i >= 0 && i !== cur) go(i, false); });
  }

  function openOv() { $('#ov').hidden = false; const g = $('#ovGrid'); [...g.children].forEach((x, i) => x.setAttribute('aria-current', i === cur)); g.children[cur].focus(); }
  function closeOv() { $('#ov').hidden = true; }

  function go(i, push = true) {
    i = Math.max(0, Math.min(N - 1, i));
    if (doc) { slides[i].scrollIntoView({ behavior: reduce ? 'auto' : 'smooth' }); return; }
    const was = cur; cur = i;
    slides.forEach((s, k) => { s.classList.toggle('on', k === i); s.classList.toggle('past', k < i); s.setAttribute('aria-hidden', k !== i); s.inert = k !== i; });
    if (was !== i) slides[i].scrollTop = 0;
    $('#count').textContent = (i + 1) + ' / ' + N;
    $('#hudT').textContent = slides[i].dataset.title;
    $('#prev').disabled = i === 0; $('#next').disabled = i === N - 1;
    $('#prog').style.width = ((i + 1) / N * 100) + '%';
    if (push) history.replaceState(null, '', '#' + slides[i].id);
    enter(slides[i]);
  }

  function setMode(d) {
    doc = d; body.classList.toggle('doc', d);
    $('#modeBtn').innerHTML = d ? '▶ <span class="lbl">Slides</span>' : '≡ <span class="lbl">One page</span>';
    slides.forEach(s => { s.inert = false; s.removeAttribute('aria-hidden'); });
    if (d) { $('#hudT').textContent = 'One-page view'; slides.forEach(s => { s.classList.remove('past'); enter(s, true); }); requestAnimationFrame(() => slides[cur].scrollIntoView()); }
    else go(cur);
  }

  function enter(s, quiet) {
    s.querySelectorAll('iframe[data-src]').forEach(f => { if (!f.src) f.src = f.dataset.src; });
    s.querySelectorAll('[data-count]').forEach(el => {
      const end = +el.dataset.count; if (reduce || quiet) { el.textContent = end; return; }
      const t0 = performance.now(); (function tick(t) { const k = Math.min(1, (t - t0) / 900); el.textContent = Math.round(end * (1 - Math.pow(1 - k, 3))); if (k < 1) requestAnimationFrame(tick); })(t0);
    });
    hooks.forEach(f => f(s));
  }

  /* canvas helpers */
  function readColors() { const st = getComputedStyle(document.documentElement); ['ink', 'mute', 'line', 'primary', 'orange', 'accent', 'card', 'sky', 'lime'].forEach(n => C[n] = st.getPropertyValue('--' + n).trim()); }
  function fit(cv, c) { const r = cv.getBoundingClientRect(), d = Math.min(2, devicePixelRatio || 1), W = Math.max(1, Math.round(r.width * d)), H = Math.max(1, Math.round(r.height * d)); if (cv.width !== W || cv.height !== H) { cv.width = W; cv.height = H; } c.setTransform(d, 0, 0, d, 0, 0); c.clearRect(0, 0, r.width, r.height); return [r.width, r.height]; }
  function loop(ms) { const t = ms / 1000; readColors(); anims.forEach(a => { if (doc || a.s.classList.contains('on')) { try { a.f(t); } catch (e) { console.error(e); } } }); requestAnimationFrame(loop); }

  function start() {
    setup(); readColors();
    const i = slides.findIndex(s => '#' + s.id === location.hash); cur = i >= 0 ? i : 0;
    setMode(new URLSearchParams(location.search).get('view') === 'page');
    requestAnimationFrame(loop);
  }

  return {
    start, go, fit, C,
    onEnter: f => hooks.push(f),
    anim: (el, f) => anims.push({ s: el.closest('.slide'), f }),
    isDoc: () => doc,
    current: () => slides[cur]
  };
})();
