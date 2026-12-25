{
  const $ = id => document.getElementById(id), KINDS = [['added', 'Added'], ['changed', 'Changed'], ['removed', 'Removed']];
  const el = (tag, text, cls) => { const e = document.createElement(tag); if (text) e.textContent = text; if (cls) e.className = cls; return e; };
  const day = d => new Date(d + 'T12:00').toLocaleDateString(undefined, {year: 'numeric', month: 'long', day: 'numeric'});
  const get = f => fetch(f, {cache: 'no-cache'}).then(r => r.ok ? r.json() : Promise.reject());

  const tabs = ['new', 'have'];
  if ($('t-new')) {
    const box = $('panels'); let now = '';
    box.addEventListener('transitionend', e => { if (e.target === box) box.style.height = ''; });
    const show = k => {
      if (k === now) return; const from = box.offsetHeight, first = !now; now = k;
      tabs.forEach(q => { $('t-' + q).setAttribute('aria-selected', q === k); $('t-' + q).tabIndex = q === k ? 0 : -1; $('p-' + q).hidden = q !== k; $('p-' + q).className = first ? '' : k === 'have' ? 'in-right' : 'in-left'; });
      $('t-new').parentNode.classList.toggle('second', k === 'have'); if (first) return;
      box.style.height = 'auto'; const to = box.offsetHeight; if (to === from) { box.style.height = ''; return; }
      box.style.height = from + 'px'; box.offsetHeight; box.style.height = to + 'px';
    };
    tabs.forEach((k, i) => { $('t-' + k).onclick = () => show(k); $('t-' + k).onkeydown = e => { if (/^Arrow(Left|Right)$/.test(e.key)) { const o = tabs[1 - i]; show(o); $('t-' + o).focus(); } }; });
    show(location.hash === '#update' ? 'have' : 'new');
    get('manifest.json').then(m => { if (m.full) $('full').textContent = 'For Windows 10 and 11, ' + Math.ceil(m.full / 1048576) + ' MB'; }).catch(() => {});
  }
  get('updates.json').then(all => {
    if ($('ll')) {
      const v = all[0]; $('lv').textContent = 'Version ' + v.version; $('ld').textContent = day(v.date);
      $('ll').replaceChildren(...(v.top || v.added).slice(0, 8).map(t => el('li', t)));
    }
    if (!$('list')) return;
    const draw = only => {
      const out = all.map((v, i) => {
        const kinds = KINDS.filter(([k]) => (!only || only === k) && v[k] && v[k].length); if (only && !kinds.length) return null;
        const a = el('article', '', 'ver'), side = el('div'), main = el('div'), t = el('time', day(v.date)); t.dateTime = v.date;
        side.append(el('h2', 'Version ' + v.version), t); if (!i) side.append(el('p', 'Newest', 'new'));
        if (v.about && !only) main.append(el('p', v.about, 'lead'));
        for (const [k, name] of kinds) { const b = el('section', '', 'kind ' + k), u = el('ul'); u.append(...v[k].map(q => el('li', q))); b.append(el('h3', name), u); main.append(b); }
        a.append(side, main); return a;
      }).filter(Boolean);
      const none = el('p', 'Nothing has been ' + only + ' yet.'); none.style.paddingBlock = '48px'; $('list').replaceChildren(...(out.length ? out : [none]));
    };
    draw('');
    $('pick').onclick = e => { const b = e.target.closest('button'); if (!b) return; for (const q of $('pick').children) q.setAttribute('aria-pressed', q === b); const go = () => draw(b.dataset.k); document.startViewTransition && !matchMedia('(prefers-reduced-motion:reduce)').matches ? document.startViewTransition(go) : go(); };
  }).catch(() => {});
}